USE electromart;
DELIMITER $$

-- 1. Menampilkan seluruh data produk
CREATE PROCEDURE SP_Tampil_Produk()
BEGIN
    SELECT id_produk, nama_produk, kategori, harga, stok
    FROM   produk
    ORDER  BY id_produk;
END$$

-- 2. Menambahkan produk baru menggunakan parameter
CREATE PROCEDURE SP_Tambah_Produk(
    IN p_id_produk   VARCHAR(10),
    IN p_nama_produk VARCHAR(100),
    IN p_kategori    VARCHAR(50),
    IN p_harga       DECIMAL(12,2),
    IN p_stok        INT
)
BEGIN
    IF p_harga IS NULL OR p_harga <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Harga produk harus lebih dari nol';
    END IF;
    IF p_stok IS NULL OR p_stok < 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Stok tidak boleh negatif';
    END IF;

    INSERT INTO produk (id_produk, nama_produk, kategori, harga, stok)
    VALUES (p_id_produk, p_nama_produk, p_kategori, p_harga, p_stok);

    -- Stok awal produk baru dicatat di log_stok
    IF p_stok > 0 THEN
        INSERT INTO log_stok (id_produk, jumlah_perubahan, tipe_transaksi, keterangan)
        VALUES (p_id_produk, p_stok, 'MASUK', 'Stok awal produk baru');
    END IF;
END$$

-- 3. Mengubah harga produk berdasarkan ID produk dan harga baru
CREATE PROCEDURE SP_Ubah_Harga(
    IN p_id_produk   VARCHAR(10),
    IN p_harga_baru  DECIMAL(12,2)
)
BEGIN
    IF p_harga_baru IS NULL OR p_harga_baru <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Harga baru harus lebih dari nol';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM produk WHERE id_produk = p_id_produk) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Produk tidak ditemukan';
    END IF;

    UPDATE produk SET harga = p_harga_baru WHERE id_produk = p_id_produk;
END$$

-- Procedure tambahan hanya untuk demonstrasi DROP PROCEDURE
CREATE PROCEDURE SP_Cari_Produk_Kategori(IN p_kategori VARCHAR(50))
BEGIN
    SELECT id_produk, nama_produk, harga, stok FROM produk WHERE kategori = p_kategori;
END$$

DELIMITER ;

-- ------------------------------ PENGUJIAN ----------------------------
-- Daftar procedure
SHOW PROCEDURE STATUS WHERE Db = 'electromart';

-- SP_Tampil_Produk
CALL SP_Tampil_Produk();

-- SP_Tambah_Produk (2 data berbeda)
CALL SP_Tambah_Produk('PRD011', 'Mousepad Gaming Razer', 'Aksesoris', 150000, 20);
CALL SP_Tambah_Produk('PRD012', 'Speaker JBL Flip 6', 'Audio', 1800000, 6);
CALL SP_Tampil_Produk();
SELECT * FROM log_stok WHERE id_produk IN ('PRD011','PRD012');   -- bukti log stok awal

-- SP_Ubah_Harga (2 data berbeda): bukti perubahan data
SELECT id_produk, nama_produk, harga AS harga_sebelum FROM produk WHERE id_produk IN ('PRD011','PRD001');
CALL SP_Ubah_Harga('PRD011', 175000);
CALL SP_Ubah_Harga('PRD001', 14000000);
SELECT id_produk, nama_produk, harga AS harga_sesudah FROM produk WHERE id_produk IN ('PRD011','PRD001');

-- Pengujian input tidak valid (harus DITOLAK)
CALL uji_sql('Tambah produk dengan ID yang sudah ada', "CALL SP_Tambah_Produk('PRD001','Duplikat','Laptop',1000000,1)");
CALL uji_sql('Tambah produk harga nol',                "CALL SP_Tambah_Produk('PRD013','Tanpa Harga','Audio',0,1)");
CALL uji_sql('Ubah harga produk tidak terdaftar',      "CALL SP_Ubah_Harga('PRD999', 100000)");
CALL uji_sql('Ubah harga menjadi negatif',             "CALL SP_Ubah_Harga('PRD002', -5)");

-- DROP PROCEDURE sebagai bukti pengelolaan procedure
CALL SP_Cari_Produk_Kategori('Aksesoris');
DROP PROCEDURE SP_Cari_Produk_Kategori;
SHOW PROCEDURE STATUS WHERE Db = 'electromart' AND Name = 'SP_Cari_Produk_Kategori';  -- kosong = sudah terhapus


