 1. SINGLE-COLUMN INDEX
-- Kebutuhan: pencarian produk berdasarkan kategori
 
CREATE INDEX IF NOT EXISTS idx_produk_kategori
    ON produk (kategori);

-- Kebutuhan: pencarian transaksi berdasarkan tanggal
CREATE INDEX IF NOT EXISTS idx_penjualan_tanggal
    ON penjualan (tanggal);

-- 2. COMPOSITE INDEX
-- Kebutuhan: pencarian transaksi berdasarkan pelanggan DAN tanggal
CREATE INDEX IF NOT EXISTS idx_penjualan_pelanggan_tanggal
    ON penjualan (id_pelanggan, tanggal);

-- 3. PERIKSA INDEKS MENGGUNAKAN KATALOG SISTEM pg_indexes
SELECT tablename, indexname, indexdef
FROM   pg_indexes
WHERE  schemaname = 'public'
  AND  tablename IN ('produk', 'penjualan')
ORDER  BY tablename, indexname;

-- 4. BUKTI INDEKS DIPAKAI (EXPLAIN)
-- Dataset kecil membuat PostgreSQL biasanya memilih Seq Scan.
-- enable_seqscan = off dipakai HANYA untuk demonstrasi agar terlihat
-- bahwa indeks tersedia dan dapat digunakan planner.
ANALYZE produk;
ANALYZE penjualan;

SET enable_seqscan = off;

EXPLAIN SELECT * FROM produk
WHERE  kategori = 'Aksesoris';

EXPLAIN SELECT * FROM penjualan
WHERE  tanggal BETWEEN '2026-11-01' AND '2026-11-05 23:59:59';

EXPLAIN SELECT * FROM penjualan
WHERE  id_pelanggan = 'PLG001'
  AND  tanggal >= '2026-11-01';

RESET enable_seqscan;   -- kembalikan ke default setelah demonstrasi




