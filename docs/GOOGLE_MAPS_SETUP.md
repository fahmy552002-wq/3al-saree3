# Google Maps setup for 3al-saree3

The Android projects now include the Google Maps Flutter, location, Firebase Auth and Cloud Functions packages. The Android build workflow reads the Maps key from the GitHub Actions secret `MAPS_API_KEY`.

## Required Google Cloud setup (account owner action)

1. Open https://console.cloud.google.com/ and select or create a Google Cloud project.
2. Attach a billing account. Google Maps Platform requires billing to be enabled; usage may incur charges. Set a budget and alerts before enabling APIs.
3. Enable **Maps SDK for Android**, **Places API (New)** and **Routes API**.
4. Create an API key in APIs & Services → Credentials.
5. Restrict the key to Android apps and add all three package names:
   - `com.alsaree3.customer`
   - `com.alsaree3.captain`
   - `com.alsaree3.admin`
6. Restrict API access to only the APIs enabled above.
7. In the GitHub repository, open Settings → Secrets and variables → Actions → New repository secret.
8. Set the secret name to `MAPS_API_KEY` and paste the key as its value. Never commit the key to source code or send it in chat.
9. Run Actions → Build Android APKs → Run workflow on branch `production-mvp`.

Until the secret is configured, Android builds can still compile, but Google Maps tiles will not load in the installed apps.

## Important implementation status

This repository is not yet a production Uber-like service. The current app entry screens are still prototype screens. The backend callable functions and database rules are a starting point only and have not been deployed or end-to-end tested. Authentication, trusted role provisioning, live driver GPS publishing, customer/driver ride streams, maps search and route calculation, push notifications, and production security review still need implementation and testing before real passengers or drivers use it.
