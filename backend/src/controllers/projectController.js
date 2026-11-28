import { projectService } from '../services/projectService.js';

export const getProjects = async (req, res, next) => {
  try {
    const rows = await projectService.getProjects();
    const projects = req.user.projectIds == null ? rows : rows.filter(row => req.user.projectIds.includes(row.id));
    res.json({ projects });
  } catch (error) {
    next(error);
  }
};

export const createProject = async (req, res, next) => {
  try {
    const project = await projectService.createProject(req.body);
    res.status(201).json({ project });
  } catch (error) {
    next(error);
  }
};
