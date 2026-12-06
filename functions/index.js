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
    pickup, destination, vehicle, area,
    distanceKm: km, ratePerKm: rate,
    fare, serviceFee, total: fare + serviceFee,
    status: "searching",
    createdAt: Date.now(),
    updatedAt: Date.now()
  };
  const requestCard = { pickup, destination, vehicle, area, distanceKm: km, estimatedTotal: ride.total, createdAt: ride.createdAt };
  const updates = {};
  updates["rides/" + ref.key] = ride;
  updates["rideRequests/" + ref.key] = requestCard;
  await db.ref().update(updates);
  return { rideId: ref.key, ...ride };
});

exports.acceptRide = onCall({ region: "europe-west1" }, async (request) => {
  requireRole(request, "driver");
  const rideId = requiredText(request.data?.rideId, "rideId");
  const ref = db.ref(`rides/${rideId}`);
  const result = await ref.transaction((ride) => {
    if (!ride || ride.status !== "searching" || ride.driverId) return;
    ride.driverId = request.auth.uid;
    ride.status = "accepted";
    ride.updatedAt = Date.now();
    return ride;
  }, undefined, false);
  if (!result.committed) throw new HttpsError("aborted", "الرحلة اتقبلت من كابتن آخر أو لم تعد متاحة.");
  await db.ref("rideRequests/" + rideId).remove();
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
      accepted: ["arrived", "cancelled"],
      arrived: ["in_progress", "cancelled"],
      in_progress: ["completed"]
    };
    if (!(allowed[ride.status] || []).includes(status)) return;
    ride.status = status;
    ride.updatedAt = Date.now();
    return ride;
  }, undefined, false);
  if (!result.committed) throw new HttpsError("failed-precondition", "لا يمكن تغيير حالة الرحلة.");
  return { rideId, status };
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
