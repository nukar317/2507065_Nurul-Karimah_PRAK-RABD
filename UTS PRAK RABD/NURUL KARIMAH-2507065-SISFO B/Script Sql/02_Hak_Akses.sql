 1. CREATE ROLE (role = kelompok hak akses, tidak bisa login)
--    + akun pengguna (LOGIN) untuk setiap role.  GANTI password sebelum dipakai nyata.
DO $$
DECLARE r TEXT;
BEGIN
    FOREACH r IN ARRAY ARRAY['role_admin','role_penjualan','role_gudang','role_manajer'] LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
            EXECUTE format('CREATE ROLE %I NOLOGIN', r);
        END IF;
    END LOOP;

    FOREACH r IN ARRAY ARRAY['user_admin','user_penjualan','user_gudang','user_manajer'] LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
            EXECUTE format('CREATE ROLE %I LOGIN PASSWORD %L', r, 'ElectroMart#2026');
        END IF;
    END LOOP;
END $$;

-- 2. HUBUNGKAN PENGGUNA DENGAN ROLE
GRANT role_admin     TO user_admin;
GRANT role_penjualan TO user_penjualan;
GRANT role_gudang    TO user_gudang;
GRANT role_manajer   TO user_manajer;

-- 3. BERSIHKAN HAK LAMA (agar skrip bisa diulang) lalu cabut dari PUBLIC
REVOKE ALL ON ALL TABLES    IN SCHEMA public FROM PUBLIC;
REVOKE ALL ON ALL TABLES    IN SCHEMA public FROM role_admin, role_penjualan, role_gudang, role_manajer;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM role_admin, role_penjualan, role_gudang, role_manajer;

-- 4. GRANT sesuai Principle of Least Privilege
GRANT USAGE ON SCHEMA public TO role_penjualan, role_gudang, role_manajer;

-- role_admin : mengelola seluruh objek dan data
GRANT USAGE, CREATE ON SCHEMA public TO role_admin;
GRANT ALL PRIVILEGES ON ALL TABLES    IN SCHEMA public TO role_admin;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO role_admin;

-- role_penjualan : lihat produk & pelanggan, input transaksi
GRANT SELECT         ON produk, pelanggan               TO role_penjualan;
GRANT SELECT, INSERT ON penjualan, detail_penjualan     TO role_penjualan;

-- role_gudang : lihat produk, perbarui STOK saja (hak level kolom)
GRANT SELECT         ON produk TO role_gudang;
GRANT UPDATE (stok)  ON produk TO role_gudang;
GRANT SELECT, INSERT ON log_stok TO role_gudang;

-- role_manajer : lihat produk dan data penjualan (laporan)
GRANT SELECT ON produk, penjualan, detail_penjualan TO role_manajer;

-- Sequence untuk kolom identity (id_detail & id_log)
DO $$
BEGIN
    EXECUTE format('GRANT USAGE ON SEQUENCE %s TO role_penjualan', pg_get_serial_sequence('detail_penjualan','id_detail'));
    EXECUTE format('GRANT USAGE ON SEQUENCE %s TO role_gudang',    pg_get_serial_sequence('log_stok','id_log'));
END $$;

-- 5. DEMONSTRASI REVOKE
--    Hak yang SENGAJA terlanjur diberikan, lalu dicabut.
GRANT UPDATE ON produk  TO role_penjualan; -- terlalu longgar
GRANT SELECT ON log_stok TO role_penjualan;  -- log stok seharusnya dibatasi
REVOKE UPDATE ON produk  FROM role_penjualan;
REVOKE ALL    ON log_stok FROM role_penjualan;

-- 6. DAFTAR HAK AKSES (bukti konfigurasi)
SELECT grantee, table_name, string_agg(privilege_type, ', ' ORDER BY privilege_type) AS hak_tabel
FROM   information_schema.role_table_grants
WHERE  table_schema = 'public' AND grantee LIKE 'role\_%'
GROUP  BY grantee, table_name
ORDER  BY grantee, table_name;

SELECT grantee, table_name, column_name, privilege_type
FROM   information_schema.column_privileges
WHERE  table_schema = 'public' AND grantee = 'role_gudang' AND privilege_type = 'UPDATE';

-- 7. FUNGSI BANTU PENGUJIAN
--    Menjalankan perintah SEBAGAI pengguna tertentu. Perubahan data dibatalkan
--    otomatis, sehingga tabel tidak berubah oleh pengujian.
CREATE OR REPLACE FUNCTION uji_akses(p_user TEXT, p_sql TEXT) RETURNS TEXT
LANGUAGE plpgsql AS $$
DECLARE hasil TEXT;
BEGIN
    EXECUTE format('SET LOCAL ROLE %I', p_user);
    BEGIN
        EXECUTE p_sql;
        hasil := 'BERHASIL';
        RAISE EXCEPTION 'batalkan perubahan uji' USING ERRCODE = 'U0001';
    EXCEPTION
        WHEN SQLSTATE 'U0001'      THEN NULL;
        WHEN insufficient_privilege THEN hasil := 'DITOLAK';
        WHEN OTHERS                THEN hasil := 'ERROR: ' || SQLERRM;
    END;
    RESET ROLE;
    RETURN hasil;
END $$;

-- 8. PENGUJIAN HAK AKSES (hasil harus SESUAI harapan semua)
SELECT no, pengguna, perintah, harapan, hasil,
       CASE WHEN hasil = harapan THEN 'SESUAI' ELSE 'TIDAK SESUAI' END AS status
FROM (
    SELECT t.no, t.pengguna, t.perintah, t.harapan,
           uji_akses(t.pengguna, t.perintah) AS hasil
    FROM (VALUES
        ( 1,'user_penjualan','SELECT * FROM produk','BERHASIL'),
        ( 2,'user_penjualan','SELECT * FROM pelanggan','BERHASIL'),
        ( 3,'user_penjualan','INSERT INTO penjualan (id_penjualan, id_pelanggan, id_pegawai) VALUES (''TRX999'',''PLG001'',''PGW002'')','BERHASIL'),
        ( 4,'user_penjualan','ALTER TABLE produk ADD COLUMN garansi INT','DITOLAK'),
        ( 5,'user_penjualan','SELECT * FROM log_stok','DITOLAK'),
        ( 6,'user_penjualan','UPDATE produk SET harga = 1','DITOLAK'),
        ( 7,'user_penjualan','UPDATE produk SET stok = stok - 1','DITOLAK'),
        ( 8,'user_penjualan','DELETE FROM penjualan','DITOLAK'),
        ( 9,'user_gudang','SELECT * FROM produk','BERHASIL'),
        (10,'user_gudang','UPDATE produk SET stok = stok + 5 WHERE id_produk = ''PRD001''','BERHASIL'),
        (11,'user_gudang','UPDATE produk SET harga = harga WHERE id_produk = ''PRD001''','DITOLAK'),
        (12,'user_gudang','SELECT * FROM penjualan','DITOLAK'),
        (13,'user_manajer','SELECT * FROM penjualan','BERHASIL'),
        (14,'user_manajer','SELECT * FROM produk','BERHASIL'),
        (15,'user_manajer','INSERT INTO produk VALUES (''PRD999'',''Uji'',''Uji'',1,1)','DITOLAK'),
        (16,'user_manajer','UPDATE produk SET stok = 0','DITOLAK'),
        (17,'user_admin','SELECT * FROM log_stok','BERHASIL'),
        (18,'user_admin','SELECT * FROM pegawai','BERHASIL')
    ) AS t(no, pengguna, perintah, harapan)
) x
ORDER BY no;
