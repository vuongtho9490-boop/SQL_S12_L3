DROP DATABASE IF EXISTS QuanLyBanHangTrucTuyen;
create database QuanLyBanHangTrucTuyen;
use QuanLyBanHangTrucTuyen;
create table customers(
customer_id int primary key auto_increment,
name varchar(255) not null,
email varchar(255),
phone varchar(20),
address text,
created_at timestamp default current_timestamp
);
create table products(
product_id int primary key auto_increment,
name varchar (255) not null,
price decimal(10,2) not null,
description text,
created_at timestamp default current_timestamp
);
create table inventory(
product_id int not null,
stock_quantity int,
last_update timestamp default current_timestamp on update current_timestamp,
foreign key (product_id) references products(product_id) on delete cascade
);
create table orders(
order_id int primary key auto_increment,
customer_id int not null,
order_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    total_amount DECIMAL(10,2) DEFAULT 0.00,
    status ENUM('Pending', 'Processing', 'Completed', 'Cancelled') DEFAULT 'Pending',
    FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
);
CREATE TABLE order_items (
    order_item_id INT AUTO_INCREMENT PRIMARY KEY,
    order_id INT NOT NULL,
    product_id INT NOT NULL,
    quantity INT NOT NULL,
    price DECIMAL(10,2) NOT NULL,
    FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE CASCADE,
    FOREIGN KEY (product_id) REFERENCES products(product_id)
);
create table payments(
payment_id INT AUTO_INCREMENT PRIMARY KEY,
    order_id INT NOT NULL,
    payment_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    amount DECIMAL(10,2) NOT NULL,
    payment_method ENUM('Cash', 'Credit Card', 'Bank Transfer', 'E-Wallet') NOT NULL,
    status ENUM('Pending', 'Completed', 'Failed') DEFAULT 'Pending',
    FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE CASCADE
);
INSERT INTO customers (name, email, phone, address) VALUES
('Nguyen Van A', 'vana@gmail.com', '0901234567', 'Ha Noi'),
('Tran Thi B', 'thib@gmail.com', '0912345678', 'TP HCM');

INSERT INTO products (name, price, description) VALUES
('Laptop Dell', 1500.00, 'Laptop van phong'),
('Chuot Logitech', 25.00, 'Chuot khong day'),
('Ban phim co', 80.00, 'Ban phim co LED');
INSERT INTO inventory (product_id, stock_quantity) VALUES
(1, 10),
(2, 50),
(3, 20);

INSERT INTO orders (customer_id, total_amount, status) VALUES
(1, 0.00, 'Pending'),
(2, 1500.00, 'Completed');

DELIMITER //
CREATE PROCEDURE sp_create_order(
    IN p_customer_id INT,
    IN p_product_id INT,
    IN p_quantity INT,
    IN p_price DECIMAL(10,2)
)
BEGIN
    DECLARE v_stock INT;
    DECLARE v_order_id INT;
     DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;
    SELECT stock_quantity INTO v_stock
    FROM inventory
    WHERE product_id = p_product_id
    FOR UPDATE;

    IF v_stock IS NULL OR v_stock < p_quantity THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'So luong ton kho khong du de tao don hang!';
    ELSE
    INSERT INTO orders (customer_id, total_amount, status)
        VALUES (p_customer_id, p_quantity * p_price, 'Pending');
  SET v_order_id = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, quantity, price)
        VALUES (v_order_id, p_product_id, p_quantity, p_price);
         UPDATE inventory
        SET stock_quantity = stock_quantity - p_quantity
        WHERE product_id = p_product_id;

        COMMIT;
    END IF;
END //
CREATE PROCEDURE sp_pay_order(
    IN p_order_id INT,
    IN p_payment_method ENUM('Cash', 'Credit Card', 'Bank Transfer', 'E-Wallet')
)
BEGIN
    DECLARE v_status VARCHAR(50);
    DECLARE v_total_amount DECIMAL(10,2);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;
     SELECT status, total_amount INTO v_status, v_total_amount
    FROM orders
    WHERE order_id = p_order_id
    FOR UPDATE;

    IF v_status IS NULL OR v_status != 'Pending' THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Don hang khong ton tai hoac khong o trang thai Pending!';
    ELSE	
    INSERT INTO payments (order_id, amount, payment_method, status)
        VALUES (p_order_id, v_total_amount, p_payment_method, 'Completed');
