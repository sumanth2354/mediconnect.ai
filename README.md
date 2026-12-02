# MediConnect.ai

MediConnect.ai is an Android medicine tracker. Phase 1 runs entirely offline and stores schedules and dose history in the app's support directory.

## Run Phase 1

From this folder, with Flutter and the Android SDK installed, connect an Android device with USB debugging or start an emulator.

```powershell
flutter pub get
flutter analyze
flutter test
flutter devices
flutter run -d <device-id>
```

## Try the offline flow

1. In **Medicines**, add **Sample medicine** with the dose label **Sample dose A** and two distinct daily times.
2. In **Today**, mark one dose taken. Close and reopen the app, then look for the entry in **History**.
3. Edit the medicine's name, dose label, or future time. The saved entry still shows the original details. Same-day schedule edits apply from the current local minute onward.
4. In **History**, change the entry to missed, then tap **Undo**. Check that the log disappears. When its slot still applies today, the dose returns to Pending or Overdue.
5. Log another dose, archive the medicine, and check that it disappears from **Medicines** while the recorded entry remains in **History**.

## Local data

The app opens the starter's `medicines.json` and converts it in memory to typed models. The first successful save writes versioned JSON to a temporary file before replacing the original. History entries carry their own medicine name, dose label, and scheduled time. For starter entries, those details come from the original schedule and the recording timestamp is unknown.

Phase 2 covers Android reminders and the SQLite migration. Phase 4 covers the Python FastAPI backend and Neon PostgreSQL.

## Run in Chrome

```powershell
flutter run -d chrome --web-port=8080
```

Chrome stores tracker data in browser storage for this address and port. Use
the same port and browser profile to reopen saved data. Flutter may launch a temporary debug profile. Android continues to
use its local JSON file.
