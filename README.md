# ObatSaku

Aplikasi mobile Flutter untuk kasir dan pengelolaan stok apotek rakyat serta toko obat berizin skala UMKM. Sistem ini memotong stok per batch memakai urutan First-Expired-First-Out (FEFO), memblokir penjualan obat yang melewati tanggal kedaluwarsa, memeriksa kecocokan alergi pasien serta nomor resep obat keras, dan mencatat setiap mutasi ke jurnal stok berantai CRC32.

## Fitur Utama

- **Alokasi FEFO Otomatis & Blokir Kedaluwarsa**: Penjualan memilih batch aktif non-expired dengan tanggal ED paling awal terlebih dahulu, memecah pemotongan lintas batch saat satu batch habis, dan menghitung HPP serta margin kotor aktual per batch. Batch dengan `expiryDate <= today` terkunci dan hanya dapat dihapusbukukan melalui pemusnahan oleh Apoteker.
- **Konversi Multi-Satuan**: Penerimaan faktur PBF dan penjualan kasir mendukung satuan dasar (`tablet`, `kaplet`, `botol`, `lembar`), kemasan (`strip`, `amplop`), dan `box` dengan harga bertingkat serta konversi presisi ke satuan dasar.
- **Gerbang Keselamatan Farmasi**: Obat golongan `OBAT_KERAS` mewajibkan nomor resep dan nama dokter (minimal 3 karakter). Jika profil pasien memiliki kecocokan kata kunci alergi terhadap isi keranjang, transaksi tertolak sampai sesi `APOTEKER_ADMIN` memasukkan alasan override klinis yang tercatat langsung di jurnal stok.
- **Shift Kasir & Kontrol Akses PIN**: PIN Kasir dan PIN Apoteker/Admin di-hash memakai PBKDF2-HMAC-SHA256 (`12.000` iterasi + salt 16-byte) dengan rate limiter persisten (lockout setelah 5 kali salah berturut-turut dan backoff eksponensial). Penutupan shift memeriksa selisih laci kasir dan mewajibkan catatan selisih saat nominal fisik berbeda.
- **Partisi Lokal Terisolasi & Blueprint MongoDB 7**: Penyimpanan lokal membagi tabel ke berkas terpisah dengan exclusive file lock, atomic rename, optimistic revision CAS, dan `stock_journal.jsonl` berantai checksum CRC32. Untuk kebutuhan produksi multi-perangkat, tersedia konfigurasi `docker-compose.yml` (`mongo:7` replica set), validator `$jsonSchema` serta compound index FEFO di `db/mongo-init.js`, dan kontrak sinkronisasi di [docs/sync-api-contract.md](docs/sync-api-contract.md).

## Desain & Arsitektur FigCraft

File desain utama tersedia di [docs/design/design.figcraft](docs/design/design.figcraft).

| Arsitektur & Model DB 3 Level | Design System | Alur UX & Layar Mobile |
| :---: | :---: | :---: |
| ![Arsitektur dan ERD ObatSaku](docs/design/01-arsitektur-erd.png) | ![Design System ObatSaku](docs/design/02-design-system.png) | ![Mockup Layar ObatSaku](docs/design/03-screens.png) |

## Menjalankan Secara Lokal (Offline Sandbox)

1. Pastikan Flutter SDK (`Dart ^3.12.1`) terpasang. Data demo tersimpan otomatis di folder `.obatsaku_local_store` pada direktori aplikasi lokal pengguna.
2. Untuk verifikasi statis dan seluruh rangkaian uji unit, penyimpanan, dan aksesibilitas secara offline:

```powershell
$env:APPDATA = $env:TEMP
$env:LOCALAPPDATA = $env:TEMP
$env:PUB_CACHE = "$PWD\.pub-cache"

"C:\Program Files\flutter\bin\cache\dart-sdk\bin\dart.exe" --suppress-analytics analyze
flutter test --no-pub --suppress-analytics
```

Kredensial PIN simulasi bawaan (hanya tampil di banner mode debug):
- PIN Kasir: `1122`
- PIN Apoteker / Admin: `135790`

## Menjalankan Blueprint MongoDB 7 (Produksi / Docker)

Salin berkas contoh environment lalu jalankan kontainer MongoDB 7 replica set:

```bash
cp .env.example .env
# Ubah nilai MONGO_ROOT_PASSWORD dan MONGODB_URI di .env
docker compose up -d
```

Skrip inisialisasi di [db/mongo-init.js](db/mongo-init.js) membuat koleksi `drugs`, `batches`, `patients`, `cashier_shifts`, `sales`, `stock_mutations`, dan `sync_outbox` beserta validator `$jsonSchema`, indeks unik `sku`, `invoiceNo`, `shiftCode`, `{ drugId: 1, batchNo: 1 }`, dan compound index FEFO `{ drugId: 1, status: 1, expiryDate: 1, receivedAt: 1 }`.

## Status Pengujian

- `dart analyze`: `No issues found!`
- `flutter test --no-pub --suppress-analytics`: `22/22` tes lulus, meliputi vektor SHA-256/PBKDF2/CRC32, pemecahan batch FEFO, blokir ED hari ini/lampau, konversi box/strip/tablet, gerbang resep Obat Keras dan alergi pasien, lockout PIN persisten pasca-restart, deteksi manipulasi/pemotongan `stock_journal.jsonl`, konkurensi paralel, `NavigationRail` tablet (`800x600`), pedoman WCAG Light/Dark di 4 tab dan dialog PIN, serta tata letak skala teks `1.6x` pada `375px` dan lanskap `667x375`.
