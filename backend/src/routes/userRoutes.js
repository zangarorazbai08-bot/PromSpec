import express from 'express';
import * as userController from '../controllers/userController.js';
import { protect, authorize } from '../middlewares/authMiddleware.js';

const router = express.Router();
router.use(protect);

// Profile endpoints
router.put('/profile', userController.updateProfile);
router.put('/profile/password', userController.updatePassword);

// Only ADMIN can see all users and approve them
router.get('/', authorize('admin', 'general_director', 'director'), userController.getUsers);
router.patch('/:id/approve', authorize('admin'), userController.approveUser);

// Admin creates employees directly (no self-registration)
router.post('/create-employee', authorize('admin'), userController.createEmployee);

// Admin deletes a user
router.delete('/:id', authorize('admin'), userController.deleteUser);

export default router;
