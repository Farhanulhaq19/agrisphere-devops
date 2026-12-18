// Expert routes — SERVICE LAYER (REST API), module: agri_inputs.
// Only maps URLs to controller functions; all logic lives in controllers/agri_inputs/expert.controller.js.
const express = require('express');
const c = require('../../controllers/agri_inputs/expert.controller');
const { requireRole } = c; // middleware (who may call)

const router = express.Router();

router.get('/queries', c.getQueries);
router.post('/queries', c.createQueries);
router.get('/expert/queries', requireRole('expert', 'supplier', 'admin'), c.getExpertQueries);
router.post('/expert/queries/:id/answer', requireRole('expert', 'supplier', 'admin'), c.postExpertQueriesAnswer);

module.exports = router;
