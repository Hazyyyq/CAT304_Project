# XRempit — Street Racing Reporting & Enforcement Platform (CAT304)

XRempit is a cross-platform **Flutter (Android & Web)** public-safety reporting and enforcement platform built with **Firebase (Auth, Cloud Firestore, Firebase Storage, Firebase Hosting)** and **AI-assisted traffic violation detection (YOLO + Gemini fallback)**.

---

## Live Website Links

- **Live Web App (Primary):** https://cat304-xrempit-project.web.app
- **Live Web App (Alternate):** https://cat304-xrempit-project.firebaseapp.com
- **Cloud YOLO AI Server Health Check:** https://cat304-project.onrender.com

> **Note:** The live website runs in release mode (`kDebugMode == false`), so developer tools (quick user switcher & Simulate GPS) are automatically hidden.

---

## User Roles & Core Features

| Role | Firestore `role` | Main Capabilities |
| :--- | :--- | :--- |
| **Civilian** | `user` | Live Malaysia heatmap, 10 km proximity alerts (with sound & notifications), report sightings (photo + live GPS required), view live reports, comment on cases |
| **Police Officer** | `police` | View HQ-assigned cases, prioritize one active case on the map with auto-suggested routing, open Google Maps navigation, submit official actions & visual evidence, update case status |
| **Admin HQ** | `admin` | Live Queue, HQ Map, Record Archive, Analytics & Statistics (KPIs, charts, officer workload, weekly 3 km hotspot zones, CSV export), assign/reassign officers, audit case statuses, inspect AI-scanned detection photos |

---

## 1. Prerequisites & First-Time Tool Installation

Follow these steps in order if you are setting up Flutter on a fresh computer (Windows instructions shown; macOS/Linux use the same Flutter commands).

### Step 1 — Install Git
1. Download and install Git from https://git-scm.com/downloads.
2. Verify in PowerShell / Terminal:
   ```powershell
   git --version
   ```

### Step 2 — Install Flutter SDK
1. Download the Flutter SDK (Dart SDK `^3.13.5` required) from https://docs.flutter.dev/get-started/install.
2. Extract Flutter to a path **without spaces** (for example, `C:\flutter` or `C:\Users\<YourName>\Downloads\Apps\flutter`).
3. Add `<flutter-folder>\bin` to your system **PATH** environment variable.
4. Restart your terminal and verify:
   ```powershell
   flutter --version
   flutter doctor
   ```

### Step 3 — Install Android Studio (Required for Android Debug & APK Builds)
1. Download and install **Android Studio** from https://developer.android.com/studio.
2. Open Android Studio → **More Actions → SDK Manager** (or **Settings → Languages & Frameworks → Android SDK**):
   - Under **SDK Platforms**, install the latest Android SDK (e.g., Android 14 / 15).
   - Under **SDK Tools**, install:
     - **Android SDK Build-Tools**
     - **Android SDK Command-line Tools (latest)**
     - **Android SDK Platform-Tools**
     - **NDK (Side by side)** — version **`28.2.13676358`** (configured in `android/app/build.gradle.kts`)
3. Accept Android licenses in your terminal:
   ```powershell
   flutter doctor --android-licenses
   ```
   Press `y` to accept all prompts.

### Step 4 — Install a Browser (Required for Web Debug)
- Install **Google Chrome** or **Microsoft Edge** (Flutter Web automatically detects Chrome and Edge).

### Step 5 — Optional Tools (Only Needed for Hosting or Local AI Server)
- **Firebase CLI** (only if you want to deploy updates to Firebase Hosting):
  1. Install Node.js LTS from https://nodejs.org.
  2. Install the Firebase CLI globally:
     ```powershell
     npm install -g firebase-tools
     firebase login
     ```
- **Python 3.10+** (only if you want to run the YOLO AI server locally instead of using the cloud server): https://www.python.org/downloads/

---

## 2. Clone & Configure the Project

