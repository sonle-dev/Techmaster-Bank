CREATE SEQUENCE seq_ma_gd START 1;

-- 1. CREATE TABLE

CREATE TABLE KhachHang (
                           id SERIAL PRIMARY KEY,
                           ma_kh VARCHAR(20) UNIQUE NOT NULL,
                           ho_ten VARCHAR(100) NOT NULL,
                           so_du_tong DECIMAL(15,2) DEFAULT 0.00,
                           trang_thai VARCHAR(20) DEFAULT 'ACTIVE',
                           created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE TaiKhoan (
                          id SERIAL PRIMARY KEY,
                          ma_tk VARCHAR(20) UNIQUE NOT NULL,
                          khach_hang_id INTEGER REFERENCES KhachHang(id),
                          so_du DECIMAL(15,2) DEFAULT 0.00,
                          loai_tk VARCHAR(50) DEFAULT 'THUONG',
                          trang_thai VARCHAR(20) DEFAULT 'ACTIVE',
                          created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE GiaoDich (
                          id SERIAL PRIMARY KEY,
                          ma_gd VARCHAR(30) UNIQUE NOT NULL,
                          tai_khoan_id INTEGER REFERENCES TaiKhoan(id),
                          loai_gd VARCHAR(20) NOT NULL,
                          so_tien DECIMAL(15,2) NOT NULL,
                          tai_khoan_doi_tac INTEGER,
                          noi_dung TEXT,
                          trang_thai VARCHAR(20) DEFAULT 'PENDING',
                          created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE LichSuSoDu (
                            id SERIAL PRIMARY KEY,
                            tai_khoan_id INTEGER REFERENCES TaiKhoan(id),
                            so_du_truoc DECIMAL(15,2),
                            so_du_sau DECIMAL(15,2),
                            thoi_gian TIMESTAMP DEFAULT NOW()
);

CREATE TABLE Error_Logs (
                            id SERIAL PRIMARY KEY,
                            procedure_name VARCHAR(100),
                            error_message TEXT,
                            error_time TIMESTAMP DEFAULT NOW()
);

-- 2. SAMPLE DATA

INSERT INTO KhachHang(ma_kh, ho_ten)
VALUES
    ('KH001', 'Nguyen Van A'),
    ('KH002', 'Tran Thi B'),
    ('KH003', 'Le Van C');

INSERT INTO TaiKhoan(ma_tk, khach_hang_id, so_du, loai_tk)
VALUES
    ('TK001', 1, 50000000, 'THUONG'),
    ('TK002', 2, 20000000, 'THUONG'),
    ('TK003', 3, 150000000, 'TIET_KIEM');

UPDATE KhachHang kh
SET so_du_tong = (
    SELECT COALESCE(SUM(tk.so_du), 0)
    FROM TaiKhoan tk
    WHERE tk.khach_hang_id = kh.id
);

-- ĐỒNG BỘ TỔNG SỐ DƯ KHÁCH HÀNG

CREATE OR REPLACE PROCEDURE dong_bo_so_du_khach_hang(
    IN p_khach_hang_id INT
)
LANGUAGE plpgsql
AS $$
BEGIN
UPDATE KhachHang kh
SET so_du_tong = (
    SELECT COALESCE(SUM(tk.so_du), 0)
    FROM TaiKhoan tk
    WHERE tk.khach_hang_id = p_khach_hang_id
)
WHERE kh.id = p_khach_hang_id;
END;
$$;


-- CHUYỂN TIỀN


CREATE OR REPLACE PROCEDURE chuyen_tien(
    IN p_ma_tk_gui VARCHAR,
    IN p_ma_tk_nhan VARCHAR,
    IN p_so_tien DECIMAL,
    IN p_noi_dung TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
v_tk_gui_id INT;
    v_tk_nhan_id INT;
    v_kh_gui_id INT;
    v_kh_nhan_id INT;
    v_so_du_gui DECIMAL(15,2);
    v_so_du_nhan DECIMAL(15,2);
BEGIN
    IF p_so_tien <= 0 THEN
        RAISE EXCEPTION 'So tien chuyen phai lon hon 0';
END IF;

SELECT id, khach_hang_id, so_du
INTO v_tk_gui_id, v_kh_gui_id, v_so_du_gui
FROM TaiKhoan
WHERE ma_tk = p_ma_tk_gui
  AND trang_thai = 'ACTIVE';

IF v_tk_gui_id IS NULL THEN
        RAISE EXCEPTION 'Tai khoan gui khong ton tai hoac bi khoa';
END IF;

SELECT id, khach_hang_id, so_du
INTO v_tk_nhan_id, v_kh_nhan_id, v_so_du_nhan
FROM TaiKhoan
WHERE ma_tk = p_ma_tk_nhan
  AND trang_thai = 'ACTIVE';

IF v_tk_nhan_id IS NULL THEN
        RAISE EXCEPTION 'Tai khoan nhan khong ton tai hoac bi khoa';
END IF;

    IF v_so_du_gui < p_so_tien THEN
        RAISE EXCEPTION 'So du khong du de chuyen tien';
END IF;

UPDATE TaiKhoan
SET so_du = so_du - p_so_tien
WHERE id = v_tk_gui_id;

UPDATE TaiKhoan
SET so_du = so_du + p_so_tien
WHERE id = v_tk_nhan_id;

INSERT INTO LichSuSoDu(tai_khoan_id, so_du_truoc, so_du_sau)
VALUES
    (v_tk_gui_id, v_so_du_gui, v_so_du_gui - p_so_tien),
    (v_tk_nhan_id, v_so_du_nhan, v_so_du_nhan + p_so_tien);

INSERT INTO GiaoDich(ma_gd, tai_khoan_id, loai_gd, so_tien, tai_khoan_doi_tac, noi_dung, trang_thai)
VALUES (
           'GD' || nextval('seq_ma_gd'),
           v_tk_gui_id,
           'CHUYEN_TIEN',
           p_so_tien,
           v_tk_nhan_id,
           p_noi_dung,
           'SUCCESS'
       );

CALL dong_bo_so_du_khach_hang(v_kh_gui_id);
CALL dong_bo_so_du_khach_hang(v_kh_nhan_id);
END;
$$;

-- RÚT TIỀN

CREATE OR REPLACE PROCEDURE rut_tien(
    IN p_ma_tk VARCHAR,
    IN p_so_tien DECIMAL
)
LANGUAGE plpgsql
AS $$
DECLARE
v_tk_id INT;
    v_kh_id INT;
    v_so_du DECIMAL(15,2);
BEGIN
    IF p_so_tien <= 0 THEN
        RAISE EXCEPTION 'So tien rut phai lon hon 0';
END IF;

SELECT id, khach_hang_id, so_du
INTO v_tk_id, v_kh_id, v_so_du
FROM TaiKhoan
WHERE ma_tk = p_ma_tk
  AND trang_thai = 'ACTIVE';

IF v_tk_id IS NULL THEN
        RAISE EXCEPTION 'Tai khoan khong ton tai hoac bi khoa';
END IF;

    IF v_so_du < p_so_tien THEN
        RAISE EXCEPTION 'So du khong du de rut tien';
END IF;

UPDATE TaiKhoan
SET so_du = so_du - p_so_tien
WHERE id = v_tk_id;

INSERT INTO LichSuSoDu(tai_khoan_id, so_du_truoc, so_du_sau)
VALUES (v_tk_id, v_so_du, v_so_du - p_so_tien);

INSERT INTO GiaoDich(ma_gd, tai_khoan_id, loai_gd, so_tien, noi_dung, trang_thai)
VALUES (
           'GD' || nextval('seq_ma_gd'),
           v_tk_id,
           'RUT_TIEN',
           p_so_tien,
           'Rut tien',
           'SUCCESS'
       );

CALL dong_bo_so_du_khach_hang(v_kh_id);
END;
$$;

-- THÔNG TIN TÀI KHOẢN

CREATE OR REPLACE PROCEDURE thong_tin_tai_khoan(
    IN p_ma_tk VARCHAR,
    OUT p_ho_ten VARCHAR,
    OUT p_so_du DECIMAL,
    OUT p_tong_giao_dich INT
)
LANGUAGE plpgsql
AS $$
BEGIN
SELECT kh.ho_ten, tk.so_du
INTO p_ho_ten, p_so_du
FROM TaiKhoan tk
         JOIN KhachHang kh ON kh.id = tk.khach_hang_id
WHERE tk.ma_tk = p_ma_tk;

IF p_ho_ten IS NULL THEN
        RAISE EXCEPTION 'Tai khoan khong ton tai';
END IF;

SELECT COUNT(gd.id)
INTO p_tong_giao_dich
FROM GiaoDich gd
         JOIN TaiKhoan tk ON tk.id = gd.tai_khoan_id
WHERE tk.ma_tk = p_ma_tk
  AND gd.trang_thai = 'SUCCESS';
END;
$$;

-- TRẢ LÃI ĐỊNH KỲ

CREATE OR REPLACE PROCEDURE tra_lai_dinh_ky(
    IN p_lai_suat DECIMAL
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_lai_suat <= 0 THEN
        RAISE EXCEPTION 'Lai suat phai lon hon 0';
END IF;

INSERT INTO GiaoDich(ma_gd, tai_khoan_id, loai_gd, so_tien, noi_dung, trang_thai)
SELECT
    'GD' || nextval('seq_ma_gd'),
    tk.id,
    'TRA_LAI',
    tk.so_du * p_lai_suat,
    'Tra lai dinh ky',
    'SUCCESS'
FROM TaiKhoan tk
WHERE tk.trang_thai = 'ACTIVE'
  AND tk.loai_tk = 'THUONG';

UPDATE TaiKhoan
SET so_du = so_du + (so_du * p_lai_suat)
WHERE trang_thai = 'ACTIVE'
  AND loai_tk = 'THUONG';

UPDATE KhachHang kh
SET so_du_tong = (
    SELECT COALESCE(SUM(tk.so_du), 0)
    FROM TaiKhoan tk
    WHERE tk.khach_hang_id = kh.id
);
END;
$$;

-- PHÂN HẠNG KHÁCH HÀNG

CREATE OR REPLACE PROCEDURE phan_hang_khach_hang()
LANGUAGE plpgsql
AS $$
BEGIN
UPDATE KhachHang
SET trang_thai =
        CASE
            WHEN so_du_tong >= 1000000000 THEN 'VIP'
            WHEN so_du_tong >= 100000000 THEN 'GOLD'
            WHEN so_du_tong >= 10000000 THEN 'SILVER'
            ELSE 'STANDARD'
            END;
END;
$$;

-- KHÓA TÀI KHOẢN NGỦ ĐÔNG

CREATE OR REPLACE PROCEDURE khoa_tk_ngu_dong(
    IN p_so_thang INT
)
LANGUAGE plpgsql
AS $$
DECLARE
v_updated_count INT;
BEGIN
    IF p_so_thang <= 0 THEN
        RAISE EXCEPTION 'So thang phai lon hon 0';
END IF;

    LOOP
UPDATE TaiKhoan
SET trang_thai = 'INACTIVE'
WHERE id IN (
    SELECT tk.id
    FROM TaiKhoan tk
    WHERE tk.trang_thai = 'ACTIVE'
      AND NOT EXISTS (
        SELECT 1
        FROM GiaoDich gd
        WHERE gd.tai_khoan_id = tk.id
          AND gd.created_at >= NOW() - (p_so_thang || ' months')::INTERVAL
    )
    LIMIT 1000
    );

GET DIAGNOSTICS v_updated_count = ROW_COUNT;

EXIT WHEN v_updated_count = 0;

        PERFORM pg_sleep(0.1);
END LOOP;
END;
$$;

-- GHI LOG LỖI

CREATE OR REPLACE PROCEDURE ghi_log_loi(
    IN p_procedure_name VARCHAR,
    IN p_error_message TEXT
)
LANGUAGE plpgsql
AS $$
BEGIN
INSERT INTO Error_Logs(procedure_name, error_message)
VALUES (p_procedure_name, p_error_message);
END;
$$;

-- GỬI TIỀN AN TOÀN

CREATE OR REPLACE PROCEDURE gui_tien_an_toan(
    IN p_ma_tk VARCHAR,
    IN p_so_tien DECIMAL
)
LANGUAGE plpgsql
AS $$
DECLARE
v_tk_id INT;
    v_kh_id INT;
    v_so_du DECIMAL(15,2);
    v_error_message TEXT;
BEGIN
    IF p_so_tien <= 0 THEN
        RAISE EXCEPTION 'So tien gui khong hop le';
END IF;

SELECT id, khach_hang_id, so_du
INTO v_tk_id, v_kh_id, v_so_du
FROM TaiKhoan
WHERE ma_tk = p_ma_tk
  AND trang_thai = 'ACTIVE';

IF v_tk_id IS NULL THEN
        RAISE EXCEPTION 'Tai khoan khong ton tai hoac bi khoa';
END IF;

UPDATE TaiKhoan
SET so_du = so_du + p_so_tien
WHERE id = v_tk_id;

INSERT INTO LichSuSoDu(tai_khoan_id, so_du_truoc, so_du_sau)
VALUES (v_tk_id, v_so_du, v_so_du + p_so_tien);

INSERT INTO GiaoDich(ma_gd, tai_khoan_id, loai_gd, so_tien, noi_dung, trang_thai)
VALUES (
           'GD' || nextval('seq_ma_gd'),
           v_tk_id,
           'GUI_TIEN',
           p_so_tien,
           'Gui tien an toan',
           'SUCCESS'
       );

CALL dong_bo_so_du_khach_hang(v_kh_id);

EXCEPTION
    WHEN OTHERS THEN
        v_error_message := SQLERRM;

CALL ghi_log_loi('gui_tien_an_toan', v_error_message);

RAISE NOTICE 'Giao dich that bai. Vui long lien he ngan hang.';
END;
$$;

-- TEST

CALL chuyen_tien('TK001', 'TK002', 5000000, 'Chuyen tien test');
CALL rut_tien('TK002', 2000000);
CALL thong_tin_tai_khoan('TK001');
CALL tra_lai_dinh_ky(0.005);
CALL phan_hang_khach_hang();
CALL gui_tien_an_toan('TK003', 10000000);
CALL gui_tien_an_toan('TK999', 1000000);

SELECT id, ma_kh, ho_ten, so_du_tong, trang_thai
FROM KhachHang;

SELECT id, ma_tk, khach_hang_id, so_du, loai_tk, trang_thai
FROM TaiKhoan;

SELECT id, ma_gd, tai_khoan_id, loai_gd, so_tien, trang_thai
FROM GiaoDich;

SELECT id, tai_khoan_id, so_du_truoc, so_du_sau
FROM LichSuSoDu;

SELECT id, procedure_name, error_message, error_time
FROM Error_Logs;
