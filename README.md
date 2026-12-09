# ojTracker

Offline-first Flutter Android app for tracking OJT attendance, overtime targets, weekly progress logs, and exporting official Folio (`8.5" x 13"`) PDF reports.

## Download & Install (Android)

Download the latest signed APK from [**GitHub Releases**](https://github.com/schrazen/ojTracker/releases/latest) (`ojTracker-v1.0.0.apk`):

1. Download `ojTracker-v1.0.0.apk` on your Android phone.
2. Open the downloaded file and allow **Install unknown apps** for your browser or file manager if prompted.
3. If Google Play Protect prompts with *"Unrecognized developer"*, tap **More details -> Install anyway**.

## Features

- **Today View**: Live clock, quick Time-In / Time-Out actions, shift countdown, and per-day or default planned Overtime (OT) target.
- **Time Guard Warnings**: Formal confirmation alerts for early, late, far-from-shift, holiday, or rest-day Time-In / Time-Out entries.
- **Offline Philippine Holiday Calendar**: Holidays (such as Christmas) are exempted automatically from duty schedules unless you explicitly log hours on that day.
- **Attendance & Weekly Progress**: Week-by-week attendance editor (Present, Absent, Holiday, custom time adjustments) and structured Weekly Progress entries.
- **Folio PDF Export**: Generates printable `8.5" x 13"` Daily Attendance and Weekly Progress PDFs with 1-inch margins and official PLP / CCS headers, ready to preview or share.
- **Offline Shift Notifications**: Customizable local reminders (`Exact time only` or `Pre-reminder soon + Exact time`) with Time-In, Time-Out, and OT adjustments.
- **Minimalist Themes**: 6 curated neutral light and dark themes (Sage & Cream, Slate & Mist, Warm Stone, Monochrome Ink, Charcoal Sage, Espresso Clay) with `PlusJakartaSans` typography.

## Development & Release Build

Built with Flutter `3.27.3` (stable).

```powershell
flutter pub get
flutter analyze
flutter test
```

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
