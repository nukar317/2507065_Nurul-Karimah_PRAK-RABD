USE electromart;

-- =====================================================================
-- A. PEMBUATAN VIEW
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) View_Produk  -> VIEW DARI SATU TABEL
--    Menampilkan info produk tanpa angka stok internal (diganti status).
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW View_Produk AS
SELECT id_produk,
       nama_produk,
       kategori,
       harga,
       CASE
           WHEN stok = 0  THEN 'Habis'
           WHEN stok < 5  THEN 'Terbatas'
           ELSE 'Tersedia'
       END AS status_stok
FROM produk;

-- ---------------------------------------------------------------------
-- 2) View_Transaksi  -> VIEW DENGAN JOIN (3 tabel)
--    Informasi transaksi beserta nama pelanggan dan nama kasir.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW View_Transaksi AS
SELECT p.id_penjualan,
       p.tanggal,
       pl.id_pelanggan,
       pl.nama_pelanggan,
       pg.nama_pegawai AS kasir,
       p.total_harga,
       p.diskon,
       p.total_bayar
FROM penjualan p
JOIN pelanggan pl ON p.id_pelanggan = pl.id_pelanggan
JOIN pegawai   pg ON p.id_pegawai   = pg.id_pegawai;

-- ---------------------------------------------------------------------
-- 3) View_Laporan_Penjualan -> VIEW AGREGASI (COUNT, SUM, GROUP BY) + JOIN
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW View_Laporan_Penjualan AS
SELECT DATE_FORMAT(p.tanggal, '%Y-%m')   AS periode,
       pr.kategori                       AS kategori,
       COUNT(DISTINCT p.id_penjualan)    AS jumlah_transaksi,
       SUM(d.jumlah)                     AS total_unit_terjual,
       SUM(d.subtotal)                   AS total_penjualan
FROM penjualan p
JOIN detail_penjualan d ON p.id_penjualan = d.id_penjualan
JOIN produk pr          ON d.id_produk    = pr.id_produk
GROUP BY DATE_FORMAT(p.tanggal, '%Y-%m'), pr.kategori;

-- ---------------------------------------------------------------------
-- 4) View_Stok_Rendah -> produk dengan stok di bawah batas (< 5 unit)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW View_Stok_Rendah AS
SELECT id_produk,
       nama_produk,
       kategori,
       stok
FROM produk
WHERE stok < 5;

-- ---------------------------------------------------------------------
-- 5) View_Produk_Aksesoris -> VIEW UPDATABLE + WITH CHECK OPTION
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW View_Produk_Aksesoris AS
SELECT id_produk, nama_produk, kategori, harga, stok
FROM produk
WHERE kategori = 'Aksesoris'
WITH CHECK OPTION;

-- Cek daftar view yang sudah dibuat
SHOW FULL TABLES WHERE Table_type = 'VIEW';

-- =====================================================================
-- B. PENGUJIAN VIEW (SELECT)
-- =====================================================================

-- Uji View_Produk (satu tabel)
SELECT * FROM View_Produk;
SELECT * FROM View_Produk WHERE kategori = 'Aksesoris';

-- Uji View_Transaksi (hasil JOIN: nama pelanggan & kasir muncul)
SELECT * FROM View_Transaksi ORDER BY tanggal;
SELECT * FROM View_Transaksi WHERE nama_pelanggan = 'Budi Santoso';

-- Uji View_Laporan_Penjualan (hasil agregasi)
SELECT * FROM View_Laporan_Penjualan ORDER BY periode, kategori;
-- Filter periode tertentu
SELECT * FROM View_Laporan_Penjualan WHERE periode = '2026-11';
-- Filter kategori tertentu
SELECT * FROM View_Laporan_Penjualan WHERE kategori = 'Aksesoris';
-- Total penjualan keseluruhan per periode
SELECT periode,
       SUM(total_penjualan) AS total_penjualan_bulan
FROM View_Laporan_Penjualan
GROUP BY periode;

