# MedRecall

MedRecall is an offline Android app for personal medical study. It turns 19 medical PDFs into flashcards and practice exams. After answering a card, tap its citation to inspect the original page and see the passage or figure in context.

The **1.0.0** release bundles **13,036 questions** from **252 chapters**. A nickname is all you need to start. The app keeps your journal in SQLite on the device, and the release APK requests no Internet permission.

## Studying with MedRecall

1. **Plan the day.** Open **Today** to review overdue cards first. If there is room in your daily goal, the planner adds new cards from across subjects. Use **Library** to study a specific subject, chapter or topic.
2. **Practise recall.** Flip a card to reveal the answer and its evidence. Rate your recall **Again**, **Hard**, **Good** or **Easy**. The FSRS-6 scheduler uses that rating and your review history to set the next due time. You can bookmark a card or revisit topics where you struggled.
3. **Test yourself.** Identify a covered label in a figure, answer a clinical question, or take a multiple-choice exam. Choose a 5-, 10- or 25-question exam when enough questions are available, or practise the whole eligible set. The results show missed answers with their source citations.
4. **Track progress.** Check your streak on **Today**. Open **Progress** for weekly activity, XP, levels, achievements and subject mastery. A due card can earn 10 XP once per local study day. Each distinct question answered correctly in an exam earns one exam point.

In **Settings**, you can adjust daily and weekly goals, switch between light and dark themes, and schedule a local study reminder. Use **Export journal** to save a JSON backup and **Restore from file** to replace the current journal with a saved one. Reminder times are configured separately on each device.

## How the question bank was built

The Python compiler reads each PDF locally, groups its pages by chapter and builds one module per subject. Text cards hide part of a printed passage. Image cards mask a label on the original figure. Clinical questions pair source findings with an answer on the cited page. Each card records the original filename and the **1-based physical PDF page** so the citation still works when printed page numbers differ.

| Card format | Questions in v1.0.0 |
| --- | ---: |
| Text recall | 10,216 |
| Image occlusion | 2,791 |
| Clinical recall | 29 |
| **Total** | **13,036** |

The compiler inspected **2,289 pages**, generated **13,262 candidates** and removed **226 duplicates**. An independent validator reopened the PDFs, checked the published questions against their evidence and compared all **2,043 bundled page images** with fresh renders.

**Editorial review is ongoing.** The queue contains 88,205 entries for fragments, positions and pages. Several entries can refer to one table or diagram. The anatomy and biochemistry PDFs also contain damaged page trees, which can cause readers to disagree on page numbering. [Coverage by subject](coverage/SUMMARY.md) · [Page-by-page results](coverage/pages.csv) · [Editorial queue](coverage/manual_review.csv)

## Install the private release

The signed APK is in the original workspace at `dist/MedRecall-1.0.0.apk`. Copy it to a device running **Android 7.0 (API 24) or later** and open it to install. The study bank and source-page images are bundled, so the first session works in airplane mode. The original PDFs, compiled bank, page images, signed APK and signing credentials stay local.

## Project structure

| Location | Responsibility |
| --- | --- |
| [lib/ui](lib/ui) and [lib/main.dart](lib/main.dart) | Flutter screens, go_router navigation, animated card flips and fl_chart progress charts |
| [lib/domain](lib/domain) | FSRS scheduling, daily planning, mastery and reward calculations |
| [lib/data](lib/data) | Riverpod study state and the Drift/SQLite journal. Reviews and rewards are written together in one transaction. |
| [Android platform code](android/app/src/main/kotlin/app/medrecall/medrecall) | Reminder scheduling and Android’s local document picker for backup and restore |
| [tools](tools) | PDF compiler, independent bank validator and Android test scripts |

## Build from a fresh clone

Use Flutter 3.38.7, JDK 17, the Android SDK and Python 3.11 or later. From the project root, place the 19 original PDFs under `source_materials/` with their original filenames. The two supplied psychiatry files were identical, so keep the canonical `psychiatry.pdf` copy.

Start an Android development emulator. Generate the private assets before launching the app. These commands use a virtual environment inside the Git-ignored `.tools/` directory.

```sh
python3 -m venv .tools/bank-env
source .tools/bank-env/bin/activate
python -m pip install -r tools/requirements.txt
python tools/compile_bank.py
python tools/validate_bank.py
flutter pub get
flutter run
```

To build a signed update, restore the original private keystore at `.tools/medrecall-release.jks` and its `android/key.properties`. Run `flutter build apk --release`. Flutter writes the APK to `build/app/outputs/flutter-apk/app-release.apk`.

## Verification

For v1.0.0, Flutter analysis reported zero issues, all five host tests passed, and the Android integration test passed. The signed release ran on an **Android 12 ARM64 emulator in airplane mode**. Device checks confirmed that an exported journal restored its bookmark, review schedule and XP. They also caught a reminder bug. After the fix, reopening the app after a force-stop restored the alarm, Android delivered the notification in the background, and the next day’s reminder was scheduled. [Release checksum, test results and known issues](DEVELOPMENT_PROGRESS.md)

To repeat the automated checks, start a dedicated Android emulator and use its serial in the last command. The script builds the test app with a separate application ID to protect the installed journal.

```sh
flutter analyze
flutter test
bash tools/test_android.sh emulator-5554
```

To repeat the reminder check, install the signed APK on an API 31 test emulator, enable a future reminder in Settings, and run `python3 tools/test_reminder_restart.py emulator-5554` with ADB on your path.
