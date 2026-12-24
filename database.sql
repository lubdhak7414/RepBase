-- RepBase Database Schema & Seed Data
-- MySQL 8.0 / MariaDB 10.11

SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS class_rating;
DROP TABLE IF EXISTS membership_freeze;
DROP TABLE IF EXISTS attendance;
DROP TABLE IF EXISTS payment;
DROP TABLE IF EXISTS booking;
DROP TABLE IF EXISTS membership;
DROP TABLE IF EXISTS class;
DROP TABLE IF EXISTS trainer;
DROP TABLE IF EXISTS plan;
DROP TABLE IF EXISTS member;
DROP TABLE IF EXISTS staff;
SET FOREIGN_KEY_CHECKS = 1;

-- -------------------------------------------------------
-- Core tables
-- -------------------------------------------------------

CREATE TABLE plan (
    Plan_id      INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    Name         VARCHAR(80)    NOT NULL,
    PriceMonthly DECIMAL(8,2)   NOT NULL,
    DurationDays INT UNSIGNED   NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE member (
    Member_id  INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    Name       VARCHAR(120)  NOT NULL,
    Email      VARCHAR(180)  NOT NULL UNIQUE,
    Password   VARCHAR(255)  NOT NULL,
    Phone      VARCHAR(30)   DEFAULT NULL,
    JoinDate   DATE          NOT NULL DEFAULT (CURDATE())
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE membership (
    Membership_id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    Member_id     INT UNSIGNED NOT NULL,
    Plan_id       INT UNSIGNED NOT NULL,
    StartDate     DATE         NOT NULL,
    EndDate       DATE         NOT NULL,
    Active        TINYINT(1)   NOT NULL DEFAULT 1,
    CONSTRAINT fk_ms_member FOREIGN KEY (Member_id) REFERENCES member (Member_id) ON DELETE CASCADE,
    CONSTRAINT fk_ms_plan   FOREIGN KEY (Plan_id)   REFERENCES plan   (Plan_id)   ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE trainer (
    Trainer_id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    Name       VARCHAR(120) NOT NULL,
    Specialty  VARCHAR(120) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE class (
    Class_id   INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    Title      VARCHAR(120)  NOT NULL,
    Trainer_id INT UNSIGNED  NOT NULL,
    StartsAt   DATETIME      NOT NULL,
    Capacity   INT UNSIGNED  NOT NULL DEFAULT 20,
    Room       VARCHAR(60)   DEFAULT NULL,
    CONSTRAINT fk_cl_trainer FOREIGN KEY (Trainer_id) REFERENCES trainer (Trainer_id) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE booking (
    Booking_id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    Class_id   INT UNSIGNED NOT NULL,
    Member_id  INT UNSIGNED NOT NULL,
    BookedAt   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    Status     ENUM('booked','waitlisted','cancelled') NOT NULL DEFAULT 'booked',
    CONSTRAINT fk_bk_class  FOREIGN KEY (Class_id)  REFERENCES class  (Class_id)  ON DELETE CASCADE,
    CONSTRAINT fk_bk_member FOREIGN KEY (Member_id) REFERENCES member (Member_id) ON DELETE CASCADE,
    CONSTRAINT uq_class_member UNIQUE (Class_id, Member_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE attendance (
    Class_id    INT UNSIGNED NOT NULL,
    Member_id   INT UNSIGNED NOT NULL,
    CheckedInAt DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (Class_id, Member_id),
    CONSTRAINT fk_at_class  FOREIGN KEY (Class_id)  REFERENCES class  (Class_id)  ON DELETE CASCADE,
    CONSTRAINT fk_at_member FOREIGN KEY (Member_id) REFERENCES member (Member_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE payment (
    Payment_id    INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    Member_id     INT UNSIGNED   NOT NULL,
    Membership_id INT UNSIGNED   NOT NULL,
    Amount        DECIMAL(8,2)   NOT NULL,
    PaidAt        DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    Method        ENUM('cash','card','bank_transfer') NOT NULL DEFAULT 'card',
    CONSTRAINT fk_pay_member     FOREIGN KEY (Member_id)     REFERENCES member     (Member_id)     ON DELETE CASCADE,
    CONSTRAINT fk_pay_membership FOREIGN KEY (Membership_id) REFERENCES membership (Membership_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE staff (
    Staff_id  INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    Username  VARCHAR(80)  NOT NULL UNIQUE,
    Password  VARCHAR(255) NOT NULL,
    Role      ENUM('admin','trainer') NOT NULL DEFAULT 'admin'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- -------------------------------------------------------
-- Performance indexes
-- -------------------------------------------------------
CREATE INDEX idx_booking_member  ON booking  (Member_id);
CREATE INDEX idx_booking_status  ON booking  (Status);
CREATE INDEX idx_membership_member ON membership (Member_id);
CREATE INDEX idx_payment_member  ON payment  (Member_id);
CREATE INDEX idx_class_starts_at ON class    (StartsAt);

-- -------------------------------------------------------
-- Seed data
-- -------------------------------------------------------

-- Plans
INSERT INTO plan (Name, PriceMonthly, DurationDays) VALUES
    ('Basic',    19.99,  30),
    ('Standard', 34.99,  30),
    ('Premium',  54.99,  30),
    ('Annual',   29.99, 365);

-- Trainers
INSERT INTO trainer (Name, Specialty) VALUES
    ('Marcus Webb',    'Strength & Conditioning'),
    ('Priya Sharma',   'Yoga & Flexibility'),
    ('Danny Okonkwo',  'HIIT & Cardio'),
    ('Leila Navarro',  'Pilates & Core');

-- Members (passwords are bcrypt of "member123")
INSERT INTO member (Name, Email, Password, Phone, JoinDate) VALUES
    ('Alice Thornton',  'alice@example.com',   '$2y$12$qsAcYWUK33ij15uphmnNp.4K35kNI8LCNnzKh4hFMf1fVEint6hjq', '555-0101', '2024-02-10'),
    ('Ben Castillo',    'ben@example.com',     '$2y$12$qsAcYWUK33ij15uphmnNp.4K35kNI8LCNnzKh4hFMf1fVEint6hjq', '555-0102', '2024-02-15'),
    ('Clara Demir',     'clara@example.com',   '$2y$12$qsAcYWUK33ij15uphmnNp.4K35kNI8LCNnzKh4hFMf1fVEint6hjq', '555-0103', '2024-03-01'),
    ('David Park',      'david@example.com',   '$2y$12$qsAcYWUK33ij15uphmnNp.4K35kNI8LCNnzKh4hFMf1fVEint6hjq', '555-0104', '2024-03-10'),
    ('Emeka Osei',      'emeka@example.com',   '$2y$12$qsAcYWUK33ij15uphmnNp.4K35kNI8LCNnzKh4hFMf1fVEint6hjq', '555-0105', '2024-04-01');

-- Staff (admin password: "admin123", trainer password: "trainer123")
-- bcrypt hashes generated with password_hash($pw, PASSWORD_BCRYPT)
INSERT INTO staff (Username, Password, Role) VALUES
    ('admin',        '$2y$12$Dn5Akp0rMV2eaJF5bxGBN.MN8WWDGZ39HJ.29.kiTinav6PxJrQBu', 'admin'),
    ('marcus.webb',  '$2y$12$Jh2Cy0idZn7H3cmcaDN1ne6UdWnZ5iibaaN/7hL1EbQJaGGVRpr/i', 'trainer'),
    ('priya.sharma', '$2y$12$Jh2Cy0idZn7H3cmcaDN1ne6UdWnZ5iibaaN/7hL1EbQJaGGVRpr/i', 'trainer'),
    ('danny.okonkwo',    '$2y$12$Jh2Cy0idZn7H3cmcaDN1ne6UdWnZ5iibaaN/7hL1EbQJaGGVRpr/i', 'trainer'),
    ('leila.navarro',  '$2y$12$Jh2Cy0idZn7H3cmcaDN1ne6UdWnZ5iibaaN/7hL1EbQJaGGVRpr/i', 'trainer');

-- Memberships
INSERT INTO membership (Member_id, Plan_id, StartDate, EndDate, Active) VALUES
    (1, 3, '2024-02-10', '2024-03-10', 0),
    (1, 3, '2024-03-10', '2024-04-10', 0),
    (1, 3, '2024-04-10', '2024-05-10', 1),
    (2, 2, '2024-02-15', '2024-03-15', 0),
    (2, 2, '2024-03-15', '2024-04-15', 1),
    (3, 1, '2024-03-01', '2024-03-31', 0),
    (3, 2, '2024-04-01', '2024-05-01', 1),
    (4, 4, '2024-03-10', '2025-03-09', 1),
    (5, 1, '2024-04-01', '2024-05-01', 1);

-- Classes (past and upcoming; dates are moved to today at the end of this file)
INSERT INTO class (Title, Trainer_id, StartsAt, Capacity, Room) VALUES
    ('Morning Strength',       1, '2024-05-06 07:00:00', 15, 'Studio A'),
    ('Lunchtime HIIT',         3, '2024-05-06 12:30:00', 20, 'Studio B'),
    ('Evening Yoga',           2, '2024-05-06 18:00:00', 12, 'Studio C'),
    ('Core Pilates',           4, '2024-05-07 09:00:00', 10, 'Studio C'),
    ('Strength Fundamentals',  1, '2024-05-07 17:00:00', 15, 'Studio A'),
    ('Cardio Blast',           3, '2024-05-08 06:30:00', 20, 'Studio B'),
    ('Flexibility Flow',       2, '2024-05-08 11:00:00', 12, 'Studio C'),
    ('Total Body Conditioning',1, '2024-05-09 07:00:00', 15, 'Studio A'),
    ('Power Yoga',             2, '2024-05-10 18:30:00', 12, 'Studio C'),
    ('HIIT Express',           3, '2024-05-11 07:30:00',  8, 'Studio B');

-- Bookings
INSERT INTO booking (Class_id, Member_id, BookedAt, Status) VALUES
    (1, 1, '2024-05-03 10:00:00', 'booked'),
    (1, 2, '2024-05-03 10:05:00', 'booked'),
    (1, 3, '2024-05-03 10:10:00', 'booked'),
    (2, 1, '2024-05-03 11:00:00', 'booked'),
    (2, 4, '2024-05-03 11:05:00', 'booked'),
    (3, 2, '2024-05-04 09:00:00', 'booked'),
    (3, 5, '2024-05-04 09:05:00', 'booked'),
    (4, 1, '2024-05-04 10:00:00', 'booked'),
    (4, 3, '2024-05-04 10:10:00', 'booked'),
    (5, 2, '2024-05-04 11:00:00', 'booked'),
    (6, 4, '2024-05-05 08:00:00', 'booked'),
    (7, 1, '2024-05-05 08:30:00', 'booked'),
    (8, 2, '2024-05-05 09:00:00', 'booked'),
    (9, 3, '2024-05-05 09:10:00', 'booked'),
    (10,1, '2024-05-06 07:00:00', 'booked'),
    (10,2, '2024-05-06 07:05:00', 'booked'),
    (10,3, '2024-05-06 07:10:00', 'booked'),
    (10,4, '2024-05-06 07:15:00', 'booked'),
    (10,5, '2024-05-06 07:20:00', 'booked');

-- Attendance (past classes)
INSERT INTO attendance (Class_id, Member_id, CheckedInAt) VALUES
    (1, 1, '2024-05-06 07:02:00'),
    (1, 2, '2024-05-06 07:04:00'),
    (2, 1, '2024-05-06 12:32:00'),
    (2, 4, '2024-05-06 12:31:00'),
    (3, 2, '2024-05-06 18:01:00'),
    (4, 1, '2024-05-07 09:03:00');

-- -------------------------------------------------------
-- Feature tables
-- -------------------------------------------------------

CREATE TABLE class_rating (
    Rating_id  INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    Class_id   INT UNSIGNED NOT NULL,
    Member_id  INT UNSIGNED NOT NULL,
    Stars      TINYINT UNSIGNED NOT NULL,
    Comment    TEXT,
    CreatedAt  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_cr_class   FOREIGN KEY (Class_id)  REFERENCES class  (Class_id)  ON DELETE CASCADE,
    CONSTRAINT fk_cr_member  FOREIGN KEY (Member_id) REFERENCES member (Member_id) ON DELETE CASCADE,
    CONSTRAINT uq_member_class_rating UNIQUE (Class_id, Member_id),
    CONSTRAINT chk_stars CHECK (Stars BETWEEN 1 AND 5)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE membership_freeze (
    Freeze_id    INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    Membership_id INT UNSIGNED NOT NULL,
    RequestedBy  INT UNSIGNED NOT NULL,
    Status       ENUM('pending','active','completed','rejected') NOT NULL DEFAULT 'pending',
    RequestedAt  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FrozenAt     DATE NULL,
    UnfrozenAt   DATE NULL,
    DaysExtended INT UNSIGNED NULL,
    CONSTRAINT fk_mf_membership FOREIGN KEY (Membership_id) REFERENCES membership (Membership_id) ON DELETE CASCADE,
    CONSTRAINT fk_mf_member     FOREIGN KEY (RequestedBy)   REFERENCES member     (Member_id)     ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Payments
INSERT INTO payment (Member_id, Membership_id, Amount, PaidAt, Method) VALUES
    (1, 1, 54.99, '2024-02-10 10:00:00', 'card'),
    (1, 2, 54.99, '2024-03-10 10:00:00', 'card'),
    (1, 3, 54.99, '2024-04-10 10:00:00', 'card'),
    (2, 4, 34.99, '2024-02-15 11:00:00', 'cash'),
    (2, 5, 34.99, '2024-03-15 11:00:00', 'card'),
    (3, 6, 19.99, '2024-03-01 14:00:00', 'bank_transfer'),
    (3, 7, 34.99, '2024-04-01 14:00:00', 'card'),
    (4, 8, 359.88, '2024-03-10 09:00:00', 'card'),
    (5, 9, 19.99, '2024-04-01 16:00:00', 'cash');

-- Class ratings (seeded against attendance records above)
-- Member 1 attended class 1, 2, 4; Member 2 attended 1, 3; Member 4 attended class 2
INSERT INTO class_rating (Class_id, Member_id, Stars, Comment, CreatedAt) VALUES
    (1, 1, 5, 'Excellent session, Marcus really pushed us hard!', '2024-05-06 09:00:00'),
    (1, 2, 4, 'Great class, good energy in the room.', '2024-05-06 09:30:00'),
    (2, 1, 4, 'Fast-paced HIIT, loved it.', '2024-05-06 14:00:00');

-- -------------------------------------------------------
-- Move the sample dates so they are current on the day of setup
-- -------------------------------------------------------
SET @class_shift  = DATEDIFF(CURDATE(), '2024-05-08');
SET @member_shift = DATEDIFF(CURDATE(), '2024-04-20');

UPDATE class        SET StartsAt    = StartsAt    + INTERVAL @class_shift DAY;
UPDATE booking      SET BookedAt    = BookedAt    + INTERVAL @class_shift DAY;
UPDATE attendance   SET CheckedInAt = CheckedInAt + INTERVAL @class_shift DAY;
UPDATE class_rating SET CreatedAt   = CreatedAt   + INTERVAL @class_shift DAY;
UPDATE member       SET JoinDate    = JoinDate    + INTERVAL @member_shift DAY;
UPDATE membership   SET StartDate   = StartDate   + INTERVAL @member_shift DAY,
                        EndDate     = EndDate     + INTERVAL @member_shift DAY;
UPDATE payment      SET PaidAt      = PaidAt      + INTERVAL @member_shift DAY;
