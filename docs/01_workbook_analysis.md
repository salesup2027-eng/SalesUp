# SalesUp · 01 — Workbook Analysis: Customer Follow-Up System.xlsx

Source: the generator script for the workbook, which is the exact definition of every sheet, list and formula.

## Sheet inventory

| # | Sheet | Purpose | Visible | Capacity |
|---|---|---|---|---|
| 1 | Guide | Instructions | Yes | — |
| 2 | Customers | Customer master list | Yes | 500 rows (2–501) |
| 3 | Follow-Up Log | One row per interaction | Yes | 1,000 rows (2–1001) |
| 4 | Daily Report | Metrics for one date + contact list | Yes | List of 60 |
| 5 | Weekly Report | Metrics for a 7-day week + chart | Yes | — |
| 6 | Monthly Report | Metrics for a calendar month + chart | Yes | — |
| 7 | Customer Ledger | One customer's profile + history | Yes | 150 history rows |
| 8 | Lists | Dropdown sources | **Hidden** | — |

Input cells have a light gray fill (F2F2F2). Every other cell is a formula.

## Lists (hidden sheet): these become the `lookups` table

| Column | List | Values |
|---|---|---|
| A | Contact Type | Phone Call, WhatsApp, Site Visit, Office Visit, Email, Meeting, SMS |
| B | Outcome | Interested, Quotation Sent, Order Confirmed, Payment Follow-up, Complaint, Service Request, No Answer, Not Interested, Call Back Later |
| C | Status | Open, In Progress, Closed |
| D | Category | Gensets, Solar, Tractors, Spare Parts, Service, Other |
| E | Source | Referral, Walk-in, Phone, Social Media, Exhibition, Existing Client |

Validation ranges point to `Lists!$X$2:$X$20`, so each list can hold up to 19 values.

## Customers

| Col | Header | Type | Input? | Required | Validation / formula |
|---|---|---|---|---|---|
| A | Customer ID | Text (C-0001) | Yes | Yes | Custom: `COUNTIF($A$2:$A$501,A2)=1` → no duplicates |
| B | Customer Name | Text | Yes | Yes | — |
| C | Phone | Text (+249 912 000 001) | Yes | Recommended | none (free text) |
| D | Company | Text | Yes | No | — |
| E | City | Text | Yes | No | — |
| F | Category | List | Yes | No | Lists!D |
| G | Source | List | Yes | No | Lists!E |
| H | Date Added | Date | Yes | No | none |
| I | Account Manager | Text | Yes | No | — |
| J | Total Contacts | Number | Formula | — | `COUNTIF(Log!D:D, A)` → number of log rows for this ID |
| K | Last Contact | Date | Formula | — | `MAXIFS(Log!B, Log!D, A)` → latest interaction date (blank if 0 contacts) |
| L | Next Follow-up | Date | Formula | — | `MINIFS(Log!M, Log!D, A, Log!K, "<>Closed")` → earliest next-follow-up date among non-Closed rows, blank if none |
| M | Notes | Text | Yes | No | — |

## Follow-Up Log

| Col | Header | Type | Input? | Formula / validation |
|---|---|---|---|---|
| A | Log No. | Int | Formula | `ROW()-1` if Date filled → this is the row position, **not** a stable ID |
| B | Date | Date | Yes | Date > 1-Jan-2000 |
| C | Time | Time | Yes | — |
| D | Customer ID | Text | Yes | List = Customers!A2:A501 |
| E | Customer Name | Text | Formula | INDEX/MATCH on Customers by ID; "ID not found" if missing |
| F | Phone | Text | Formula | INDEX/MATCH on Customers by ID |
| G | Contact Type | List | Yes | Lists!A |
| H | Subject | Text | Yes | — |
| I | Conversation / What Happened | Long text | Yes | Cell note explains Win+H dictation |
| J | Outcome | List | Yes | Lists!B |
| K | Status | List | Yes | Lists!C |
| L | Next Action | Text | Yes | — |
| M | Next Follow-up | Date | Yes | Date > 1-Jan-2000 |
| N | Handled By | Text | Yes | — |
| O | Voice Note / Link | Text | Yes | Path/link to audio |
| P | Ledger Key (hidden) | Helper | Formula | Nth occurrence of the ledger's selected customer |
| Q | Daily Key (hidden) | Helper | Formula | Nth occurrence of the daily report date |
| R | Overdue? | Text | Formula | `"OVERDUE"` if M not blank AND K ≠ "Closed" AND M < TODAY() |

