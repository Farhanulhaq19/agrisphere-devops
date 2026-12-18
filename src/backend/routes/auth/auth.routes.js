// Auth routes — SERVICE LAYER (REST API), module: auth.
// Only maps URLs to controller functions; all logic lives in controllers/auth/auth.controller.js.
const express = require('express');
const c = require('../../controllers/auth/auth.controller');
const { codeLimit, loginLimit, requireAuth } = c; // middleware (who may call)

const router = express.Router();

router.post('/signup', codeLimit, c.postSignup);
router.post('/send-otp', codeLimit, c.postSendOtp);
router.post('/verify-email', codeLimit, c.postVerifyEmail);
router.post('/login', loginLimit, c.postLogin);
router.post('/forgot-password', codeLimit, c.postForgotPassword);
router.post('/reset-password', codeLimit, c.postResetPassword);
router.post('/change-password', requireAuth, loginLimit, c.postChangePassword);
router.post('/switch-role', requireAuth, c.postSwitchRole);
router.post('/add-role', requireAuth, c.postAddRole);
router.post('/remove-role', requireAuth, c.postRemoveRole);
router.put('/account', requireAuth, c.updateAccount);
router.post('/google', loginLimit, c.postGoogle);
router.get('/me', requireAuth, c.getMe);

module.exports = router;
