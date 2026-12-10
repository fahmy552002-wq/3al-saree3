const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { initializeApp } = require("firebase-admin/app");
const { getDatabase } = require("firebase-admin/database");

initializeApp();
const db = getDatabase();

function requireRole(request, role) {
  if (!request.auth) throw new HttpsError("unauthenticated", "سجل الدخول أولاً.");
  if (request.auth.token.role !== role && request.auth.token.role !== "admin") {
    throw new HttpsError("permission-denied", "ليس لديك صلاحية لتنفيذ هذا الإجراء.");
  }
}

function requiredText(value, field) {
  if (typeof value !== "string" || !value.trim() || value.length > 300) {
    throw new HttpsError("invalid-argument", `بيانات غير صحيحة: ${field}`);
  }
  return value.trim();
}

exports.createRide = onCall({ region: "europe-west1", enforceAppCheck: false }, async (request) => {
  requireRole(request, "customer");
  const pickup = requiredText(request.data?.pickup, "pickup");
  const destination = requiredText(request.data?.destination, "destination");
  const pickupLat = Number(request.data?.pickupLat);
  const pickupLng = Number(request.data?.pickupLng);
  const destinationLat = Number(request.data?.destinationLat);
  const destinationLng = Number(request.data?.destinationLng);
  for (const [name, value] of Object.entries({ pickupLat, pickupLng, destinationLat, destinationLng })) {
    if (!Number.isFinite(value) || (name.endsWith("Lat") ? (value < -90 || value > 90) : (value < -180 || value > 180))) {
      throw new HttpsError("invalid-argument", "إحداثيات غير صحيحة: " + name);
    }
  }
  const vehicle = request.data?.vehicle;
  if (!["motorcycle", "car"].includes(vehicle)) {
    throw new HttpsError("invalid-argument", "نوع المركبة غير صحيح.");
  }
  const area = ["quiet", "medium", "crowded", "downtown"].includes(request.data?.area) ? request.data.area : "crowded";
  const km = Number(request.data?.distanceKm);
  if (!Number.isFinite(km) || km <= 0 || km > 200) {
    throw new HttpsError("invalid-argument", "المسافة غير صحيحة.");
  }
  const rates = { quiet: { motorcycle: 4, car: 6 }, medium: { motorcycle: 6, car: 8 }, crowded: { motorcycle: 8, car: 10 }, downtown: { motorcycle: 8, car: 10 } };
  const rate = rates[area][vehicle];
  const fare = Math.ceil(km * rate);
  const serviceFee = Math.ceil(fare * 0.05);
  const ref = db.ref("rides").push();
  const ride = {
    customerId: request.auth.uid,
    driverId: null,
    pickup, destination, pickupLat, pickupLng, destinationLat, destinationLng, vehicle, capacity: vehicle === 'car' ? 4 : 1, area,
    distanceKm: km, ratePerKm: rate,
    fare, serviceFee, total: fare + serviceFee,
    status: "searching",
    createdAt: Date.now(),
    updatedAt: Date.now()
  };
  const requestCard = { pickup, destination, vehicle, capacity: ride.capacity, area, distanceKm: km, estimatedTotal: ride.total, createdAt: ride.createdAt };
  const updates = {};
  updates["rides/" + ref.key] = ride;
  updates["rideRequests/" + ref.key] = { ...requestCard, pickupLat, pickupLng, destinationLat, destinationLng };
  updates["customerRides/" + request.auth.uid + "/" + ref.key] = ride;
  await db.ref().update(updates);
  return { rideId: ref.key, ...ride };
});

exports.acceptRide = onCall({ region: "europe-west1" }, async (request) => {
  requireRole(request, "driver");
  const rideId = requiredText(request.data?.rideId, "rideId");
  const ref = db.ref(`rides/${rideId}`);
  const result = await ref.transaction((ride) => {
    if (!ride || !["searching", "assigned"].includes(ride.status) || (ride.driverId && ride.driverId !== request.auth.uid)) return;
    ride.driverId = request.auth.uid;
    ride.status = "accepted";
    ride.updatedAt = Date.now();
    return ride;
  }, undefined, false);
  if (!result.committed) throw new HttpsError("aborted", "الرحلة اتقبلت من كابتن آخر أو لم تعد متاحة.");
  const ride = result.snapshot.val();
  const updates = {};
  updates["rideRequests/" + rideId] = null;
  updates["customerRides/" + ride.customerId + "/" + rideId] = ride;
  updates["driverRides/" + request.auth.uid + "/" + rideId] = ride;
  await db.ref().update(updates);
  return { rideId, status: "accepted" };
});

