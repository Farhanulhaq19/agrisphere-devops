// Farmer routes — SERVICE LAYER (REST API), module: farm.
// Only maps URLs to controller functions; all logic lives in controllers/farm/farmer.controller.js.
const express = require('express');
const c = require('../../controllers/farm/farmer.controller');

const router = express.Router();

router.get('/dashboard', c.getDashboard);
router.get('/crops', c.getCrops);
router.get('/crops/:id', c.getCropsById);
router.post('/crops', c.createCrops);
router.patch('/crops/:id', c.updateCropsById);
router.post('/crops/:id/tasks/:tid/toggle', c.postCropsTasksToggle);
router.delete('/crops/:id', c.removeCropsById);

module.exports = router;
