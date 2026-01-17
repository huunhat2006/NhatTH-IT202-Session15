DROP DATABASE IF EXISTS mini_social_network;
CREATE DATABASE mini_social_network;
USE mini_social_network;

/* PHẦN 1: TẠO BẢNG (DDL) */
-- 1.1 Bảng Users
CREATE TABLE Users (
    user_id INT PRIMARY KEY AUTO_INCREMENT,
    username VARCHAR(50) UNIQUE NOT NULL,
    password VARCHAR(255) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    
    posts_count INT DEFAULT 0
);

-- 1.2 Bảng Posts 
CREATE TABLE Posts (
    post_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT,
    content TEXT NOT NULL,
    like_count INT DEFAULT 0, -- Cột đếm like tự động
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES Users(user_id) ON DELETE CASCADE
);

-- 1.3 Bảng Comments
CREATE TABLE Comments (
    comment_id INT PRIMARY KEY AUTO_INCREMENT,
    post_id INT,
    user_id INT,
    content TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (post_id) REFERENCES Posts(post_id) ON DELETE CASCADE,
    FOREIGN KEY (user_id) REFERENCES Users(user_id) ON DELETE CASCADE
);

-- 1.4 Bảng Likes
CREATE TABLE Likes (
    user_id INT,
    post_id INT,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY(user_id, post_id), -- Khóa chính tổ hợp ngăn thích trùng
    FOREIGN KEY (user_id) REFERENCES Users(user_id) ON DELETE CASCADE,
    FOREIGN KEY (post_id) REFERENCES Posts(post_id) ON DELETE CASCADE
);

-- 1.5 Bảng Friends
CREATE TABLE Friends (
    user_id INT,
    friend_id INT,
    status VARCHAR(20) DEFAULT 'pending',
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY(user_id, friend_id),
    FOREIGN KEY (user_id) REFERENCES Users(user_id) ON DELETE CASCADE,
    FOREIGN KEY (friend_id) REFERENCES Users(user_id) ON DELETE CASCADE,
    CHECK (status IN ('pending', 'accepted'))
);

