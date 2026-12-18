// Warehouse routes — SERVICE LAYER (REST API), module: warehouse.
// Only maps URLs to controller functions; all logic lives in controllers/warehouse/warehouse.controller.js.
const express = require('express');
const c = require('../../controllers/warehouse/warehouse.controller');
const { loggedIn, owner } = c; // middleware (who may call)

const router = express.Router();

router.get('/warehouses/options', c.getWarehousesOptions);
router.get('/warehouses', c.getWarehouses);
router.get('/warehouses/:id', c.getWarehousesById);
router.get('/warehouses/:id/calendar', c.getWarehouseCalendar);
router.post('/storage-bookings/:id/sell', loggedIn, c.postStorageSell);
router.get('/storage-bookings/:id/receipt', loggedIn, c.getStorageReceipt);
router.get('/receipts/storage/:id/:code', c.getStorageReceiptCheck);
router.post('/warehouses/:id/request', loggedIn, c.postWarehousesRequest);
router.get('/storage-bookings/mine', loggedIn, c.getStorageBookingsMine);
router.get('/storage-bookings/:id', loggedIn, c.getStorageBookingsById);
router.patch('/storage-bookings/:id/cancel', loggedIn, c.updateStorageBookingsCancel);
router.post('/storage-bookings/:id/pay', loggedIn, c.postStorageBookingsPay);
router.patch('/storage-bookings/:id/payments/:pid', owner, c.updateStorageBookingsPaymentsById);
router.post('/storage-bookings/:id/rate', loggedIn, c.postStorageBookingsRate);
router.get('/warehouse-owner/dashboard', owner, c.getWarehouseOwnerDashboard);
router.get('/warehouse-owner/usage', owner, c.getWarehouseOwnerUsage);
router.get('/warehouse-owner/warehouses', owner, c.getWarehouseOwnerWarehouses);
router.post('/warehouse-owner/warehouses', owner, c.createWarehouseOwnerWarehouses);
router.put('/warehouse-owner/warehouses/:id', owner, c.updateWarehouseOwnerWarehousesById);
router.delete('/warehouse-owner/warehouses/:id', owner, c.removeWarehouseOwnerWarehousesById);
router.get('/warehouse-owner/labour', owner, c.getWarehouseOwnerLabour);
router.post('/warehouse-owner/labour', owner, c.createWarehouseOwnerLabour);
router.put('/warehouse-owner/labour/:id', owner, c.updateWarehouseOwnerLabourById);
router.delete('/warehouse-owner/labour/:id', owner, c.removeWarehouseOwnerLabourById);
router.get('/warehouse-owner/bookings', owner, c.getWarehouseOwnerBookings);
router.patch('/storage-bookings/:id/respond', owner, c.updateStorageBookingsRespond);
router.patch('/storage-bookings/:id/stored', owner, c.updateStorageBookingsStored);
router.patch('/storage-bookings/:id/release', owner, c.updateStorageBookingsRelease);
router.post('/storage-bookings/:id/readings', owner, c.postStorageBookingsReadings);
router.post('/storage-bookings/:id/tasks', owner, c.postStorageBookingsTasks);
router.patch('/storage-bookings/:id/tasks/:taskId', owner, c.updateStorageBookingsTasksById);
router.get('/warehouse-owner/payments', owner, c.getWarehouseOwnerPayments);
router.post('/storage-bookings/:id/mark-paid', owner, c.postStorageBookingsMarkPaid);

module.exports = router;
