USE RikkeiClinicDB;

/*
Tiền bị trừ nhưng nợ không giảm  dữ liệu không nhất quán.
Vi phạm tính Atomicity (Tính nguyên tử).
Một giao dịch phải là "tất cả hoặc không có gì" — hai bước trừ ví và giảm nợ phải thành công cùng nhau. 
Khi hệ thống gặp sự cố giữa chừng, bước 1 đã commit nhưng bước 2 chưa chạy, 
khiến giao dịch bị tách đôi, dữ liệu rơi vào trạng thái không nhất quán (vi phạm thêm Consistency).
*/


DROP PROCEDURE IF EXISTS PayHospitalFee;

DELIMITER //

CREATE PROCEDURE PayHospitalFee(IN p_patient_id INT, IN p_amount DECIMAL(18,2))
BEGIN
    DECLARE v_balance     DECIMAL(18,2);
    DECLARE v_total_due   DECIMAL(18,2);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Lỗi: Giao dịch thất bại, đã hoàn tác toàn bộ thao tác.';
    END;

    START TRANSACTION;

    SELECT balance   INTO v_balance   FROM Wallets          WHERE patient_id = p_patient_id FOR UPDATE;
    SELECT total_due INTO v_total_due FROM Patient_Invoices WHERE patient_id = p_patient_id FOR UPDATE;

    IF v_balance < p_amount THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Lỗi: Số dư ví không đủ để thanh toán.';
    END IF;

    IF p_amount > v_total_due THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Lỗi: Số tiền thanh toán vượt quá công nợ hiện tại.';
    END IF;

    UPDATE Wallets
    SET balance = balance - p_amount
    WHERE patient_id = p_patient_id;
    
    -- SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lỗi: Hệ thống gặp sự cố mạng đột ngột!';

    UPDATE Patient_Invoices
    SET total_due    = total_due - p_amount,
        last_updated = NOW()
    WHERE patient_id = p_patient_id;
    COMMIT;

END //

DELIMITER ;

-- Test Case 1: Thanh toán thành công 
CALL PayHospitalFee(1, 200000);
SELECT patient_id, balance FROM Wallets          WHERE patient_id = 1;
-- balance = 300,000

SELECT patient_id, total_due FROM Patient_Invoices WHERE patient_id = 1;
-- Kỳ vọng: total_due = 1,300,000

-- Test Case 2: Tái hiện sự cố (bỏ comment dòng SIGNAL trong thủ tục)
-- ROLLBACK hoạt động đúng