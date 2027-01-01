# ojTracker

Offline-first Flutter Android app for tracking OJT attendance, overtime targets, weekly progress logs, and exporting official Folio (`8.5" x 13"`) PDF reports.

## Download & Install (Android)

Download the latest signed APK from [**GitHub Releases**](https://github.com/schrazen/ojTracker-PLP/releases/latest) (`ojTracker-v1.6.0.apk`):

1. Download `ojTracker-v1.6.0.apk` on your Android phone.
2. Open the downloaded file and allow **Install unknown apps** for your browser or file manager if prompted.
3. If Google Play Protect prompts with *"Unrecognized developer"*, tap **More details -> Install anyway**.
4. Upgrading over an existing release install keeps all your logged hours, progress reports, and settings intact. You can check for newer releases directly in **Settings -> App & Updates -> Check for Updates**.

## Features

- **Today View & Smart OJT Completion Forecast**: Live clock, quick Time-In / Time-Out actions, shift countdown, per-day or default planned Overtime (OT) targets, a per-day `2× OT` credit toggle (logs natural shifted target out when leaving early), projected OJT finish date on the Goal card, and an interactive **Completion Planner** with What-If OT simulations.
- **Time Guard Warnings**: Formal confirmation alerts for early, late, far-from-shift, holiday, or rest-day Time-In / Time-Out entries, including a one-tap **Log Target Out** vs **Log Actual** choice when timing out early with planned OT.
- **Offline Philippine Holiday Calendar**: Holidays (such as Christmas) are exempted automatically from duty schedules unless you explicitly log hours on that day, plus full CRUD for custom holidays and skipped dates.
- **Attendance, Per-Day Shift Snapshots & Reusable Chips**: Week-by-week attendance editor (Present, Absent, Holiday, Rest Day, custom time adjustments, or remove non-holiday days), per-day custom Time-In/Time-Out and Shift Schedule snapshots (`Edit Time / Shift` on Today and `Day Shift Schedule` in Attendance Editor) so changing global Settings never retroactively alters past hours, auto-jumping to newly added entries, a `Log Duties` prompt right after Time-Out, and saved **Quick Duty Chips** in Weekly Progress.
- **Customizable PDF & Word (`.docx`) Exports, Reusable Templates & Drafts**: Generates printable `8.5" x 13"` Folio (plus Legal, Letter, and A4) PDFs and editable Microsoft Word (`.docx`) files for Daily Attendance, Weekly Progress, and one-tap **Full OJT Compilations** with official PLP / CCS headers, `Logged Days Only` filtering, and `Remove Unused Trailing Rows`. Includes a detached in-app **Export Editor** that shows the report as a page where you tap any text and type over it (header, lines, table, totals, signatures, footer note), add, move, or delete lines, rows, signatures, and sheets, and undo, with saved per-period drafts, reusable templates, and a free-form **Edit Summary** sheet that never alters tracked OJT logs.
- **Offline JSON Backup & Restore**: Export all logs, weekly progress, custom holidays, saved export drafts, and settings to a `.json` file via Android Share, or restore via file picker or pasted JSON with a pre-restore preview.
- **Offline Shift Notifications & Pinned On-Duty Status**: Customizable local reminders (`One-time` or `Pre-reminder + Exact time`), optional **Strict Exact-Time Reminders**, and a quiet ongoing **On Duty** chronometer notification while clocked in.
- **In-App Check for Updates**: On-demand release checker against `schrazen/ojTracker-PLP` GitHub Releases with formatted Markdown release notes (`ReleaseNotesView`), APK size, and one-tap download link.
- **Minimalist Themes**: 6 curated neutral light and dark themes (Sage & Cream, Slate & Mist, Warm Stone, Monochrome Ink, Charcoal Sage, Espresso Clay) with `PlusJakartaSans` typography and adaptive status bar icons.
- **More Themes**: 8 optional charm themes (Lily Pond, Ink & Lemon, Plum Moon, Sakura, Soft Cloud, Honey, Cherry, Starlight), folded under **More themes** in Settings. Each has its own loading cat, a small badge beside the app name, and a matching app icon (Android 8 and newer) that changes after you leave the app.

## Development & Release Build

Built with Flutter `3.27.3` (stable).

```powershell
flutter pub get
flutter analyze
flutter test
```

### Testing the Whole App on a PC

```powershell
powershell -ExecutionPolicy Bypass -File tool\test_on_pc.ps1
```

Builds the app, starts the `OJT_Phone` virtual phone (an Android Studio emulator with an x86_64 image), and opens ojTracker in it. Every PDF or Word file exported there is copied to `build\pc_exports` and opened on the PC. Add `-SkipBuild` to reuse the last build.

### Building a Signed Release APK

Release builds read signing credentials from `android/key.properties` (kept local and excluded via `android/.gitignore` alongside `**/*.jks`):

```properties
storePassword=<your-store-password>
keyPassword=<your-key-password>
keyAlias=ojtracker
storeFile=ojtracker-release.jks
```

Then build the universal release APK:

```powershell
flutter build apk --release
```