P and Q exist only so Excel can list rows (INDEX/MATCH) without needing FILTER. **The app doesn't need them.**

## Daily Report (input: C3 = report date, default TODAY())

| Metric | Excel logic |
|---|---|
| Total contacts | count of log rows where Date = D |
| Customers contacted | count of distinct customer IDs with ≥1 log row on D |
| New customers added | count of customers where Date Added = D |
| Follow-ups due today | Next Follow-up = D AND Status ≠ Closed |
| Overdue follow-ups (all) | Next Follow-up < D AND Status ≠ Closed (all dates, not only D's contacts) |
| Closed today | Date = D AND Status = Closed |
| By Status (E5:F9) | Count per Status where Date = D, + total |
| By Contact Type (B12:C20) | Count per type where Date = D, + total |
| By Outcome (E12:F22) | Count per outcome where Date = D, + total |
| Contacts of the Day (row 25+) | First 60 rows where Date = D, in sheet order: Time, Customer, Phone, Type, Conversation, Outcome, Status, Next Action, Next Follow-up, Handled By |

## Weekly Report (input: C3 = week start)

- Default start: `TODAY()-MOD(WEEKDAY(TODAY())-7,7)` = most recent **Saturday**. C4 = C3+6.
- The week is 7 days (Sat–Fri), inclusive. Friday is included in the counts.

| Metric | Logic (Date between start and end) |
|---|---|
| Total contacts | count |
| New customers added | Date Added in range |
| Orders confirmed | Outcome = Order Confirmed |
| Quotations sent | Outcome = Quotation Sent |
| Complaints | Outcome = Complaint |
| Follow-ups due this week (open) | Next Follow-up in range AND Status ≠ Closed |
| Overdue at week end (open) | Next Follow-up < week end AND Status ≠ Closed |
| Day-by-day (E5:G13) | 7 rows: day name, date, count |
| Breakdowns | By Contact Type, Outcome, Status |
| Chart | Column chart "Contacts per Day" |

## Monthly Report (input: C3 = any date in month)

- C4 = first day of the month, C5 = EOMONTH (last day).

| Metric | Logic (Date in month) |
|---|---|
| Total contacts | count |
| Customers contacted | distinct customer IDs |
| New customers added | Date Added in month |
| Orders confirmed / Quotations sent / Complaints | Outcome counts |
| Quote-to-order rate | Orders ÷ Quotations (0 if no quotations). **Both counted in the same month; not linked per customer.** |
| Avg contacts per working day | Total ÷ `NETWORKDAYS.INTL(start,end,7)`. Weekend code 7 = **Friday + Saturday**, so the formula counts **Sun–Thu**, which contradicts the Sat–Thu note in the cell. See open question Q1. |
| Week-by-week (E6:H12) | Week n = month start + 7(n−1) … min(+6, month end), up to 5 weeks. These are **calendar-day blocks from the 1st, not Saturday weeks.** |
| By Customer Category (E28:F35) | Contacts in month whose customer's Category = X |
| Breakdowns | By Contact Type, Outcome, Status |
| Chart | Column chart "Contacts per Week" |

## Customer Ledger (input: C3 = Customer ID)

- Profile: Name, Phone, Company, City, Category, Account Manager.
- Stats: Total contacts, First contact (MINIFS date), Last contact (MAXIFS date), Open items (Status ≠ Closed), Orders confirmed, Next follow-up (earliest non-Closed).
- History: up to 150 rows **in sheet order (oldest first)**: Date, Time, Type, Subject, Conversation, Outcome, Status, Next Action, Next Follow-up, Handled By.

## Data-quality risks found in the design

1. **Phone is free text**, with no format check. Normalise to +249 during import.
2. **Log No. = row number.** It changes if rows are sorted or deleted, so don't use it as a key.
3. **Customer ID is typed by hand.** Duplicates are blocked only for typed entries, not pasted ones.
4. **Dates may be typed as text** (e.g. "12/12/2026"), so the import must parse them.
5. **Log rows with a blank Customer ID or Date** are counted inconsistently, so the import must flag them.
6. **Overdue uses different reference dates.** The log uses TODAY(), the daily report uses the report date and the weekly report uses the week end. The app should keep these three meanings.
7. **Fixed capacity limits** (500 customers, 1,000 log rows, 60-row daily list, 150-row ledger). The app removes all of them.
8. **Status vs Outcome overlap.** "Closed" is a status, "Order Confirmed" is an outcome. Both are independent.
9. **The example rows** (C-0001…C-0003 and 4 log rows) must be skipped or flagged when importing.
