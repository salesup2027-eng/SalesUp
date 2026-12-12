# SalesUp · 03 — Feature Spec

## Screens

| # | Screen | Replaces | Key elements |
|---|---|---|---|
| 1 | Lock | — | PIN / fingerprint (Phase 7) |
| 2 | Home dashboard | — | Today's contacts, Due today, Overdue (red), Due this week, big "+ Log contact" button |
| 3 | Customers list | Customers | Search (name/phone/company/code), filters (category, city, source), sort (name, last contact, next follow-up), overdue badge |
| 4 | Customer form | Customers row | Fields A–I, M. Code auto C-0001. Duplicate-phone warning |
| 5 | Customer ledger | Customer Ledger | Profile, 6 stats, history newest-first (Excel is oldest-first; the app offers a sort toggle), Call / WhatsApp / New contact buttons |
| 6 | Interaction form | Follow-Up Log row | Customer picker, date/time (now), type, subject, conversation + 🎤 Dictate (AR/EN), ⏺ Record voice note, outcome, status, next action, next follow-up (+1d/+3d/+1w chips), handled by |
| 7 | Interactions list | Follow-Up Log | Filters: date range, status, outcome, type, overdue only. Quick status change |
| 8 | Reports: Daily / Weekly / Monthly | Report sheets | Pickers, KPI tiles, breakdown tables, charts, drill-down, Export PDF/XLSX |
| 9 | Import wizard | — | Pick file → map → preview → validate → import |
| 10 | Settings | Guide / Lists | Name, language, reminder & digest times, week/weekend, lookups editor, holidays, backup/restore, PIN |

## Main flows

1. **Log a call (target: under 30 s):** Home → + → pick customer → type defaults to Phone Call → dictate or type → outcome → next follow-up chip → Save. A reminder is scheduled.
2. **After a call from the ledger:** tap Call → return to the app → "Log this call?" opens a pre-filled form.
3. **Morning:** an 8:00 digest notification opens the Overdue / Due today list.
4. **End of week/month:** Reports → Weekly → Export PDF → share to WhatsApp.

## Report definitions (must match the workbook exactly; see 01)

| Report | Range | Metrics |
|---|---|---|
| Daily | D..D | total, customers contacted (distinct), new customers, due today (next_follow_up = D, not closed), overdue (next_follow_up < D, not closed, any date), closed today; by type / outcome / status; list of contacts |
| Weekly | S..S+6, S = Saturday | total, new customers, orders, quotations, complaints, due in week (open), overdue at week end (open, < S+6); day-by-day ×7; by type / outcome / status; chart |
| Monthly | 1st..EOM | total, customers contacted, new customers, orders, quotations, quote→order % (orders ÷ quotations, 0 if none), complaints, avg per working day, week blocks 1–5 (calendar 7-day blocks from the 1st), by category; by type / outcome / status; chart |

## Import mapping (Excel → app)

| Sheet.Column | Table.column | Rule |
|---|---|---|
| Customers.A | customers.code | Must be unique; if blank, auto-generate |
| Customers.B–E, I, M | name, phone_raw→phone, company, city, account_manager, notes | Normalise phone: `09xxxxxxxx`/`01xxxxxxxx` → `+2499xxxxxxxx`/`+2491xxxxxxxx`; strip spaces |
| Customers.F, G | category_id, source_id | Match label (EN or AR), case-insensitive; offer to add unknown values |
| Customers.H | date_added | Parse Excel serial or text date |
| Customers.J–L | — | Ignored (recomputed); used only to verify after import |
| Log.A | log_no | Keep in source order |
| Log.B, C | occurred_on, occurred_time | |
| Log.D | customer_id | Lookup by code; skip row if not found (report it) |
| Log.E, F, P, Q, R | — | Ignored (computed) |
| Log.G, J, K | contact_type_id, outcome_id, status_id | Lookup by label; status blank → Open |
| Log.H, I, L, M, N | subject, conversation, next_action, next_follow_up, handled_by | |
| Log.O | attachments (kind=link) | Stored as a link; audio files are not imported |

Example rows (C-0001..C-0003 with the sample names) are flagged "Looks like sample data, skip?".

Export reverses this mapping into the same sheet and column names, so the file reopens in Excel.

## Decisions (approved by Ahmed, 12-Dec-2026): all configurable in Settings

Each proposed answer is the default. Each one is a setting stored in the `settings` table and changeable in Settings › Preferences.

| # | Setting key | Default | Options |
|---|---|---|---|
| 1 | `working_days` | Sat–Thu (Friday off) | Any set of weekdays; holidays table also excluded |
| 2 | `week_start` / `week_length` | Saturday / 7 days (Sat–Fri) | Any start day |
| 3 | `monthly_breakdown` | Calendar blocks (1–7, 8–14, 15–21, 22–28, 29–EOM) | Calendar blocks / Saturday weeks |
| 4 | `conversion_method` | Simple: orders ÷ quotations in the same period | Simple / Linked (order matched to an earlier quotation for the same customer) |
| 5 | `ledger_sort` | Newest first | Newest first / Oldest first (also toggle on screen) |
| 6 | `handled_by_mode` | Free text, default = user name | Free text / Pick from staff list (Settings › Staff) |
| 7 | `reminder_time` / `digest_time` / `digest_enabled` | 09:00 / 08:00 / on | Any time; digest on/off |
| 8 | `dictation_locales` / `dictation_default` | ar-SA + en-US / ar-SA | Any locale the phone supports (shows the available list) |
| 9 | `customer_code_prefix` / `code_digits` / `prefix_by_category` | C- / 4 / off | Any prefix; optional per-category prefix (e.g. Gensets → G-) |

Rules:
- Changing a setting recalculates reports immediately; stored data is never rewritten.
- Changing the code prefix applies to new customers only. Existing codes stay unchanged.
- Report PDFs/Excel exports print the settings used (e.g. "Working days: Sat–Thu").
- Unit tests cover each option, including both values for settings 1–4.
