// Machinery routes — SERVICE LAYER (REST API), module: machinery.
// Only maps URLs to controller functions; all logic lives in controllers/machinery/machinery.controller.js.
const express = require('express');
const c = require('../../controllers/machinery/machinery.controller');
const { loggedIn, owner } = c; // middleware (who may call)

const router = express.Router();

router.get('/machinery/categories', c.getMachineryCategories);
router.get('/machinery', c.getMachinery);
router.get('/machinery/:id', c.getMachineryById);
router.post('/machinery/:id/book', loggedIn, c.postMachineryBook);
router.get('/machinery-bookings/mine', loggedIn, c.getMachineryBookingsMine);
router.get('/machinery-bookings/:id', loggedIn, c.getMachineryBookingsById);
router.patch('/machinery-bookings/:id/cancel', loggedIn, c.updateMachineryBookingsCancel);
router.post('/machinery-bookings/:id/pay', loggedIn, c.postMachineryBookingsPay);
router.patch('/machinery-bookings/:id/payment', owner, c.updateMachineryBookingsPayment);
router.post('/machinery-bookings/:id/rate', loggedIn, c.postMachineryBookingsRate);
router.get('/machinery-owner/dashboard', owner, c.getMachineryOwnerDashboard);
router.get('/machinery-owner/machines', owner, c.getMachineryOwnerMachines);
router.post('/machinery-owner/machines', owner, c.createMachineryOwnerMachines);
router.put('/machinery-owner/machines/:id', owner, c.updateMachineryOwnerMachinesById);
router.patch('/machinery-owner/machines/:id/status', owner, c.updateMachineryOwnerMachinesStatus);
router.delete('/machinery-owner/machines/:id', owner, c.removeMachineryOwnerMachinesById);
router.get('/machinery-owner/technicians', owner, c.getMachineryOwnerTechnicians);
router.post('/machinery-owner/technicians', owner, c.createMachineryOwnerTechnicians);
router.put('/machinery-owner/technicians/:id', owner, c.updateMachineryOwnerTechniciansById);
router.delete('/machinery-owner/technicians/:id', owner, c.removeMachineryOwnerTechniciansById);
router.get('/machinery-owner/bookings', owner, c.getMachineryOwnerBookings);
router.get('/machinery-owner/schedule', owner, c.getMachineryOwnerSchedule);
router.patch('/machinery-bookings/:id/respond', owner, c.updateMachineryBookingsRespond);
router.patch('/machinery-bookings/:id/progress', owner, c.updateMachineryBookingsProgress);
router.patch('/machinery-bookings/:id/location', owner, c.updateMachineryBookingsLocation);
router.patch('/machinery-bookings/:id/mark-paid', owner, c.updateMachineryBookingsMarkPaid);
router.get('/machinery-owner/earnings', owner, c.getMachineryOwnerEarnings);
router.get('/machinery-owner/usage', owner, c.getMachineryOwnerUsage);
router.get('/machinery-owner/maintenance', owner, c.getMachineryOwnerMaintenance);
router.post('/machinery-owner/maintenance', owner, c.createMachineryOwnerMaintenance);
router.patch('/machinery-owner/maintenance/:id/done', owner, c.updateMachineryOwnerMaintenanceDone);

module.exports = router;
