# Prompt to continue SalesUp (paste into a new chat or Claude Code session)

You are continuing SalesUp, my offline Flutter Android app for customer follow-up (repo: github.com/salesup2027-eng/SalesUp, branch main). Read, in this order: docs/BUILD_PROMPT.md (role, fixed tech decisions, working rules, phases), docs/01_workbook_analysis.md, docs/02_data_model.md, docs/03_feature_spec.md, docs/BRANDING.md, CHANGELOG.md.

Status:
- Phase 1 (setup, encrypted Drift DB, customers) is DONE and released (v0.1.0, build 5).
- Release 0.3.0 (Home, Navigation & Brand) is DONE: bottom bar with centre "+" quick-add, Home dashboard, Follow-ups and Reports tabs, chip-based filters, Settings behind the Home profile button.
- Branding update v0.2.0 is DONE: brand theme (SalesUp green #0B6E4F, growth amber #E8A317, Space Grotesk / Inter / IBM Plex Sans Arabic bundled), SalesUpMark logo widget, adaptive launcher icon, brand rules in docs/BRANDING.md. Every new screen must follow docs/BRANDING.md and take colours and fonts from lib/core/theme.dart only.

How builds work:
- GitHub Actions (.github/workflows/build-apk.yml) runs on every push to main: unpack uploaded zip (if any) → tool/ensure_android.sh (creates android/, fonts, launcher icon) → pub get → build_runner + gen-l10n → flutter analyze (must be clean, infos count) → flutter test → flutter build apk --release → GitHub Release "SalesUp <version> (build N)".
- If you can push to the repo: commit directly to main (or a branch + PR), then watch the Actions run and fix every analyzer/test/build error until the Release is published.
- If you cannot push (no GitHub access in the session): send me the whole project as ONE zip named SalesUp_vN.zip (project root inside, no .git). I upload it at github.com/salesup2027-eng/SalesUp/upload/main; the workflow unpacks the newest zip, commits it and builds. Never ask me to edit or delete the workflow file. When a build fails I send a screenshot of the failed step; reply with a fixed zip.
- Bump `version:` in pubspec.yaml and lib/core/app_info.dart for every release; add a CHANGELOG entry.

Next: start PHASE 2 — FOLLOW-UP LOG WITH DICTATION AND VOICE NOTES, exactly as written in docs/BUILD_PROMPT.md. Add "New follow-up" (primary), "Voice note" and "Log a call" to `quickActions` in lib/features/quick_add/quick_add.dart (the "+" then opens the sheet), make the Follow-ups tab list real interactions, use a SegmentedButton for the AR/EN dictation toggle and chips for status choices, the brand OVERDUE badge (colorScheme.error), and 48 px touch targets. Ask before adding any package not listed in BUILD_PROMPT.md. At the end of the phase give the five-part report (what you built, files changed, how I test on my phone, acceptance checklist pass/fail, known issues), then STOP and wait for "APPROVED – next phase".
