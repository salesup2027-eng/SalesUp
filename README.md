# SalesUp (سيلز أب)

Offline-first Android app that replaces the "Customer Follow-Up System.xlsx" workbook: customers, follow-up log, ledger, daily/weekly/monthly reports, reminders. One user now, built for multi-user sync later.

Specs: `docs/01_workbook_analysis.md`, `docs/02_data_model.md`, `docs/03_feature_spec.md`, `docs/BUILD_PROMPT.md`.

## Status

Phase 1 – project setup, encrypted database, customers. See `CHANGELOG.md`.

## Install on a phone

1. Open the repository's **Releases** page on the phone and download the latest `SalesUp-…apk`.
2. Open the file. If Android asks, allow "Install unknown apps" for your browser or Files app.
3. Open SalesUp. No internet or login is needed.

Updates: install the newer APK over the old one; data is kept. Since 0.6.1 every build is signed with the same key (tool/signing/salesup.keystore, applied by tool/ensure_android.sh), so updates always install over the old app. Do not delete or replace that file: a different key means Android refuses the update ("App not installed") and the app must be uninstalled, which deletes its data. Export to Excel before any uninstall.

## Build

GitHub Actions builds every push to `main` (`.github/workflows/build-apk.yml`): analyze → test → APK → GitHub Release.

Local build (Flutter stable, JDK 17, Android SDK):

```bash
bash tool/ensure_android.sh          # only if android/ is missing
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # Drift code
flutter gen-l10n                     # localization code
flutter analyze && flutter test
flutter build apk --release
```

Generated files (`*.g.dart`, `lib/l10n/gen/`) are not committed; the commands above recreate them.

## Structure

```
lib/core        clock, dates (Saturday weeks, working days), phone, codes, theme, router
lib/data        db (Drift tables, view, seed, encryption), daos, repositories, providers
lib/features    customers, settings, home (one folder per feature: ui, providers)
lib/l10n        app_en.arb, app_ar.arb
test/           unit, database, encryption and widget tests
```

## Database

- Drift on SQLite3MultipleCiphers (`hooks: user_defines: sqlite3: source: sqlite3mc` in `pubspec.yaml`).
- Key: 32 random bytes, stored in Android Keystore-backed `flutter_secure_storage`. Without it the file can't be read.
- Every table: UUID `id`, `created_at`, `updated_at`, `deleted_at` (soft delete), `device_id`.
- Schema snapshots: `dart run drift_dev make-migrations` writes `drift_schemas/`.
