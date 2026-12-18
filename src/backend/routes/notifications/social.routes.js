// Social routes — SERVICE LAYER (REST API), module: notifications.
// Only maps URLs to controller functions; all logic lives in controllers/notifications/social.controller.js.
const express = require('express');
const c = require('../../controllers/notifications/social.controller');

const router = express.Router();

router.get('/favorites', c.getFavorites);
router.get('/favorites/ids', c.getFavoritesIds);
router.post('/favorites/toggle', c.postFavoritesToggle);
router.post('/chats/start', c.postChatsStart);
router.get('/chats', c.getChats);
router.get('/chats/unread', c.getChatsUnread);
router.get('/chats/:id/messages', c.getChatsMessages);
router.post('/chats/:id/messages', c.postChatsMessages);
router.post('/devices', c.createDevices);
router.delete('/devices', c.removeDevices);

module.exports = router;
