# HarshDetector 👮📱  
_A face-based phone guard for serial phone chor Harsh & Co._

HarshDetector (project name: `face_guardian`) is a Flutter app that **locks your Android phone automatically** if an **unauthorized face** is detected in front of the camera.

Everything runs **fully offline on-device**:

- No server
- No cloud
- No data upload

It was originally built to gently troll (and protect phones from) **Harsh**, the family member who keeps taking phones without permission 😈

---

## ✨ Features

- **Admin Panel**
  - Register faces with a name (e.g. “Divyesh”, “Mom”, “Harsh”)
  - Mark each face as:
    - ✅ **Allowed** – can use the phone
    - ❌ **Blocked** – phone will lock when this face is seen
  - Delete or toggle faces anytime

- **Guard Mode**
  - Uses the **front camera** to periodically capture frames
  - Extracts a face embedding (FaceNet vector) on-device
  - Compares the current face against stored faces
  - If:
    - Face is **unknown** → lock device  
    - Face is **blocked** → lock device  
    - Face is **allowed** → keep device unlocked & show who it is

- **Fully Local & Private**
  - Face embeddings + photos stored in local app storage
  - No internet required after install
  - No trackers, no ads

- **Device Admin Integration**
  - Uses Android’s `DevicePolicyManager.lockNow()` via a plugin  
  - Only to **lock the screen** (no wiping / resetting)

---

## 🏗 Tech Stack

