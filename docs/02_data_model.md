# SalesUp · 02 — Data Model (Drift / SQLite)

Conventions for every table: `id TEXT PRIMARY KEY` (UUID v4), `created_at`, `updated_at`, `deleted_at` (nullable, soft delete), `device_id`. Dates are stored as ISO-8601 TEXT (`YYYY-MM-DD`) and date-times as `YYYY-MM-DDTHH:MM` local Africa/Khartoum time. All queries filter `deleted_at IS NULL`.

## Tables

### lookups
| Column | Type | Notes |
|---|---|---|
| id | TEXT PK | |
| type | TEXT | `contact_type` / `outcome` / `status` / `category` / `source` |
| code | TEXT | Stable key, e.g. `ORDER_CONFIRMED`, `CLOSED` |
| label_en | TEXT | |
| label_ar | TEXT | |
| sort | INT | |
| active | INT (bool) | Hide without deleting |
| is_system | INT (bool) | Logic depends on it (CLOSED, ORDER_CONFIRMED, QUOTATION_SENT, COMPLAINT), so it can't be deleted |

Unique: (type, code). Seeded from the Lists sheet (01 §Lists).

### customers
| Column | Type | Excel source |
|---|---|---|
| id | TEXT PK | — |
| code | TEXT UNIQUE | A Customer ID (C-0001, auto-generated, editable on import) |
| name | TEXT NOT NULL | B |
| phone | TEXT | C, normalised to +249XXXXXXXXX |
| phone_raw | TEXT | C as typed (audit) |
| company | TEXT | D |
| city | TEXT | E |
| category_id | TEXT FK→lookups | F |
| source_id | TEXT FK→lookups | G |
| date_added | TEXT (date) | H, default today |
| account_manager | TEXT | I |
| notes | TEXT | M |

Indexes: `code`, `phone`, `name`. Columns J/K/L are **not stored** (see views).

### interactions (replaces Follow-Up Log)
| Column | Type | Excel source |
|---|---|---|
| id | TEXT PK | — |
| log_no | INT UNIQUE | A (sequential, assigned once, never reused) |
| customer_id | TEXT FK→customers NOT NULL | D |
| occurred_on | TEXT (date) NOT NULL | B |
| occurred_time | TEXT (HH:MM) | C |
| contact_type_id | TEXT FK→lookups | G |
| subject | TEXT | H |
| conversation | TEXT | I |
| outcome_id | TEXT FK→lookups | J |
| status_id | TEXT FK→lookups NOT NULL | K, default OPEN |
| next_action | TEXT | L |
| next_follow_up | TEXT (date) | M |
| reminder_at | TEXT (datetime) | new: date + time for the notification (default 09:00) |
| handled_by | TEXT | N |

Indexes: `(customer_id, occurred_on)`, `occurred_on`, `(next_follow_up, status_id)`. E/F come from a join. P/Q are dropped. R is computed.

### attachments (replaces column O, allows many per interaction)
| Column | Type |
|---|---|
| id | TEXT PK |
| interaction_id | TEXT FK→interactions |
| kind | TEXT (`voice_note` / `photo` / `link`) |
| path_or_url | TEXT (relative path inside app storage, or URL) |
| duration_ms | INT |
| transcript | TEXT (optional, later) |

### holidays
`id`, `date` (UNIQUE), `name`. These are excluded from working-day counts.

### settings
`key TEXT PK`, `value TEXT`. Keys include: user_name, default_handled_by, reminder_time, digest_time, language, week_start (=6 Saturday), weekend_days (=5 Friday), next_customer_seq, next_log_no, last_backup_at.

## Views / queries replacing Excel formulas