exports.updateRideStatus = onCall({ region: "europe-west1" }, async (request) => {
  const role = request.auth?.token?.role;
  if (!request.auth || !["driver", "admin"].includes(role)) {
    throw new HttpsError("permission-denied", "غير مصرح لك.");
  }
  const rideId = requiredText(request.data?.rideId, "rideId");
  const status = request.data?.status;
  if (!["arrived", "in_progress", "completed", "cancelled"].includes(status)) {
    throw new HttpsError("invalid-argument", "حالة الرحلة غير صحيحة.");
  }
  const ref = db.ref(`rides/${rideId}`);
  const result = await ref.transaction((ride) => {
    if (!ride) return;
    if (role !== "admin" && ride.driverId !== request.auth.uid) return;
    const allowed = {
      assigned: ["arrived", "cancelled"],\n      accepted: ["arrived", "cancelled"],
      arrived: ["in_progress", "cancelled"],
      in_progress: ["completed"]
    };
    if (!(allowed[ride.status] || []).includes(status)) return;
    ride.status = status;
    ride.updatedAt = Date.now();
    return ride;
  }, undefined, false);
  if (!result.committed) throw new HttpsError("failed-precondition", "لا يمكن تغيير حالة الرحلة.");
  const ride = result.snapshot.val();
  const updates = {};
  updates["customerRides/" + ride.customerId + "/" + rideId] = ride;
  if (ride.driverId) updates["driverRides/" + ride.driverId + "/" + rideId] = ride;
  await db.ref().update(updates);
  return { rideId, status };
});

exports.updateDriverLocation = onCall({ region: "europe-west1" }, async (request) => {
  requireRole(request, "driver");
  const lat = Number(request.data?.lat);
  const lng = Number(request.data?.lng);
  if (!Number.isFinite(lat) || lat < -90 || lat > 90 || !Number.isFinite(lng) || lng < -180 || lng > 180) {
    throw new HttpsError("invalid-argument", "إحداثيات الموقع غير صحيحة.");
  }
  await db.ref("driverLocations/" + request.auth.uid).set({ lat, lng, updatedAt: Date.now(), online: request.data?.online === true });
  return { success: true };
});

exports.setUserRole = onCall({ region: "europe-west1" }, async (request) => {
  requireRole(request, "admin");
  const uid = requiredText(request.data?.uid, "uid");
  const role = request.data?.role;
  if (!["customer", "driver", "admin"].includes(role)) {
    throw new HttpsError("invalid-argument", "الدور غير صحيح.");
  }
  const { getAuth } = require("firebase-admin/auth");
  const user = await getAuth().getUser(uid);
  await getAuth().setCustomUserClaims(uid, { ...(user.customClaims || {}), role });
  return { uid, role };
});


exports.saveProfile = onCall({ region: "europe-west1" }, async (request) => {
  if (!request.auth) throw new HttpsError("unauthenticated", "سجل الدخول برقم الهاتف أولاً.");
  const displayName = requiredText(request.data?.displayName, "displayName");
  const phoneNumber = requiredText(request.data?.phoneNumber, "phoneNumber");
  if (!/^\+[1-9][0-9]{8,14}$/.test(phoneNumber)) throw new HttpsError("invalid-argument", "رقم الهاتف غير صحيح.");
  if (displayName.length < 2 || displayName.length > 40) {
    throw new HttpsError("invalid-argument", "اسم المستخدم يجب أن يكون من حرفين إلى 40 حرفاً.");
  }
  const appType = request.data?.appType;
  if (!["customer", "driver"].includes(appType)) {
    throw new HttpsError("invalid-argument", "نوع التطبيق غير صحيح.");
  }
  const user = await require("firebase-admin/auth").getAuth().getUser(request.auth.uid);
  const profileRef = db.ref("users/" + request.auth.uid);
  const existing = (await profileRef.get()).val() || {};
  await profileRef.update({
    displayName,
    phoneNumber,
    appType,
    createdAt: existing.createdAt || Date.now(),
    updatedAt: Date.now()
  });
  // A new account may self-provision only the low-privilege customer role.
  // Driver and admin privileges must be granted by an existing administrator.
  const claims = user.customClaims || {};
  if (appType === "customer" && !claims.role) {
    await require("firebase-admin/auth").getAuth().setCustomUserClaims(user.uid, { ...claims, role: "customer" });
  }
  return { success: true, displayName };
});


// Assign a searching ride to a specific approved driver from the admin app.
exports.assignRide = onCall({ region: "europe-west1" }, async (request) => {
  requireRole(request, "admin");
  const rideId = requiredText(request.data?.rideId, "rideId");
  const driverUid = requiredText(request.data?.driverUid, "driverUid");
  const { getAuth } = require("firebase-admin/auth");
  const driver = await getAuth().getUser(driverUid);
  if (driver.customClaims?.role !== "driver") {
    throw new HttpsError("failed-precondition", "الحساب المحدد ليس كابتن معتمداً.");
  }
  const ref = db.ref("rides/" + rideId);
  const result = await ref.transaction((ride) => {
    if (!ride || ride.status !== "searching" || ride.driverId) return;
    ride.driverId = driverUid;
    ride.status = "assigned";
    ride.assignedBy = request.auth.uid;
    ride.updatedAt = Date.now();
    return ride;
  }, undefined, false);
  if (!result.committed) throw new HttpsError("aborted", "الرحلة لم تعد متاحة للتعيين.");
  const ride = result.snapshot.val();
  const updates = {};
  updates["rideRequests/" + rideId] = null;
  updates["customerRides/" + ride.customerId + "/" + rideId] = ride;
  updates["driverRides/" + driverUid + "/" + rideId] = ride;
  await db.ref().update(updates);
  return { rideId, driverUid, status: "assigned" };
});
