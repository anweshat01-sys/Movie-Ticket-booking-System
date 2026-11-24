# Movie Ticket Booking: MySQL Capstone Project (`cinema_db`)

A multiplex database that sells seats for shows on several screens and **refuses to sell the same seat twice**.

---

## Table of contents

1. [Problem statement](#1-problem-statement)
2. [Requirements](#2-requirements)
3. [ER diagram](#3-er-diagram)
4. [Tables and how they relate](#4-tables-and-how-they-relate)
5. [Constraints used](#5-constraints-used)
6. [Sample data](#6-sample-data)
7. [Views](#7-views)
8. [Triggers](#8-triggers)
9. [SQL queries explained](#9-sql-queries-explained)
10. [Transactions](#10-transactions)
11. [CSV import, CSV export and backup](#11-csv-import-csv-export-and-backup)
12. [How to run](#12-how-to-run)
13. [Files in this project](#13-files-in-this-project)
14. [Design decisions and known limits](#14-design-decisions-and-known-limits)
15. [Future improvements](#15-future-improvements)

---

## 1. Problem statement

A multiplex runs several screens. Every day it schedules **shows** (a movie on a screen at a date and time).
Customers buy seats for a show and pay for them.

The multiplex needs one database that:

* records movies, screens, seats, customers, shows, payments and tickets;
* **never lets two customers hold the same seat for the same show**;
* keeps the price a customer actually paid, even if the show price changes later;
* lets a customer buy several seats and pay in one step, **all or nothing**;
* answers management questions: *how many seats are left, which movie earns most, which show timing is busiest*;
* can load a show schedule from a CSV file and export daily sales to a CSV file.

Why this project? Everyone understands ticket booking, the model has a rich set of one-to-many relationships,
it uses every skill in the handbook (constraints, joins, `GROUP BY`, views, triggers, transactions, import/export),
and double-booking is a real data-integrity problem that triggers and transactions exist to solve.

## 2. Requirements

| # | Requirement | Where it is met |
|---|---|---|
| 1 | Store movies, screens, seats, customers and shows | Tables `movies`, `theatres`, `seats`, `customers`, `shows` |
| 2 | A screen cannot have two shows at the same date and time | `UNIQUE (theatre_id, show_date, show_time)` on `shows` |
| 3 | One ticket = one seat in one show, sold only once | Table `bookings` + trigger `trg_bookings_before_insert` |
| 4 | Price = base price + seat-class surcharge, stored on the ticket | `bookings.price_paid`, filled by the BEFORE INSERT trigger |
| 5 | Multi-seat purchase with payment is all or nothing | Transactions A (COMMIT) and B (ROLLBACK) |
| 6 | Cancelling frees the seat and is logged | `status = 'CANCELLED'` + `booking_log` + AFTER UPDATE trigger |
| 7 | Reports: seats left, collection per movie, busiest timings | Views `v_seats_left`, `v_movie_collection`, queries Q10 to Q20 |
| 8 | Import schedule, export daily sales, take a backup | `csv_import_export.sql`, `mysqldump` commands |

## 3. ER diagram
<p align="center">
  <img width="1425" height="982" alt="ER diagram of cinema_db" src="https://github.com/user-attachments/assets/327197a3-cc4a-419e-8ab0-8ffcd6d23259" />
</p>

*(The same diagram as editable source: `er_diagram.dot`. Render with `dot -Tpng er_diagram.dot -o er_diagram.png`.)*

The same model as a Mermaid diagram (renders on GitHub and in most Markdown viewers):

```mermaid
erDiagram
    movies    ||--o{ shows    : "is screened in"
    theatres  ||--o{ shows    : "hosts"
    theatres  ||--o{ seats    : "contains"
    shows     ||--o{ bookings : "sells"
    seats     ||--o{ bookings : "is sold as"
    customers ||--o{ bookings : "buys"
    customers ||--o{ payments : "makes"
    payments  ||--o{ bookings : "covers"
    bookings  ||--o{ booking_log : "is logged by triggers"

    movies {
        int movie_id PK
        varchar title
        enum genre
        varchar language
        smallint duration_min
        enum cert_rating
        date release_date
        tinyint is_active
    }
    theatres {
        int theatre_id PK
        varchar name UK
        enum screen_type
        smallint total_seats
    }
    seats {
        int seat_id PK
        int theatre_id FK
        char row_label
        tinyint seat_number
        enum seat_class
    }
    customers {
        int customer_id PK
        varchar full_name
        varchar email UK
        char phone UK
        varchar city
        date joined_on
    }
    shows {
        int show_id PK
        int movie_id FK
        int theatre_id FK
        date show_date
        time show_time
        decimal base_price
        enum status
    }
    payments {
        int payment_id PK
        int customer_id FK
        decimal amount
        enum method
        enum status
        datetime paid_at
    }
    bookings {
        int booking_id PK
        int show_id FK
        int seat_id FK
        int customer_id FK
        int payment_id FK
        decimal price_paid
        enum status
        datetime booked_at
    }
    booking_log {
        int log_id PK
        int booking_id
        enum action
        datetime logged_at
    }
```

## 4. Tables and how they relate

The database has **8 tables** and **8 foreign keys**. Every relationship is one-to-many (1 : N).
Parent tables are created and loaded before child tables.

### 4.1 Relationships at a glance

| Parent (1) | Child (N) | Foreign key | Meaning |
|---|---|---|---|
| `movies` | `shows` | `shows.movie_id` | One movie is screened in many shows |
| `theatres` | `shows` | `shows.theatre_id` | One screen hosts many shows |
| `theatres` | `seats` | `seats.theatre_id` | One screen contains many seats |
| `shows` | `bookings` | `bookings.show_id` | One show has many tickets |
| `seats` | `bookings` | `bookings.seat_id` | One seat is sold in many different shows over time |
| `customers` | `bookings` | `bookings.customer_id` | One customer buys many tickets |
| `customers` | `payments` | `payments.customer_id` | One customer makes many payments |
| `payments` | `bookings` | `bookings.payment_id` | One payment covers several tickets (nullable until paid) |

`booking_log` has **no** foreign key on purpose: only triggers write to it, and an audit trail should survive even if a booking is later removed.

### 4.2 Table by table

#### `movies`: what is being screened
| Column | Type | Constraints | Meaning |
|---|---|---|---|
| `movie_id` | INT | PK, AUTO_INCREMENT | Movie code |
| `title` | VARCHAR(100) | NOT NULL; UNIQUE with `release_date` | Movie name |
| `genre` | ENUM | NOT NULL | ACTION, ADVENTURE, COMEDY, DRAMA, FAMILY, HORROR, SCIFI, THRILLER |
| `language` | VARCHAR(20) | NOT NULL, DEFAULT 'Hindi' | Language of the film |
| `duration_min` | SMALLINT | NOT NULL, CHECK 30 to 400 | Running time in minutes |
| `cert_rating` | ENUM | NOT NULL, DEFAULT 'UA' | U, UA or A certificate |
| `release_date` | DATE | NOT NULL | Release date |
| `is_active` | TINYINT(1) | NOT NULL, DEFAULT 1 | Still being screened |

#### `theatres`: the screens (auditoriums) of the multiplex
| Column | Type | Constraints | Meaning |
|---|---|---|---|
| `theatre_id` | INT | PK, AUTO_INCREMENT | Screen code |
| `name` | VARCHAR(50) | NOT NULL, UNIQUE | e.g. "Screen 1 - Imperial" |
| `screen_type` | ENUM | NOT NULL, DEFAULT 'STANDARD' | STANDARD, GOLD, IMAX, 4DX |
| `total_seats` | SMALLINT | NOT NULL, CHECK > 0 | Seat capacity |

#### `seats`: every physical seat of every screen
| Column | Type | Constraints | Meaning |
|---|---|---|---|
| `seat_id` | INT | PK, AUTO_INCREMENT | Seat code |
| `theatre_id` | INT | FK → `theatres`, NOT NULL | Screen the seat is in |
| `row_label` | CHAR(1) | NOT NULL | Row A to E |
| `seat_number` | TINYINT | NOT NULL, CHECK > 0 | Position in the row |
| `seat_class` | ENUM | NOT NULL, DEFAULT 'REGULAR' | REGULAR, PREMIUM, RECLINER (drives the price surcharge) |

`UNIQUE (theatre_id, row_label, seat_number)` means a seat position exists only once per screen.

#### `customers`: who buys tickets
| Column | Type | Constraints | Meaning |
|---|---|---|---|
| `customer_id` | INT | PK, AUTO_INCREMENT | Customer code |
| `full_name` | VARCHAR(80) | NOT NULL | Name |
| `email` | VARCHAR(100) | NOT NULL, UNIQUE | One account per e-mail |
| `phone` | CHAR(10) | NOT NULL, UNIQUE | One account per mobile number |
| `city` | VARCHAR(40) | NOT NULL, DEFAULT 'Kolkata' | City |
| `joined_on` | DATE | NOT NULL, DEFAULT CURRENT_DATE | Registration date |

#### `shows`: the schedule (a movie on a screen at a date and time)
| Column | Type | Constraints | Meaning |
|---|---|---|---|
| `show_id` | INT | PK, AUTO_INCREMENT | Show code |
| `movie_id` | INT | FK → `movies`, NOT NULL | Movie screened |
| `theatre_id` | INT | FK → `theatres`, NOT NULL | Screen used |
| `show_date` | DATE | NOT NULL | Date |
| `show_time` | TIME | NOT NULL | Start time |
| `base_price` | DECIMAL(8,2) | NOT NULL, CHECK > 0 | Price of a REGULAR seat |
| `status` | ENUM | NOT NULL, DEFAULT 'SCHEDULED' | SCHEDULED, CANCELLED, COMPLETED |

`UNIQUE (theatre_id, show_date, show_time)` stops a screen being double-scheduled.

#### `payments`: money received
| Column | Type | Constraints | Meaning |
|---|---|---|---|
| `payment_id` | INT | PK, AUTO_INCREMENT | Payment code |
| `customer_id` | INT | FK → `customers`, NOT NULL | Who paid |
| `amount` | DECIMAL(10,2) | NOT NULL, CHECK > 0 | Total for all seats in the purchase |
| `method` | ENUM | NOT NULL | UPI, CARD, CASH, NETBANKING |
| `status` | ENUM | NOT NULL, DEFAULT 'PAID' | PAID or REFUNDED |
| `paid_at` | DATETIME | NOT NULL, DEFAULT CURRENT_TIMESTAMP | Time of payment |

#### `bookings`: the core table (one row = one seat in one show)
| Column | Type | Constraints | Meaning |
|---|---|---|---|
| `booking_id` | INT | PK, AUTO_INCREMENT | Ticket code |
| `show_id` | INT | FK → `shows`, NOT NULL | Which show |
| `seat_id` | INT | FK → `seats`, NOT NULL | Which seat |
| `customer_id` | INT | FK → `customers`, NOT NULL | Who bought it |
| `payment_id` | INT | FK → `payments`, **NULL allowed** | Empty until the customer pays |
| `price_paid` | DECIMAL(8,2) | NOT NULL, DEFAULT 0.00 | **Set by the BEFORE INSERT trigger** |
| `status` | ENUM | NOT NULL, DEFAULT 'CONFIRMED' | CONFIRMED or CANCELLED |
| `booked_at` | DATETIME | NOT NULL, DEFAULT CURRENT_TIMESTAMP | Booking time |

#### `booking_log`: audit trail written only by triggers
| Column | Type | Constraints | Meaning |
|---|---|---|---|
| `log_id` | INT | PK, AUTO_INCREMENT | Log row |
| `booking_id` | INT | NOT NULL | Ticket the entry is about |
| `action` | ENUM | NOT NULL | BOOKED or CANCELLED |
| `logged_at` | DATETIME | NOT NULL, DEFAULT CURRENT_TIMESTAMP | When it happened |

### 4.3 Indexes

| Index | On | Why |
|---|---|---|
| `idx_bookings_show_seat` | `bookings (show_id, seat_id, status)` | Makes the "is this seat taken?" check in the trigger fast |
| `idx_shows_date_time` | `shows (show_date, show_time)` | Fast lookups by date and time slot |
| `idx_movies_title` | `movies (title)` | Fast title search |

## 5. Constraints used

| Constraint | Purpose | Example in this database |
|---|---|---|
| PRIMARY KEY | One row = one thing | `movie_id INT AUTO_INCREMENT PRIMARY KEY` |
| FOREIGN KEY | No orphan rows | `bookings.show_id REFERENCES shows(show_id)` |
| NOT NULL | Required data | `title VARCHAR(100) NOT NULL` |
| UNIQUE | No duplicates | `email`, `phone`, `(theatre_id, show_date, show_time)` |
| DEFAULT | Sensible starting value | `status DEFAULT 'CONFIRMED'`, `city DEFAULT 'Kolkata'` |
| CHECK | Valid ranges only | `base_price > 0`, `duration_min BETWEEN 30 AND 400` |
| ENUM | Fixed list of allowed values | `seat_class`, `genre`, `method`, `status` |

Money uses `DECIMAL`, never `FLOAT`. Dates and times use `DATE`, `TIME` and `DATETIME`, never text.

## 6. Sample data

`project.sql` inserts **1,160 rows** of fictional data. The data is generated deterministically, so every run of the generator gives the same rows.

| Table | Rows | Notes |
|---|---|---|
| `movies` | 12 | Two of them (*Orbit Seven*, *Desert Comet*) have no shows yet, which gives the LEFT JOIN query something to find |
| `theatres` | 6 | IMAX, STANDARD, GOLD, 4DX, STANDARD, GOLD |
| `seats` | 180 | 6 screens × 30 seats (rows A to E, 6 seats per row) |
| `customers` | 500 | Unique names, e-mails and phone numbers; customer 500 never books (used by a DELETE) |
| `shows` | 36 | 5 and 6 Dec 2026: 6 screens × 3 time slots × 2 days; show 36 has no bookings (used by a DELETE) |
| `payments` | 123 | One payment per purchase; amount equals the sum of its tickets |
| `bookings` | 303 | Sold to 82 different customers; evening shows are busier |
| `booking_log` | 303 | Not inserted by hand: written by the AFTER INSERT trigger |

**Seat classes and pricing**

| Rows | Class | Surcharge |
|---|---|---|
| A, B | REGULAR | + 0 |
| C, D | PREMIUM | + 100 |
| E | RECLINER | + 250 |

`price_paid` = show `base_price` + surcharge of the seat's class. The show base price depends on the time slot
(10:30 = 180, 14:00 = 220, 18:30 = 300, 21:30 = 260) plus a screen extra (IMAX +50, GOLD +100, 4DX +70).

## 7. Views

| View | What it returns | SQL techniques |
|---|---|---|
| `v_seats_left` | For every show: title, screen, date, time, total seats, seats booked, **seats left** | 3-table JOIN, LEFT JOIN, GROUP BY |
| `v_movie_collection` | For every movie: tickets sold and total collection (0 for unsold movies) | LEFT JOIN, GROUP BY, COALESCE |
| `v_daily_sales` | For every show date: tickets sold and sales amount (source of the CSV export) | JOIN, GROUP BY |

*How `v_seats_left` works:* it starts from `shows`, joins `movies` and `theatres` for names and capacity, then
**LEFT JOINs only the CONFIRMED bookings**. `COUNT(b.booking_id)` counts those tickets, and
`total_seats - COUNT(...)` is the seats left. A cancelled ticket is not counted, so its seat shows as free again.
The LEFT JOIN keeps shows with zero bookings (they show a full house of free seats instead of disappearing).

## 8. Triggers

Triggers are rules that run **inside** the database, so no application can bypass them. There are **4 triggers**: two BEFORE and two AFTER.

| Trigger | Fires | What it does |
|---|---|---|
| `trg_bookings_before_insert` | BEFORE INSERT on `bookings` | 1) Show must be `SCHEDULED`. 2) The seat must belong to the show's screen. 3) **The seat must not already be CONFIRMED for that show** (double-booking block). 4) Sets `price_paid` = base price + class surcharge. A broken rule raises `SIGNAL SQLSTATE '45000'` (shown as ERROR 1644) and the row is rejected. |
| `trg_bookings_after_insert` | AFTER INSERT on `bookings` | Writes a `BOOKED` row in `booking_log` |
| `trg_bookings_before_update` | BEFORE UPDATE on `bookings` | Blocks `CANCELLED` → `CONFIRMED` (the seat may already be resold; make a new booking instead) |
| `trg_bookings_after_update` | AFTER UPDATE on `bookings` | When `CONFIRMED` → `CANCELLED`, writes a `CANCELLED` row in `booking_log` |

Messages raised on purpose:

| Situation | Error text |
|---|---|
| Show not open | `Show is not open for booking` |
| Seat on another screen | `This seat does not belong to the screen of the show` |
| Seat already sold | `Seat already booked for this show` |
| Re-confirming a cancelled ticket | `Cancelled booking cannot be re-confirmed; create a new booking` |

*Why a trigger and not `UNIQUE (show_id, seat_id)`?* A plain UNIQUE key would also block selling a seat again after a
cancellation. The trigger checks only `CONFIRMED` rows, so cancelled seats stay re-sellable.

## 9. SQL queries explained

All queries are in `queries.sql`, with a comment above each one. They are grouped here by skill.
*Numbers quoted below are from the generated sample data, before the UPDATE/DELETE/transaction sections are run.*

### 9.1 Filtering (WHERE, LIKE, IN, BETWEEN, DISTINCT)

| # | Question | How it works |
|---|---|---|
| Q1 | Hindi movies, longest first | `WHERE language = 'Hindi' ORDER BY duration_min DESC` |
| Q2 | Titles containing "Monsoon" | `LIKE '%Monsoon%'`: `%` matches any text before and after |
| Q3 | Which cities do customers come from? | `SELECT DISTINCT city` removes repeats |
| Q4 | Evening and night shows on 5 Dec | `show_time IN ('18:30:00','21:30:00')` plus a date filter, sorted by time |
| Q5 | Shows priced between 250 and 330 | `BETWEEN 250 AND 330` (both ends included), `LIMIT 10` |

### 9.2 Joins (INNER and LEFT)

| # | Question | How it works |
|---|---|---|
| Q6 | Full show schedule with movie and screen names | `shows` INNER JOIN `movies` and `theatres`: only rows that match in all three tables |
| Q7 | Movies with no show scheduled | `movies LEFT JOIN shows ... WHERE s.show_id IS NULL`: keeps every movie, then keeps only those with no matching show. Returns *Orbit Seven* and *Desert Comet* |
| Q8 | Customers who never booked (first 10) | Same LEFT JOIN + `IS NULL` pattern on `bookings`; 418 of the 500 customers have no ticket |
| Q9 | Ticket list of one customer (customer 43) | Four-table join (`bookings`, `shows`, `movies`, `seats`); `CONCAT(row_label, seat_number)` builds seat names like "C4" |

### 9.3 Reports (GROUP BY, HAVING, ORDER BY, LIMIT, views)

| # | Question | How it works |
|---|---|---|
| Q10 | Seats left per show, fullest first | `SELECT * FROM v_seats_left ORDER BY seats_left LIMIT 10` |
| Q11 | Collection per movie, best first | Reads `v_movie_collection`, `ORDER BY collection DESC` |
| Q12 | Movies earning more than 10,000 | `WHERE collection > 10000` on the view |
| Q13 | **Busiest show timings** | `GROUP BY show_time` with `COUNT(booking_id)`. Result: 21:30 = 111 tickets, 18:30 = 104, 14:00 = 53, 10:30 = 35, so the two evening slots sell 71% of all tickets |
| Q14 | Occupancy percentage per show, only above 40% | `ROUND(100 * seats_booked / total_seats, 1)` computed on the view |
| Q15 | Revenue by payment method | `GROUP BY method`, `SUM(amount)`, only `status = 'PAID'` payments |
| Q16 | Revenue by seat class | Joins `bookings` to `seats`, `GROUP BY seat_class` |
| Q17 | Customers with 8 or more tickets | `GROUP BY customer ... HAVING COUNT(*) >= 8`. **WHERE filters rows before grouping; HAVING filters the groups after** |
| Q18 | Top 5 customers by spending | `SUM(price_paid)` per customer, `ORDER BY spent DESC LIMIT 5` |
| Q19 | Daily sales | Reads `v_daily_sales`: 5 Dec = 164 tickets (67,530.00), 6 Dec = 139 tickets (54,260.00) |
| Q20 | Collection per screen | Three-table join `theatres → shows → bookings`, `GROUP BY` screen |

### 9.4 UPDATE and DELETE (always keyed on a primary key)

| # | Statement | Why it is safe |
|---|---|---|
| U1 | Change `base_price` of show 35 to 300.00 | `WHERE show_id = 35`. Old tickets keep their stored `price_paid` |
| U2 | Move customer 5 to 'New Town' | `WHERE customer_id = 5` |
| U3 | Cancel booking 61 and mark payment 22 `REFUNDED` | Status change instead of deleting the business record; the AFTER UPDATE trigger logs the cancellation. The freed seat is then re-sold to customer 15 to prove the seat is available again |
| D1 | Delete show 36 | It has no bookings, so no foreign key is violated |
| D2 | Delete customer 500 | Never booked or paid, so no child rows exist |

Good habit used throughout: run the same `WHERE` in a `SELECT` first, then run the `UPDATE`/`DELETE`.
Delete children before parents; prefer a status such as `CANCELLED` over deleting business records.

### 9.5 Trigger tests (they fail on purpose)

| # | Statement | Expected result |
|---|---|---|
| T1 | Book seat 31 for show 5 (already sold) | ERROR 1644: `Seat already booked for this show` |
| T2 | Book seat 5 (Screen 1) for show 5 (Screen 2) | ERROR 1644: `This seat does not belong to the screen of the show` |
| T3 | Set booking 61 (cancelled in U3) back to CONFIRMED | ERROR 1644: `Cancelled booking cannot be re-confirmed; create a new booking` |

## 10. Transactions

A transaction groups statements so they succeed or fail together.

**A. COMMIT with a SAVEPOINT** (`queries.sql`, section 8A): customer 12 books seats 32, 33, 34 for show 6 and pays.

1. `START TRANSACTION`
2. Insert three bookings in one statement; `LAST_INSERT_ID()` returns the id of the first.
3. `SAVEPOINT after_three_seats`, insert a fourth seat (35), then `ROLLBACK TO SAVEPOINT`: only that fourth seat is undone (the customer changed their mind).
4. Add up `price_paid` of the three tickets, insert a `payments` row, and set `payment_id` on the three tickets.
5. `COMMIT`: everything becomes permanent.

**B. ROLLBACK** (section 8B): customer 13 wants seats 32 and 31 of show 5. Seat 32 is free and is inserted;
seat 31 is already sold, so the trigger raises ERROR 1644. `ROLLBACK` then removes the seat 32 booking too, and the
log rows the triggers wrote. Show 5 has **11 confirmed tickets before and after**.

> In the `mysql` command-line client a script stops at the first error. Run transaction B and the trigger tests
> statement by statement (Workbench: select a statement and press Ctrl+Enter). After the error, type `ROLLBACK;`.

## 11. CSV import, CSV export and backup

All in `csv_import_export.sql`. The server can only read and write inside the folder shown by
`SHOW VARIABLES LIKE 'secure_file_priv';`. Change the path `/var/lib/mysql-files/` in the script to match
(Windows default: `C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/`) and copy the import files there first.

### Exports (Part A)

The first `SELECT` supplies the column headings, `UNION ALL` adds the data rows, `INTO OUTFILE` writes the file.
The target file must not already exist.

| Output file | Source | Rows |
|---|---|---|
| `daily_sales.csv` | view `v_daily_sales` | 2 |
| `movie_collection.csv` | view `v_movie_collection` | 12 |
| `seats_left.csv` | view `v_seats_left` | 36 |
| `bookings_export.csv` | table `bookings` | 303 |

`*_export_preview.csv` in this folder show what the exports produce on a freshly built database.

### Imports (Part B)

`LOAD DATA INFILE ... IGNORE 1 LINES (column list)` skips the header row. The column list leaves out the
AUTO_INCREMENT key (and columns with a default or filled by a trigger).

| Input file | Loads into | Rows | Note |
|---|---|---|---|
| `new_customers_import.csv` | `customers` | 8 | New ids 501 to 508 |
| `show_schedule_import.csv` | `shows` | 8 | 7 Dec 2026 schedule; `status` defaults to SCHEDULED |
| `bookings_import.csv` | `bookings` | 6 | Every row passes through the BEFORE INSERT trigger: price is set automatically, and one bad row makes the whole load fail (all or nothing) |

Part B4 then pays for the imported tickets inside a transaction (`INSERT ... SELECT ... GROUP BY customer_id`, `COMMIT`)
and links each ticket to its payment.

If the server forbids `LOAD DATA INFILE`, use `LOAD DATA LOCAL INFILE 'C:/path/file.csv'` and start the client with
`mysql --local-infile=1 -u root -p`. Workbench alternative: Table Data Import / Export Wizard.

### Full backup and restore (run in the operating-system prompt, not in MySQL)

```bash
mysqldump -u root -p --routines --triggers cinema_db > cinema_backup.sql
mysql -u root -p -e "CREATE DATABASE cinema_restored"
mysql -u root -p cinema_restored < cinema_backup.sql
mysql -u root -p -e "SELECT COUNT(*) FROM cinema_restored.bookings"
```

A CSV holds the rows of one query; a `mysqldump` backup holds the whole database: tables, data, views and triggers.

## 12. How to run

Requirements: MySQL **8.0.16 or newer** (earlier versions accept CHECK constraints but do not enforce them).

```bash
# 1. Build everything: schema, 1,160 rows, views, triggers
mysql -u root -p < project.sql

# 2. CSV exports, then imports (edit the folder path first)
mysql -u root -p cinema_db < csv_import_export.sql

# 3. Queries, UPDATE/DELETE, trigger tests, transactions  (run section by section)
mysql -u root -p cinema_db < queries.sql
```

Run order matters: `project.sql` → `csv_import_export.sql` → `queries.sql`. `project.sql` drops and recreates
`cinema_db`, so it rebuilds the whole project from scratch each time. In Workbench, open each file and run it with the lightning-bolt button,
or select a block and press Ctrl+Enter. Sections that fail on purpose (trigger tests, transaction B) should be run one statement at a time.

## 13. Files in this project

| File | What it is |
|---|---|
| `project.sql` | Creates the database, 8 tables, indexes, inserts 1,160 rows, creates 3 views and 4 triggers |
| `queries.sql` | 20 SELECT queries, 4 UPDATE, 2 DELETE, trigger tests, COMMIT and ROLLBACK transactions, final checks |
| `csv_import_export.sql` | 4 CSV exports, 3 CSV imports, payment transaction, backup commands |
| `new_customers_import.csv`, `show_schedule_import.csv`, `bookings_import.csv` | Input files for the imports |
| `daily_sales_export_preview.csv`, `movie_collection_export_preview.csv`, `seats_left_export_preview.csv`, `bookings_export_preview.csv` | What the exports should produce on a fresh database |
| `er_diagram.png`, `er_diagram.dot` | ER diagram (image and editable Graphviz source) |
| `Movie_Ticket_Booking_Report.pdf` | Project report: problem statement, ER diagram, data dictionary, views, triggers, transactions, CSV work |
| `README.md` | This file |

## 14. Design decisions and known limits

* **One booking row per seat per show.** A multi-seat purchase is several rows sharing one `payment_id`.
* **`price_paid` is stored, not recalculated.** Changing a show's price later must not change tickets already sold.
* **No `UNIQUE (show_id, seat_id)`.** It would block re-selling a cancelled seat, so a trigger checks only CONFIRMED rows.
* **Cancel, do not delete.** Cancelled tickets stay in the table with `status = 'CANCELLED'`.
* **`theatres` means screens.** The model describes one multiplex with several screens.
* **Race condition (known limit).** The double-booking check reads before it writes. If two buyers pay for the same
  seat at exactly the same instant, both could pass the check. Two possible hardening steps (test them on MySQL before use):
  * add `FOR UPDATE` to the `SELECT COUNT(*)` inside the trigger so the second buyer waits and then sees the seat as taken;
  * or add a generated column that holds `show_id-seat_id` only while the booking is CONFIRMED, with a UNIQUE key on it
    (`NULL`s are allowed many times in a UNIQUE index, so cancelled seats stay re-sellable).
* **Sample data is fictional** and generated with a fixed random seed.

## 15. Future improvements

* A stored procedure `sp_book_seats(show_id, seat_list, customer_id, method)` that runs the whole booking flow.
* A seat-hold timer so seats are held for a few minutes while the customer pays.
* Locking read or a unique key to remove the race condition above.
* A `cinemas` table above `theatres` to support several multiplex branches.
* Discount coupons and refunds with their own tables.
* Users and roles with `GRANT`: a cashier who can insert bookings and read `v_seats_left`, a manager who can read all reports.
