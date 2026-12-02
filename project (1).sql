-- =====================================================================
-- Project   : Movie Ticket Booking (cinema_db)
-- File      : project.sql  -  rebuilds the whole project from scratch
-- Scenario  : A multiplex sells seats for shows on several screens.
-- Run with  : mysql -u root -p < project.sql      (or SOURCE project.sql; in the shell)
-- Needs     : MySQL 8.0.16 or newer (CHECK constraints are enforced from 8.0.16)
-- Note      : 'theatres' holds the screens (auditoriums) of the multiplex.
-- =====================================================================

DROP DATABASE IF EXISTS cinema_db;
CREATE DATABASE cinema_db;
USE cinema_db;

-- ---------------------------------------------------------------------
-- PHASE 3: SCHEMA (parent tables first, child tables after)
-- ---------------------------------------------------------------------

CREATE TABLE movies (
    movie_id      INT AUTO_INCREMENT PRIMARY KEY,
    title         VARCHAR(100) NOT NULL,
    genre         ENUM('ACTION','ADVENTURE','COMEDY','DRAMA','FAMILY','HORROR','SCIFI','THRILLER') NOT NULL,
    language      VARCHAR(20)  NOT NULL DEFAULT 'Hindi',
    duration_min  SMALLINT     NOT NULL,
    cert_rating   ENUM('U','UA','A') NOT NULL DEFAULT 'UA',
    release_date  DATE         NOT NULL,
    is_active     TINYINT(1)   NOT NULL DEFAULT 1,
    CONSTRAINT uq_movie UNIQUE (title, release_date),
    CONSTRAINT ck_movie_duration CHECK (duration_min BETWEEN 30 AND 400)
);

CREATE TABLE theatres (
    theatre_id    INT AUTO_INCREMENT PRIMARY KEY,
    name          VARCHAR(50)  NOT NULL UNIQUE,
    screen_type   ENUM('STANDARD','GOLD','IMAX','4DX') NOT NULL DEFAULT 'STANDARD',
    total_seats   SMALLINT     NOT NULL,
    CONSTRAINT ck_theatre_seats CHECK (total_seats > 0)
);

CREATE TABLE seats (
    seat_id       INT AUTO_INCREMENT PRIMARY KEY,
    theatre_id    INT          NOT NULL,
    row_label     CHAR(1)      NOT NULL,
    seat_number   TINYINT      NOT NULL,
    seat_class    ENUM('REGULAR','PREMIUM','RECLINER') NOT NULL DEFAULT 'REGULAR',
    CONSTRAINT uq_seat_position UNIQUE (theatre_id, row_label, seat_number),
    CONSTRAINT ck_seat_number CHECK (seat_number > 0),
    CONSTRAINT fk_seats_theatre FOREIGN KEY (theatre_id) REFERENCES theatres(theatre_id)
);

CREATE TABLE customers (
    customer_id   INT AUTO_INCREMENT PRIMARY KEY,
    full_name     VARCHAR(80)  NOT NULL,
    email         VARCHAR(100) NOT NULL UNIQUE,
    phone         CHAR(10)     NOT NULL UNIQUE,
    city          VARCHAR(40)  NOT NULL DEFAULT 'Kolkata',
    joined_on     DATE         NOT NULL DEFAULT (CURRENT_DATE)
);

CREATE TABLE shows (
    show_id       INT AUTO_INCREMENT PRIMARY KEY,
    movie_id      INT          NOT NULL,
    theatre_id    INT          NOT NULL,
    show_date     DATE         NOT NULL,
    show_time     TIME         NOT NULL,
    base_price    DECIMAL(8,2) NOT NULL,
    status        ENUM('SCHEDULED','CANCELLED','COMPLETED') NOT NULL DEFAULT 'SCHEDULED',
    CONSTRAINT uq_screen_slot UNIQUE (theatre_id, show_date, show_time),
    CONSTRAINT ck_show_price CHECK (base_price > 0),
    CONSTRAINT fk_shows_movie   FOREIGN KEY (movie_id)   REFERENCES movies(movie_id),
    CONSTRAINT fk_shows_theatre FOREIGN KEY (theatre_id) REFERENCES theatres(theatre_id)
);

CREATE TABLE payments (
    payment_id    INT AUTO_INCREMENT PRIMARY KEY,
    customer_id   INT          NOT NULL,
    amount        DECIMAL(10,2) NOT NULL,
    method        ENUM('UPI','CARD','CASH','NETBANKING') NOT NULL,
    status        ENUM('PAID','REFUNDED') NOT NULL DEFAULT 'PAID',
    paid_at       DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT ck_payment_amount CHECK (amount > 0),
    CONSTRAINT fk_payments_customer FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
);

-- One row = one seat in one show. price_paid is stored (not calculated later)
-- so an old ticket keeps the price the customer actually paid.
CREATE TABLE bookings (
    booking_id    INT AUTO_INCREMENT PRIMARY KEY,
    show_id       INT          NOT NULL,
    seat_id       INT          NOT NULL,
    customer_id   INT          NOT NULL,
    payment_id    INT          NULL,
    price_paid    DECIMAL(8,2) NOT NULL DEFAULT 0.00,   -- filled by the BEFORE INSERT trigger
    status        ENUM('CONFIRMED','CANCELLED') NOT NULL DEFAULT 'CONFIRMED',
    booked_at     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_bookings_show     FOREIGN KEY (show_id)     REFERENCES shows(show_id),
    CONSTRAINT fk_bookings_seat     FOREIGN KEY (seat_id)     REFERENCES seats(seat_id),
    CONSTRAINT fk_bookings_customer FOREIGN KEY (customer_id) REFERENCES customers(customer_id),
    CONSTRAINT fk_bookings_payment  FOREIGN KEY (payment_id)  REFERENCES payments(payment_id)
);
-- A UNIQUE (show_id, seat_id) key is NOT used on purpose: a cancelled seat must be
-- bookable again. The double-booking rule is enforced by a trigger instead.