1. Clone the repository and move into the Flutter app folder (`xrempit`):
   ```powershell
   git clone https://github.com/Hazyyyq/CAT304_Project.git
   cd CAT304_Project/xrempit
   ```

2. Download all Flutter packages:
   ```powershell
   flutter pub get
   ```

3. Verify your setup has no errors:
   ```powershell
   flutter doctor
   flutter analyze
   ```
   `flutter analyze` should report `No issues found!`.

### Project Folder Tour
```text
xrempit/
├── lib/
│   ├── main.dart              # App entry point, ThemeMode, & kEnableDevMode flag
│   ├── firebase_options.dart  # Pre-configured Firebase Web & Android options
│   ├── Admins/                # Admin HQ dashboard, archive, case detail, & analytics
│   ├── Police/                # Police Officer dashboard, triage, actions, & routing
│   ├── Pages/                 # Civilian pages (login/signup, heatmap, camera, report, profile)
│   ├── Components/            # Shared UI widgets (image preview, map layers, dev switcher)
│   ├── Models/                # Data models & user role validation
│   ├── Services/              # Auth, Firestore, Storage media, AI detection, proximity alerts, CSV export
│   └── Theme/                 # Centralized Light & Dark color tokens
├── android/                   # Android Gradle config, manifest permissions, & native MainActivity.kt
├── web/                       # Flutter Web index.html & icons
├── assets/
│   ├── icon/app_icon.png      # App icon & splash animation logo
│   └── dev/                   # Local-only dev configs (gitignored)
├── ai_server/                 # Optional self-hosted YOLO FastAPI/HTTP server
├── firebase.json              # FlutterFire + Firebase Hosting config
└── .firebaserc                # Default Firebase project binding
```

---

## 3. Running the App in Debug Mode

Always run commands from inside the `xrempit/` directory.

### Option A — Run on Web (Chrome or Edge)
```powershell
flutter run -d chrome
```
Or for Microsoft Edge:
```powershell
flutter run -d edge
```

### Option B — Run on a Physical Android Phone (Recommended for Camera & GPS)
1. On your Android phone, enable **Developer Options**:
   - Open **Settings → About phone** and tap **Build number** 7 times.
2. Open **Settings → System → Developer options** and turn on **USB debugging**.
3. Connect your phone to your PC with a USB data cable and tap **Allow** on the phone's *"Allow USB debugging?"* prompt.
4. List connected devices:
   ```powershell
   flutter devices
   ```
   Copy your phone's device ID (for example, `V2250` or `R58M123456A`).
5. Launch the app in debug mode:
   ```powershell
   flutter run -d <YOUR_DEVICE_ID>
   ```

### Option C — Run on an Android Emulator
1. Open **Android Studio → Device Manager → Create Device** and start an emulator.
2. Run:
   ```powershell
   flutter run
   ```

### Useful Debug Terminal Shortcuts (While `flutter run` is Active)
- Press **`r`** — **Hot Reload** (instant UI update without losing state)
- Press **`R`** — **Hot Restart** (full app restart; use this after changing `initState`, routes, or globals)
- Press **`q`** — **Quit** the debug session

> **Important:** Whenever you change native Android files (`AndroidManifest.xml`, `MainActivity.kt`, or `build.gradle.kts`), stop the app (`q`) and run `flutter run -d <DEVICE_ID>` again — Hot Reload/Hot Restart will not recompile native Kotlin/Android code.

---

## 4. Using Built-In Developer Debug Tools (Role Switcher & Simulate GPS)

XRempit includes a built-in **Debug Mode** to help during development and testing:
- Controlled by `const bool kEnableDevMode = kDebugMode;` in `lib/main.dart`.
- **Automatically enabled** during `flutter run` (debug builds).
- **Automatically hidden** in release builds (`flutter build web --release` and `flutter build apk --release`).

### How to Toggle Debug Mode Inside the App
1. Sign in with an **Admin HQ** account.
2. Open the **Profile** page (top-right profile icon).
3. Turn on the **Debug Mode** switch.
4. Once enabled:
   - A floating **DEV User Switcher** pill appears so you can switch between Civilian, Police, and Admin accounts in one tap.
   - A **DEV Simulate GPS** button appears on the live map so you can tap anywhere on the map to test 10 km proximity alerts without physically moving.

