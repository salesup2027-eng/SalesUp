# Changelog

## 0.2.0 – Branding (2026-12-13)

- SalesUp brand applied: green #0B6E4F / growth amber #E8A317 theme (light and dark), Space Grotesk titles, Inter text, IBM Plex Sans Arabic for Arabic (fonts bundled, SIL OFL).
- New logo: follow-up loop mark (`SalesUpMark`) on the empty customers list and in Settings › About.
- Adaptive launcher icon (green background, loop mark, Android 13 themed icon).
- Customers filter: sort toggle replaced by large square tiles (icon + label, easy to tap).
- Buttons, inputs, sheets and dialogs use the brand radii; 48 px touch targets.
- docs/BRANDING.md (rules for every phase) and docs/NEXT_PROMPT.md (prompt to continue).

## 0.1.0 – Phase 1 (2026-12-12)

- Flutter project (Material 3, Riverpod, go_router), English + Arabic localization scaffolding with RTL.
- Encrypted Drift database (SQLite3MultipleCiphers, key in secure storage): lookups, customers, interactions, attachments, holidays, staff, settings; `v_customer_stats` view.
- Lookups seeded from the workbook's Lists sheet (English + Arabic).
- Settings table with defaults for all nine approved decisions; customer-code settings editable in Settings.
- Customers: list, search (name / phone / company / code), filters (category, city, source), sort, add / edit / soft delete with undo.
- Auto codes C-0001… (prefix, digits, optional per-category prefix), never reused.
- Sudanese phone normalisation to +249 with validation and duplicate-phone warning.
- Total contacts / last contact / next follow-up and overdue badge from `v_customer_stats`.
- GitHub Actions: analyze, test, build APK, publish Release.