-- Uji View_Stok_Rendah (data awal: PRD003=3, PRD006=2, PRD009=4)
SELECT * FROM View_Stok_Rendah ORDER BY stok;

-- Bukti view mengikuti perubahan data tabel dasar:
-- naikkan stok PRD003 -> hilang dari View_Stok_Rendah, lalu kembalikan
UPDATE produk SET stok = 20 WHERE id_produk = 'PRD003';
SELECT * FROM View_Stok_Rendah;          -- PRD003 tidak muncul
UPDATE produk SET stok = 3  WHERE id_produk = 'PRD003';
SELECT * FROM View_Stok_Rendah;          -- PRD003 muncul lagi

-- =====================================================================
-- C. PENGUJIAN WITH CHECK OPTION (View_Produk_Aksesoris)
-- =====================================================================

-- Uji 1 : update yang MASIH memenuhi kondisi view -> BERHASIL
UPDATE View_Produk_Aksesoris SET harga = 260000 WHERE id_produk = 'PRD002';
SELECT id_produk, nama_produk, harga FROM View_Produk_Aksesoris WHERE id_produk = 'PRD002';

-- Uji 2 : update yang membuat baris KELUAR dari kondisi view -> DITOLAK
UPDATE View_Produk_Aksesoris SET kategori = 'Laptop' WHERE id_produk = 'PRD002';
-- ERROR 1369: CHECK OPTION failed 'electromart.View_Produk_Aksesoris'

-- Uji 3 : insert produk kategori selain Aksesoris -> DITOLAK
INSERT INTO View_Produk_Aksesoris (id_produk, nama_produk, kategori, harga, stok)
VALUES ('PRD011', 'Laptop Percobaan', 'Laptop', 9000000, 5);
-- ERROR 1369: CHECK OPTION failed 'electromart.View_Produk_Aksesoris'

-- Uji 4 : insert produk kategori Aksesoris -> BERHASIL
INSERT INTO View_Produk_Aksesoris (id_produk, nama_produk, kategori, harga, stok)
VALUES ('PRD011', 'Mousepad Gaming', 'Aksesoris', 75000, 30);
SELECT * FROM produk WHERE id_produk = 'PRD011';

-- Bersihkan data uji & kembalikan harga semula agar dataset tetap bersih
DELETE FROM produk WHERE id_produk = 'PRD011';
UPDATE produk SET harga = 250000 WHERE id_produk = 'PRD002';

-- =====================================================================
-- D. DROP VIEW (bukti pengelolaan view)
--    Memakai view sementara supaya 5 view utama tetap utuh.
-- =====================================================================
CREATE OR REPLACE VIEW View_Produk_Mahal AS
SELECT id_produk, nama_produk, harga
FROM produk
WHERE harga >= 10000000;

SELECT * FROM View_Produk_Mahal;

DROP VIEW View_Produk_Mahal;

-- Bukti view sudah terhapus (akan error: table doesn't exist)
-- SELECT * FROM View_Produk_Mahal;
SHOW FULL TABLES WHERE Table_type = 'VIEW';

-- =====================================================================
-- E. (OPSIONAL) INTEGRASI DENGAN HAK AKSES 
-- =====================================================================
-- 1) Cek versi (role butuh MySQL 8.0 ke atas)
SELECT VERSION();

-- 2) Buat role
CREATE ROLE IF NOT EXISTS 'role_admin', 'role_penjualan', 'role_gudang', 'role_manajer';

-- 3) Ulangi GRANT untuk view
GRANT SELECT ON electromart.View_Produk TO 'role_manajer';
GRANT SELECT ON electromart.View_Transaksi TO 'role_manajer';
GRANT SELECT ON electromart.View_Laporan_Penjualan TO 'role_manajer';
GRANT SELECT ON electromart.View_Stok_Rendah TO 'role_manajer';
GRANT SELECT ON electromart.View_Stok_Rendah TO 'role_gudang';

-- 4) Cek hasilnya
SHOW GRANTS FOR 'role_manajer';