### Optional: Configure Quick-Switch Test Accounts Locally
Create a local file at `assets/dev/dev_users.local.json` (this file is gitignored and excluded from Firebase Hosting so credentials stay private on your machine):

```json
{
  "presets": [
    {
      "id": "civilian_1",
      "label": "Civilian 1",
      "roleLabel": "Civilian",
      "email": "test2@gmail.com",
      "password": "test123"
    },
    {
      "id": "civilian_2",
      "label": "Civilian 2",
      "roleLabel": "Civilian",
      "email": "testemail@gmail.com",
      "password": "test123"
    },
    {
      "id": "police_1",
      "label": "Police 1",
      "roleLabel": "Police",
      "email": "police1@gmail.com",
      "password": "police123"
    },
    {
      "id": "police_2",
      "label": "Police 2",
      "roleLabel": "Police",
      "email": "police2@gmail.com",
      "password": "police123"
    },
    {
      "id": "police_3",
      "label": "Police 3",
      "roleLabel": "Police",
      "email": "police3@gmail.com",
      "password": "police123"
    },
    {
      "id": "admin",
      "label": "Admin HQ",
      "roleLabel": "Admin",
      "email": "admin@gmail.com",
      "password": "admin123"
    }
  ]
}

```
Restart `flutter run` after creating or editing this file so Flutter bundles the local asset in debug mode.

---

## 5. Creating User Accounts (Civilian, Police & Admin HQ)

1. **Civilian Account:** Open the app → **Sign Up** → keep **Civilian** selected → enter Name, Email, and Password.
2. **Police Officer Account:** Open the app → **Sign Up** → select **Police Officer** → enter:
   - **Badge Number** (e.g., `123`)
   - **Police Station / Unit** (e.g., `Balai Polis Bayan Baru`)
   - **Officer Verification Code:** `XREMPIT-PDRM-2026` *(defined in `lib/Models/user_role.dart`)*
3. **Admin HQ Account:**
   - Sign up as a normal user first.
   - Open **Firebase Console → Firestore Database** (select database **`default`**) → `users` collection → find that user's UID document → change `role` from `"user"` to `"admin"`.
   - Sign out and sign back in to enter the Admin HQ dashboard.

---

## 6. AI Violation Detection Setup (YOLO + Gemini Fallback)

When a civilian submits an incident photo, the app scans it in **hybrid mode**:
1. **Primary (Custom YOLO Model):** Connects to `kDeployedYoloServerUrl` (`https://cat304-project.onrender.com` in `lib/Services/ai_detection_service.dart`). This works automatically out of the box on both Web and Android.
   - *Note:* Render's free tier sleeps after 15 minutes of inactivity, so the first scan after idle time can take ~30–60 seconds to wake up. Subsequent scans take ~1–3 seconds.
2. **Optional Local YOLO Server (Fast Local Development):**
   - Install Python dependencies once:
     ```powershell
     cd ai_server
     python -m venv .venv
     .\.venv\Scripts\activate
     pip install -r requirements.txt
     python server.py
     ```
   - Point Flutter to your local server:
     - **Web / Desktop:** `flutter run -d chrome --dart-define=AI_SERVER_URL=http://127.0.0.1:8000`
     - **Android Emulator:** `flutter run --dart-define=AI_SERVER_URL=http://10.0.2.2:8000`
     - **Physical Phone (same Wi-Fi):** Find your PC's IPv4 address using `ipconfig`, then run:
       ```powershell
       flutter run -d <DEVICE_ID> --dart-define=AI_SERVER_URL=http://<YOUR_PC_IP>:8000
       ```
   - See `ai_server/README.md` for Docker/Render deployment details.