```sql
-- Status helpers
-- :closed = id of lookups(type='status', code='CLOSED')

-- Customer computed columns (Customers J, K, L)
CREATE VIEW v_customer_stats AS
SELECT c.id,
  COUNT(i.id)                                   AS total_contacts,
  MIN(i.occurred_on)                            AS first_contact,
  MAX(i.occurred_on)                            AS last_contact,
  MIN(CASE WHEN s.code <> 'CLOSED' THEN i.next_follow_up END) AS next_follow_up,
  SUM(CASE WHEN s.code <> 'CLOSED' THEN 1 ELSE 0 END)         AS open_items,
  SUM(CASE WHEN o.code = 'ORDER_CONFIRMED' THEN 1 ELSE 0 END) AS orders_confirmed
FROM customers c
LEFT JOIN interactions i ON i.customer_id = c.id AND i.deleted_at IS NULL
LEFT JOIN lookups s ON s.id = i.status_id
LEFT JOIN lookups o ON o.id = i.outcome_id
WHERE c.deleted_at IS NULL
GROUP BY c.id;

-- Overdue (Log R): reference date :ref (today / report date / week end)
-- next_follow_up IS NOT NULL AND status <> CLOSED AND next_follow_up < :ref

-- Range counts (daily: from=to=D; weekly: Sat..Sat+6; monthly: 1st..EOM)
SELECT COUNT(*) total,
       COUNT(DISTINCT customer_id) customers_contacted,
       SUM(o.code='ORDER_CONFIRMED') orders,
       SUM(o.code='QUOTATION_SENT') quotations,
       SUM(o.code='COMPLAINT') complaints,
       SUM(s.code='CLOSED') closed
FROM interactions i
LEFT JOIN lookups o ON o.id=i.outcome_id
LEFT JOIN lookups s ON s.id=i.status_id
WHERE i.deleted_at IS NULL AND i.occurred_on BETWEEN :from AND :to;

-- Breakdown by any lookup (contact_type_id / outcome_id / status_id)
SELECT l.label_en, l.label_ar, COUNT(i.id) n
FROM lookups l
LEFT JOIN interactions i ON i.<col> = l.id AND i.deleted_at IS NULL
  AND i.occurred_on BETWEEN :from AND :to
WHERE l.type = :type AND l.active = 1
GROUP BY l.id ORDER BY l.sort;

-- Saturday week start for any date d
-- date(d, '-' || ((CAST(strftime('%w', d) AS INTEGER) + 1) % 7) || ' days')

-- Monthly week blocks (Excel style: days 1-7, 8-14, 15-21, 22-28, 29-EOM)
-- block = (CAST(strftime('%d', occurred_on) AS INTEGER) - 1) / 7 + 1

-- Contacts by customer category in range
SELECT l.label_en, COUNT(i.id) FROM lookups l
LEFT JOIN customers c ON c.category_id = l.id
LEFT JOIN interactions i ON i.customer_id = c.id AND i.deleted_at IS NULL
  AND i.occurred_on BETWEEN :from AND :to
WHERE l.type='category' GROUP BY l.id ORDER BY l.sort;
```

Working days in a range are computed in Dart (testable): count the days whose weekday isn't in the weekend set (default {Friday}) and that aren't in `holidays`.

## ER diagram

```mermaid
erDiagram
  CUSTOMERS ||--o{ INTERACTIONS : has
  INTERACTIONS ||--o{ ATTACHMENTS : has
  LOOKUPS ||--o{ CUSTOMERS : "category / source"
  LOOKUPS ||--o{ INTERACTIONS : "type / outcome / status"
  CUSTOMERS { text id PK  text code UK  text name  text phone  text category_id FK  text source_id FK  text date_added }
  INTERACTIONS { text id PK  int log_no UK  text customer_id FK  text occurred_on  text status_id FK  text outcome_id FK  text next_follow_up }
  ATTACHMENTS { text id PK  text interaction_id FK  text kind  text path_or_url }
  LOOKUPS { text id PK  text type  text code  text label_en  text label_ar }
```

## Schema 2 (0.5.0)

Migration 1 → 2 only adds; no existing row is changed except that `customers.product_ids` is filled from `category_id`.

