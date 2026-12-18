-- Hospital Management System (MySQL 8) - Phase 1 to 4
-- To run again from scratch, remove "-- " from the next line (it DELETES hospital_db)
-- DROP DATABASE IF EXISTS hospital_db;
CREATE DATABASE hospital_db;
USE hospital_db;

-- ========== 1. TABLES ==========
CREATE TABLE Department (
    dept_id INT PRIMARY KEY,
    dept_name VARCHAR(100) NOT NULL UNIQUE,
    dept_head_id INT NULL UNIQUE
);

CREATE TABLE Doctor (
    doctor_id INT PRIMARY KEY,
    doctor_name VARCHAR(100) NOT NULL,
    specialization VARCHAR(100) NOT NULL,
    dept_id INT NOT NULL,
    consultation_fee DECIMAL(10,2) NOT NULL CHECK (consultation_fee >= 0),
    CONSTRAINT fk_doctor_dept FOREIGN KEY (dept_id) REFERENCES Department(dept_id)
);

ALTER TABLE Department
    ADD CONSTRAINT fk_dept_head FOREIGN KEY (dept_head_id) REFERENCES Doctor(doctor_id);

CREATE TABLE Patient (
    patient_id INT PRIMARY KEY,
    patient_name VARCHAR(100) NOT NULL,
    patient_phone VARCHAR(15) NOT NULL UNIQUE,
    patient_dob DATE NOT NULL
);

CREATE TABLE Appointment (
    appointment_id INT PRIMARY KEY AUTO_INCREMENT,
    patient_id INT NOT NULL,
    doctor_id INT NOT NULL,
    appointment_date DATE NOT NULL,
    appointment_time TIME NOT NULL,
    diagnosis VARCHAR(255) DEFAULT 'Pending Evaluation',
    prescription VARCHAR(255) DEFAULT 'None',
    status VARCHAR(10) NOT NULL DEFAULT 'Scheduled',
    bill_amount DECIMAL(10,2) NULL,
    CONSTRAINT ck_appt_status CHECK (status IN ('Scheduled','Completed','Cancelled','No-Show')),
    CONSTRAINT fk_appt_patient FOREIGN KEY (patient_id) REFERENCES Patient(patient_id),
    CONSTRAINT fk_appt_doctor FOREIGN KEY (doctor_id) REFERENCES Doctor(doctor_id),
    CONSTRAINT uq_doctor_slot UNIQUE (doctor_id, appointment_date, appointment_time)
);

