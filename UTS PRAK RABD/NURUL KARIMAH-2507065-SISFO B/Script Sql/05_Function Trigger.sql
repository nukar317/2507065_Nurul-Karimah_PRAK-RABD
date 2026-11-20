USE electromart;

DELIMITER $$
-- A. STORED FUNCTION
-- hitung_total : Total = harga satuan x jumlah
CREATE FUNCTION hitung_total(p_harga DECIMAL(12,2), p_jumlah INT)
RETURNS DECIMAL(12,2)
DETERMINISTIC
BEGIN
    RETURN p_harga * p_jumlah;
END$$

-- hitung_diskon : diskon 10% jika total >= 1.000.000, selain itu 0
CREATE FUNCTION hitung_diskon(p_total DECIMAL(12,2))
RETURNS DECIMAL(12,2)
DETERMINISTIC
BEGIN
    IF p_total >= 1000000 THEN
        RETURN p_total * 0.10;
    ELSE
        RETURN 0;
    END IF;
END$$

-- B. TRIGGER
-- 1) validasi_penjualan : sebelum detail penjualan disimpan
CREATE TRIGGER validasi_penjualan
BEFORE INSERT ON detail_penjualan
FOR EACH ROW
BEGIN
    DECLARE v_ada  INT;
    DECLARE v_stok INT;

    -- cek produk terdaftar
    SELECT COUNT(*) INTO v_ada FROM produk WHERE id_produk = NEW.id_produk;
    IF v_ada = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Validasi gagal: produk tidak terdaftar';
    END IF;

    -- cek jumlah
    IF NEW.jumlah <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Validasi gagal: jumlah harus lebih dari 0';
    END IF;

    -- cek harga
    IF NEW.harga_satuan <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Validasi gagal: harga harus lebih dari 0';
    END IF;

    -- cek stok
    SELECT stok INTO v_stok FROM produk WHERE id_produk = NEW.id_produk;
    IF v_stok < NEW.jumlah THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Validasi gagal: stok tidak mencukupi';
    END IF;

    -- subtotal dihitung dengan function
    SET NEW.subtotal = hitung_total(NEW.harga_satuan, NEW.jumlah);
END$$

-- 2) update_stok_penjualan : setelah detail penjualan tersimpan
CREATE TRIGGER update_stok_penjualan
AFTER INSERT ON detail_penjualan
FOR EACH ROW
BEGIN
    -- kurangi stok
    UPDATE produk
    SET stok = stok - NEW.jumlah
    WHERE id_produk = NEW.id_produk;

    -- catat ke log_stok
    INSERT INTO log_stok (id_produk, jumlah_perubahan, tipe_transaksi, keterangan)
    VALUES (NEW.id_produk, -NEW.jumlah, 'KELUAR',
            CONCAT('Pengurangan stok dari ', NEW.id_penjualan));
END$$

-- 3) update_total_penjualan : memperbarui total, diskon, total bayar di penjualan
CREATE TRIGGER update_total_penjualan
AFTER INSERT ON detail_penjualan
FOR EACH ROW
BEGIN
    DECLARE v_total DECIMAL(12,2);

    SELECT SUM(subtotal) INTO v_total
    FROM detail_penjualan
    WHERE id_penjualan = NEW.id_penjualan;

    UPDATE penjualan
    SET total_harga = v_total,
        diskon      = hitung_diskon(v_total),
        total_bayar = v_total - hitung_diskon(v_total)
    WHERE id_penjualan = NEW.id_penjualan;
END$$

DELIMITER ;

SHOW TRIGGERS;

-- C. PENGUJIAN

-- Uji function langsung
SELECT hitung_total(250000, 4)  AS total,
       hitung_diskon(1000000)   AS diskon_1_juta,    -- 100.000
       hitung_diskon(999999)    AS diskon_999rb,     -- 0
       hitung_diskon(5000000)   AS diskon_5_juta;    -- 500.000

-- Stok sebelum pengujian
SELECT id_produk, stok FROM produk WHERE id_produk IN ('PRD002', 'PRD006', 'PRD007', 'PRD008');

