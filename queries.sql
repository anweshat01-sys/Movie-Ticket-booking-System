-- =====================================================================
-- Project : Movie Ticket Booking (cinema_db)
-- File    : queries.sql  -  run AFTER project.sql and csv_import_export.sql
-- Tip     : run section by section (Workbench: select a block, Ctrl+Enter).
--           Sections 7 and 8 contain a statement that fails ON PURPOSE.
-- =====================================================================
USE cinema_db;

-- =====================================================================
-- 1. SELECT BASICS  (WHERE, DISTINCT, LIKE, BETWEEN, IN)
-- =====================================================================

-- Q1. Hindi movies, longest first
SELECT movie_id, title, duration_min, cert_rating
FROM movies
WHERE language = 'Hindi'
ORDER BY duration_min DESC;

-- Q2. Movies whose title contains the word 'Monsoon'
SELECT movie_id, title, genre FROM movies WHERE title LIKE '%Monsoon%';

-- Q3. Distinct cities our customers come from
SELECT DISTINCT city FROM customers ORDER BY city;

-- Q4. Shows on 5 Dec in the evening and night slots
SELECT show_id, theatre_id, show_date, show_time, base_price
FROM shows
WHERE show_date = '2026-12-05'
  AND show_time IN ('18:30:00', '21:30:00')
ORDER BY show_time, theatre_id;

-- Q5. Shows with a base price between 250 and 330
SELECT show_id, show_date, show_time, base_price
FROM shows
WHERE base_price BETWEEN 250 AND 330
ORDER BY base_price DESC, show_id
LIMIT 10;

-- =====================================================================
-- 2. JOINS
-- =====================================================================

-- Q6. INNER JOIN: full show schedule with movie name and screen
SELECT s.show_id, m.title, t.name AS screen, s.show_date, s.show_time, s.base_price
FROM shows s
JOIN movies   m ON m.movie_id   = s.movie_id
JOIN theatres t ON t.theatre_id = s.theatre_id
ORDER BY s.show_date, s.show_time, t.name
LIMIT 15;

-- Q7. LEFT JOIN: movies that have no show scheduled
SELECT m.movie_id, m.title
FROM movies m
LEFT JOIN shows s ON s.movie_id = m.movie_id
WHERE s.show_id IS NULL;

-- Q8. LEFT JOIN: customers who have never booked a ticket
SELECT c.customer_id, c.full_name
FROM customers c
LEFT JOIN bookings b ON b.customer_id = c.customer_id
WHERE b.booking_id IS NULL;

-- Q9. Ticket details of one customer (4 tables joined)
SELECT b.booking_id, m.title, s.show_date, s.show_time,
       CONCAT(se.row_label, se.seat_number) AS seat, se.seat_class, b.price_paid
FROM bookings b
JOIN shows    s  ON s.show_id  = b.show_id
JOIN movies   m  ON m.movie_id = s.movie_id
JOIN seats    se ON se.seat_id = b.seat_id
WHERE b.customer_id = 1
ORDER BY s.show_date, s.show_time;

-- =====================================================================
-- 3. VIEWS AND REPORT QUERIES  (GROUP BY, HAVING, ORDER BY, LIMIT)
-- =====================================================================

-- Q10. VIEW: seats left per show (fullest shows first)
SELECT * FROM v_seats_left ORDER BY seats_left, show_id LIMIT 10;

-- Q11. VIEW: collection per movie, best earner first
SELECT * FROM v_movie_collection ORDER BY collection DESC;

-- Q12. Movies that earned more than 10,000
SELECT title, tickets_sold, collection
FROM v_movie_collection
WHERE collection > 10000
ORDER BY collection DESC;

-- Q13. Busiest show timings (tickets sold per time slot)
SELECT s.show_time, COUNT(b.booking_id) AS tickets_sold, COUNT(DISTINCT s.show_id) AS shows_run
FROM shows s
JOIN bookings b ON b.show_id = s.show_id AND b.status = 'CONFIRMED'
GROUP BY s.show_time
ORDER BY tickets_sold DESC;

-- Q14. Occupancy percentage per show, only shows above 40 percent (computed on the view)
SELECT show_id, title, screen, seats_booked, total_seats,
       ROUND(100 * seats_booked / total_seats, 1) AS occupancy_pct