UPDATE orders
        SET status = 'Completed'
        WHERE order_id = p_order_id;

        COMMIT;
    END IF;
END //
CREATE PROCEDURE sp_cancel_order(
    IN p_order_id INT
)
BEGIN
    DECLARE v_status VARCHAR(50);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;
    SELECT status INTO v_status
    FROM orders
    WHERE order_id = p_order_id
    FOR UPDATE;

    IF v_status IS NULL OR v_status != 'Pending' THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Chi co the huy don hang dang o trang thai Pending!';
    ELSE
    UPDATE inventory i
        JOIN order_items oi ON i.product_id = oi.product_id
        SET i.stock_quantity = i.stock_quantity + oi.quantity
        WHERE oi.order_id = p_order_id;
  DELETE FROM order_items
        WHERE order_id = p_order_id;
        UPDATE orders
        SET status = 'Cancelled', total_amount = 0.00
        WHERE order_id = p_order_id;

        COMMIT;
    END IF;
END //

DELIMITER ;
DROP TABLE IF EXISTS order_logs;
CREATE TABLE order_logs (
    log_id INT PRIMARY KEY AUTO_INCREMENT,
    order_id INT NOT NULL,
    old_status ENUM('Pending', 'Completed', 'Cancelled'),
    new_status ENUM('Pending', 'Completed', 'Cancelled'),
    log_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE CASCADE
);

DELIMITER //
CREATE TRIGGER before_insert_check_payment
BEFORE INSERT ON payments
FOR EACH ROW
BEGIN
    DECLARE v_total_amount DECIMAL(10,2);

    SELECT total_amount INTO v_total_amount
    FROM orders
    WHERE order_id = NEW.order_id;

    IF v_total_amount IS NULL OR NEW.amount <> v_total_amount THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'So tien thanh toan khong khop voi tong tien don hang!';
    END IF;
END //
CREATE TRIGGER after_update_order_status
AFTER UPDATE ON orders
FOR EACH ROW
BEGIN
    IF OLD.status <> NEW.status THEN
        INSERT INTO order_logs (order_id, old_status, new_status)
        VALUES (NEW.order_id, OLD.status, NEW.status);
    END IF;
END //
CREATE PROCEDURE sp_update_order_status_with_payment(
    IN p_order_id INT,
    IN p_new_status ENUM('Pending', 'Completed', 'Cancelled'),
    IN p_payment_amount DECIMAL(10,2),
    IN p_payment_method ENUM('Cash', 'Credit Card', 'Bank Transfer', 'E-Wallet')
)
BEGIN
    DECLARE v_current_status ENUM('Pending', 'Completed', 'Cancelled');
DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;
     SELECT status INTO v_current_status
    FROM orders
    WHERE order_id = p_order_id
    FOR UPDATE;
    IF v_current_status IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Don hang khong ton tai!';
    ELSEIF v_current_status = p_new_status THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Trang thai moi trung voi trang thai hien tai cua don hang!';
    END IF;
     IF p_new_status = 'Completed' THEN
        INSERT INTO payments (order_id, amount, payment_method, status)
        VALUES (p_order_id, p_payment_amount, p_payment_method, 'Completed');
    END IF;
UPDATE orders
    SET status = p_new_status
    WHERE order_id = p_order_id;

    COMMIT;
END //

DELIMITER ;
INSERT INTO orders (customer_id, total_amount, status)
VALUES (1, 500.00, 'Pending');
SET @test_order_id = LAST_INSERT_ID();
CALL sp_update_order_status_with_payment(@test_order_id, 'Completed', 300.00, 'Bank Transfer');
CALL sp_update_order_status_with_payment(@test_order_id, 'Completed', 500.00, 'Bank Transfer');
CALL sp_update_order_status_with_payment(@test_order_id, 'Completed', 500.00, 'Bank Transfer');
SELECT * FROM order_logs;
SELECT * FROM orders WHERE order_id = @test_order_id;
DROP TRIGGER IF EXISTS before_insert_check_payment;
DROP TRIGGER IF EXISTS after_update_order_status;
DROP PROCEDURE IF EXISTS sp_update_order_status_with_payment;
