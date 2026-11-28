import express from 'express';
import * as projectController from '../controllers/projectController.js';
import { protect, authorize } from '../middlewares/authMiddleware.js';

const router = express.Router();

router.use(protect, authorize('admin', 'general_director', 'director', 'storekeeper', 'foreman', 'supplier'));

router.get('/', projectController.getProjects);
router.post('/', authorize('admin', 'general_director', 'director'), (req, res, next) => {
  if (req.user.projectIds != null) return res.status(403).json({ message: 'Жаңа нысанды әкімші ашады.' });
  next();
}, projectController.createProject);

export default router;