FROM v_seats_left
WHERE 100 * seats_booked / total_seats > 40
ORDER BY occupancy_pct DESC;

-- Q15. Revenue by payment method
SELECT method, COUNT(*) AS payments, SUM(amount) AS total_amount
FROM payments
WHERE status = 'PAID'
GROUP BY method
ORDER BY total_amount DESC;

-- Q16. Revenue by seat class
SELECT se.seat_class, COUNT(*) AS tickets, SUM(b.price_paid) AS revenue
FROM bookings b
JOIN seats se ON se.seat_id = b.seat_id
WHERE b.status = 'CONFIRMED'
GROUP BY se.seat_class
ORDER BY revenue DESC;

-- Q17. Customers who bought 8 or more tickets (HAVING)
SELECT c.customer_id, c.full_name, COUNT(*) AS tickets, SUM(b.price_paid) AS spent
FROM customers c
JOIN bookings b ON b.customer_id = c.customer_id AND b.status = 'CONFIRMED'
GROUP BY c.customer_id, c.full_name
HAVING COUNT(*) >= 8
ORDER BY tickets DESC;

-- Q18. Top 5 customers by spending
SELECT c.full_name, SUM(b.price_paid) AS spent
FROM customers c
JOIN bookings b ON b.customer_id = c.customer_id AND b.status = 'CONFIRMED'
GROUP BY c.customer_id, c.full_name
ORDER BY spent DESC
LIMIT 5;

-- Q19. Daily sales (view)
SELECT * FROM v_daily_sales ORDER BY show_date;

-- Q20. Collection per screen
SELECT t.name AS screen, COUNT(b.booking_id) AS tickets, SUM(b.price_paid) AS collection
FROM theatres t
JOIN shows s    ON s.theatre_id = t.theatre_id
JOIN bookings b ON b.show_id    = s.show_id AND b.status = 'CONFIRMED'
GROUP BY t.theatre_id, t.name
ORDER BY collection DESC;

-- =====================================================================
-- 4. CSV EXPORT AND IMPORT: see csv_import_export.sql
--    (run order: project.sql -> csv_import_export.sql -> queries.sql)
-- =====================================================================

-- =====================================================================
-- 5. UPDATE  (always test the WHERE with a SELECT first)
-- =====================================================================

-- U1. Raise the price of show 35
SELECT show_id, base_price FROM shows WHERE show_id = 35;
UPDATE shows SET base_price = 300.00 WHERE show_id = 35;

-- U2. Customer 5 moved to New Town
SELECT customer_id, city FROM customers WHERE customer_id = 5;
UPDATE customers SET city = 'New Town' WHERE customer_id = 5;

-- U3. Cancel booking 61 (show 6, seat 50): AFTER UPDATE trigger writes the log row
SELECT booking_id, show_id, seat_id, status FROM bookings WHERE booking_id = 61;
UPDATE bookings SET status = 'CANCELLED' WHERE booking_id = 61;
UPDATE payments SET status = 'REFUNDED' WHERE payment_id = 22;   -- booking 61 was alone on payment 22

-- Check the trigger log, then check the seat is free again
SELECT * FROM booking_log WHERE booking_id = 61;
SELECT show_id, seats_booked, seats_left FROM v_seats_left WHERE show_id = 6;

-- The freed seat can be booked again (customer 15 takes seat 50 for show 6)
INSERT INTO bookings (show_id, seat_id, customer_id) VALUES (6, 50, 15);
SELECT booking_id, show_id, seat_id, customer_id, price_paid, status
FROM bookings WHERE show_id = 6 AND seat_id = 50;

-- =====================================================================
-- 6. DELETE  (children first, parents last; business records are normally
--    cancelled, not deleted. These two rows have no children.)
-- =====================================================================

-- D1. Show 36 has no bookings
SELECT COUNT(*) AS bookings_of_show_36 FROM bookings WHERE show_id = 36;
DELETE FROM shows WHERE show_id = 36;

-- D2. Customer 30 never booked or paid
SELECT COUNT(*) AS bookings_of_customer_30 FROM bookings WHERE customer_id = 30;
DELETE FROM customers WHERE customer_id = 30;

