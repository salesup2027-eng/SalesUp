# Changelog

## 0.3.2 – Call & WhatsApp (2026-12-15)

- One-tap Call and WhatsApp buttons on every customer row with a phone (Customers and Follow-ups) and on the customer screen. Call opens the dialler; WhatsApp opens wa.me (app or browser). A message shows if the phone has no app for it.
- Rows with call buttons show the next follow-up date in the details line.
- New package: url_launcher.

## 0.3.1 – Save bar fix (2026-12-15)

- Customer form: the squashed floating Save button is replaced by a full-width Save bar pinned to the bottom, above the keyboard.

## 0.3.0 – Home, Navigation & Brand (2026-12-13)

- New bottom bar: Home · Customers · centre "+" · Follow-ups · Reports (80 dp, mint pill, overdue badge on Follow-ups; mirrors in Arabic). Back on a tab returns to Home first.
- Home dashboard: greeting and date, green summary card with period switch (Today / This week / This month: follow-ups due, new customers, overdue), Overdue / Today / This week chips, "Up next" list, shortcut tiles (Customers, Follow-ups, Reports, Settings).
- Quick-add "+" (data-driven; opens New customer directly while it is the only action).
- Follow-ups tab (Overdue · Today · This week from each customer's next follow-up date) and Reports tab (customers by category, source and top cities).
- Customers: restyled rows (mint initials, tinted OVERDUE label, phone always left-to-right); filter sheet with chips (multi-select category and source, searchable city list, 5 sort options) and a sticky "Show N customers" button.
- Settings moved behind the profile button on Home; new Theme setting (follow phone / light / dark).
- Theme: exact brand colour roles (dark theme uses ink on green for contrast), cards, chips, sheets, circular "+"; Arabic typography (IBM Plex Sans Arabic everywhere, larger body, 1.6 line height); tabular figures; Western digits in Arabic.
- Tests: period and follow-up bucket maths; Home renders counts; Home in Arabic at 320 dp with 130 % text has no overflow.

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
