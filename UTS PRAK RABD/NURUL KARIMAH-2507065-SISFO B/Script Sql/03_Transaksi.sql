USE electromart;

-- Kondisi awal
SELECT id_produk, nama_produk, stok FROM produk
WHERE id_produk IN ('PRD001', 'PRD002', 'PRD006', 'PRD007', 'PRD010');

-- =====================================================================
-- SKENARIO A : Transaksi BERHASIL (COMMIT)
-- PLG001 membeli 1 Laptop (PRD001) dan 2 Mouse (PRD002)
-- =====================================================================
START TRANSACTION;

INSERT INTO penjualan (id_penjualan, tanggal, id_pelanggan, id_pegawai)
VALUES ('TRX005', '2026-11-10 09:30:00', 'PLG001', 'PGW002');

SAVEPOINT sp_header;

INSERT INTO detail_penjualan (id_penjualan, id_produk, jumlah, harga_satuan, subtotal)
VALUES ('TRX005', 'PRD001', 1, 14500000, 14500000);
UPDATE produk SET stok = stok - 1 WHERE id_produk = 'PRD001';
INSERT INTO log_stok (id_produk, jumlah_perubahan, tipe_transaksi, keterangan, tanggal)
VALUES ('PRD001', -1, 'KELUAR', 'Pengurangan stok dari TRX005', '2026-11-10 09:30:00');

INSERT INTO detail_penjualan (id_penjualan, id_produk, jumlah, harga_satuan, subtotal)
VALUES ('TRX005', 'PRD002', 2, 250000, 500000);
UPDATE produk SET stok = stok - 2 WHERE id_produk = 'PRD002';
INSERT INTO log_stok (id_produk, jumlah_perubahan, tipe_transaksi, keterangan, tanggal)
VALUES ('PRD002', -2, 'KELUAR', 'Pengurangan stok dari TRX005', '2026-11-10 09:30:00');

-- Total = 15.000.000 | diskon 10% = 1.500.000 | bayar = 13.500.000
UPDATE penjualan
SET total_harga = 15000000, diskon = 1500000, total_bayar = 13500000
WHERE id_penjualan = 'TRX005';

RELEASE SAVEPOINT sp_header;
COMMIT;

-- Bukti transaksi berhasil
SELECT * FROM penjualan WHERE id_penjualan = 'TRX005';
SELECT * FROM detail_penjualan WHERE id_penjualan = 'TRX005';
SELECT id_produk, stok FROM produk WHERE id_produk IN ('PRD001', 'PRD002');  -- 14 dan 48
SELECT * FROM log_stok WHERE keterangan LIKE '%TRX005%';

-- =====================================================================
-- SKENARIO B : Transaksi GAGAL (ROLLBACK)
-- PLG002 membeli 5 Smart TV (PRD006), padahal stok hanya 2
-- =====================================================================
START TRANSACTION;

INSERT INTO penjualan (id_penjualan, tanggal, id_pelanggan, id_pegawai)
VALUES ('TRX006', '2026-11-10 11:00:00', 'PLG002', 'PGW002');

INSERT INTO detail_penjualan (id_penjualan, id_produk, jumlah, harga_satuan, subtotal)
VALUES ('TRX006', 'PRD006', 5, 8500000, 42500000);

UPDATE produk SET stok = stok - 5 WHERE id_produk = 'PRD006';

-- Stok menjadi -3 (tidak valid, karena stok hanya 2)
SELECT id_produk, stok FROM produk WHERE id_produk = 'PRD006';

ROLLBACK;   -- semua perubahan dibatalkan

-- Bukti pembatalan
SELECT * FROM penjualan WHERE id_penjualan = 'TRX006';         -- 0 baris
SELECT * FROM detail_penjualan WHERE id_penjualan = 'TRX006';   -- 0 baris
SELECT id_produk, stok FROM produk WHERE id_produk = 'PRD006';  -- kembali 2

-- =====================================================================
-- SKENARIO C : Pembatalan SEBAGIAN (SAVEPOINT + ROLLBACK TO SAVEPOINT)
-- PLG003 membeli Headphone (PRD007); penambahan Webcam (PRD010) dibatalkan
-- =====================================================================
START TRANSACTION;

INSERT INTO penjualan (id_penjualan, tanggal, id_pelanggan, id_pegawai)
VALUES ('TRX007', '2026-11-10 13:15:00', 'PLG003', 'PGW002');

-- Item 1 : Headphone (dipertahankan)
INSERT INTO detail_penjualan (id_penjualan, id_produk, jumlah, harga_satuan, subtotal)
VALUES ('TRX007', 'PRD007', 1, 4499000, 4499000);
UPDATE produk SET stok = stok - 1 WHERE id_produk = 'PRD007';
INSERT INTO log_stok (id_produk, jumlah_perubahan, tipe_transaksi, keterangan, tanggal)
VALUES ('PRD007', -1, 'KELUAR', 'Pengurangan stok dari TRX007', '2026-11-10 13:15:00');

SAVEPOINT sp_tambahan;

-- Item 2 : Webcam (akan dibatalkan)
INSERT INTO detail_penjualan (id_penjualan, id_produk, jumlah, harga_satuan, subtotal)
VALUES ('TRX007', 'PRD010', 2, 950000, 1900000);
UPDATE produk SET stok = stok - 2 WHERE id_produk = 'PRD010';
INSERT INTO log_stok (id_produk, jumlah_perubahan, tipe_transaksi, keterangan, tanggal)
VALUES ('PRD010', -2, 'KELUAR', 'Pengurangan stok dari TRX007', '2026-11-10 13:15:00');

SELECT id_produk, stok FROM produk WHERE id_produk = 'PRD010';   -- 23 (sementara)

ROLLBACK TO SAVEPOINT sp_tambahan;  -- hanya item Webcam yang dibatalkan

SELECT id_produk, stok FROM produk WHERE id_produk = 'PRD010';  -- kembali 25
SELECT * FROM detail_penjualan WHERE id_penjualan = 'TRX007';   -- hanya PRD007

-- Total = 4.499.000 | diskon 10% = 449.900 | bayar = 4.049.100
UPDATE penjualan
SET total_harga = 4499000, diskon = 449900, total_bayar = 4049100
WHERE id_penjualan = 'TRX007';

COMMIT;   -- item Headphone tetap disimpan

-- Bukti akhir
SELECT * FROM penjualan WHERE id_penjualan = 'TRX007';
SELECT * FROM detail_penjualan WHERE id_penjualan = 'TRX007';             -- 1 baris
SELECT id_produk, stok FROM produk WHERE id_produk IN ('PRD007', 'PRD010');   -- 11 dan 25
SELECT * FROM log_stok WHERE keterangan LIKE '%TRX007%';                    -- hanya PRD007

SELECT * FROM penjualan ORDER BY tanggal;