-- =====================================================================
-- 7. TRIGGER TESTS
-- =====================================================================

-- T1. BEFORE INSERT trigger: seat 31 is already booked for show 5 -> ERROR 1644
--     "Seat already booked for this show"
INSERT INTO bookings (show_id, seat_id, customer_id) VALUES (5, 31, 20);

-- T2. Seat 5 belongs to Screen 1, show 5 runs on Screen 2 -> ERROR 1644
--     "This seat does not belong to the screen of the show"
INSERT INTO bookings (show_id, seat_id, customer_id) VALUES (5, 5, 20);

-- T3. A cancelled ticket cannot be re-confirmed (booking 61 was cancelled in U3) -> ERROR 1644
UPDATE bookings SET status = 'CONFIRMED' WHERE booking_id = 61;

-- List the triggers
SELECT trigger_name, event_manipulation AS event, event_object_table AS on_table, action_timing AS timing
FROM information_schema.triggers
WHERE trigger_schema = 'cinema_db'
ORDER BY trigger_name;

-- =====================================================================
-- 8. TRANSACTIONS
-- =====================================================================

-- ---------------------------------------------------------------------
-- A) COMMIT: customer 12 books 3 seats for show 6 (Screen 2) and pays.
--    A SAVEPOINT removes an extra 4th seat before the payment.
-- ---------------------------------------------------------------------
START TRANSACTION;

INSERT INTO bookings (show_id, seat_id, customer_id) VALUES
  (6, 32, 12), (6, 33, 12), (6, 34, 12);
SET @first_booking = LAST_INSERT_ID();            -- id of the first of the 3 rows

SAVEPOINT after_three_seats;
INSERT INTO bookings (show_id, seat_id, customer_id) VALUES (6, 35, 12);
ROLLBACK TO SAVEPOINT after_three_seats;          -- customer changed mind about seat 35

SELECT SUM(price_paid) INTO @total
FROM bookings
WHERE booking_id BETWEEN @first_booking AND @first_booking + 2;

INSERT INTO payments (customer_id, amount, method) VALUES (12, @total, 'UPI');
SET @pay = LAST_INSERT_ID();

UPDATE bookings SET payment_id = @pay
WHERE booking_id BETWEEN @first_booking AND @first_booking + 2;

COMMIT;

SELECT b.booking_id, CONCAT(se.row_label, se.seat_number) AS seat, b.price_paid, b.payment_id
FROM bookings b JOIN seats se ON se.seat_id = b.seat_id
WHERE b.customer_id = 12 AND b.show_id = 6;
SELECT payment_id, amount, method, status FROM payments WHERE payment_id = @pay;

-- ---------------------------------------------------------------------
-- B) ROLLBACK: customer 13 wants seats 32 and 31 of show 5. Seat 31 is taken, so
--    the trigger raises an error and ROLLBACK undoes the seat 32 booking too.
--    Run line by line: when the 2nd INSERT shows the error, run ROLLBACK;
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS confirmed_before FROM bookings WHERE show_id = 5 AND status = 'CONFIRMED';

START TRANSACTION;
INSERT INTO bookings (show_id, seat_id, customer_id) VALUES (5, 32, 13);   -- succeeds
INSERT INTO bookings (show_id, seat_id, customer_id) VALUES (5, 31, 13);   -- ERROR 1644: seat taken
ROLLBACK;

SELECT COUNT(*) AS confirmed_after FROM bookings WHERE show_id = 5 AND status = 'CONFIRMED';  -- same number
SELECT COUNT(*) AS bookings_of_customer_13_for_show_5 FROM bookings WHERE customer_id = 13 AND show_id = 5;

-- =====================================================================
-- 9. FINAL CHECKS
-- =====================================================================
SELECT 'bookings' AS tbl, COUNT(*) AS row_count FROM bookings
UNION ALL SELECT 'payments', COUNT(*) FROM payments
UNION ALL SELECT 'booking_log', COUNT(*) FROM booking_log;
-- Every CONFIRMED booking should have a log row; there should be no double-booked seat:
SELECT show_id, seat_id, COUNT(*) AS times_booked
FROM bookings WHERE status = 'CONFIRMED'
GROUP BY show_id, seat_id HAVING COUNT(*) > 1;      -- expect an empty result
