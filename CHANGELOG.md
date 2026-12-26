# Changelog

## 0.9.0 – Import customers from Excel (2026-12-22)

- Import from Excel (Customers › upload icon, the + button, Settings, and the empty Customers screen): choose an .xlsx or .csv file, check the list, tap Import.
- Titles are recognised in English and Arabic, in any order; the best sheet is chosen automatically. Every column can be changed, and lists without titles work too.
- Customers already in the app are never added twice. Same phone with another name, and repeated rows, wait under "Check". Optional: fill in only the empty details of existing customers.
- Customer IDs from the file are kept when they are free. New categories, sources etc. can be added to the lists.
- Undo right after the import. Blank sheet with drop-down lists to fill in (Save or Share).
- No new packages and no database change.
- Fixed a ledger test that failed on some weekdays and would have stopped the build.

## 0.8.1 – Fix Excel share (2026-12-20)

- Fixed: "Share Excel file" failed with an error about SendPort.send() restrictions. The workbook is built in a background isolate, and the code that started it also carried the screen itself, which cannot be sent there. The background build now starts from a separate function that only receives the data. The same safety change is applied to backup and restore. A test reproduces the old error and checks the fix.

## 0.8.0 – Backup, app lock, customer accounts (2026-12-19)

- Backup and restore (Settings › Backup): one password-protected .salesup file with the whole database and all voice notes. Share it (WhatsApp, Drive, email) or save it to a folder. Restore checks the password, shows what is inside (date, customers, entries) and keeps a safety copy of the current data before replacing it. A backup from phone A restores on phone B. Weekly backup reminder (day and time can be changed) and an amber banner on Home when the last backup is older than 7 days.
- App lock (Settings › App lock): 4–6 digit PIN, optional fingerprint, lock after 0 / 1 / 5 / 15 minutes in the background. 5 wrong PINs wait 30 seconds.
- Customer account (ledger): invoices, opening balances, payments and credit notes per customer, in SDG, USD or any currency, never converted. Payment method (Cash, Bankak, Fawry, Bank transfer, Cheque with number and due date, Other; list editable). Balance per currency, overdue amount and aging (not due, 1–30, 31–60, 61–90, 90+ days). Account card on the customer screen; full account screen; delete with Undo.
- Home: receivables card (total owed and overdue per currency, top debtors). Customers: "Owes money" and "Overdue payment" chips and a "Highest balance" sort.
- Payment reminders: "Record payment" opens a pre-filled payment and marks the reminder done, linked to the entry. "+" › Record payment.
- Exchange rate (Settings › Exchange rate): SDG per USD with history; used only for "≈ SDG" totals.
- Excel workbook: new Ledger and Balances sheets (11 sheets).
- Database schema 4 (adds ledger_entries and exchange_rates, payment method list). Migration tested from the 0.7 schema.
- New approved packages: local_auth, file_picker. tool/ensure_android.sh switches MainActivity to FlutterFragmentActivity and the launch themes to AppCompat (needed by fingerprint). Same signing key.

## 0.7.0 – Export all data to one Excel workbook (2026-12-17)

