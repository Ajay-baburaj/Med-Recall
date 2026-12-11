# MedRecall development progress

## Android release

MedRecall 1.0.0, build 1, is stored locally at `dist/MedRecall-1.0.0.apk`. The universal APK supports Android 7.0 (API 24) and later on ARM64, 32-bit ARM and x86-64. Release verification took place on 11 December 2026.

| Package check | Result |
|---|---|
| Size | 225,532,066 bytes |
| APK SHA-256 | `e4438ccca2ac0670b6a30293d287d8545a841a4ffcda879f9704e564f1fefd3d` |
| Signing | Android APK Signature Scheme v2, private RSA-3072 key |
| Connectivity | Merged release manifest excludes Internet permission |
| Assets | All bundled bank files and page images match the validated local artifacts byte-for-byte |
| Installation | Signed release installed and cold-launched on the Android 12 ARM64 emulator in airplane mode with Wi-Fi disabled |

## Completed roadmap

The initial audit found an empty workspace. The application was built from a new Android Flutter project. The two supplied psychiatry PDFs had identical SHA-256 hashes. The compiler uses one copy and preserves all 19 canonical PDF filenames.

| Area | Implementation |
|---|---|
| Offline journal | Nickname onboarding, Riverpod state, go_router navigation and Drift/SQLite persistence. Android handles local backup documents and scheduled reminders. |
| Study | Daily due-first plan, subject/chapter/topic navigation, animated 3D reveal, four recall ratings, FSRS-6 scheduling, bookmarks and weak-topic revision. |
| Questions | Clinical recall, masked figure labels and configurable MCQ exams with scoring and missed-answer review. Cards open their local source page for inspection. |
| Progress | Daily and weekly goals, streaks, XP, levels, achievements, exam points, subject mastery and a seven-day chart. Review and reward writes are transactional. |
| Content pipeline | Staged compilation of all subjects with independent evidence, geometry and page-image verification. Modules and reports publish after validation. |

## Test results

- Flutter analysis passed with zero findings. All five host tests passed. They cover the scheduler's learning, review and relearning states, all ratings, planner ordering, concurrent reward attempts, file reopen, backup rollback and onboarding.
- The Android integration test passed on API 31. It exercised source-card review and rating, bookmarking, image occlusion, the zoomable source page, clinical practice, a five-question exam, journal restoration, database reopen and reminder scheduling.
- Flutter 3.38.7 selected the release package for test teardown during an earlier clean run on the disposable emulator. The Android test script now builds a separate test APK and verifies its application ID before running the suite. After the suite passed, the signed release was still installed and displayed the restored nickname and bookmark. The test package had been removed.
- On the installed release, nickname onboarding, a bookmarked review and rating worked offline. Android's package verifier accepted the private signature and the entire APK passed ZIP integrity checks.
- The emulator exposed a reminder lifecycle bug. Force-stop cleared the Android alarm while the saved reminder stayed enabled. Cold initialization now re-arms the saved reminder and preserves a pending trigger for today. The restart regression verified a single alarm at the original timestamp after force-stop and launch. Android controls the delivery window for the inexact daily alarm.
- With the signed app in the background after that restart, Android posted “Your daily review is ready.” on the daily study channel and registered exactly one alarm at the selected time the following day.
- The release exported a journal through Android’s local document picker. Its JSON contained the expected nickname, bookmark, FSRS memory and 10 XP. Importing it after changing the nickname restored the original journal.
- The independent bank audit reopened the PDFs, checked all 13,036 questions against their source evidence, and compared all 2,043 published page images with fresh PDF renders.

## Content coverage and pending review

| PDFs | Physical pages inspected | Chapters indexed | Generated candidates | Validated cards | Duplicates removed | Review entries |
|---:|---:|---:|---:|---:|---:|---:|
| 19 | 2,289 | 252 | 13,262 | 13,036 | 226 | 88,205 |

The bank contains 10,216 text recalls, 2,791 figure-label questions and 29 clinical questions. Of the inspected pages, 2,111 had a processed study layout, 78 were front matter, 63 were held for editorial review, 29 had no recognized study layout and 8 were flagged for damaged objects or misplaced text.

Editorial review remains open. Many entries represent individual fragments within the same table or diagram. Automated checks establish source correspondence. Human review is still needed to resolve ambiguous relationships and assess additional question opportunities. The anatomy and biochemistry files have damaged page trees, so PDF readers can disagree on physical indexes. Published cards include their source image and a printed page number when recoverable.

[Subject coverage](coverage/SUMMARY.md) · [Page-by-page counts](coverage/pages.csv) · [Editorial queue](coverage/manual_review.csv)

## Build notes

Flutter 3.38.7, JDK 17 and the Android SDK produced the release. Running the regular `flutter build apk --release` after integration tests regenerated the release plugin registrant. An earlier debug build exhausted the host's disk space. Cleanup of temporary build outputs and smaller WebP assets allowed the tests to complete. Build commands and local signing-key locations are in [README.md](README.md).
