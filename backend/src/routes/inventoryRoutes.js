import express from 'express';
import * as inventoryController from '../controllers/inventoryController.js';
import { protect, authorize } from '../middlewares/authMiddleware.js';
import { warehouseService } from '../services/warehouseService.js';
import asyncHandler from '../utils/asyncHandler.js';

const router = express.Router();

router.use(protect, authorize('admin', 'director', 'general_director', 'storekeeper', 'foreman', 'supplier'));

const warehouseWrite = authorize('admin', 'director', 'general_director', 'storekeeper');
const allowedWarehouses = async (req, ...ids) => {
  if (req.user.projectIds == null) return;
  const available = await warehouseService.list(req.user.projectIds);
  if (ids.some(id => id != null && !available.some(row => row.id === Number(id)))) {
    throw Object.assign(new Error('Бұл қоймаға қолжетімділік жоқ.'), { status: 403 });
  }
};
router.get('/warehouses', asyncHandler(async (req, res) => {
  res.json({ warehouses: await warehouseService.list(req.user.projectIds) });
}));
router.post('/warehouses', authorize('admin', 'general_director'), asyncHandler(async (req, res) => {
  res.status(201).json({ warehouse: await warehouseService.create(req.body) });
}));
router.get('/warehouses/:id/materials', asyncHandler(async (req, res) => {
  await allowedWarehouses(req, req.params.id);
  res.json({ materials: await warehouseService.balances(req.params.id, req.query.search) });
}));
router.post('/adjustments', warehouseWrite, asyncHandler(async (req, res) => {
  await allowedWarehouses(req, req.body.warehouse_id, req.body.destination_id);
  res.status(201).json(await warehouseService.adjust(req.body, req.user.id));
}));
router.post('/receipts', warehouseWrite, asyncHandler(async (req, res) => {
  await allowedWarehouses(req, req.body.warehouse_id);
  res.status(201).json(await warehouseService.receive(req.body, req.user.id));
}));

router.get('/', inventoryController.getTransactions);

// Only admin, director, storekeeper can add direct inventory transactions
router.post('/', authorize('admin', 'director', 'storekeeper'), inventoryController.addTransaction);
router.post('/scan', warehouseWrite, inventoryController.scanImage);
router.post('/add-scanned', authorize('admin', 'director', 'storekeeper'), inventoryController.addScannedProduct);

export default router;
