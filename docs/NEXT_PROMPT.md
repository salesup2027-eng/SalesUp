# Prompt to continue SalesUp (paste into a new chat or Claude Code session)

You are continuing SalesUp, my offline Flutter Android app for customer follow-up (repo: github.com/salesup2027-eng/SalesUp, branch main). Read, in this order: docs/BUILD_PROMPT.md (role, fixed tech decisions, working rules, phases), docs/01_workbook_analysis.md, docs/02_data_model.md, docs/03_feature_spec.md, docs/BRANDING.md, CHANGELOG.md.

Status:
- 0.6.1 (SalesUp_v14.zip): same app as 0.6.0; every APK is now signed with the fixed key tool/signing/salesup.keystore (alias androiddebugkey, password android), patched into android/app/build.gradle.kts by tool/ensure_android.sh. Never change or remove it. The repo is public, so the key is public too; Phase 7 may move to a private release key (one more uninstall, back up first).
- 0.6.0 (SalesUp_v13.zip, built on v12): product catalog (products table, Settings › Products, "+" › Products, Excel export), customer products (Interested in / Owns with qty, serial no., purchase date) and the customer status list Prospect / Closing deal / Regular customer / Inactive / Lost (schema 3). Later for products: barcode scan (needs a new package, ask first), photos, Excel import of a price list, warranty end and service intervals from owned units, products on quotes. Pending Ahmed's phone test.
- 0.5.1 (v12): compileSdk 37 build fix.
- 0.5.0 (SalesUp_v11.zip, built on v10): reminders (meetings, payments, follow-up calls) with offline notifications, customer classification (class / type / status / product interest, lists editable in Settings), customer registration data (schema 2 migration), and Excel export + share of the customers and reminders lists. Phase 5 reminders and the Excel-export part of Phase 6 are therefore done early; Phase 6 still owns Excel import, PDF reports and backup/restore. Pending Ahmed's phone test and approval.
- 0.4.1 (v10): Call and WhatsApp buttons (url_launcher).
- Phase 2 (follow-up log, dictation, voice notes) is DONE in 0.4.0 (SalesUp_v9.zip), pending Ahmed's phone test and "APPROVED – next phase". Packages added: speech_to_text, record, audioplayers (approved by Ahmed for voice-note playback), path.
- Phase 1 (setup, encrypted Drift DB, customers) is DONE and released (v0.1.0, build 5).
- Release 0.3.0 (Home, Navigation & Brand) is DONE: bottom bar with centre "+" quick-add, Home dashboard, Follow-ups and Reports tabs, chip-based filters, Settings behind the Home profile button.
- Branding update v0.2.0 is DONE: brand theme (SalesUp green #0B6E4F, growth amber #E8A317, Space Grotesk / Inter / IBM Plex Sans Arabic bundled), SalesUpMark logo widget, adaptive launcher icon, brand rules in docs/BRANDING.md. Every new screen must follow docs/BRANDING.md and take colours and fonts from lib/core/theme.dart only.

How builds work:
- GitHub Actions (.github/workflows/build-apk.yml) runs on every push to main: unpack uploaded zip (if any) → tool/ensure_android.sh (creates android/, fonts, launcher icon) → pub get → build_runner + gen-l10n → flutter analyze (must be clean, infos count) → flutter test → flutter build apk --release → GitHub Release "SalesUp <version> (build N)".
- If you can push to the repo: commit directly to main (or a branch + PR), then watch the Actions run and fix every analyzer/test/build error until the Release is published.
- If you cannot push (no GitHub access in the session): send me the whole project as ONE zip named SalesUp_vN.zip (project root inside, no .git). I upload it at github.com/salesup2027-eng/SalesUp/upload/main; the workflow unpacks the newest zip, commits it and builds. Never ask me to edit or delete the workflow file. When a build fails I send a screenshot of the failed step; reply with a fixed zip.
- Bump `version:` in pubspec.yaml and lib/core/app_info.dart for every release; add a CHANGELOG entry.

Checking without a phone: the Flutter SDK tarball from storage.googleapis.com can be downloaded in Claude's sandbox, so run `flutter pub get`, `dart run build_runner build`, `flutter gen-l10n`, `flutter analyze` and `flutter test` before sending a zip (the Android SDK is not reachable, so the APK itself is only built by the workflow).

Next (after approval): PHASE 3 — CUSTOMER LEDGER, exactly as written in docs/BUILD_PROMPT.md. Link payment reminders to ledger entries through reminders.ledger_entry_id (already in schema 2). Reuse InteractionsDao.watchList with InteractionFilter(customerId: …) for the history and VoiceNoteTile for playback.

Phase 2 notes (done): Add "New follow-up" (primary), "Voice note" and "Log a call" to `quickActions` in lib/features/quick_add/quick_add.dart (the "+" then opens the sheet), make the Follow-ups tab list real interactions, use a SegmentedButton for the AR/EN dictation toggle and chips for status choices, the brand OVERDUE badge (colorScheme.error), and 48 px touch targets. Ask before adding any package not listed in BUILD_PROMPT.md. At the end of the phase give the five-part report (what you built, files changed, how I test on my phone, acceptance checklist pass/fail, known issues), then STOP and wait for "APPROVED – next phase".
