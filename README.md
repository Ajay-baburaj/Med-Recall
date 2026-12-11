# MedRecall

MedRecall is a private Android study journal built with Flutter. The installed app uses a bundled question bank, source-page images and an on-device SQLite journal. Reviews use FSRS-6. Set a nickname, open the daily plan or choose a subject, chapter or topic in Library. Tap a source citation to zoom the original page.

## Install on Android

The signed APK is stored in the original project workspace at `dist/MedRecall-1.0.0.apk`. Copy it to an Android 7.0 or newer device and open it to install. The question bank and page images are included. For updates, keep the existing installation so Android preserves the journal.

## Build and test

For a fresh clone, put the 19 original PDFs in `source_materials/` and follow the Source bank steps below to generate the private assets before building or testing. To sign an update, restore your original private keystore and `android/key.properties` locally.

Use Flutter 3.38.7, its bundled Dart SDK, JDK 17 and the Android SDK. From this directory run:

```sh
flutter pub get
flutter analyze
flutter test
bash tools/test_android.sh emulator-5554
flutter build apk --release
```

For the reminder restart regression, install the signed APK on the API 31 test emulator, enable a future daily reminder in Settings, and run `python3 tools/test_reminder_restart.py emulator-5554` with ADB on the path. It checks that cold launch restores the original alarm after a force-stop.

The Android test script prebuilds the instrumented APK with its own application ID before invoking Flutter’s device test runner. This gives Flutter the correct package ID for teardown. The integration test uses a disposable journal and sets a local reminder for the next minute on the test emulator. The private release signing key lives in .tools/medrecall-release.jks. Android reads the credentials from android/key.properties. Preserve both privately to sign future updates. Use Settings → Offline backup to export a journal before switching devices. Android reminder settings are device-local.

## Source bank

Install the pinned packages in tools/requirements.txt in a Python virtual environment. Run the following commands from the project root:

```sh
python tools/compile_bank.py
python tools/validate_bank.py
```

The compiler stages and validates all 19 modules before publishing them. It extracts source-completion questions and figure labels and uses linked findings for clinical recall. Every card retains its original PDF name, physical page, evidence and source coordinates. Exam choices are taken from other answers in the same source module. The page-level inventory, manual-review queue and summary are under coverage/. See DEVELOPMENT_PROGRESS.md for release verification and source limitations.