CREATE TABLE Appointment_Audit (
    audit_id INT AUTO_INCREMENT PRIMARY KEY,
    appointment_id INT NOT NULL,
    old_status VARCHAR(10), new_status VARCHAR(10),
    old_bill DECIMAL(10,2), new_bill DECIMAL(10,2),
    changed_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE Appointment_Reminder (
    reminder_id INT AUTO_INCREMENT PRIMARY KEY,
    appointment_id INT NOT NULL,
    reminder_text VARCHAR(255) NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_reminder_appt FOREIGN KEY (appointment_id)
        REFERENCES Appointment(appointment_id) ON DELETE CASCADE
);

-- ========== 2. SAMPLE DATA ==========
INSERT INTO Department VALUES (1,'Cardiology',NULL), (2,'General Medicine',NULL), (3,'Orthopedics',NULL);

INSERT INTO Doctor VALUES
(101,'Dr. Aarav Mehta','Interventional Cardiology',1,800.00),
(102,'Dr. Kavita Nair','Internal Medicine',2,500.00),
(103,'Dr. Vikram Rao','Joint Replacement Surgery',3,750.00);

UPDATE Department SET dept_head_id = 101 WHERE dept_id = 1;
UPDATE Department SET dept_head_id = 102 WHERE dept_id = 2;
UPDATE Department SET dept_head_id = 103 WHERE dept_id = 3;

INSERT INTO Patient VALUES
(201,'Rohan Verma','9876543210','1998-04-12'),
(202,'Ananya Sharma','9876543211','2001-09-25'),
(203,'Siddharth Iyer','9876543212','1985-12-03'),
(204,'Harbans Singh','9876543213','1958-02-15');

INSERT INTO Appointment
(appointment_id, patient_id, doctor_id, appointment_date, appointment_time, diagnosis, prescription) VALUES
(1001,201,101,'2026-11-20','10:30:00','Mild Hypertension','Amlodipine 5mg once daily'),
(1002,202,102,'2026-11-20','11:15:00','Seasonal Viral Fever','Paracetamol 500mg SOS'),
(1003,203,103,'2026-11-21','09:45:00','Ligament Sprain','Rest, Ice Pack, Ibuprofen 400mg');

INSERT INTO Appointment (appointment_id, patient_id, doctor_id, appointment_date, appointment_time) VALUES
(1004,204,101,'2026-12-18','10:00:00'),
(1005,201,101,'2026-11-25','10:30:00');

-- ========== 3. JOIN QUERIES ==========
SHOW TABLES;

SELECT a.appointment_id, a.appointment_date, a.appointment_time, p.patient_name,
       d.doctor_name, d.specialization, dept.dept_name, d.consultation_fee,
       a.diagnosis, a.prescription
FROM Appointment a
JOIN Patient p ON a.patient_id = p.patient_id
JOIN Doctor d ON a.doctor_id = d.doctor_id
JOIN Department dept ON d.dept_id = dept.dept_id
ORDER BY a.appointment_date, a.appointment_time;

SELECT dept.dept_id, dept.dept_name, d.doctor_name AS department_head
FROM Department dept
LEFT JOIN Doctor d ON dept.dept_head_id = d.doctor_id;

DELIMITER $$

-- ========== 4. FUNCTIONS ==========
CREATE FUNCTION fn_appointment_bill(p_appt_id INT)
RETURNS DECIMAL(10,2)
READS SQL DATA
BEGIN
    DECLARE v_patient, v_doctor INT;
    DECLARE v_date, v_dob DATE;
    DECLARE v_fee DECIMAL(10,2);
    DECLARE v_previous INT DEFAULT 0;
    DECLARE v_found INT DEFAULT 1;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_found = 0;

    SELECT a.patient_id, a.doctor_id, a.appointment_date, p.patient_dob, d.consultation_fee
      INTO v_patient, v_doctor, v_date, v_dob, v_fee
    FROM Appointment a
    JOIN Patient p ON p.patient_id = a.patient_id
    JOIN Doctor d ON d.doctor_id = a.doctor_id
    WHERE a.appointment_id = p_appt_id;

    IF v_found = 0 THEN
        RETURN NULL;
    END IF;

    SELECT COUNT(*) INTO v_previous FROM Appointment
    WHERE patient_id = v_patient AND doctor_id = v_doctor
      AND status NOT IN ('Cancelled','No-Show')
      AND appointment_date < v_date
      AND appointment_date >= v_date - INTERVAL 7 DAY;

    IF v_previous > 0 THEN
        RETURN ROUND(v_fee * 0.50, 2);
    ELSEIF TIMESTAMPDIFF(YEAR, v_dob, v_date) >= 60 THEN
        RETURN ROUND(v_fee * 0.80, 2);
    END IF;
    RETURN v_fee;
END$$

CREATE FUNCTION fn_doctor_day_load(p_doctor_id INT, p_date DATE)
RETURNS INT
READS SQL DATA
BEGIN
    DECLARE v_id, v_count INT;
    DECLARE v_found INT DEFAULT 1;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_found = 0;

    IF p_doctor_id IS NULL OR p_date IS NULL THEN
        RETURN NULL;
    END IF;
    SELECT doctor_id INTO v_id FROM Doctor WHERE doctor_id = p_doctor_id;
    IF v_found = 0 THEN
        RETURN -1;
    END IF;
    SELECT COUNT(*) INTO v_count FROM Appointment
    WHERE doctor_id = p_doctor_id AND appointment_date = p_date AND status <> 'Cancelled';
    RETURN v_count;
END$$

-- ========== 5. TRIGGERS ==========
CREATE TRIGGER trg_appointment_check
BEFORE INSERT ON Appointment
FOR EACH ROW
BEGIN
    IF NEW.appointment_time < '09:00:00' OR NEW.appointment_time > '17:00:00' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Appointment must be between 09:00 and 17:00';
    END IF;
    IF fn_doctor_day_load(NEW.doctor_id, NEW.appointment_date) >= 10 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Doctor has reached the limit of 10 appointments';
    END IF;
    IF EXISTS (SELECT 1 FROM Appointment
               WHERE patient_id = NEW.patient_id
                 AND appointment_date = NEW.appointment_date
                 AND appointment_time = NEW.appointment_time
                 AND status <> 'Cancelled') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Patient already has an appointment at this time';
    END IF;
END$$

CREATE TRIGGER trg_appointment_audit
AFTER UPDATE ON Appointment
FOR EACH ROW
BEGIN
    IF OLD.status <> NEW.status AND OLD.status <> 'Scheduled' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid status change: only Scheduled can be changed';
    END IF;
    IF OLD.status <> NEW.status OR NOT (OLD.bill_amount <=> NEW.bill_amount) THEN
        INSERT INTO Appointment_Audit (appointment_id, old_status, new_status, old_bill, new_bill)
        VALUES (OLD.appointment_id, OLD.status, NEW.status, OLD.bill_amount, NEW.bill_amount);
    END IF;
END$$

-- ========== 6. CURSOR PROGRAMS ==========
CREATE PROCEDURE sp_refresh_bills(IN p_status VARCHAR(10), OUT p_updated INT)
BEGIN
    DECLARE v_done INT DEFAULT 0;
    DECLARE v_id INT;
    DECLARE v_bill DECIMAL(10,2);
    DECLARE cur_appt CURSOR FOR
        SELECT appointment_id FROM Appointment WHERE status = p_status ORDER BY appointment_id;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_updated = -1;
    END;

    SET p_updated = 0;
    START TRANSACTION;
    OPEN cur_appt;
    read_loop: LOOP
        FETCH cur_appt INTO v_id;
        IF v_done = 1 THEN LEAVE read_loop; END IF;
        SET v_bill = fn_appointment_bill(v_id);
        UPDATE Appointment SET bill_amount = v_bill
        WHERE appointment_id = v_id AND NOT (bill_amount <=> v_bill);
        SET p_updated = p_updated + ROW_COUNT();
    END LOOP;
    CLOSE cur_appt;
    COMMIT;
END$$

CREATE PROCEDURE sp_appointment_reminders(IN p_from DATE, IN p_days INT, OUT p_count INT)
BEGIN
    DECLARE v_done INT DEFAULT 0;
    DECLARE v_id INT;
    DECLARE v_patient, v_doctor VARCHAR(100);
    DECLARE v_date DATE;
    DECLARE v_time TIME;
    DECLARE cur_due CURSOR FOR
        SELECT a.appointment_id, p.patient_name, d.doctor_name, a.appointment_date, a.appointment_time
        FROM Appointment a
        JOIN Patient p ON p.patient_id = a.patient_id
        JOIN Doctor d ON d.doctor_id = a.doctor_id
        WHERE a.status = 'Scheduled'
          AND a.appointment_date BETWEEN p_from AND p_from + INTERVAL p_days DAY
        ORDER BY a.appointment_date, a.appointment_time;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_count = -1;
    END;

    SET p_count = 0;
    IF p_from IS NULL OR p_days IS NULL OR p_days NOT BETWEEN 0 AND 30 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Days must be between 0 and 30';
    END IF;
    START TRANSACTION;
    DELETE FROM Appointment_Reminder;
    OPEN cur_due;
    read_loop: LOOP
        FETCH cur_due INTO v_id, v_patient, v_doctor, v_date, v_time;
        IF v_done = 1 THEN LEAVE read_loop; END IF;
        INSERT INTO Appointment_Reminder (appointment_id, reminder_text)
        VALUES (v_id, CONCAT('Dear ', v_patient, ', you have an appointment with ',
                             v_doctor, ' on ', v_date, ' at ', v_time, '.'));
        SET p_count = p_count + 1;
    END LOOP;
    CLOSE cur_due;
    COMMIT;
END$$

-- ========== 7. STORED PROCEDURES ==========
CREATE PROCEDURE sp_book_appointment(
    IN p_patient INT, IN p_doctor INT, IN p_date DATE, IN p_time TIME,
    OUT p_appt_id INT, OUT p_message VARCHAR(200))
BEGIN
    DECLARE v_err VARCHAR(255);
    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        ROLLBACK;
        SET p_appt_id = NULL;
        SET p_message = 'Booking failed: this doctor slot is already taken';
    END;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_err = MESSAGE_TEXT;
        ROLLBACK;
        SET p_appt_id = NULL;
        SET p_message = CONCAT('Booking failed: ', LEFT(v_err, 150));
    END;

    SET p_appt_id = NULL;
    IF NOT EXISTS (SELECT 1 FROM Patient WHERE patient_id = p_patient)
       OR NOT EXISTS (SELECT 1 FROM Doctor WHERE doctor_id = p_doctor) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Patient or doctor does not exist';
    END IF;
    START TRANSACTION;
    INSERT INTO Appointment (patient_id, doctor_id, appointment_date, appointment_time)
    VALUES (p_patient, p_doctor, p_date, p_time);
    SET p_appt_id = LAST_INSERT_ID();
    COMMIT;
    SET p_message = 'Appointment booked successfully';
END$$

CREATE PROCEDURE sp_complete_appointment(
    IN p_appt_id INT, IN p_diagnosis VARCHAR(255), IN p_prescription VARCHAR(255),
    OUT p_bill DECIMAL(10,2), OUT p_message VARCHAR(200))
BEGIN
    DECLARE v_status VARCHAR(10) DEFAULT NULL;
    DECLARE v_err VARCHAR(255);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_err = MESSAGE_TEXT;
        ROLLBACK;
        SET p_bill = NULL;
        SET p_message = CONCAT('Not completed: ', LEFT(v_err, 150));
    END;

    SET p_bill = NULL;
    START TRANSACTION;
    SELECT MAX(status) INTO v_status FROM Appointment
    WHERE appointment_id = p_appt_id FOR UPDATE;
    IF v_status IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Appointment does not exist';
    END IF;
    IF v_status <> 'Scheduled' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a Scheduled appointment can be completed';
    END IF;
    IF p_diagnosis IS NULL OR TRIM(p_diagnosis) = '' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Diagnosis is required';
    END IF;
    SET p_bill = fn_appointment_bill(p_appt_id);
    UPDATE Appointment
    SET status = 'Completed', diagnosis = p_diagnosis,
        prescription = COALESCE(p_prescription, 'None'), bill_amount = p_bill
    WHERE appointment_id = p_appt_id;
    COMMIT;
    SET p_message = 'Appointment completed';
END$$

DELIMITER ;

-- ========== 8. TEST RUNS ==========
-- Functions
SELECT appointment_id, fn_appointment_bill(appointment_id) AS bill FROM Appointment ORDER BY 1;
SELECT fn_appointment_bill(9999), fn_doctor_day_load(101,'2026-11-20'), fn_doctor_day_load(999,'2026-11-20');

-- Cursors
CALL sp_refresh_bills('Scheduled', @n); SELECT @n;
SELECT appointment_id, status, bill_amount FROM Appointment;
CALL sp_refresh_bills('Scheduled', @n); SELECT @n;
CALL sp_refresh_bills('Unknown', @n); SELECT @n;
CALL sp_appointment_reminders('2026-12-16', 7, @c); SELECT @c;
SELECT appointment_id, reminder_text FROM Appointment_Reminder;
CALL sp_appointment_reminders('2026-12-16', 90, @b); SELECT @b;

-- Procedures
CALL sp_book_appointment(202,103,'2026-12-21','11:00:00',@id,@m); SELECT @id,@m;
CALL sp_book_appointment(203,103,'2026-12-21','11:00:00',@id2,@m2); SELECT @id2,@m2;
CALL sp_book_appointment(203,103,'2026-12-21','20:00:00',@id3,@m3); SELECT @id3,@m3;
CALL sp_book_appointment(202,101,'2026-12-21','11:00:00',@id4,@m4); SELECT @id4,@m4;
CALL sp_book_appointment(999,101,'2026-12-21','12:00:00',@id5,@m5); SELECT @id5,@m5;
CALL sp_complete_appointment(1004,'Stable Angina','Aspirin 75mg once daily',@b1,@g1); SELECT @b1,@g1;
CALL sp_complete_appointment(1004,'Again',NULL,@b2,@g2); SELECT @b2,@g2;
CALL sp_complete_appointment(9999,'X',NULL,@b3,@g3); SELECT @b3,@g3;
CALL sp_complete_appointment(1002,'',NULL,@b4,@g4); SELECT @b4,@g4;

-- Triggers
START TRANSACTION;
UPDATE Appointment SET status='Cancelled' WHERE appointment_id=1003;
SELECT * FROM Appointment_Audit WHERE appointment_id=1003;
ROLLBACK;
SELECT * FROM Appointment_Audit WHERE appointment_id=1004;

-- ========== 9. ERROR DEMOS (run one at a time; each SHOULD fail) ==========
-- INSERT INTO Appointment (patient_id,doctor_id,appointment_date,appointment_time) VALUES (999,101,'2026-11-22','10:00:00');
-- INSERT INTO Appointment (patient_id,doctor_id,appointment_date,appointment_time) VALUES (201,102,'2026-12-22','07:00:00');
-- UPDATE Appointment SET status='Scheduled' WHERE appointment_id=1004;
