// Ai routes — SERVICE LAYER (REST API), module: ai.
// Only maps URLs to controller functions; all logic lives in controllers/ai/ai.controller.js.
const express = require('express');
const c = require('../../controllers/ai/ai.controller');
const { chatLimit } = c; // middleware (who may call)

const router = express.Router();

router.get('/ai/chat', c.getAiChat);
router.delete('/ai/chat', c.removeAiChat);
router.post('/ai/chat', chatLimit, c.createAiChat);
router.get('/ai/status', c.getAiStatus);

router.provider = c.provider;

module.exports = router;