- **Framework:** Flutter
- **Language:** Dart
- **Platform:** Android (minSdk = Flutter default / ML-kit compatible)
- **Key packages:**
  - [`camera`](https://pub.dev/packages/camera) – camera preview + photo capture
  - [`path_provider`](https://pub.dev/packages/path_provider) – local file paths
  - [`tensorflow_face_verification`](https://pub.dev/packages/tensorflow_face_verification) – on-device FaceNet embeddings + similarity
  - [`device_policy_manager`](https://pub.dev/packages/device_policy_manager) – Device Admin / `lockNow()`
  - [`flutter_launcher_icons`](https://pub.dev/packages/flutter_launcher_icons) – app icon generation

- **Model assets:**
  - `assets/models/facenet.tflite` – FaceNet model for face embeddings
  - (Optional extra models/images kept in `assets/models/` for experimentation)

---

## 🧱 Project Structure (high level)

```text
face_guardian/
  lib/
    main.dart                # All app logic (storage, UI, guard mode)
  android/
    app/
      src/main/
        AndroidManifest.xml  # Permissions, DeviceAdmin, activity
        kotlin/com/face_guardian/face_guardian/MainActivity.kt
        res/values/strings.xml
        res/xml/policies.xml # Device admin policies
  assets/
    icon/icon.png            # App icon source
    models/facenet.tflite    # Face embedding model
    ...
  pubspec.yaml               # Dependencies & assets config
  README.md                  # (this file)
```

**Core Dart classes inside `lib/main.dart` (simplified):**

* `FaceEntry` – one registered face (id, name, embedding, blocked/allowed, image path)
* `FaceStorage` – saves faces to a local JSON file (`faces.json`)
* `FaceGuardianApp` – root widget for the app
* `HomeScreen` – main screen (admin permission + navigation)
* `AdminPanelScreen` – list/add/delete/toggle faces
* `CaptureFaceScreen` – camera page to capture a face photo
* `GuardScreen` – runs guard mode, checks the face and locks if required

---

## 🚀 Getting Started (Development)

### 1. Prerequisites

* Flutter SDK installed
* Android Studio (or VS Code with Flutter extension)
* A physical Android device (recommended for testing Device Admin + camera)

### 2. Clone & install

```bash
git clone https://github.com/divyesh1099/harshDetector.git
cd harshDetector   # or face_guardian if that’s your folder name
flutter pub get
```

### 3. Run in debug

Plug in your Android device (with USB debugging enabled):

```bash
flutter run
```

This launches **HarshDetector** in debug mode.
You can already test:

* Camera preview
* Adding faces in Admin Panel
* Guard Mode (without locking, if device admin isn’t granted yet)

---

## 🔐 Android Device Admin Setup

Device Admin is what lets the app **lock the screen**.

This repo already includes the necessary configuration:

* `android/app/src/main/AndroidManifest.xml` includes:

  ```xml
  <!-- Camera permission + feature -->
  <uses-permission android:name="android.permission.CAMERA" />
  <uses-feature
      android:name="android.hardware.camera"
      android:required="false" />

  <application
      android:label="@string/app_name"
      android:name="${applicationName}"
      android:icon="@mipmap/launcher_icon">

      <activity
          android:name="com.face_guardian.face_guardian.MainActivity"
          android:exported="true"
          ... />

      <receiver
          android:name="device.policy.manager.DeviceAdmin"
          android:permission="android.permission.BIND_DEVICE_ADMIN"
          android:exported="true">
          <meta-data
              android:name="android.app.device_admin"
              android:resource="@xml/policies" />
          <intent-filter android:exported="true">
              <action android:name="android.app.action.DEVICE_ADMIN_ENABLED" />
              <action android:name="android.app.action.ACTION_DEVICE_ADMIN_DISABLE_REQUESTED" />
              <action android:name="android.app.action.ACTION_DEVICE_ADMIN_DISABLED" />
          </intent-filter>
      </receiver>
  </application>
  ```

* `android/app/src/main/res/xml/policies.xml`:

  ```xml
  <?xml version="1.0" encoding="utf-8"?>
  <device-admin xmlns:android="http://schemas.android.com/apk/res/android">
      <uses-policies>
          <!-- We only need to be able to force-lock the device -->
          <force-lock />
      </uses-policies>
  </device-admin>
  ```

You **don’t** need to touch these unless you want to customize behavior.

---

## 📱 App Name, ID & Icon

### App name

Defined in `android/app/src/main/res/values/strings.xml`:

```xml
<resources>
    <string name="app_name">HarshDetector</string>
</resources>
```

Change `HarshDetector` if you want a different display name.

### Application ID (for Google Play)

Set in `android/app/build.gradle.kts`:

```kotlin
android {
    namespace = "com.divyeshvishwakarma.harshdetector"

    defaultConfig {
        applicationId = "com.divyeshvishwakarma.harshdetector"
        ...
    }
}
```

### App icon

Source icon: `assets/icon/icon.png`.

Generated launcher icons with:

```bash
flutter pub get
dart run flutter_launcher_icons
```

---

## 📦 Building a Release App Bundle (.aab)

To publish on the Play Store you need a **signed release bundle**.

### 1. Create a keystore (one-time)

From `android/`:

```bash
cd android

keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Answer the prompts and remember the password(s).

Move the keystore into `android/app/` if needed:

```bash
move upload-keystore.jks app\upload-keystore.jks
```

### 2. Create `key.properties`

In `android/key.properties`:

```properties
storePassword=YOUR_PASSWORD
keyPassword=YOUR_PASSWORD
keyAlias=upload
storeFile=upload-keystore.jks
```

### 3. Wire signing into `android/app/build.gradle.kts`

```kotlin
import java.util.Properties
import java.io.FileInputStream

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    ...

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String
            keyPassword = keystoreProperties["keyPassword"] as String
            storeFile = keystoreProperties["storeFile"]?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String
        }
    }

    buildTypes {
        getByName("release") {
            isMinifyEnabled = false
            isShrinkResources = false
            signingConfig = signingConfigs.getByName("release")
        }
    }
}
```

### 4. Build the bundle

From project root:

```bash
flutter clean
flutter pub get
flutter build appbundle --release
```

Output:

```text
build/app/outputs/bundle/release/app-release.aab
```

Upload this `.aab` to Google Play Console.

---

## 🕹 How to Use HarshDetector

1. **Install & open the app** on your Android phone.
2. On the home screen:

    * Tap **“Enable admin permission”** (if visible)
    * Android will show a system dialog → grant Device Admin so the app can lock the screen.
3. Tap **“Admin Panel (manage faces)”**

    * Tap **“Add face”**
    * Enter a **name**
    * Choose whether this person is **Blocked** or **Allowed**
    * Capture a clear, front-facing picture of their face
    * Save
4. Add faces for:

    * Yourself (Allowed)
    * Any trusted users (Allowed)
    * Harsh & other phone chors (Blocked 😈)
5. Back on the home screen, tap **“Start Guard Mode”**

    * The front camera preview appears
    * The app scans every few seconds:

        * If it sees an **allowed** person → shows their name
        * If it sees a **blocked or unknown** person → **locks the screen immediately**

> Guard Mode only works while the app is in the foreground with camera permission granted.

---

## 🔒 Privacy & Security

* All face data is processed and stored **locally on the device**.
* No network requests are made for face recognition.
* The app uses Device Admin **only** to lock the screen; it does **not** wipe data.
* Uninstalling the app removes all stored data.
* You should only use this app on **your own devices** or with clear consent.

A full, more formal privacy policy can be hosted (e.g. on GitHub Pages or Google Sites) and linked in the Play Store listing.

---

## ⚠️ Limitations

* **Foreground only:** Android does not allow background camera access for normal apps → Guard Mode works only while the app is open.
* Requires:

    * Camera permission
    * Device Admin permission for locking
* Accuracy depends on:

    * Lighting
    * Camera quality
    * How many faces are registered and how different they look

---

## 💡 Future Ideas

* Add **anti-spoofing** (detect photos vs real faces)
* Support multiple guard profiles (e.g. “Work mode”, “Family mode”)
* Custom lock actions: send a notification, play a funny sound when Harsh is detected 😏
* iOS support (without Device Admin lock, but maybe with other tricks)

---

## ❤️ Credits / Story

Built by **Divyesh Vishwakarma** as a fun + practical side project to stop his niece **Harsh** from constantly grabbing phones without permission.

If it saves even one phone from being “borrowed”, it’s a success.
If it also makes Harsh mildly annoyed, that’s just a bonus 😄

❤️Moti