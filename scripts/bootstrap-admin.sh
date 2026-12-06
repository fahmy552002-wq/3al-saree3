#!/usr/bin/env bash
set -euo pipefail
: "${FIREBASE_ADMIN_UID:?Set FIREBASE_ADMIN_UID to the Firebase Auth UID of the owner account}"
: "${GOOGLE_APPLICATION_CREDENTIALS:?Set GOOGLE_APPLICATION_CREDENTIALS to a private service-account JSON path}"
node - <<'NODE'
const { initializeApp, applicationDefault } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
initializeApp({ credential: applicationDefault() });
(async () => {
  const uid = process.env.FIREBASE_ADMIN_UID;
  const user = await getAuth().getUser(uid);
  await getAuth().setCustomUserClaims(uid, { ...(user.customClaims || {}), role: 'admin' });
  console.log('Admin role assigned to:', uid);
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
NODE