-- ---- Uji 1 & 6 : jumlah tersedia, TIDAK memenuhi syarat diskon (5 flashdisk = 425.000)
INSERT INTO penjualan (id_penjualan, id_pelanggan, id_pegawai) VALUES ('TRX101', 'PLG002', 'PGW002');
INSERT INTO detail_penjualan (id_penjualan, id_produk, jumlah, harga_satuan, subtotal)
VALUES ('TRX101', 'PRD008', 5, 85000, 0);
SELECT * FROM penjualan WHERE id_penjualan = 'TRX101'  -- total 425.000 | diskon 0 | bayar 425.000

-- ---- Uji 5 : MEMENUHI syarat diskon (1 Headphone + 2 Mouse = 4.999.000)
INSERT INTO penjualan (id_penjualan, id_pelanggan, id_pegawai) VALUES ('TRX103', 'PLG003', 'PGW002');
INSERT INTO detail_penjualan (id_penjualan, id_produk, jumlah, harga_satuan, subtotal)
VALUES ('TRX103', 'PRD007', 1, 4499000, 0);
INSERT INTO detail_penjualan (id_penjualan, id_produk, jumlah, harga_satuan, subtotal)
VALUES ('TRX103', 'PRD002', 2, 250000, 0);
SELECT * FROM penjualan WHERE id_penjualan = 'TRX103';  -- total 4.999.000 | diskon 499.900 | bayar 4.499.100

-- ---- Uji batas diskon : tepat 1.000.000 (4 mouse)
INSERT INTO penjualan (id_penjualan, id_pelanggan, id_pegawai) VALUES ('TRX104', 'PLG004', 'PGW002');
INSERT INTO detail_penjualan (id_penjualan, id_produk, jumlah, harga_satuan, subtotal)
VALUES ('TRX104', 'PRD002', 4, 250000, 0);
SELECT * FROM penjualan WHERE id_penjualan = 'TRX104'; -- total 1.000.000 | diskon 100.000 | bayar 900.000

-- ---- Uji tidak valid : header kosong khusus untuk percobaan yang ditolak
INSERT INTO penjualan (id_penjualan, id_pelanggan, id_pegawai) VALUES ('TRX102', 'PLG001', 'PGW002');

-- Uji 2 : jumlah melebihi stok (Smart TV stok 2, beli 5) -> DITOLAK
INSERT INTO detail_penjualan (id_penjualan, id_produk, jumlah, harga_satuan, subtotal)
VALUES ('TRX102', 'PRD006', 5, 8500000, 0);
-- ERROR 1644: Validasi gagal: stok tidak mencukupi

-- Uji 3a : jumlah nol -> DITOLAK
INSERT INTO detail_penjualan (id_penjualan, id_produk, jumlah, harga_satuan, subtotal)
VALUES ('TRX102', 'PRD002', 0, 250000, 0);
-- ERROR 1644: Validasi gagal: jumlah harus lebih dari 0

-- Uji 3b : jumlah negatif -> DITOLAK
INSERT INTO detail_penjualan (id_penjualan, id_produk, jumlah, harga_satuan, subtotal)
VALUES ('TRX102', 'PRD002', -3, 250000, 0);
-- ERROR 1644: Validasi gagal: jumlah harus lebih dari 0

-- Uji 4 : produk tidak terdaftar -> DITOLAK
INSERT INTO detail_penjualan (id_penjualan, id_produk, jumlah, harga_satuan, subtotal)
VALUES ('TRX102', 'PRD999', 1, 100000, 0);
-- ERROR 1644: Validasi gagal: produk tidak terdaftar

-- Uji harga tidak valid -> DITOLAK
INSERT INTO detail_penjualan (id_penjualan, id_produk, jumlah, harga_satuan, subtotal)
VALUES ('TRX102', 'PRD002', 1, 0, 0);
-- ERROR 1644: Validasi gagal: harga harus lebih dari 0

-- Bukti transaksi tidak valid tidak tersimpan
SELECT COUNT(*) AS jumlah_detail_trx102 FROM detail_penjualan WHERE id_penjualan = 'TRX102';   -- 0
DELETE FROM penjualan WHERE id_penjualan = 'TRX102';

-- ---- Bukti stok berkurang otomatis
SELECT id_produk, nama_produk, stok FROM produk
WHERE id_produk IN ('PRD002', 'PRD006', 'PRD007', 'PRD008');
-- PRD008 berkurang 5, PRD007 berkurang 1, PRD002 berkurang 6, PRD006 tetap

-- ---- Bukti log_stok tercatat otomatis (id_log 13 ke atas)
SELECT * FROM log_stok WHERE id_log > 12;