**customers** new columns: `name_alt`, `contact_person`, `job_title`, `phone2` / `phone2_raw`, `whatsapp` / `whatsapp_raw`, `email`, `state`, `address`, `commercial_reg_no`, `tax_no`, `class_id`, `type_id`, `status_id` (→ lookups), `product_ids` (comma-separated `category` lookup ids; the first one is also `category_id`), `credit_limit` (REAL), `credit_currency`, `payment_terms`.

**lookups** new types: `customer_class` (A, B, C), `customer_type` (INDIVIDUAL, COMPANY, GOVERNMENT, DEALER), `customer_status` (LEAD, ACTIVE, INACTIVE, LOST). Items added in Settings get the code `CUSTOM_xxxxxxxx`; items are hidden, never deleted.

**reminders** (new table, sync columns as every table): `seq` (unique int; notification id = seq × 10 + slot), `customer_id`, `kind` (MEETING / PAYMENT / CALL), `title`, `due_date` (YYYY-MM-DD), `due_time` (HH:mm, Africa/Khartoum wall clock), `location`, `amount`, `currency`, `notes`, `repeat` (none / weekly / monthly), `alerts` (minutes before, e.g. `1440,60`), `status` (open / done), `done_at`, `snoozed_until`, `parent_id` (previous occurrence), `interaction_id`, `ledger_entry_id` (reserved for Phase 3). Indexes: (status, due_date), (customer_id).

## Schema 3 (0.6.0)

**products** (syncable columns +) `code` (P-0001, unique, never reused), `name`, `name_alt`, `category_id` → lookups (`category`), `brand`, `model`, `price_sdg`, `price_usd`, `stock_qty` (null = not tracked), `notes`, `active` (offered for sale). Indexes on name and category.

**customer_products** (syncable columns +) `customer_id` → customers, `product_id` → products, `relation` (`interest` | `owned`), `qty` (default 1), `serial_no`, `purchase_date` (YYYY-MM-DD), `notes`. Soft delete like every table. Owned rows are the installed base for later warranty / service-interval reminders and quotes.

**customer_status** list becomes LEAD "Prospect", CLOSING "Closing deal" (new), ACTIVE "Regular customer", INACTIVE, LOST. The 2 → 3 migration renames LEAD and ACTIVE only if their English label is still the 0.5.0 default, and inserts CLOSING right after LEAD (shifting the others' sort). customers.product_ids (category-level interest) is unchanged.


## Schema 4 (0.8.0)

**ledger_entries** (syncable columns +) `code` (L-0001, unique, never reused), `customer_id` → customers, `kind` (INVOICE / OPENING = debit, customer owes more; PAYMENT / CREDIT_NOTE = credit), `entry_date`, `due_date` (debits; empty = due on entry date), `reference` (invoice or receipt no.), `amount` (> 0, REAL), `currency` (SDG / USD / other; never converted), `method_id` → lookups (`payment_method`), `cheque_no`, `cheque_due_date`, `product_id`, `interaction_id` (stored, no UI yet), `notes`. Indexes: (customer_id, entry_date), (entry_date). Balance per currency = debits − credits; credits pay the oldest due date first; aging buckets by days past due (not due, 1–30, 31–60, 61–90, 90+).

**exchange_rates** (syncable columns +) `rate_date`, `sdg_per_usd`, `notes`. Newest non-deleted row is the current rate. Display only ("≈ SDG"); stored amounts are never converted.

**lookups** new type `payment_method`: CASH, BANKAK (بنكك), FAWRY (فوري), BANK_TRANSFER, CHEQUE (system, shows cheque fields), OTHER.

**reminders.ledger_entry_id** is now filled when a payment reminder is settled through "Record payment".

**settings** new keys: `backup_reminder_enabled`, `backup_reminder_day` (1 = Mon … 7 = Sun, default 4), `backup_reminder_time` (HH:mm, default 18:00), `last_backup_at`, `ledger_sort`.

Backups (`.salesup` file) are a full copy of the encrypted database re-keyed with the backup password, plus two extra tables (`backup_meta`, `backup_files` with the voice notes as blobs). Restore checks the password and schema, keeps a safety copy, then swaps the database. The app-lock PIN lives in secure storage and is not in backups.
