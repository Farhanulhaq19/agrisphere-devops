// Profile routes — SERVICE LAYER (REST API), module: auth.
// Only maps URLs to controller functions; all logic lives in controllers/auth/profile.controller.js.
const express = require('express');
const c = require('../../controllers/auth/profile.controller');

const router = express.Router();

router.get('/me', c.getMe);
router.put('/profile', c.updateProfile);
router.get('/notifications', c.getNotifications);
router.post('/notifications/read', c.postNotificationsRead);

module.exports = router;