3. **Optional Google Gemini Fallback:**
   - Copy `assets/dev/gemini_config.example.json` to `assets/dev/gemini_config.local.json` and paste your Google AI Studio API key, **or** pass it at run time:
     ```powershell
     flutter run --dart-define=GEMINI_API_KEY=<YOUR_API_KEY>
     ```

---

## 7. Firebase Backend Reference

This repository is already connected to Firebase project **`cat304-xrempit-project`** via `lib/firebase_options.dart` and `android/app/google-services.json`.

If you ever connect XRempit to a brand-new Firebase project:
1. Run `flutterfire configure` inside `xrempit/` to regenerate `lib/firebase_options.dart` and `android/app/google-services.json`.
2. Enable **Authentication → Email/Password**.
3. Create a **Cloud Firestore** database named **`default`** (note: `lib/Services/firestore_service.dart` connects to `databaseId: 'default'` without parentheses).
4. Enable **Firebase Storage** and configure Web CORS in Google Cloud Shell so web browsers can load report images:
   ```bash
   echo '[{"origin":["*"],"method":["GET","HEAD"],"maxAgeSeconds":3600}]' > cors.json
   gcloud storage buckets update gs://<YOUR_STORAGE_BUCKET> --cors-file=cors.json
   ```
5. Publish your Cloud Firestore and Firebase Storage security rules in the Firebase Console.

---

## 8. Building & Installing the Android APK

### Build a Universal Release APK (Works on All Android Phones)
```powershell
flutter build apk --release
```
Output file:
```text
xrempit/build/app/outputs/flutter-apk/app-release.apk
```

### Build Smaller Per-Architecture APKs (Optional)
```powershell
flutter build apk --split-per-abi --release
```
For most modern 64-bit Android phones, share `app-arm64-v8a-release.apk`.

### Install the APK on a Phone
- **Direct Transfer:** Copy `app-release.apk` to the phone (USB, Google Drive, WhatsApp/Telegram) and tap to install (enable *"Install unknown apps"* if prompted).
- **Via USB:**
  ```powershell
  flutter install --release
  ```

---

## 9. Deploying Updates to Firebase Hosting (Live Website)

1. Make sure you are signed into Firebase CLI (`firebase login`) with access to `cat304-xrempit-project`.
2. Build the production Flutter Web bundle and deploy:
   ```powershell
   flutter build web --release
   firebase deploy --only hosting
   ```
3. To test changes on a temporary 7-day preview URL before updating the live site:
   ```powershell
   flutter build web --release
   firebase hosting:channel:deploy preview
   ```

---

## 10. Running Tests & Static Analysis

Run these before committing or deploying:
```powershell
flutter analyze
flutter test
```

---

## 11. Troubleshooting for Beginners

| Problem | Fix |
| :--- | :--- |
| `'flutter' is not recognized` | Add `<flutter-folder>\bin` to your Windows **PATH**, then reopen your terminal. |
| Missing packages / import errors after `git pull` | Run `flutter pub get` inside `xrempit/`. |
| Phone not showing in `flutter devices` | Enable **USB debugging**, switch USB mode to **File Transfer (MTP)**, tap **Allow** on the phone prompt, and try a different data cable. |
| Gradle daemon crashes with out-of-memory error | `android/gradle.properties` is tuned to `-Xmx3G`. Close heavy apps (or lower to `-Xmx2G` on 8 GB RAM laptops) and retry. |
| Images fail to load on Web (`CORS` error) | Make sure Firebase Storage CORS is applied to your bucket (see Section 7). |
| `permission-denied` or `firebase_storage/unauthorized` | Ensure you pulled the latest `main`, ran `flutter pub get`, and that your Firebase Storage & Firestore rules allow authenticated users on the `default` database. |
| GPS or Camera blocked on Web | Always test on `localhost` or the `https://` Firebase Hosting URL (browsers block camera/GPS on plain `http://` non-localhost addresses) and click **Allow** on the browser prompt. |
| CSV export didn't save on Android after editing Kotlin code | Native Android changes require a full rebuild (`flutter run -d <DEVICE_ID>`), not Hot Reload. |
