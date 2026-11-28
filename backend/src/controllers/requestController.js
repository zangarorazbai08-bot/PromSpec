import { requestService } from '../services/requestService.js';
import { warehouseService } from '../services/warehouseService.js';
import { randomUUID } from 'node:crypto';

export const getRequests = async (req, res, next) => {
  try {
    const filters = { ...req.query };
    if (req.user.role === 'foreman') filters.foreman_id = req.user.id;
    const requests = await requestService.getRequests(filters);
    res.json({ requests });
  } catch (error) { next(error); }
};

export const getRequestById = async (req, res, next) => {
  try {
    const request = await requestService.getById(req.params.id);
    if (req.user.role === 'foreman' && request.foreman_id !== req.user.id) {
      return res.status(403).json({ message: 'Бұл өтінім сізге тиесілі емес.' });
    }
    request.dispatches = await warehouseService.dispatches(request.id);
    res.json({ request });
  } catch (error) { next(error); }
};

export const createRequest = async (req, res, next) => {
  try {
    if (req.user.projectIds != null && !req.user.projectIds.includes(Number(req.body.project_id))) {
      return res.status(403).json({ message: 'Бұл нысанға қолжетімділік жоқ.' });
    }
    const request = await requestService.createRequest(req.body, req.user.id);
    res.status(201).json({ request });
  } catch (error) { next(error); }
};

// Storekeeper issues materials from warehouse
export const issueRequest = async (req, res, next) => {
  try {
    const request = await requestService.getById(req.params.id);
    const items = request.items.map(line => ({
      id: line.id, quantity: Math.round((Number(line.quantity) - Number(line.issued_quantity)) * 100) / 100
    })).filter(line => line.quantity > 0);
    await warehouseService.dispatch(request.id, { operation_key: randomUUID(), items }, req.user);
    res.json({ request: await requestService.getById(request.id) });
  } catch (error) { next(error); }
};

// Foreman confirms receipt
export const confirmReceipt = async (req, res, next) => {
  try {
    const request = await requestService.confirmReceipt(req.params.id, req.user.id, req.body?.notes);
    res.json({ request });
  } catch (error) { next(error); }
};

export const updateStatus = async (req, res, next) => {
  try {
    const { status } = req.body;
    const request = await requestService.updateStatus(req.params.id, status, req.user.id);
    res.json({ request });
  } catch (error) { next(error); }
};