CREATE TABLE booking_log (
    log_id        INT AUTO_INCREMENT PRIMARY KEY,
    booking_id    INT          NOT NULL,
    action        ENUM('BOOKED','CANCELLED') NOT NULL,
    logged_at     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------
-- Indexes (foreign-key columns are indexed automatically; these are extra)
-- ---------------------------------------------------------------------
CREATE INDEX idx_bookings_show_seat ON bookings (show_id, seat_id, status);
CREATE INDEX idx_shows_date_time    ON shows (show_date, show_time);
CREATE INDEX idx_movies_title       ON movies (title);

-- ---------------------------------------------------------------------
-- PHASE 4a: MASTER DATA (parents)
-- ---------------------------------------------------------------------
INSERT INTO movies (movie_id, title, genre, language, duration_min, cert_rating, release_date, is_active) VALUES
  (1, 'The Last Monsoon', 'DRAMA', 'Hindi', 148, 'UA', '2026-11-14', 1),
  (2, 'Chai and Chaos', 'COMEDY', 'Hindi', 126, 'U', '2026-11-21', 1),
  (3, 'Orbit Seven', 'SCIFI', 'English', 139, 'UA', '2026-11-07', 1),
  (4, 'Howrah Bridge Heist', 'THRILLER', 'Bengali', 132, 'UA', '2026-11-28', 1),
  (5, 'Paper Boats', 'DRAMA', 'Bengali', 118, 'U', '2026-10-31', 1),
  (6, 'Neon Tigers', 'ACTION', 'English', 144, 'A', '2026-11-14', 1),
  (7, 'The Silent Lighthouse', 'HORROR', 'English', 109, 'A', '2026-11-21', 1),
  (8, 'Rangoli Run', 'FAMILY', 'Hindi', 121, 'U', '2026-11-28', 1),
  (9, 'Quantum Kitchen', 'COMEDY', 'English', 112, 'U', '2026-11-07', 1),
  (10, 'Midnight Local', 'THRILLER', 'Hindi', 130, 'UA', '2026-11-14', 1),
  (11, 'Monsoon Melody', 'DRAMA', 'Bengali', 124, 'U', '2026-11-21', 1),
  (12, 'Desert Comet', 'ADVENTURE', 'Hindi', 153, 'UA', '2026-12-12', 1);

INSERT INTO theatres (theatre_id, name, screen_type, total_seats) VALUES
  (1, 'Screen 1 - Imperial', 'IMAX', 30),
  (2, 'Screen 2 - Lotus', 'STANDARD', 30),
  (3, 'Screen 3 - Gold Class', 'GOLD', 30),
  (4, 'Screen 4 - Vista', '4DX', 30),
  (5, 'Screen 5 - Orchid', 'STANDARD', 30),
  (6, 'Screen 6 - Sapphire', 'GOLD', 30);

INSERT INTO seats (seat_id, theatre_id, row_label, seat_number, seat_class) VALUES
  (1, 1, 'A', 1, 'REGULAR'),
  (2, 1, 'A', 2, 'REGULAR'),
  (3, 1, 'A', 3, 'REGULAR'),
  (4, 1, 'A', 4, 'REGULAR'),
  (5, 1, 'A', 5, 'REGULAR'),
  (6, 1, 'A', 6, 'REGULAR'),
  (7, 1, 'B', 1, 'REGULAR'),
  (8, 1, 'B', 2, 'REGULAR'),
  (9, 1, 'B', 3, 'REGULAR'),
  (10, 1, 'B', 4, 'REGULAR'),
  (11, 1, 'B', 5, 'REGULAR'),
  (12, 1, 'B', 6, 'REGULAR'),
  (13, 1, 'C', 1, 'PREMIUM'),
  (14, 1, 'C', 2, 'PREMIUM'),
  (15, 1, 'C', 3, 'PREMIUM'),
  (16, 1, 'C', 4, 'PREMIUM'),
  (17, 1, 'C', 5, 'PREMIUM'),
  (18, 1, 'C', 6, 'PREMIUM'),
  (19, 1, 'D', 1, 'PREMIUM'),
  (20, 1, 'D', 2, 'PREMIUM'),
  (21, 1, 'D', 3, 'PREMIUM'),
  (22, 1, 'D', 4, 'PREMIUM'),
  (23, 1, 'D', 5, 'PREMIUM'),
  (24, 1, 'D', 6, 'PREMIUM'),
  (25, 1, 'E', 1, 'RECLINER'),
  (26, 1, 'E', 2, 'RECLINER'),
  (27, 1, 'E', 3, 'RECLINER'),
  (28, 1, 'E', 4, 'RECLINER'),
  (29, 1, 'E', 5, 'RECLINER'),
  (30, 1, 'E', 6, 'RECLINER'),
  (31, 2, 'A', 1, 'REGULAR'),
  (32, 2, 'A', 2, 'REGULAR'),
  (33, 2, 'A', 3, 'REGULAR'),
  (34, 2, 'A', 4, 'REGULAR'),
  (35, 2, 'A', 5, 'REGULAR'),
  (36, 2, 'A', 6, 'REGULAR'),
  (37, 2, 'B', 1, 'REGULAR'),
  (38, 2, 'B', 2, 'REGULAR'),
  (39, 2, 'B', 3, 'REGULAR'),
  (40, 2, 'B', 4, 'REGULAR'),
  (41, 2, 'B', 5, 'REGULAR'),
  (42, 2, 'B', 6, 'REGULAR'),
  (43, 2, 'C', 1, 'PREMIUM'),
  (44, 2, 'C', 2, 'PREMIUM'),
  (45, 2, 'C', 3, 'PREMIUM'),
  (46, 2, 'C', 4, 'PREMIUM'),
  (47, 2, 'C', 5, 'PREMIUM'),
  (48, 2, 'C', 6, 'PREMIUM'),
  (49, 2, 'D', 1, 'PREMIUM'),
  (50, 2, 'D', 2, 'PREMIUM'),
  (51, 2, 'D', 3, 'PREMIUM'),
  (52, 2, 'D', 4, 'PREMIUM'),
  (53, 2, 'D', 5, 'PREMIUM'),
  (54, 2, 'D', 6, 'PREMIUM'),
  (55, 2, 'E', 1, 'RECLINER'),
  (56, 2, 'E', 2, 'RECLINER'),
  (57, 2, 'E', 3, 'RECLINER'),
  (58, 2, 'E', 4, 'RECLINER'),
  (59, 2, 'E', 5, 'RECLINER'),
  (60, 2, 'E', 6, 'RECLINER'),
  (61, 3, 'A', 1, 'REGULAR'),
  (62, 3, 'A', 2, 'REGULAR'),
  (63, 3, 'A', 3, 'REGULAR'),
  (64, 3, 'A', 4, 'REGULAR'),
  (65, 3, 'A', 5, 'REGULAR'),
  (66, 3, 'A', 6, 'REGULAR'),
  (67, 3, 'B', 1, 'REGULAR'),
  (68, 3, 'B', 2, 'REGULAR'),
  (69, 3, 'B', 3, 'REGULAR'),
  (70, 3, 'B', 4, 'REGULAR'),
  (71, 3, 'B', 5, 'REGULAR'),
  (72, 3, 'B', 6, 'REGULAR'),
  (73, 3, 'C', 1, 'PREMIUM'),
  (74, 3, 'C', 2, 'PREMIUM'),
  (75, 3, 'C', 3, 'PREMIUM'),
  (76, 3, 'C', 4, 'PREMIUM'),
  (77, 3, 'C', 5, 'PREMIUM'),
  (78, 3, 'C', 6, 'PREMIUM'),
  (79, 3, 'D', 1, 'PREMIUM'),
  (80, 3, 'D', 2, 'PREMIUM'),
  (81, 3, 'D', 3, 'PREMIUM'),
  (82, 3, 'D', 4, 'PREMIUM'),
  (83, 3, 'D', 5, 'PREMIUM'),
  (84, 3, 'D', 6, 'PREMIUM'),
  (85, 3, 'E', 1, 'RECLINER'),
  (86, 3, 'E', 2, 'RECLINER'),
  (87, 3, 'E', 3, 'RECLINER'),
  (88, 3, 'E', 4, 'RECLINER'),
  (89, 3, 'E', 5, 'RECLINER'),
  (90, 3, 'E', 6, 'RECLINER'),
  (91, 4, 'A', 1, 'REGULAR'),
  (92, 4, 'A', 2, 'REGULAR'),
  (93, 4, 'A', 3, 'REGULAR'),
  (94, 4, 'A', 4, 'REGULAR'),
  (95, 4, 'A', 5, 'REGULAR'),
  (96, 4, 'A', 6, 'REGULAR'),
  (97, 4, 'B', 1, 'REGULAR'),
  (98, 4, 'B', 2, 'REGULAR'),
  (99, 4, 'B', 3, 'REGULAR'),
  (100, 4, 'B', 4, 'REGULAR'),
  (101, 4, 'B', 5, 'REGULAR'),
  (102, 4, 'B', 6, 'REGULAR'),
  (103, 4, 'C', 1, 'PREMIUM'),
  (104, 4, 'C', 2, 'PREMIUM'),
  (105, 4, 'C', 3, 'PREMIUM'),
  (106, 4, 'C', 4, 'PREMIUM'),
  (107, 4, 'C', 5, 'PREMIUM'),
  (108, 4, 'C', 6, 'PREMIUM'),
  (109, 4, 'D', 1, 'PREMIUM'),
  (110, 4, 'D', 2, 'PREMIUM'),
  (111, 4, 'D', 3, 'PREMIUM'),
  (112, 4, 'D', 4, 'PREMIUM'),
  (113, 4, 'D', 5, 'PREMIUM'),
  (114, 4, 'D', 6, 'PREMIUM'),
  (115, 4, 'E', 1, 'RECLINER'),
  (116, 4, 'E', 2, 'RECLINER'),
  (117, 4, 'E', 3, 'RECLINER'),
  (118, 4, 'E', 4, 'RECLINER'),
  (119, 4, 'E', 5, 'RECLINER'),
  (120, 4, 'E', 6, 'RECLINER'),
  (121, 5, 'A', 1, 'REGULAR'),
  (122, 5, 'A', 2, 'REGULAR'),
  (123, 5, 'A', 3, 'REGULAR'),
  (124, 5, 'A', 4, 'REGULAR'),
  (125, 5, 'A', 5, 'REGULAR'),
  (126, 5, 'A', 6, 'REGULAR'),
  (127, 5, 'B', 1, 'REGULAR'),
  (128, 5, 'B', 2, 'REGULAR'),
  (129, 5, 'B', 3, 'REGULAR'),
  (130, 5, 'B', 4, 'REGULAR'),
  (131, 5, 'B', 5, 'REGULAR'),
  (132, 5, 'B', 6, 'REGULAR'),
  (133, 5, 'C', 1, 'PREMIUM'),
  (134, 5, 'C', 2, 'PREMIUM'),
  (135, 5, 'C', 3, 'PREMIUM'),
  (136, 5, 'C', 4, 'PREMIUM'),
  (137, 5, 'C', 5, 'PREMIUM'),
  (138, 5, 'C', 6, 'PREMIUM'),
  (139, 5, 'D', 1, 'PREMIUM'),
  (140, 5, 'D', 2, 'PREMIUM'),
  (141, 5, 'D', 3, 'PREMIUM'),
  (142, 5, 'D', 4, 'PREMIUM'),
  (143, 5, 'D', 5, 'PREMIUM'),
  (144, 5, 'D', 6, 'PREMIUM'),
  (145, 5, 'E', 1, 'RECLINER'),
  (146, 5, 'E', 2, 'RECLINER'),
  (147, 5, 'E', 3, 'RECLINER'),
  (148, 5, 'E', 4, 'RECLINER'),
  (149, 5, 'E', 5, 'RECLINER'),
  (150, 5, 'E', 6, 'RECLINER'),
  (151, 6, 'A', 1, 'REGULAR'),
  (152, 6, 'A', 2, 'REGULAR'),
  (153, 6, 'A', 3, 'REGULAR'),
  (154, 6, 'A', 4, 'REGULAR'),
  (155, 6, 'A', 5, 'REGULAR'),
  (156, 6, 'A', 6, 'REGULAR'),
  (157, 6, 'B', 1, 'REGULAR'),
  (158, 6, 'B', 2, 'REGULAR'),
  (159, 6, 'B', 3, 'REGULAR'),
  (160, 6, 'B', 4, 'REGULAR'),
  (161, 6, 'B', 5, 'REGULAR'),
  (162, 6, 'B', 6, 'REGULAR'),
  (163, 6, 'C', 1, 'PREMIUM'),
  (164, 6, 'C', 2, 'PREMIUM'),
  (165, 6, 'C', 3, 'PREMIUM'),
  (166, 6, 'C', 4, 'PREMIUM'),
  (167, 6, 'C', 5, 'PREMIUM'),
  (168, 6, 'C', 6, 'PREMIUM'),
  (169, 6, 'D', 1, 'PREMIUM'),
  (170, 6, 'D', 2, 'PREMIUM'),
  (171, 6, 'D', 3, 'PREMIUM'),
  (172, 6, 'D', 4, 'PREMIUM'),
  (173, 6, 'D', 5, 'PREMIUM'),
  (174, 6, 'D', 6, 'PREMIUM'),
  (175, 6, 'E', 1, 'RECLINER'),
  (176, 6, 'E', 2, 'RECLINER'),
  (177, 6, 'E', 3, 'RECLINER'),
  (178, 6, 'E', 4, 'RECLINER'),
  (179, 6, 'E', 5, 'RECLINER'),
  (180, 6, 'E', 6, 'RECLINER');

INSERT INTO customers (customer_id, full_name, email, phone, city, joined_on) VALUES
  (1, 'Aarav Sen', 'aarav.sen1@example.com', '9000000001', 'Kolkata', '2026-01-01'),
  (2, 'Diya Bose', 'diya.bose2@example.com', '9000000002', 'Kolkata', '2026-01-06'),
  (3, 'Rohan Chatterjee', 'rohan.chatterjee3@example.com', '9000000003', 'Kolkata', '2026-01-11'),
  (4, 'Ishita Mukherjee', 'ishita.mukherjee4@example.com', '9000000004', 'Howrah', '2026-01-16'),
  (5, 'Kabir Singh', 'kabir.singh5@example.com', '9000000005', 'Salt Lake', '2026-02-21'),
  (6, 'Meera Banerjee', 'meera.banerjee6@example.com', '9000000006', 'Barrackpore', '2026-02-26'),
  (7, 'Sahil Das', 'sahil.das7@example.com', '9000000007', 'Dum Dum', '2026-02-03'),
  (8, 'Tanvi Dutta', 'tanvi.dutta8@example.com', '9000000008', 'New Town', '2026-02-08'),
  (9, 'Vikram Gupta', 'vikram.gupta9@example.com', '9000000009', 'Kolkata', '2026-03-13'),
  (10, 'Anaya Roy', 'anaya.roy10@example.com', '9000000010', 'Kolkata', '2026-03-18'),
  (11, 'Arjun Paul', 'arjun.paul11@example.com', '9000000011', 'Kolkata', '2026-03-23'),
  (12, 'Nisha Mehta', 'nisha.mehta12@example.com', '9000000012', 'Howrah', '2026-03-28'),
  (13, 'Dev Ghosh', 'dev.ghosh13@example.com', '9000000013', 'Salt Lake', '2026-04-05'),
  (14, 'Pooja Basu', 'pooja.basu14@example.com', '9000000014', 'Barrackpore', '2026-04-10'),
  (15, 'Imran Saha', 'imran.saha15@example.com', '9000000015', 'Dum Dum', '2026-04-15'),
  (16, 'Sneha Nair', 'sneha.nair16@example.com', '9000000016', 'New Town', '2026-04-20'),
  (17, 'Rahul Sharma', 'rahul.sharma17@example.com', '9000000017', 'Kolkata', '2026-05-25'),
  (18, 'Kavya Ali', 'kavya.ali18@example.com', '9000000018', 'Kolkata', '2026-05-02'),
  (19, 'Yash Khan', 'yash.khan19@example.com', '9000000019', 'Kolkata', '2026-05-07'),
  (20, 'Riya Iyer', 'riya.iyer20@example.com', '9000000020', 'Howrah', '2026-05-12'),
  (21, 'Neil Sen', 'neil.sen21@example.com', '9000000021', 'Salt Lake', '2026-06-17'),
  (22, 'Sara Bose', 'sara.bose22@example.com', '9000000022', 'Barrackpore', '2026-06-22'),
  (23, 'Aditya Chatterjee', 'aditya.chatterjee23@example.com', '9000000023', 'Dum Dum', '2026-06-27'),
  (24, 'Mitali Mukherjee', 'mitali.mukherjee24@example.com', '9000000024', 'New Town', '2026-06-04'),
  (25, 'Farhan Singh', 'farhan.singh25@example.com', '9000000025', 'Kolkata', '2026-07-09'),
  (26, 'Priya Banerjee', 'priya.banerjee26@example.com', '9000000026', 'Kolkata', '2026-07-14'),
  (27, 'Karan Das', 'karan.das27@example.com', '9000000027', 'Kolkata', '2026-07-19'),
  (28, 'Lipika Dutta', 'lipika.dutta28@example.com', '9000000028', 'Howrah', '2026-07-24'),
  (29, 'Omar Gupta', 'omar.gupta29@example.com', '9000000029', 'Salt Lake', '2026-08-01'),
  (30, 'Zoya Roy', 'zoya.roy30@example.com', '9000000030', 'Barrackpore', '2026-08-06');

INSERT INTO shows (show_id, movie_id, theatre_id, show_date, show_time, base_price) VALUES
  (1, 2, 1, '2026-12-05', '14:00:00', 270),
  (2, 6, 1, '2026-12-05', '18:30:00', 350),
  (3, 9, 1, '2026-12-05', '21:30:00', 310),
  (4, 9, 2, '2026-12-05', '18:30:00', 300),
  (5, 11, 2, '2026-12-05', '21:30:00', 260),
  (6, 2, 2, '2026-12-05', '10:30:00', 180),
  (7, 4, 3, '2026-12-05', '21:30:00', 360),
  (8, 10, 3, '2026-12-05', '10:30:00', 280),
  (9, 10, 3, '2026-12-05', '14:00:00', 320),
  (10, 9, 4, '2026-12-05', '10:30:00', 250),
  (11, 7, 4, '2026-12-05', '14:00:00', 290),
  (12, 10, 4, '2026-12-05', '18:30:00', 370),
  (13, 9, 5, '2026-12-05', '14:00:00', 220),
  (14, 8, 5, '2026-12-05', '18:30:00', 300),
  (15, 10, 5, '2026-12-05', '21:30:00', 260),
  (16, 8, 6, '2026-12-05', '18:30:00', 400),
  (17, 4, 6, '2026-12-05', '21:30:00', 360),
  (18, 1, 6, '2026-12-05', '10:30:00', 280),
  (19, 10, 1, '2026-12-06', '18:30:00', 350),
  (20, 2, 1, '2026-12-06', '21:30:00', 310),
  (21, 2, 1, '2026-12-06', '10:30:00', 230),
  (22, 5, 2, '2026-12-06', '21:30:00', 260),
  (23, 2, 2, '2026-12-06', '10:30:00', 180),
  (24, 8, 2, '2026-12-06', '14:00:00', 220),
  (25, 1, 3, '2026-12-06', '10:30:00', 280),
  (26, 11, 3, '2026-12-06', '14:00:00', 320),
  (27, 8, 3, '2026-12-06', '18:30:00', 400),
  (28, 11, 4, '2026-12-06', '14:00:00', 290),
  (29, 6, 4, '2026-12-06', '18:30:00', 370),
  (30, 4, 4, '2026-12-06', '21:30:00', 330),
  (31, 7, 5, '2026-12-06', '18:30:00', 300),
  (32, 5, 5, '2026-12-06', '21:30:00', 260),
  (33, 6, 5, '2026-12-06', '10:30:00', 180),
  (34, 6, 6, '2026-12-06', '21:30:00', 360),
  (35, 7, 6, '2026-12-06', '10:30:00', 280),
  (36, 9, 6, '2026-12-06', '14:00:00', 320);

-- ---------------------------------------------------------------------
-- PHASE 6: VIEWS
-- ---------------------------------------------------------------------

-- View 1: seats left per show (joins 3 tables, uses GROUP BY)
CREATE VIEW v_seats_left AS
SELECT s.show_id,
       m.title,
       t.name AS screen,
       s.show_date,
       s.show_time,
       t.total_seats,
       COUNT(b.booking_id)                     AS seats_booked,
       t.total_seats - COUNT(b.booking_id)     AS seats_left
FROM shows s
JOIN movies   m ON m.movie_id   = s.movie_id
JOIN theatres t ON t.theatre_id = s.theatre_id
LEFT JOIN bookings b ON b.show_id = s.show_id AND b.status = 'CONFIRMED'
GROUP BY s.show_id, m.title, t.name, s.show_date, s.show_time, t.total_seats;

-- View 2: ticket collection per movie (movies with no sales still appear with 0)
CREATE VIEW v_movie_collection AS
SELECT m.movie_id,
       m.title,
       COUNT(b.booking_id)                AS tickets_sold,
       COALESCE(SUM(b.price_paid), 0.00)  AS collection
FROM movies m
LEFT JOIN shows s    ON s.movie_id = m.movie_id
LEFT JOIN bookings b ON b.show_id  = s.show_id AND b.status = 'CONFIRMED'
GROUP BY m.movie_id, m.title;

-- View 3: daily sales (used for the CSV export)
CREATE VIEW v_daily_sales AS
SELECT s.show_date,
       COUNT(b.booking_id)                AS tickets_sold,
       COALESCE(SUM(b.price_paid), 0.00)  AS sales_amount
FROM shows s
JOIN bookings b ON b.show_id = s.show_id AND b.status = 'CONFIRMED'
GROUP BY s.show_date;

-- ---------------------------------------------------------------------
-- PHASE 6: TRIGGERS
-- ---------------------------------------------------------------------
DELIMITER $$

-- Rule 1 (BEFORE INSERT): block double-booking; check show and seat; fix the price.
CREATE TRIGGER trg_bookings_before_insert
BEFORE INSERT ON bookings
FOR EACH ROW
BEGIN
    DECLARE v_show_status VARCHAR(20);
    DECLARE v_show_theatre INT;
    DECLARE v_seat_theatre INT;
    DECLARE v_base DECIMAL(8,2);
    DECLARE v_class VARCHAR(20);
    DECLARE v_taken INT;

    SELECT status, theatre_id, base_price
      INTO v_show_status, v_show_theatre, v_base
      FROM shows WHERE show_id = NEW.show_id;

    SELECT theatre_id, seat_class
      INTO v_seat_theatre, v_class
      FROM seats WHERE seat_id = NEW.seat_id;

    IF v_show_status <> 'SCHEDULED' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Show is not open for booking';
    END IF;

    IF v_seat_theatre <> v_show_theatre THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This seat does not belong to the screen of the show';
    END IF;

    SELECT COUNT(*) INTO v_taken
      FROM bookings
     WHERE show_id = NEW.show_id AND seat_id = NEW.seat_id AND status = 'CONFIRMED';

    IF v_taken > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Seat already booked for this show';
    END IF;

    -- price = show base price + seat-class surcharge
    SET NEW.price_paid = v_base + CASE v_class
                                     WHEN 'PREMIUM'  THEN 100
                                     WHEN 'RECLINER' THEN 250
                                     ELSE 0 END;
END$$

-- Rule 2 (AFTER INSERT): write a BOOKED row in the log.
CREATE TRIGGER trg_bookings_after_insert
AFTER INSERT ON bookings
FOR EACH ROW
BEGIN
    INSERT INTO booking_log (booking_id, action) VALUES (NEW.booking_id, 'BOOKED');
END$$

-- Rule 3 (BEFORE UPDATE): a cancelled ticket cannot be switched back to CONFIRMED
-- (the seat may have been sold again). Make a new booking instead.
CREATE TRIGGER trg_bookings_before_update
BEFORE UPDATE ON bookings
FOR EACH ROW
BEGIN
    IF OLD.status = 'CANCELLED' AND NEW.status = 'CONFIRMED' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Cancelled booking cannot be re-confirmed; create a new booking';
    END IF;
END$$

-- Rule 4 (AFTER UPDATE): write a CANCELLED row in the log when a ticket is cancelled.
CREATE TRIGGER trg_bookings_after_update
AFTER UPDATE ON bookings
FOR EACH ROW
BEGIN
    IF OLD.status = 'CONFIRMED' AND NEW.status = 'CANCELLED' THEN
        INSERT INTO booking_log (booking_id, action) VALUES (NEW.booking_id, 'CANCELLED');
    END IF;
END$$

DELIMITER ;

-- ---------------------------------------------------------------------
-- PHASE 4b: TRANSACTION DATA (children). The trigger sets price_paid and writes the log.
-- ---------------------------------------------------------------------
INSERT INTO payments (payment_id, customer_id, amount, method, status, paid_at) VALUES
  (1, 3, 910, 'UPI', 'PAID', '2026-11-20 09:00:00'),
  (2, 15, 890, 'CASH', 'PAID', '2026-11-21 10:07:00'),
  (3, 19, 1160, 'UPI', 'PAID', '2026-11-22 11:14:00'),
  (4, 15, 1530, 'CARD', 'PAID', '2026-11-23 12:21:00'),
  (5, 14, 1850, 'NETBANKING', 'PAID', '2026-11-24 13:28:00'),
  (6, 14, 1850, 'UPI', 'PAID', '2026-11-20 14:35:00'),
  (7, 25, 800, 'CASH', 'PAID', '2026-11-21 15:42:00'),
  (8, 4, 1750, 'NETBANKING', 'PAID', '2026-11-22 16:49:00'),
  (9, 21, 1790, 'CARD', 'PAID', '2026-11-23 17:56:00'),
  (10, 9, 1840, 'CASH', 'PAID', '2026-11-24 18:03:00'),
  (11, 17, 1440, 'NETBANKING', 'PAID', '2026-11-20 19:10:00'),
  (12, 1, 300, 'CASH', 'PAID', '2026-11-21 20:17:00'),
  (13, 29, 1750, 'UPI', 'PAID', '2026-11-22 09:24:00'),
  (14, 9, 1750, 'NETBANKING', 'PAID', '2026-11-23 10:31:00'),
  (15, 14, 300, 'UPI', 'PAID', '2026-11-24 11:38:00'),
  (16, 15, 400, 'CASH', 'PAID', '2026-11-20 12:45:00'),
  (17, 26, 1130, 'CARD', 'PAID', '2026-11-21 13:52:00'),
  (18, 27, 1240, 'UPI', 'PAID', '2026-11-22 14:59:00'),
  (19, 4, 620, 'CARD', 'PAID', '2026-11-23 15:06:00'),
  (20, 1, 260, 'CARD', 'PAID', '2026-11-24 16:13:00'),
  (21, 19, 510, 'NETBANKING', 'PAID', '2026-11-20 17:20:00'),
  (22, 8, 280, 'UPI', 'PAID', '2026-11-21 18:27:00'),
  (23, 9, 1080, 'CASH', 'PAID', '2026-11-22 19:34:00'),
  (24, 19, 2040, 'UPI', 'PAID', '2026-11-23 20:41:00'),
  (25, 16, 1220, 'CARD', 'PAID', '2026-11-24 09:48:00'),
  (26, 10, 460, 'CASH', 'PAID', '2026-11-20 10:55:00'),
  (27, 6, 1070, 'CARD', 'PAID', '2026-11-21 11:02:00'),
  (28, 13, 910, 'UPI', 'PAID', '2026-11-22 12:09:00'),
  (29, 13, 280, 'CARD', 'PAID', '2026-11-23 13:16:00'),
  (30, 2, 1310, 'NETBANKING', 'PAID', '2026-11-24 14:23:00'),
  (31, 1, 420, 'CARD', 'PAID', '2026-11-20 15:30:00'),
  (32, 22, 1100, 'UPI', 'PAID', '2026-11-21 16:37:00'),
  (33, 16, 1450, 'UPI', 'PAID', '2026-11-22 17:44:00'),
  (34, 17, 780, 'UPI', 'PAID', '2026-11-23 18:51:00'),
  (35, 15, 930, 'UPI', 'PAID', '2026-11-24 19:58:00'),
  (36, 18, 1260, 'UPI', 'PAID', '2026-11-20 20:05:00'),
  (37, 21, 390, 'NETBANKING', 'PAID', '2026-11-21 09:12:00'),
  (38, 7, 1930, 'UPI', 'PAID', '2026-11-22 10:19:00'),
  (39, 21, 1090, 'UPI', 'PAID', '2026-11-23 11:26:00'),
  (40, 6, 840, 'CARD', 'PAID', '2026-11-24 12:33:00'),
  (41, 18, 1580, 'UPI', 'PAID', '2026-11-20 13:40:00'),
  (42, 6, 1710, 'UPI', 'PAID', '2026-11-21 14:47:00'),
  (43, 15, 840, 'CARD', 'PAID', '2026-11-22 15:54:00'),
  (44, 4, 1160, 'UPI', 'PAID', '2026-11-23 16:01:00'),
  (45, 8, 220, 'CARD', 'PAID', '2026-11-24 17:08:00'),
  (46, 21, 1110, 'NETBANKING', 'PAID', '2026-11-20 18:15:00'),
  (47, 6, 300, 'NETBANKING', 'PAID', '2026-11-21 19:22:00'),
  (48, 6, 1200, 'NETBANKING', 'PAID', '2026-11-22 20:29:00'),
  (49, 18, 700, 'CASH', 'PAID', '2026-11-23 09:36:00'),
  (50, 9, 850, 'CARD', 'PAID', '2026-11-24 10:43:00'),
  (51, 9, 600, 'UPI', 'PAID', '2026-11-20 11:50:00'),
  (52, 14, 600, 'NETBANKING', 'PAID', '2026-11-21 12:57:00'),
  (53, 24, 620, 'CARD', 'PAID', '2026-11-22 13:04:00'),
  (54, 11, 1130, 'UPI', 'PAID', '2026-11-23 14:11:00'),
  (55, 11, 520, 'UPI', 'PAID', '2026-11-24 15:18:00'),
  (56, 14, 880, 'UPI', 'PAID', '2026-11-20 16:25:00'),
  (57, 1, 1400, 'CARD', 'PAID', '2026-11-21 17:32:00'),
  (58, 28, 1550, 'CARD', 'PAID', '2026-11-22 18:39:00'),
  (59, 21, 500, 'UPI', 'PAID', '2026-11-23 19:46:00'),
  (60, 20, 1150, 'CARD', 'PAID', '2026-11-24 20:53:00'),
  (61, 29, 460, 'UPI', 'PAID', '2026-11-20 09:00:00'),
  (62, 28, 1430, 'UPI', 'PAID', '2026-11-21 10:07:00'),
  (63, 2, 1690, 'UPI', 'PAID', '2026-11-22 11:14:00'),
  (64, 24, 460, 'NETBANKING', 'PAID', '2026-11-23 12:21:00'),
  (65, 14, 1580, 'UPI', 'PAID', '2026-11-24 13:28:00'),
  (66, 18, 380, 'UPI', 'PAID', '2026-11-20 14:35:00'),
  (67, 20, 350, 'UPI', 'PAID', '2026-11-21 15:42:00'),
  (68, 5, 1250, 'UPI', 'PAID', '2026-11-22 16:49:00'),
  (69, 14, 900, 'CARD', 'PAID', '2026-11-23 17:56:00'),
  (70, 13, 1050, 'UPI', 'PAID', '2026-11-24 18:03:00'),
  (71, 6, 410, 'CASH', 'PAID', '2026-11-20 19:10:00'),
  (72, 18, 1740, 'UPI', 'PAID', '2026-11-21 20:17:00'),
  (73, 1, 310, 'CARD', 'PAID', '2026-11-22 09:24:00'),
  (74, 14, 790, 'CARD', 'PAID', '2026-11-23 10:31:00'),
  (75, 3, 560, 'CASH', 'PAID', '2026-11-24 11:38:00'),
  (76, 27, 980, 'NETBANKING', 'PAID', '2026-11-20 12:45:00'),
  (77, 24, 1280, 'UPI', 'PAID', '2026-11-21 13:52:00'),
  (78, 21, 620, 'UPI', 'PAID', '2026-11-22 14:59:00'),
  (79, 22, 720, 'NETBANKING', 'PAID', '2026-11-23 15:06:00'),
  (80, 8, 980, 'UPI', 'PAID', '2026-11-24 16:13:00'),
  (81, 21, 1420, 'NETBANKING', 'PAID', '2026-11-20 17:20:00'),
  (82, 22, 640, 'CARD', 'PAID', '2026-11-21 18:27:00'),
  (83, 16, 220, 'NETBANKING', 'PAID', '2026-11-22 19:34:00'),
  (84, 27, 1230, 'UPI', 'PAID', '2026-11-23 20:41:00'),
  (85, 12, 1040, 'UPI', 'PAID', '2026-11-24 09:48:00'),
  (86, 29, 380, 'UPI', 'PAID', '2026-11-20 10:55:00'),
  (87, 19, 1160, 'CARD', 'PAID', '2026-11-21 11:02:00'),
  (88, 18, 740, 'UPI', 'PAID', '2026-11-22 12:09:00'),
  (89, 5, 1480, 'UPI', 'PAID', '2026-11-23 13:16:00'),
  (90, 24, 740, 'UPI', 'PAID', '2026-11-24 14:23:00'),
  (91, 10, 1300, 'CASH', 'PAID', '2026-11-20 15:30:00'),
  (92, 21, 500, 'CASH', 'PAID', '2026-11-21 16:37:00'),
  (93, 16, 2300, 'UPI', 'PAID', '2026-11-22 17:44:00'),
  (94, 24, 400, 'UPI', 'PAID', '2026-11-23 18:51:00'),
  (95, 18, 800, 'UPI', 'PAID', '2026-11-24 19:58:00'),
  (96, 17, 500, 'UPI', 'PAID', '2026-11-20 20:05:00'),
  (97, 10, 680, 'CARD', 'PAID', '2026-11-21 09:12:00'),
  (98, 20, 580, 'UPI', 'PAID', '2026-11-22 10:19:00'),
  (99, 16, 540, 'UPI', 'PAID', '2026-11-23 11:26:00'),
  (100, 9, 1210, 'CARD', 'PAID', '2026-11-24 12:33:00'),
  (101, 16, 470, 'CARD', 'PAID', '2026-11-20 13:40:00'),
  (102, 8, 1560, 'UPI', 'PAID', '2026-11-21 14:47:00'),
  (103, 3, 370, 'NETBANKING', 'PAID', '2026-11-22 15:54:00'),
  (104, 16, 1360, 'UPI', 'PAID', '2026-11-23 16:01:00'),
  (105, 14, 1490, 'CASH', 'PAID', '2026-11-24 17:08:00'),
  (106, 22, 1420, 'NETBANKING', 'PAID', '2026-11-20 18:15:00'),
  (107, 15, 1010, 'NETBANKING', 'PAID', '2026-11-21 19:22:00'),
  (108, 26, 1440, 'UPI', 'PAID', '2026-11-22 20:29:00'),
  (109, 15, 700, 'UPI', 'PAID', '2026-11-23 09:36:00'),
  (110, 27, 300, 'UPI', 'PAID', '2026-11-24 10:43:00'),
  (111, 27, 1400, 'UPI', 'PAID', '2026-11-20 11:50:00'),
  (112, 8, 1150, 'UPI', 'PAID', '2026-11-21 12:57:00'),
  (113, 19, 1340, 'CASH', 'PAID', '2026-11-22 13:04:00'),
  (114, 11, 1540, 'CARD', 'PAID', '2026-11-23 14:11:00'),
  (115, 22, 720, 'CASH', 'PAID', '2026-11-24 15:18:00'),
  (116, 11, 360, 'CASH', 'PAID', '2026-11-20 16:25:00'),
  (117, 1, 740, 'UPI', 'PAID', '2026-11-21 17:32:00'),
  (118, 19, 2290, 'NETBANKING', 'PAID', '2026-11-22 18:39:00'),
  (119, 29, 1690, 'UPI', 'PAID', '2026-11-23 19:46:00'),
  (120, 21, 610, 'NETBANKING', 'PAID', '2026-11-24 20:53:00'),
  (121, 9, 1180, 'CARD', 'PAID', '2026-11-20 09:00:00'),
  (122, 20, 1040, 'UPI', 'PAID', '2026-11-21 10:07:00'),
  (123, 18, 280, 'UPI', 'PAID', '2026-11-22 11:14:00');

INSERT INTO bookings (booking_id, show_id, seat_id, customer_id, payment_id, booked_at) VALUES
  (1, 1, 3, 3, 1, '2026-11-20 09:00:00'),
  (2, 1, 10, 3, 1, '2026-11-20 09:00:00'),
  (3, 1, 18, 3, 1, '2026-11-20 09:00:00'),
  (4, 1, 24, 15, 2, '2026-11-21 10:07:00'),
  (5, 1, 26, 15, 2, '2026-11-21 10:07:00'),
  (6, 1, 1, 19, 3, '2026-11-22 11:14:00'),
  (7, 1, 14, 19, 3, '2026-11-22 11:14:00'),
  (8, 1, 28, 19, 3, '2026-11-22 11:14:00'),
  (9, 1, 5, 15, 4, '2026-11-23 12:21:00'),
  (10, 1, 17, 15, 4, '2026-11-23 12:21:00'),
  (11, 1, 23, 15, 4, '2026-11-23 12:21:00'),
  (12, 1, 25, 15, 4, '2026-11-23 12:21:00'),
  (13, 2, 9, 14, 5, '2026-11-24 13:28:00'),
  (14, 2, 13, 14, 5, '2026-11-24 13:28:00'),
  (15, 2, 17, 14, 5, '2026-11-24 13:28:00'),
  (16, 2, 30, 14, 5, '2026-11-24 13:28:00'),
  (17, 2, 1, 14, 6, '2026-11-20 14:35:00'),
  (18, 2, 20, 14, 6, '2026-11-20 14:35:00'),
  (19, 2, 22, 14, 6, '2026-11-20 14:35:00'),
  (20, 2, 29, 14, 6, '2026-11-20 14:35:00'),
  (21, 2, 3, 25, 7, '2026-11-21 15:42:00'),
  (22, 2, 23, 25, 7, '2026-11-21 15:42:00'),
  (23, 2, 7, 4, 8, '2026-11-22 16:49:00'),
  (24, 2, 11, 4, 8, '2026-11-22 16:49:00'),
  (25, 2, 24, 4, 8, '2026-11-22 16:49:00'),
  (26, 2, 28, 4, 8, '2026-11-22 16:49:00'),
  (27, 3, 16, 21, 9, '2026-11-23 17:56:00'),
  (28, 3, 22, 21, 9, '2026-11-23 17:56:00'),
  (29, 3, 23, 21, 9, '2026-11-23 17:56:00'),
  (30, 3, 30, 21, 9, '2026-11-23 17:56:00'),
  (31, 3, 10, 9, 10, '2026-11-24 18:03:00'),
  (32, 3, 19, 9, 10, '2026-11-24 18:03:00'),
  (33, 3, 25, 9, 10, '2026-11-24 18:03:00'),
  (34, 3, 29, 9, 10, '2026-11-24 18:03:00'),
  (35, 3, 7, 17, 11, '2026-11-20 19:10:00'),
  (36, 3, 11, 17, 11, '2026-11-20 19:10:00'),
  (37, 3, 14, 17, 11, '2026-11-20 19:10:00'),
  (38, 3, 15, 17, 11, '2026-11-20 19:10:00'),
  (39, 4, 35, 1, 12, '2026-11-21 20:17:00'),
  (40, 4, 43, 29, 13, '2026-11-22 09:24:00'),
  (41, 4, 47, 29, 13, '2026-11-22 09:24:00'),
  (42, 4, 48, 29, 13, '2026-11-22 09:24:00'),
  (43, 4, 57, 29, 13, '2026-11-22 09:24:00'),
  (44, 4, 49, 9, 14, '2026-11-23 10:31:00'),
  (45, 4, 50, 9, 14, '2026-11-23 10:31:00'),
  (46, 4, 51, 9, 14, '2026-11-23 10:31:00'),
  (47, 4, 60, 9, 14, '2026-11-23 10:31:00'),
  (48, 4, 41, 14, 15, '2026-11-24 11:38:00'),
  (49, 4, 53, 15, 16, '2026-11-20 12:45:00'),
  (50, 5, 36, 26, 17, '2026-11-21 13:52:00'),
  (51, 5, 45, 26, 17, '2026-11-21 13:52:00'),
  (52, 5, 60, 26, 17, '2026-11-21 13:52:00'),
  (53, 5, 33, 27, 18, '2026-11-22 14:59:00'),
  (54, 5, 40, 27, 18, '2026-11-22 14:59:00'),
  (55, 5, 48, 27, 18, '2026-11-22 14:59:00'),
  (56, 5, 53, 27, 18, '2026-11-22 14:59:00'),
  (57, 5, 37, 4, 19, '2026-11-23 15:06:00'),
  (58, 5, 49, 4, 19, '2026-11-23 15:06:00'),
  (59, 5, 31, 1, 20, '2026-11-24 16:13:00'),
  (60, 5, 59, 19, 21, '2026-11-20 17:20:00'),
  (61, 6, 50, 8, 22, '2026-11-21 18:27:00'),
  (62, 7, 61, 9, 23, '2026-11-22 19:34:00'),
  (63, 7, 65, 9, 23, '2026-11-22 19:34:00'),
  (64, 7, 71, 9, 23, '2026-11-22 19:34:00'),
  (65, 7, 67, 19, 24, '2026-11-23 20:41:00'),
  (66, 7, 81, 19, 24, '2026-11-23 20:41:00'),
  (67, 7, 86, 19, 24, '2026-11-23 20:41:00'),
  (68, 7, 87, 19, 24, '2026-11-23 20:41:00'),
  (69, 7, 85, 16, 25, '2026-11-24 09:48:00'),
  (70, 7, 90, 16, 25, '2026-11-24 09:48:00'),
  (71, 7, 78, 10, 26, '2026-11-20 10:55:00'),
  (72, 7, 74, 6, 27, '2026-11-21 11:02:00'),
  (73, 7, 88, 6, 27, '2026-11-21 11:02:00'),
  (74, 8, 77, 13, 28, '2026-11-22 12:09:00'),
  (75, 8, 86, 13, 28, '2026-11-22 12:09:00'),
  (76, 8, 64, 13, 29, '2026-11-23 13:16:00'),
  (77, 9, 72, 2, 30, '2026-11-24 14:23:00'),
  (78, 9, 81, 2, 30, '2026-11-24 14:23:00'),
  (79, 9, 90, 2, 30, '2026-11-24 14:23:00'),
  (80, 9, 78, 1, 31, '2026-11-20 15:30:00'),
  (81, 10, 101, 22, 32, '2026-11-21 16:37:00'),
  (82, 10, 105, 22, 32, '2026-11-21 16:37:00'),
  (83, 10, 120, 22, 32, '2026-11-21 16:37:00'),
  (84, 10, 96, 16, 33, '2026-11-22 17:44:00'),
  (85, 10, 111, 16, 33, '2026-11-22 17:44:00'),
  (86, 10, 112, 16, 33, '2026-11-22 17:44:00'),
  (87, 10, 118, 16, 33, '2026-11-22 17:44:00'),
  (88, 11, 104, 17, 34, '2026-11-23 18:51:00'),
  (89, 11, 110, 17, 34, '2026-11-23 18:51:00'),
  (90, 11, 114, 15, 35, '2026-11-24 19:58:00'),
  (91, 11, 115, 15, 35, '2026-11-24 19:58:00'),
  (92, 11, 92, 18, 36, '2026-11-20 20:05:00'),
  (93, 11, 96, 18, 36, '2026-11-20 20:05:00'),
  (94, 11, 97, 18, 36, '2026-11-20 20:05:00'),
  (95, 11, 113, 18, 36, '2026-11-20 20:05:00'),
  (96, 11, 109, 21, 37, '2026-11-21 09:12:00'),
  (97, 12, 91, 7, 38, '2026-11-22 10:19:00'),
  (98, 12, 112, 7, 38, '2026-11-22 10:19:00'),
  (99, 12, 113, 7, 38, '2026-11-22 10:19:00'),
  (100, 12, 119, 7, 38, '2026-11-22 10:19:00'),
  (101, 12, 108, 21, 39, '2026-11-23 11:26:00'),
  (102, 12, 120, 21, 39, '2026-11-23 11:26:00'),
  (103, 12, 100, 6, 40, '2026-11-24 12:33:00'),
  (104, 12, 104, 6, 40, '2026-11-24 12:33:00'),
  (105, 12, 94, 18, 41, '2026-11-20 13:40:00'),
  (106, 12, 97, 18, 41, '2026-11-20 13:40:00'),
  (107, 12, 102, 18, 41, '2026-11-20 13:40:00'),
  (108, 12, 106, 18, 41, '2026-11-20 13:40:00'),
  (109, 12, 114, 6, 42, '2026-11-21 14:47:00'),
  (110, 12, 115, 6, 42, '2026-11-21 14:47:00'),
  (111, 12, 116, 6, 42, '2026-11-21 14:47:00'),
  (112, 12, 99, 15, 43, '2026-11-22 15:54:00'),
  (113, 12, 105, 15, 43, '2026-11-22 15:54:00'),
  (114, 13, 124, 4, 44, '2026-11-23 16:01:00'),
  (115, 13, 147, 4, 44, '2026-11-23 16:01:00'),
  (116, 13, 148, 4, 44, '2026-11-23 16:01:00'),
  (117, 13, 123, 8, 45, '2026-11-24 17:08:00'),
  (118, 13, 136, 21, 46, '2026-11-20 18:15:00'),
  (119, 13, 140, 21, 46, '2026-11-20 18:15:00'),
  (120, 13, 150, 21, 46, '2026-11-20 18:15:00'),
  (121, 14, 132, 6, 47, '2026-11-21 19:22:00'),
  (122, 14, 139, 6, 48, '2026-11-22 20:29:00'),
  (123, 14, 140, 6, 48, '2026-11-22 20:29:00'),
  (124, 14, 143, 6, 48, '2026-11-22 20:29:00'),
  (125, 14, 124, 18, 49, '2026-11-23 09:36:00'),
  (126, 14, 144, 18, 49, '2026-11-23 09:36:00'),
  (127, 14, 131, 9, 50, '2026-11-24 10:43:00'),
  (128, 14, 145, 9, 50, '2026-11-24 10:43:00'),
  (129, 14, 125, 9, 51, '2026-11-20 11:50:00'),
  (130, 14, 130, 9, 51, '2026-11-20 11:50:00'),
  (131, 14, 122, 14, 52, '2026-11-21 12:57:00'),
  (132, 14, 126, 14, 52, '2026-11-21 12:57:00'),
  (133, 15, 124, 24, 53, '2026-11-22 13:04:00'),
  (134, 15, 141, 24, 53, '2026-11-22 13:04:00'),
  (135, 15, 123, 11, 54, '2026-11-23 14:11:00'),
  (136, 15, 140, 11, 54, '2026-11-23 14:11:00'),
  (137, 15, 149, 11, 54, '2026-11-23 14:11:00'),
  (138, 15, 125, 11, 55, '2026-11-24 15:18:00'),
  (139, 15, 131, 11, 55, '2026-11-24 15:18:00'),
  (140, 15, 121, 14, 56, '2026-11-20 16:25:00'),
  (141, 15, 122, 14, 56, '2026-11-20 16:25:00'),
  (142, 15, 138, 14, 56, '2026-11-20 16:25:00'),
  (143, 16, 154, 1, 57, '2026-11-21 17:32:00'),
  (144, 16, 168, 1, 57, '2026-11-21 17:32:00'),
  (145, 16, 172, 1, 57, '2026-11-21 17:32:00'),
  (146, 16, 162, 28, 58, '2026-11-22 18:39:00'),
  (147, 16, 166, 28, 58, '2026-11-22 18:39:00'),
  (148, 16, 178, 28, 58, '2026-11-22 18:39:00'),
  (149, 16, 165, 21, 59, '2026-11-23 19:46:00'),
  (150, 16, 170, 20, 60, '2026-11-24 20:53:00'),
  (151, 16, 176, 20, 60, '2026-11-24 20:53:00'),
  (152, 17, 172, 29, 61, '2026-11-20 09:00:00'),
  (153, 17, 160, 28, 62, '2026-11-21 10:07:00'),
  (154, 17, 163, 28, 62, '2026-11-21 10:07:00'),
  (155, 17, 178, 28, 62, '2026-11-21 10:07:00'),
  (156, 17, 151, 2, 63, '2026-11-22 11:14:00'),
  (157, 17, 161, 2, 63, '2026-11-22 11:14:00'),
  (158, 17, 162, 2, 63, '2026-11-22 11:14:00'),
  (159, 17, 176, 2, 63, '2026-11-22 11:14:00'),
  (160, 17, 165, 24, 64, '2026-11-23 12:21:00'),
  (161, 17, 152, 14, 65, '2026-11-24 13:28:00'),
  (162, 17, 175, 14, 65, '2026-11-24 13:28:00'),
  (163, 17, 177, 14, 65, '2026-11-24 13:28:00'),
  (164, 18, 174, 18, 66, '2026-11-20 14:35:00'),
  (165, 19, 4, 20, 67, '2026-11-21 15:42:00'),
  (166, 19, 11, 5, 68, '2026-11-22 16:49:00'),
  (167, 19, 21, 5, 68, '2026-11-22 16:49:00'),
  (168, 19, 22, 5, 68, '2026-11-22 16:49:00'),
  (169, 19, 14, 14, 69, '2026-11-23 17:56:00'),
  (170, 19, 16, 14, 69, '2026-11-23 17:56:00'),
  (171, 19, 18, 13, 70, '2026-11-24 18:03:00'),
  (172, 19, 28, 13, 70, '2026-11-24 18:03:00'),
  (173, 20, 22, 6, 71, '2026-11-20 19:10:00'),
  (174, 20, 5, 18, 72, '2026-11-21 20:17:00'),
  (175, 20, 9, 18, 72, '2026-11-21 20:17:00'),
  (176, 20, 27, 18, 72, '2026-11-21 20:17:00'),
  (177, 20, 30, 18, 72, '2026-11-21 20:17:00'),
  (178, 20, 11, 1, 73, '2026-11-22 09:24:00'),
  (179, 21, 5, 14, 74, '2026-11-23 10:31:00'),
  (180, 21, 11, 14, 74, '2026-11-23 10:31:00'),
  (181, 21, 21, 14, 74, '2026-11-23 10:31:00'),
  (182, 21, 2, 3, 75, '2026-11-24 11:38:00'),
  (183, 21, 20, 3, 75, '2026-11-24 11:38:00'),
  (184, 22, 41, 27, 76, '2026-11-20 12:45:00'),
  (185, 22, 47, 27, 76, '2026-11-20 12:45:00'),
  (186, 22, 51, 27, 76, '2026-11-20 12:45:00'),
  (187, 22, 32, 24, 77, '2026-11-21 13:52:00'),
  (188, 22, 55, 24, 77, '2026-11-21 13:52:00'),
  (189, 22, 60, 24, 77, '2026-11-21 13:52:00'),
  (190, 22, 33, 21, 78, '2026-11-22 14:59:00'),
  (191, 22, 49, 21, 78, '2026-11-22 14:59:00'),
  (192, 22, 45, 22, 79, '2026-11-23 15:06:00'),
  (193, 22, 46, 22, 79, '2026-11-23 15:06:00'),
  (194, 22, 39, 8, 80, '2026-11-24 16:13:00'),
  (195, 22, 44, 8, 80, '2026-11-24 16:13:00'),
  (196, 22, 48, 8, 80, '2026-11-24 16:13:00'),
  (197, 23, 46, 21, 81, '2026-11-20 17:20:00'),
  (198, 23, 48, 21, 81, '2026-11-20 17:20:00'),
  (199, 23, 56, 21, 81, '2026-11-20 17:20:00'),
  (200, 23, 59, 21, 81, '2026-11-20 17:20:00'),
  (201, 23, 36, 22, 82, '2026-11-21 18:27:00'),
  (202, 23, 37, 22, 82, '2026-11-21 18:27:00'),
  (203, 23, 53, 22, 82, '2026-11-21 18:27:00'),
  (204, 24, 42, 16, 83, '2026-11-22 19:34:00'),
  (205, 24, 32, 27, 84, '2026-11-23 20:41:00'),
  (206, 24, 36, 27, 84, '2026-11-23 20:41:00'),
  (207, 24, 52, 27, 84, '2026-11-23 20:41:00'),
  (208, 24, 57, 27, 84, '2026-11-23 20:41:00'),
  (209, 25, 65, 12, 85, '2026-11-24 09:48:00'),
  (210, 25, 83, 12, 85, '2026-11-24 09:48:00'),
  (211, 25, 84, 12, 85, '2026-11-24 09:48:00'),
  (212, 25, 79, 29, 86, '2026-11-20 10:55:00'),
  (213, 26, 62, 19, 87, '2026-11-21 11:02:00'),
  (214, 26, 73, 19, 87, '2026-11-21 11:02:00'),
  (215, 26, 79, 19, 87, '2026-11-21 11:02:00'),
  (216, 26, 65, 18, 88, '2026-11-22 12:09:00'),
  (217, 26, 80, 18, 88, '2026-11-22 12:09:00'),
  (218, 26, 71, 5, 89, '2026-11-23 13:16:00'),
  (219, 26, 72, 5, 89, '2026-11-23 13:16:00'),
  (220, 26, 74, 5, 89, '2026-11-23 13:16:00'),
  (221, 26, 83, 5, 89, '2026-11-23 13:16:00'),
  (222, 26, 68, 24, 90, '2026-11-24 14:23:00'),
  (223, 26, 76, 24, 90, '2026-11-24 14:23:00'),
  (224, 27, 65, 10, 91, '2026-11-20 15:30:00'),
  (225, 27, 67, 10, 91, '2026-11-20 15:30:00'),
  (226, 27, 73, 10, 91, '2026-11-20 15:30:00'),
  (227, 27, 83, 21, 92, '2026-11-21 16:37:00'),
  (228, 27, 75, 16, 93, '2026-11-22 17:44:00'),
  (229, 27, 81, 16, 93, '2026-11-22 17:44:00'),
  (230, 27, 89, 16, 93, '2026-11-22 17:44:00'),
  (231, 27, 90, 16, 93, '2026-11-22 17:44:00'),
  (232, 27, 68, 24, 94, '2026-11-23 18:51:00'),
  (233, 27, 61, 18, 95, '2026-11-24 19:58:00'),
  (234, 27, 69, 18, 95, '2026-11-24 19:58:00'),
  (235, 27, 79, 17, 96, '2026-11-20 20:05:00'),
  (236, 28, 95, 10, 97, '2026-11-21 09:12:00'),
  (237, 28, 108, 10, 97, '2026-11-21 09:12:00'),
  (238, 28, 94, 20, 98, '2026-11-22 10:19:00'),
  (239, 28, 96, 20, 98, '2026-11-22 10:19:00'),
  (240, 28, 118, 16, 99, '2026-11-23 11:26:00'),
  (241, 29, 94, 9, 100, '2026-11-24 12:33:00'),
  (242, 29, 102, 9, 100, '2026-11-24 12:33:00'),
  (243, 29, 111, 9, 100, '2026-11-24 12:33:00'),
  (244, 29, 110, 16, 101, '2026-11-20 13:40:00'),
  (245, 29, 107, 8, 102, '2026-11-21 14:47:00'),
  (246, 29, 113, 8, 102, '2026-11-21 14:47:00'),
  (247, 29, 116, 8, 102, '2026-11-21 14:47:00'),
  (248, 29, 93, 3, 103, '2026-11-22 15:54:00'),
  (249, 29, 100, 16, 104, '2026-11-23 16:01:00'),
  (250, 29, 101, 16, 104, '2026-11-23 16:01:00'),
  (251, 29, 120, 16, 104, '2026-11-23 16:01:00'),
  (252, 30, 101, 14, 105, '2026-11-24 17:08:00'),
  (253, 30, 119, 14, 105, '2026-11-24 17:08:00'),
  (254, 30, 120, 14, 105, '2026-11-24 17:08:00'),
  (255, 30, 96, 22, 106, '2026-11-20 18:15:00'),
  (256, 30, 97, 22, 106, '2026-11-20 18:15:00'),
  (257, 30, 102, 22, 106, '2026-11-20 18:15:00'),
  (258, 30, 104, 22, 106, '2026-11-20 18:15:00'),
  (259, 30, 107, 15, 107, '2026-11-21 19:22:00'),
  (260, 30, 118, 15, 107, '2026-11-21 19:22:00'),
  (261, 30, 109, 26, 108, '2026-11-22 20:29:00'),
  (262, 30, 110, 26, 108, '2026-11-22 20:29:00'),
  (263, 30, 115, 26, 108, '2026-11-22 20:29:00'),
  (264, 31, 129, 15, 109, '2026-11-23 09:36:00'),
  (265, 31, 134, 15, 109, '2026-11-23 09:36:00'),
  (266, 31, 132, 27, 110, '2026-11-24 10:43:00'),
  (267, 31, 125, 27, 111, '2026-11-20 11:50:00'),
  (268, 31, 130, 27, 111, '2026-11-20 11:50:00'),
  (269, 31, 141, 27, 111, '2026-11-20 11:50:00'),
  (270, 31, 144, 27, 111, '2026-11-20 11:50:00'),
  (271, 31, 124, 8, 112, '2026-11-21 12:57:00'),
  (272, 31, 126, 8, 112, '2026-11-21 12:57:00'),
  (273, 31, 145, 8, 112, '2026-11-21 12:57:00'),
  (274, 32, 121, 19, 113, '2026-11-22 13:04:00'),
  (275, 32, 133, 19, 113, '2026-11-22 13:04:00'),
  (276, 32, 138, 19, 113, '2026-11-22 13:04:00'),
  (277, 32, 141, 19, 113, '2026-11-22 13:04:00'),
  (278, 32, 125, 11, 114, '2026-11-23 14:11:00'),
  (279, 32, 132, 11, 114, '2026-11-23 14:11:00'),
  (280, 32, 146, 11, 114, '2026-11-23 14:11:00'),
  (281, 32, 149, 11, 114, '2026-11-23 14:11:00'),
  (282, 32, 136, 22, 115, '2026-11-24 15:18:00'),
  (283, 32, 139, 22, 115, '2026-11-24 15:18:00'),
  (284, 32, 140, 11, 116, '2026-11-20 16:25:00'),
  (285, 33, 129, 1, 117, '2026-11-21 17:32:00'),
  (286, 33, 138, 1, 117, '2026-11-21 17:32:00'),
  (287, 33, 143, 1, 117, '2026-11-21 17:32:00'),
  (288, 34, 166, 19, 118, '2026-11-22 18:39:00'),
  (289, 34, 175, 19, 118, '2026-11-22 18:39:00'),
  (290, 34, 176, 19, 118, '2026-11-22 18:39:00'),
  (291, 34, 177, 19, 118, '2026-11-22 18:39:00'),
  (292, 34, 151, 29, 119, '2026-11-23 19:46:00'),
  (293, 34, 152, 29, 119, '2026-11-23 19:46:00'),
  (294, 34, 161, 29, 119, '2026-11-23 19:46:00'),
  (295, 34, 179, 29, 119, '2026-11-23 19:46:00'),
  (296, 34, 180, 21, 120, '2026-11-24 20:53:00'),
  (297, 34, 153, 9, 121, '2026-11-20 09:00:00'),
  (298, 34, 159, 9, 121, '2026-11-20 09:00:00'),
  (299, 34, 169, 9, 121, '2026-11-20 09:00:00'),
  (300, 35, 153, 20, 122, '2026-11-21 10:07:00'),
  (301, 35, 168, 20, 122, '2026-11-21 10:07:00'),
  (302, 35, 173, 20, 122, '2026-11-21 10:07:00'),
  (303, 35, 155, 18, 123, '2026-11-22 11:14:00');

-- Quick check after loading
SELECT 'movies' AS tbl, COUNT(*) AS row_count FROM movies
UNION ALL SELECT 'theatres', COUNT(*) FROM theatres
UNION ALL SELECT 'seats', COUNT(*) FROM seats
UNION ALL SELECT 'customers', COUNT(*) FROM customers
UNION ALL SELECT 'shows', COUNT(*) FROM shows
UNION ALL SELECT 'payments', COUNT(*) FROM payments
UNION ALL SELECT 'bookings', COUNT(*) FROM bookings
UNION ALL SELECT 'booking_log', COUNT(*) FROM booking_log;
