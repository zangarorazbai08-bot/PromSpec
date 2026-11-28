import { userService } from '../services/userService.js';

export const getUsers = async (req, res, next) => {
  try {
    const users = await userService.getUsers();
    res.json({ users });
  } catch (error) {
    next(error);
  }
};

export const approveUser = async (req, res, next) => {
  try {
    const user = await userService.approveUser(req.params.id, req.body, req.user.id);
    res.json({ user });
  } catch (error) {
    next(error);
  }
};

// Admin creates an employee directly (no self-registration)
export const createEmployee = async (req, res, next) => {
  try {
    const user = await userService.createEmployee(req.body);
    res.status(201).json({ user, message: 'Қызметкер сәтті тіркелді' });
  } catch (error) {
    next(error);
  }
};

// Admin deletes a user
export const deleteUser = async (req, res, next) => {
  try {
    await userService.deleteUser(req.params.id);
    res.json({ success: true, message: 'Пайдаланушы жойылды' });
  } catch (error) {
    next(error);
  }
};

export const updateProfile = async (req, res, next) => {
  try {
    const user = await userService.updateProfile(req.user.id, req.body);
    res.json({ user });
  } catch (error) {
    next(error);
  }
};

export const updatePassword = async (req, res, next) => {
  try {
    const { oldPassword, newPassword } = req.body;
    const result = await userService.updatePassword(req.user.id, oldPassword, newPassword);
    res.json(result);
  } catch (error) {
    next(error);
  }
};
