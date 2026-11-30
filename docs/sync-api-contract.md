# Kontrak Sinkronisasi ObatSaku <-> MongoDB 7

Dokumen ini mendefinisikan kontrak antara penyimpanan terisolasi lokal (`PartitionedLocalStoreRepository`) dan klaster **MongoDB 7 Replica Set** di produksi (`docker-compose.yml`).

## 1. Pemetaan Koleksi & Partisi Lokal

| Berkas Lokal | Koleksi MongoDB 7 | Strategi Sinkronisasi |
| :--- | :--- | :--- |
| `catalog.json` | `drugs` | Upsert by `_id` (`sku` unique index) |
| `batches.json` | `batches` | Transactional FEFO decrement (`qtyRemainingBase >= needed`) + expiry guard |
| `patients.json` | `patients` | Upsert by `_id` (alergi wajib sinkron sebelum checkout) |
| `shifts.json` | `cashier_shifts` | Upsert by `_id` (`shiftCode` unique) |
| `sales.json` | `sales` | Append-only by `invoiceNo` dalam MongoDB multi-document ACID session |
| `stock_journal.jsonl` | `stock_mutations` | Append-only berurutan (`seq` unique) mempertahankan rantai `prevCrc32 -> crc32` |
| `sync_outbox.json` | `sync_outbox` | Antrean idempoten per mutasi (`PENDING -> SYNCED`) |

## 2. Alur Transaksi Produksi (Multi-Document Session)

1. Klien mobile memvalidasi transaksi secara offline terlebih dahulu (`FefoAllocator` + `SafetyPolicyEngine` + `Crc32Digest`) dan menulis partisi lokal dengan `expectedRevision` CAS.
2. Mutasi yang berhasil menambah entri `SyncOutboxRecord` dengan `revision` dan `payload` terstruktur.
3. Saat sinkronisasi ke server API / MongoDB 7 berjalan:
   - Buka `client.startSession()` + `session.startTransaction()`.
   - Verifikasi seluruh batch alokasi FEFO masih memiliki `qtyRemainingBase >= allocation.qtyBase` dan `expiryDate > businessDate`.
   - Eksekusi `updateOne` bersyarat (`$inc: { qtyRemainingBase: -qty }`) + `insertOne` ke `sales` & `stock_mutations`.
   - Commit transaksi dan tandai item `sync_outbox` sebagai `SYNCED`.