- One tap exports everything as a single .xlsx laid out like "Customer Follow-Up System.xlsx": Customers, Follow-Up Log, Reminders, Products, Customer Products (interested / owns, serial, purchase date), Daily, Weekly and Monthly Summary (the workbook's report logic: contacts, customers contacted, new customers, open follow-ups due, quotations, orders, complaints, closed, quote-to-order rate), Lists.
- Options: period (today, this week, this month, custom dates, all time) for follow-ups, reminders and summaries; one customer or all; customer status and class; English or Arabic headers.
- Format: green bold header, frozen header row, auto-filter, column widths, real Excel dates (dd/mm/yyyy) and numbers, phones as text, SDG / USD / other currency in separate columns, no formulas. Arabic sheets open right-to-left (also fixed for the single Customers / Reminders / Products files, which were not RTL before). File name SalesUp_Export_YYYY-MM-DD_HHmm.xlsx.
- Where: Settings › Export to Excel, the share icon on Customers (status / class chips become presets) and Follow-ups (this month), and "Export this customer to Excel" at the bottom of a customer.
- Built in a background isolate with a progress message (5,000 customers + 10,000 follow-ups: about 2.5 s on a PC), shared through the Android share sheet; a clear message if the phone storage is full. Works offline; nothing leaves the phone until shared.
- No new packages: frozen header, auto-filter and right-to-left are added by a small built-in xlsx post-processor (lib/features/export/xlsx_polish.dart), because the excel package cannot write them.
- Keeps the fixed signing key from 0.6.1.

## 0.6.1 – One fixed signing key (2026-12-17)

- Every APK is now signed with the same key, kept in the project (tool/signing/salesup.keystore) and set by tool/ensure_android.sh. Before, the key lived only in the GitHub Actions cache; it was lost between build 10 and build 11, so Android said "App not installed" when updating. This is the last time an uninstall is needed; from now on every new APK installs over the old one and keeps the data.
- App the same as 0.6.0 (product catalog, new status list).

## 0.6.0 – Product catalog, new customer status list (2026-12-17)

- Product catalog (Settings › Products, and "Products" in the "+" sheet): code P-0001 …, name, name in the other language, category (the Product interest list: Gensets, Solar, Tractors, Spare parts …), brand, model, price in SDG and USD, stock on hand (optional), notes, "Offered for sale" switch. Search by name, code, brand or model; category chips; counts of interested customers and units owned. Delete with Undo; codes are never reused.
- Customer screen: new Products section with two lists, "Interested in" and "Owns". Owned units keep quantity, serial number and purchase date (base for warranty and service reminders later). Add from a searchable picker (or create a new product from it); tap a row to edit or remove (with Undo). Saved at once.
- Product screen lists its customers (interested and owners); tap opens the customer.
- Customer status list is now Prospect, Closing deal, Regular customer, Inactive, Lost. Existing customers keep their status: Lead shows as Prospect and Active as Regular customer. A status the user already renamed keeps its name.
- Excel export and share of the product list (English or Arabic headers).
- Database schema 3: adds the products and customer_products tables; nothing is removed or changed except the two status labels. Tested on a real 0.5 database file.
- No new packages.

## 0.5.1 – Build fix (2026-12-16)

- Android: compileSdk raised to at least 37 (needed by flutter_local_notifications 23 and androidx.core 1.19). targetSdk and minSdk unchanged. No app changes.

## 0.5.0 – Reminders, customer classification, registration data, Excel export (2026-12-15)

Brings reminders (Phase 5) and Excel export / share (part of Phase 6) forward, as Ahmed approved.

- Reminders: Meeting, Payment due (resale / instalment collection) and Follow-up call. Customer, subject, date and time, location (meetings), amount + currency (payments), notes, repeat (none / weekly / monthly), alerts (at the time, 15 min, 1 h, 3 h, 1 day, 2 days before; default 1 day + 1 hour). Warning when the date is a day off (Friday by default, from the working-days setting).
- Fully offline phone notifications in Africa/Khartoum time (flutter_local_notifications + timezone). Exact alarms where Android allows, otherwise inexact. Notification buttons: Done and Snooze 1 hour. Tapping opens the reminder. All alerts are re-created from the database at every start (also after a phone restart via the boot receiver).
- Reminders screen: All open / Overdue / Today / Upcoming / Done chips with counts, type filter, payment totals per currency, row menu with Done (Undo), Snooze (1 h, 3 h, tomorrow), Reschedule, Call, WhatsApp, Delete (Undo). Done on a repeating reminder creates the next one (monthly keeps the day, or the month's last day).
- Home: new Reminders card with Overdue, Today and Payments counts, upcoming and overdue payment totals, and the next three reminders. "+" sheet: New reminder and Payment reminder. Customer form: "New reminder" button.
- Payment reminders keep an empty ledger_entry_id, ready to link to the Customer Ledger in Phase 3.
- Customer classification: Class A/B/C, Type (Individual, Company, Government, Dealer / Reseller), Status (Lead, Active, Inactive, Lost), Product interest (multi-select Gensets, Solar, Tractors, Spare parts …). Customers screen: Status and Class chips with counts; filter sheet adds Type and Product interest. All lists editable in Settings › Customer lists (add, rename EN/AR, hide, drag to reorder).
- Customer registration data: auto code and registration date, name in the other language, company, contact person, job title, phone, phone 2, WhatsApp number, email, state, city, address, commercial registration no., tax no., lead source, assigned salesperson, credit limit + currency, payment terms, notes. Required: name and at least one phone. Duplicate warning checks phone, phone 2 and WhatsApp across all customers. WhatsApp buttons use the WhatsApp number when set.
- Excel export and share: the customers list as filtered now (columns A–M of the workbook's Customers sheet, then the registration columns) and the reminders list, with English or Arabic headers (Arabic sheet is right-to-left). Shared through the Android share sheet (WhatsApp, Gmail, Drive …).
- Settings: default currency, default reminder time, notifications status with a test notification.
- Database schema 2: migration only adds columns, the reminders table and the new lists; every existing customer and follow-up is kept, and each customer's category becomes its first product interest.
- New approved packages: flutter_local_notifications, timezone, excel, share_plus. Android (tool/ensure_android.sh): notification and exact-alarm permissions, the plugin's receivers, core library desugaring, a notification icon and its R8 keep rule.
- Tests: reminder rules (repeat, alerts, buckets, Friday warning, totals, amounts), reminders database (numbering, buckets, Done + repeat + Undo, snooze, reschedule, delete), the 1 → 2 migration on a real 0.4 database, registration fields, filters, counts, duplicate check, list editor, Excel files (English and Arabic), and the new screens in Arabic at 320 dp with 130 % text.

## 0.4.1 – Call and WhatsApp buttons (2026-12-15)

- Call and WhatsApp buttons on every customer row, on every follow-up row and under the phone field of a saved customer. Call opens the dialer with the +249 number filled in; WhatsApp opens the chat (WhatsApp or WhatsApp Business). If the app is missing, a short message says so.
- New approved package: url_launcher (brought forward from Phase 5). Android: dialer and web-link queries added to the manifest by tool/ensure_android.sh.
- Tests: call and WhatsApp links from stored and typed phone numbers.

## 0.4.0 – Phase 2: Follow-up log, dictation, voice notes (2026-12-14)

- Follow-up form (Excel Follow-Up Log row): customer search picker, date and time (default now), contact type chips (default Phone Call), subject, conversation, outcome, status chips (default Open), next action, next follow-up with +1 day / +3 days / +1 week chips, handled by (default from Settings). Log numbers are assigned on save, sequential, never reused. Reminder date-time stored from the reminder time setting (notifications come in Phase 5).
- Dictation into Conversation: AR / EN switch, live partial text appended to what is typed. Tries on-device recognition first, falls back to online once; if offline without the language pack it explains where to download it.
- Voice notes (the permanent record): record, pause / resume, timer, save; play, seek and delete on the form; AAC .m4a mono 64 kbps in app storage, linked as attachments. Works in airplane mode.
- Follow-ups tab now lists real follow-ups: Overdue / Today / This week / All chips with counts, search, filters (date range, status, outcome, type, overdue only), red OVERDUE badge (status not Closed and next follow-up before today), quick status change with Undo, delete with Undo.
- "+" opens the quick-add sheet: New follow-up, Voice note (starts recording at once), Log a call, New customer. Customer form: "New follow-up" button for that customer.
- Home counts (Overdue, Today, This week, Follow-ups due) now count open follow-ups, like the Excel log and reports.
- Settings › Follow-ups: default "Handled by"; dictation languages (up to three, default one, pick from the phone's speech languages).
- Full-width Save bar on forms (customer form included; replaces the 0.3.1 fix).
- New packages: speech_to_text, record, audioplayers (approved), path. Android: RECORD_AUDIO permission and the speech service query.
- Tests: log numbers, reminder time, overdue rules and queues, filters, quick status, voice-note attachments, Home counts, chips and dictation helpers; follow-ups list and follow-up form in Arabic at 320 dp with 130 % text.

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