CREATE TABLE user_log (
    log_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT,
    action VARCHAR(50),
    log_time DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE post_log (
    log_id INT PRIMARY KEY AUTO_INCREMENT,
    post_id INT,
    user_id INT,
    action VARCHAR(50),
    log_time DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE friend_log (
    log_id INT PRIMARY KEY AUTO_INCREMENT,
    sender_id INT,
    receiver_id INT,
    action VARCHAR(50),
    log_time DATETIME DEFAULT CURRENT_TIMESTAMP
);

DELIMITER $$

-- BÀI 1: ĐĂNG KÝ THÀNH VIÊN
DROP PROCEDURE IF EXISTS sp_register_user $$
CREATE PROCEDURE sp_register_user(
    IN p_username VARCHAR(50),
    IN p_password VARCHAR(255),
    IN p_email VARCHAR(100)
)
BEGIN
    -- Kiểm tra trùng username hoặc email
    IF EXISTS (SELECT 1 FROM Users WHERE username = p_username OR email = p_email) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Lỗi: Username hoặc Email đã tồn tại!';
    ELSE
        INSERT INTO Users(username, password, email) 
        VALUES (p_username, p_password, p_email);
    END IF;
END $$

-- Trigger: Ghi log sau khi đăng ký thành công
DROP TRIGGER IF EXISTS trg_after_user_insert $$
CREATE TRIGGER trg_after_user_insert
AFTER INSERT ON Users
FOR EACH ROW
BEGIN
    INSERT INTO user_log(user_id, action) 
    VALUES (NEW.user_id, 'REGISTERED');
END $$

-- BÀI 2: ĐĂNG BÀI VIẾT
-- SP: Đăng bài (Kiểm tra nội dung rỗng)
DROP PROCEDURE IF EXISTS sp_create_post $$
CREATE PROCEDURE sp_create_post(
    IN p_user_id INT,
    IN p_content TEXT
)
BEGIN
    IF TRIM(p_content) = '' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Lỗi: Nội dung bài viết không được để trống!';
    ELSE
        INSERT INTO Posts(user_id, content) 
        VALUES (p_user_id, p_content);
    END IF;
END $$

-- Trigger: Ghi log sau khi đăng bài
DROP TRIGGER IF EXISTS trg_after_post_insert $$
CREATE TRIGGER trg_after_post_insert
AFTER INSERT ON Posts
FOR EACH ROW
BEGIN
    INSERT INTO post_log(post_id, user_id, action)
    VALUES (NEW.post_id, NEW.user_id, 'CREATED_POST');
END $$

-- BÀI 3: THÍCH BÀI VIẾT (TỰ ĐỘNG CẬP NHẬT LIKE_COUNT)

-- Trigger: Tăng like_count khi Insert vào Likes
DROP TRIGGER IF EXISTS trg_likes_insert $$
CREATE TRIGGER trg_likes_insert
AFTER INSERT ON Likes
FOR EACH ROW
BEGIN
    UPDATE Posts 
    SET like_count = like_count + 1 
    WHERE post_id = NEW.post_id;
END $$

-- Trigger: Giảm like_count khi Delete khỏi Likes
DROP TRIGGER IF EXISTS trg_likes_delete $$
CREATE TRIGGER trg_likes_delete
AFTER DELETE ON Likes
FOR EACH ROW
BEGIN
    UPDATE Posts 
    SET like_count = like_count - 1 
    WHERE post_id = OLD.post_id;
END $$

-- BÀI 4: GỬI LỜI MỜI KẾT BẠN
-- SP: Gửi lời mời (Kiểm tra tự gửi, trùng lặp)
DROP PROCEDURE IF EXISTS sp_send_friend_request $$
CREATE PROCEDURE sp_send_friend_request(
    IN p_sender_id INT,
    IN p_receiver_id INT
)
BEGIN
    -- 1. Kiểm tra tự gửi cho chính mình
    IF p_sender_id = p_receiver_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lỗi: Không thể tự kết bạn với chính mình!';
    
    -- 2. Kiểm tra đã tồn tại lời mời hoặc đã là bạn bè
    ELSEIF EXISTS (SELECT 1 FROM Friends WHERE user_id = p_sender_id AND friend_id = p_receiver_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lỗi: Lời mời đã được gửi hoặc đã là bạn bè!';
    
    ELSE
        INSERT INTO Friends(user_id, friend_id, status)
        VALUES (p_sender_id, p_receiver_id, 'pending');
    END IF;
END $$

-- Trigger: Ghi log gửi lời mời
DROP TRIGGER IF EXISTS trg_friend_insert $$
CREATE TRIGGER trg_friend_insert
AFTER INSERT ON Friends
FOR EACH ROW
BEGIN
    INSERT INTO friend_log(sender_id, receiver_id, action)
    VALUES (NEW.user_id, NEW.friend_id, CONCAT('SENT_REQUEST_', NEW.status));
END $$

-- BÀI 5: CHẤP NHẬN LỜI MỜI KẾT BẠN
-- SP: Chấp nhận lời mời
DROP PROCEDURE IF EXISTS sp_accept_friend_request $$
CREATE PROCEDURE sp_accept_friend_request(
    IN p_requester_id INT, -- Người gửi lời mời ban đầu
    IN p_accepter_id INT   -- Người nhận (đang thực hiện chấp nhận)
)
BEGIN
    -- Cập nhật trạng thái
    UPDATE Friends 
    SET status = 'accepted'
    WHERE user_id = p_requester_id AND friend_id = p_accepter_id AND status = 'pending';
    
    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lỗi: Không tìm thấy lời mời chờ xử lý!';
    END IF;
END $$

-- Trigger: Tự động tạo bản ghi ngược lại (Đối xứng) khi status chuyển sang 'accepted'
DROP TRIGGER IF EXISTS trg_friend_update_accept $$
CREATE TRIGGER trg_friend_update_accept
AFTER UPDATE ON Friends
FOR EACH ROW
BEGIN
    IF NEW.status = 'accepted' AND OLD.status != 'accepted' THEN
        -- Chèn bản ghi ngược lại: Friend -> User
        INSERT IGNORE INTO Friends(user_id, friend_id, status)
        VALUES (NEW.friend_id, NEW.user_id, 'accepted');
        
        -- Ghi log chấp nhận
        INSERT INTO friend_log(sender_id, receiver_id, action)
        VALUES (NEW.friend_id, NEW.user_id, 'ACCEPTED_REQUEST');
    END IF;
END $$

-- BÀI 6: QUẢN LÝ MỐI QUAN HỆ (TRANSACTION)
-- SP: Xóa bạn bè (Unfriend) - Xóa cả 2 chiều
DROP PROCEDURE IF EXISTS sp_unfriend $$
CREATE PROCEDURE sp_unfriend(
    IN p_user1 INT,
    IN p_user2 INT
)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SELECT 'Lỗi: Đã xảy ra sự cố, hoàn tác giao dịch.' AS Message;
    END;

    START TRANSACTION;
        -- Xóa chiều A -> B
        DELETE FROM Friends WHERE user_id = p_user1 AND friend_id = p_user2;
        -- Xóa chiều B -> A
        DELETE FROM Friends WHERE user_id = p_user2 AND friend_id = p_user1;
        
    COMMIT;
    SELECT 'Thành công: Đã hủy kết bạn.' AS Message;
END $$

-- BÀI 7: QUẢN LÝ XÓA BÀI VIẾT (TRANSACTION)

DROP PROCEDURE IF EXISTS sp_delete_post $$
CREATE PROCEDURE sp_delete_post(
    IN p_post_id INT,
    IN p_user_id INT 
)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lỗi xóa bài viết!';
    END;

    START TRANSACTION;
        -- Kiểm tra quyền sở hữu
        IF NOT EXISTS (SELECT 1 FROM Posts WHERE post_id = p_post_id AND user_id = p_user_id) THEN
            ROLLBACK;
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lỗi: Bài viết không tồn tại hoặc bạn không có quyền xóa!';
        ELSE
            DELETE FROM Likes WHERE post_id = p_post_id;
            DELETE FROM Comments WHERE post_id = p_post_id;
            DELETE FROM Posts WHERE post_id = p_post_id;
            
            COMMIT;
        END IF;
END $$

-- BÀI 8: QUẢN LÝ XÓA TÀI KHOẢN (TRANSACTION)

DROP PROCEDURE IF EXISTS sp_delete_user $$
CREATE PROCEDURE sp_delete_user(
    IN p_user_id INT
)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lỗi xóa tài khoản!';
    END;

    START TRANSACTION;
        DELETE FROM Likes WHERE user_id = p_user_id;
        DELETE FROM Comments WHERE user_id = p_user_id;
        DELETE FROM Friends WHERE user_id = p_user_id OR friend_id = p_user_id;
        DELETE FROM Posts WHERE user_id = p_user_id;
        
        DELETE FROM Users WHERE user_id = p_user_id;
        
    COMMIT;
END $$

DELIMITER ;

/* PHẦN 3: KIỂM TRA VÀ DEMO (TEST CASES) */

-- 1. Demo Đăng ký User
CALL sp_register_user('nguyenvan_a', 'pass123', 'a@email.com');
CALL sp_register_user('tranthi_b', 'pass456', 'b@email.com');
CALL sp_register_user('le_c', 'pass789', 'c@email.com');

SELECT * FROM Users; 

SELECT * FROM user_log; 


-- Test lỗi trùng:
-- CALL sp_register_user('nguyenvan_a', 'newpass', 'new@email.com'); 

-- 2. Demo Đăng bài
CALL sp_create_post(1, 'Hello World! Đây là bài viết đầu tiên của A.');
CALL sp_create_post(2, 'Hôm nay trời đẹp quá!');
CALL sp_create_post(1, 'Database thật thú vị.');

SELECT * FROM Posts; 

SELECT * FROM post_log;

-- Test lỗi content rỗng:
-- CALL sp_create_post(1, ''); -- Sẽ báo lỗi

-- 3. Demo Like
-- User 2 like bài 1 của User 1
INSERT INTO Likes(user_id, post_id) VALUES (2, 1);
-- User 3 like bài 1 của User 1
INSERT INTO Likes(user_id, post_id) VALUES (3, 1);

SELECT * FROM Posts WHERE post_id = 1; -- like_count phải là 2


-- Test Unlike (Xóa like của user 2)
DELETE FROM Likes WHERE user_id = 2 AND post_id = 1;
SELECT * FROM Posts WHERE post_id = 1; -- like_count giảm còn 1

-- 4 & 5. Demo Kết bạn (Gửi & Chấp nhận)
-- A gửi cho B
CALL sp_send_friend_request(1, 2);

SELECT * FROM Friends;
SELECT * FROM friend_log;

-- B chấp nhận A 
CALL sp_accept_friend_request(1, 2);

SELECT * FROM Friends; 


-- 6. Demo Quản lý bạn bè 
CALL sp_unfriend(1, 2);
SELECT * FROM Friends; 

-- 7. Demo Xóa bài viết
-- Tạo lại like và comment cho bài 3 (của user 1) để test
INSERT INTO Comments(post_id, user_id, content) VALUES (3, 2, 'Hay quá!');
INSERT INTO Likes(user_id, post_id) VALUES (2, 3);

-- Xóa bài 3
CALL sp_delete_post(3, 1); 

SELECT * FROM Posts WHERE post_id = 3; 
SELECT * FROM Comments WHERE post_id = 3; 
SELECT * FROM Likes WHERE post_id = 3;

-- 8. Demo Xóa User
-- Xóa user C (id 3)
CALL sp_delete_user(3);
SELECT * FROM Users WHERE user_id = 3; 