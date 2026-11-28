import pool from '../db/pool.js';

export function addExecutiveMeetingRoutes(router, { authorizeAssistant, run, fail, text, aiDraft, validatedDueDate }) {
  const endpoint = (method, path, handler) => router[method](path, authorizeAssistant, run(handler));
  const meetingId = req => {
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id < 1 || id > 2147483647) throw fail(400, 'Жиналыс нөмірі жарамсыз.');
    return id;
  };
  async function membership(id, userId) {
    const { rows: [room] } = await pool.query(`SELECT m.*, p.state, p.consent
      FROM executive_meetings m JOIN executive_meeting_members p ON p.meeting_id=m.id
      WHERE m.id=$1 AND p.user_id=$2`, [id, userId]);
    if (!room) throw fail(404, 'Жиналыс табылмады.');
    return room;
  }

  endpoint('post', '/meetings', async (req, res) => {
    const recording = req.body.recording === true;
    const { rows: [room] } = await pool.query(`WITH recipients AS MATERIALIZED (
        SELECT id FROM users WHERE id<>$1 AND is_approved AND role='director' AND ai_enabled
      ), room AS (
        INSERT INTO executive_meetings(host_id, host_name, host_role, recording)
        SELECT $1,$2,$3,$4 WHERE EXISTS (SELECT 1 FROM recipients) RETURNING *
      ), members AS (
        INSERT INTO executive_meeting_members(meeting_id,user_id,state,consent)
        SELECT id,$1,'joined',$4 FROM room
        UNION ALL SELECT room.id,recipients.id,'invited',false FROM room CROSS JOIN recipients
      ) SELECT * FROM room`, [req.user.id, req.user.fullName, req.user.role, recording]);
    if (!room) throw fail(409, 'Stroy AI рұқсаты бар директор әзірге жоқ.');
    res.status(201).json({ room });
  });

  endpoint('get', '/meetings/incoming', async (req, res) => {
    const { rows: [room] } = await pool.query(`SELECT m.id,m.host_name,m.recording
      FROM executive_meetings m JOIN executive_meeting_members p ON p.meeting_id=m.id
      WHERE p.user_id=$1 AND p.state='invited' AND m.ended_at IS NULL
        AND m.created_at > now()-interval '2 minutes' ORDER BY m.created_at DESC LIMIT 1`, [req.user.id]);
    res.json({ room: room ?? null });
  });

  async function deliverDocuments(id, userId) {
    const room = await membership(id, userId);
    if (!room.ended_at || !room.recording || room.documents_at) return;
    const { rows: members } = await pool.query(`SELECT p.user_id,u.full_name,p.transcript
      FROM executive_meeting_members p JOIN users u ON u.id=p.user_id
      WHERE p.meeting_id=$1 AND p.consent AND p.state IN ('joined','left') ORDER BY p.user_id`, [id]);
    if (members.length < 2 || members.some(person => person.transcript == null)) return;
    const source = members.map(person =>
      `[${person.user_id === room.host_id ? 'meeting host' : 'director'}] ${person.user_id} ${person.full_name}:\n${person.transcript}`
    ).join('\n\n');
    const drafts = await aiDraft('meeting', source);
    const recipients = members.filter(person => person.user_id !== room.host_id);
    const assignments = recipients.flatMap(person => {
      const draft = drafts.assignments.find(item => item.recipient_id === person.user_id);
      return draft ? [{ ...draft, due_at: validatedDueDate(draft.due_at) }] : [];
    });
    await pool.query(`WITH finished AS (
      UPDATE executive_meetings SET documents_at=now() WHERE id=$1 AND documents_at IS NULL RETURNING *
    ) INSERT INTO workspace_tasks
      (author_id,author_name,author_role,assignee_id,assignee_name,title,details,due_at,meeting_id)
    SELECT f.host_id,f.host_name,f.host_role,u.id,u.full_name,d.title,d.details,d.due_at,f.id
    FROM finished f CROSS JOIN jsonb_to_recordset($2::jsonb) d(recipient_id INT,title TEXT,details TEXT,due_at TIMESTAMPTZ)
    JOIN users u ON u.id=d.recipient_id AND u.is_approved
    ON CONFLICT (meeting_id,assignee_id) WHERE meeting_id IS NOT NULL DO NOTHING`, [id, JSON.stringify(assignments)]);
  }

  endpoint('patch', '/meetings/:id', async (req, res) => {
    const id = meetingId(req);
    const user = req.user.id;
    const room = await membership(id, user);
    const { action } = req.body;
    if (action === 'join') {
      if (room.host_id === user || (room.recording && req.body.consent !== true)) throw fail(409, 'Жазбаға нақты келісім қажет.');
      const { rowCount } = await pool.query(`UPDATE executive_meeting_members p SET state='joined', consent=m.recording
        FROM executive_meetings m WHERE m.id=p.meeting_id AND p.meeting_id=$1 AND p.user_id=$2
          AND p.state='invited' AND m.ended_at IS NULL AND m.created_at > now()-interval '2 minutes'`, [id,user]);
      if (!rowCount) throw fail(409, 'Жиналыс шақыруының мерзімі бітті.');
    } else if (action === 'leave') {
      await pool.query(`UPDATE executive_meeting_members SET state=CASE WHEN state='invited' THEN 'declined' ELSE 'left' END
        WHERE meeting_id=$1 AND user_id=$2 AND state IN ('invited','joined')`, [id,user]);
      if (room.host_id === user) await pool.query('UPDATE executive_meetings SET ended_at=COALESCE(ended_at,now()) WHERE id=$1',[id]);
    } else throw fail(400, 'Жиналыс әрекеті жарамсыз.');
    res.json({ ok: true });
  });

  endpoint('get', '/meetings/:id', async (req, res) => {
    const id = meetingId(req);
    const room = await membership(id, req.user.id);
    if (!['joined','left'].includes(room.state)) throw fail(403, 'Алдымен шақыруды қабылдаңыз.');
    const after = Number(req.query.after ?? 0);
    if (!Number.isSafeInteger(after) || after < 0) throw fail(400, 'Қоңырау күйі жарамсыз.');
    const [members, signals] = await Promise.all([
      pool.query(`SELECT p.user_id id, p.state, u.full_name FROM executive_meeting_members p
        JOIN users u ON u.id=p.user_id WHERE p.meeting_id=$1 ORDER BY p.user_id`, [id]),
      pool.query(`SELECT id,sender_id,kind,payload FROM executive_meeting_signals
        WHERE meeting_id=$1 AND target_id=$2 AND id>$3 ORDER BY id LIMIT 150`, [id,req.user.id,after]),
    ]);
    res.json({ room, members: members.rows, signals: signals.rows });
  });

  endpoint('post', '/meetings/:id/signals', async (req, res) => {
    const id = meetingId(req);
    const room = await membership(id,req.user.id);
    const { target, kind, payload } = req.body;
    if (room.state !== 'joined' || room.ended_at || !Number.isInteger(target) || target < 1 || target > 2147483647 ||
        target === req.user.id || !['offer','answer','ice'].includes(kind) || !payload || typeof payload !== 'object' || JSON.stringify(payload).length > 32000) {
      throw fail(400, 'Жиналыс сигналы жарамсыз.');
    }
    const { rowCount } = await pool.query(`INSERT INTO executive_meeting_signals(meeting_id,sender_id,target_id,kind,payload)
      SELECT $1,$2,$3,$4,$5 FROM executive_meeting_members WHERE meeting_id=$1 AND user_id=$3 AND state='joined'
      AND (SELECT count(*) FROM executive_meeting_signals WHERE meeting_id=$1 AND sender_id=$2 AND target_id=$3)<150`,
    [id,req.user.id,target,kind,JSON.stringify(payload)]);
    if (!rowCount) throw fail(409, 'Қатысушы байланыстан шықты немесе сигнал шегіне жетті.');
    res.status(201).json({ ok: true });
  });

  endpoint('post', '/meetings/:id/transcript', async (req, res) => {
    const id = meetingId(req);
    const room = await membership(id, req.user.id);
    if (!room.recording || !room.consent || (room.state !== 'left' && (!room.ended_at || room.state !== 'joined'))) {
      throw fail(403, 'Жазба жиналыстан шыққан соң өңделеді.');
    }
    if (req.body.audio || req.body.empty === true) {
      const { transcript } = req.body.audio ? await aiDraft('transcript', '', req.body.audio) : { transcript: '' };
      await pool.query(`UPDATE executive_meeting_members SET transcript=$3 WHERE meeting_id=$1 AND user_id=$2
        AND transcript IS NULL`, [id,req.user.id,text(transcript,8000)]);
    }
    await deliverDocuments(id, req.user.id);
    res.json({ ok: true });
  });
}
