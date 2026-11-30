import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_app/data/pharmacy_store_repository.dart';
import 'package:umkm_app/domain/models.dart';
import 'package:umkm_app/domain/security.dart';
import 'package:umkm_app/domain/seed_data.dart';
import 'package:umkm_app/state/pharmacy_controller.dart';

void main() {
  DateTime fixedClock() => DateTime(2026, 11, 30, 10, 30);

  Future<PharmacyController> createInMemoryController({
    DateTime Function()? clock,
  }) async {
    final store = InMemoryPharmacyStore();
    final controller = PharmacyController(
      repository: store,
      clock: clock ?? fixedClock,
    );
    await controller.init();
    return controller;
  }

  group('Kripto & CRC32 Integrity Vectors', () {
    test('SHA-256 & CRC32 menghasilkan digest standar deterministik', () {
      expect(
        PinSecurityService.sha256Hex('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(Crc32Digest.computeHex('123456789'), 'CBF43926');
    });

    test('PBKDF2-HMAC-SHA256 memverifikasi PIN benar dan menolak PIN salah', () {
      final salt = PinSecurityService.generateSaltHex();
      final hash = PinSecurityService.hashPin('135790', salt);
      expect(PinSecurityService.verifyPin('135790', salt, hash), isTrue);
      expect(PinSecurityService.verifyPin('000000', salt, hash), isFalse);
      expect(PinSecurityService.isValidPinFormat('123'), isFalse);
      expect(PinSecurityService.isValidPinFormat('123456789'), isFalse);
      expect(PinSecurityService.isValidPinFormat('12ab'), isFalse);
      expect(PinSecurityService.isValidPinFormat('1122'), isTrue);
    });
  });

  group('KT-1, KT-2, KT-3: Alokasi FEFO, Blokir ED & Multi-Satuan', () {
    test('KT-1: Penjualan 40 tablet sisa Paracetamol split FEFO lintas 2 batch & hitung HPP akurat', () async {
      final ctrl = await createInMemoryController();
      await ctrl.unlockWithPin('1122');

      // Seed awal BTH-001 (ED 2026-12-20): 35 awal - 10 terjual di seed = 25 sisa @Rp260; BTH-002 (ED 2027-09-15): 120 sisa @Rp250.
      final pctBatchesBefore = ctrl.batchesForDrug('OBT-001');
      final firstBatchRemaining = pctBatchesBefore.first.qtyRemainingBase;
      expect(firstBatchRemaining, 25); // 35 - 10 (1 strip di transaksi contoh awal)

      final tx = await ctrl.checkoutSale(
        items: const [
          CartItemInput(
            drugId: 'OBT-001',
            unitMode: SaleUnitMode.base,
            quantity: 40,
          ),
        ],
        paymentMethod: PaymentMethod.tunai,
        paidIdr: 30000,
      );

      final line = tx.lines.single;
      expect(line.baseQtyDeducted, 40);
      expect(line.allocations.length, 2);
      expect(line.allocations[0].batchId, 'BTH-001');
      expect(line.allocations[0].qtyBase, 25);
      expect(line.allocations[1].batchId, 'BTH-002');
      expect(line.allocations[1].qtyBase, 15);

      // COGS = 25 * 260 + 15 * 250 = 6500 + 3750 = 10250
      expect(tx.totalSellIdr, 24000); // 40 * 600
      expect(tx.totalCogsIdr, 10250);
      expect(tx.grossMarginIdr, 13750);
      expect(tx.changeIdr, 6000);

      final bth1 = ctrl.state.batches.firstWhere((b) => b.id == 'BTH-001');
      final bth2 = ctrl.state.batches.firstWhere((b) => b.id == 'BTH-002');
      expect(bth1.qtyRemainingBase, 0);
      expect(bth1.status, BatchStatus.depleted);
      expect(bth2.qtyRemainingBase, 105);
    });

    test('KT-2: Batch kadaluwarsa mutlak terblokir dari penjualan walau stok total fisik terlihat cukup', () async {
      final ctrl = await createInMemoryController();
      await ctrl.unlockWithPin('1122');

      // OBT-002 Amoxicillin: BTH-003 (ED 2026-11-15, EXPIRED) sisa 18; BTH-004 (ED 2027-06-30) sisa 80.
      // Total fisik 98, tapi stok aman non-expired hanya 80!
      expect(ctrl.safeStockBaseForDrug('OBT-002'), 80);
      expect(ctrl.expiredStockBaseForDrug('OBT-002'), 18);

      await expectLater(
        () => ctrl.checkoutSale(
          items: const [
            CartItemInput(
              drugId: 'OBT-002',
              unitMode: SaleUnitMode.pack, // 9 strip = 90 kaplet > 80 aman
              quantity: 9,
            ),
          ],
          prescriptionNo: 'RSP-01',
          doctorName: 'dr. Andi',
          paymentMethod: PaymentMethod.qris,
          paidIdr: 85500,
        ),
        throwsA(isA<DomainException>()),
      );

      // Pastikan stok tidak berubah setelah gagal
      expect(ctrl.safeStockBaseForDrug('OBT-002'), 80);
    });

    test('KT-3: Penerimaan 2 box & penjualan 1 strip memakai konversi dan harga satuan presisi', () async {
      final ctrl = await createInMemoryController();
      await ctrl.unlockWithPin('1122');

      final batch = await ctrl.receiveBatch(
        drugId: 'OBT-004', // Antasida: 10 tab/strip, 10 strip/box -> 100 tab/box
        batchNo: 'ER2611Z',
        supplierName: 'PT Bina San Prima',
        expiryDate: DateTime(2028, 1, 15),
        inputUnitMode: SaleUnitMode.box,
        quantity: 2,
        totalPurchaseCostIdr: 40000, // Rp 200/tab
      );
      expect(batch.initialQtyBase, 200);
      expect(batch.costPerBaseIdr, 200);

      final tx = await ctrl.checkoutSale(
        items: const [
          CartItemInput(
            drugId: 'OBT-004',
            unitMode: SaleUnitMode.pack, // 1 strip = 10 tab, harga strip Rp 4.000
            quantity: 1,
          ),
        ],
        paymentMethod: PaymentMethod.tunai,
        paidIdr: 5000,
      );
      expect(tx.totalSellIdr, 4000);
      expect(tx.changeIdr, 1000);
      // Harus memotong BTH-006 (ED 2027-04-10, sisa 8) + 2 dari ER2611Z (ED 2028-01-15)
      expect(tx.lines.single.allocations.first.batchId, 'BTH-006');
      expect(tx.lines.single.allocations.first.qtyBase, 8);
      expect(tx.lines.single.allocations.last.batchId, batch.id);
      expect(tx.lines.single.allocations.last.qtyBase, 2);
    });
  });

  group('KT-4, KT-5, KT-6, KT-7: Kebijakan Keselamatan Farmasi, Shift & PIN', () {
    test('KT-4: Obat Keras menolak checkout tanpa No. Resep & Nama Dokter', () async {
      final ctrl = await createInMemoryController();
      await ctrl.unlockWithPin('1122');

      await expectLater(
        () => ctrl.checkoutSale(
          items: const [
            CartItemInput(
              drugId: 'OBT-005', // Cetirizine (OBAT_KERAS)
              unitMode: SaleUnitMode.pack,
              quantity: 1,
            ),
          ],
          paymentMethod: PaymentMethod.qris,
          paidIdr: 8000,
        ),
        throwsA(isA<DomainException>()),
      );

      final tx = await ctrl.checkoutSale(
        items: const [
          CartItemInput(
            drugId: 'OBT-005',
            unitMode: SaleUnitMode.pack,
            quantity: 1,
          ),
        ],
        prescriptionNo: 'RSP-2026-99',
        doctorName: 'dr. Rina Sp.PD',
        paymentMethod: PaymentMethod.qris,
        paidIdr: 8000,
      );
      expect(tx.prescriptionNo, 'RSP-2026-99');
    });

    test('KT-5: Peringatan alergi pasien memblokir kasir kecuali APOTEKER_ADMIN memberi alasan override', () async {
      final ctrl = await createInMemoryController();
      await ctrl.unlockWithPin('1122'); // KASIR saja

      // PAT-001 Ibu Siti Aminah punya alergi ['amoxicillin', 'penisilin']
      await expectLater(
        () => ctrl.checkoutSale(
          items: const [
            CartItemInput(
              drugId: 'OBT-002', // Amoxicillin
              unitMode: SaleUnitMode.pack,
              quantity: 1,
            ),
          ],
          patientId: 'PAT-001',
          prescriptionNo: 'RSP-77',
          doctorName: 'dr. Budi',
          allergyOverrideReason: 'Coba bypass sebagai kasir',
          paymentMethod: PaymentMethod.tunai,
          paidIdr: 10000,
        ),
        throwsA(isA<DomainException>()),
      );

      // Unlock sebagai APOTEKER_ADMIN namun tanpa alasan -> tetap ditolak
      await ctrl.unlockWithPin('135790');
      await expectLater(
        () => ctrl.checkoutSale(
          items: const [
            CartItemInput(
              drugId: 'OBT-002',
              unitMode: SaleUnitMode.pack,
              quantity: 1,
            ),
          ],
          patientId: 'PAT-001',
          prescriptionNo: 'RSP-77',
          doctorName: 'dr. Budi',
          paymentMethod: PaymentMethod.tunai,
          paidIdr: 10000,
        ),
        throwsA(isA<DomainException>()),
      );

      // Dengan APOTEKER_ADMIN + alasan klinis -> sukses
      final tx = await ctrl.checkoutSale(
        items: const [
          CartItemInput(
            drugId: 'OBT-002',
            unitMode: SaleUnitMode.pack,
            quantity: 1,
          ),
        ],
        patientId: 'PAT-001',
        prescriptionNo: 'RSP-77',
        doctorName: 'dr. Budi',
        allergyOverrideReason: 'Konfirmasi dr. Budi via telepon: ganti uji kulit negatif',
        paymentMethod: PaymentMethod.tunai,
        paidIdr: 10000,
      );
      expect(tx.allergyOverrideReason, contains('Konfirmasi dr. Budi'));
      expect(
        ctrl.state.journal.last.note,
        contains('Override Alergi: Konfirmasi dr. Budi'),
      );
    });

    test('KT-6 & KT-7: Gate Shift Kasir, PIN Rate Limit 5x, Opname & Pemusnahan ED', () async {
      final now = DateTime(2026, 11, 30, 12, 0);
      var currentTime = now;
      final ctrl = await createInMemoryController(clock: () => currentTime);

      // Kasir tidak boleh memusnahkan batch ED atau opname
      await ctrl.unlockWithPin('1122');
      await expectLater(
        () => ctrl.disposeExpiredBatch(batchId: 'BTH-003', note: 'Rusak'),
        throwsA(isA<DomainException>()),
      );
      await expectLater(
        () => ctrl.closeActiveShift(actualCashIdr: 313000, note: 'Tutup'),
        throwsA(isA<DomainException>()),
      );

      // Uji Rate Limiter: 5x salah -> terkunci 60 detik
      for (var i = 0; i < 5; i++) {
        await expectLater(
          () => ctrl.unlockWithPin('999999'),
          throwsA(isA<DomainException>()),
        );
      }
      await expectLater(
        () => ctrl.unlockWithPin('135790'),
        throwsA(isA<DomainException>()),
      );

      // Maju 61 detik -> bisa unlock
      currentTime = currentTime.add(const Duration(seconds: 61));
      final role = await ctrl.unlockWithPin('135790');
      expect(role, AuthRole.apotekerAdmin);

      // Musnahkan batch ED BTH-003
      await ctrl.disposeExpiredBatch(
        batchId: 'BTH-003',
        note: 'Berita Acara Pemusnahan #BAP-01',
      );
      final disposed = ctrl.state.batches.firstWhere((b) => b.id == 'BTH-003');
      expect(disposed.status, BatchStatus.disposed);
      expect(disposed.qtyRemainingBase, 0);

      // Tutup shift dengan selisih kas tanpa catatan wajib ditolak
      await expectLater(
        () => ctrl.closeActiveShift(actualCashIdr: 310000, note: ''),
        throwsA(isA<DomainException>()),
      );

      // Tutup shift aktif dengan catatan selisih -> expected cash 300.000 + 13.000 = 313.000
      final closed = await ctrl.closeActiveShift(
        actualCashIdr: 310000,
        note: 'Kurang receh Rp 3.000',
      );
      expect(closed.status, ShiftStatus.closed);
      expect(closed.expectedCashIdr, 313000);
      expect(closed.cashVarianceIdr, -3000);

      // Checkout saat shift tertutup wajib ditolak
      await expectLater(
        () => ctrl.checkoutSale(
          items: const [
            CartItemInput(
              drugId: 'OBT-006',
              unitMode: SaleUnitMode.base,
              quantity: 1,
            ),
          ],
          paymentMethod: PaymentMethod.tunai,
          paidIdr: 1000,
        ),
        throwsA(isA<DomainException>()),
      );
    });
  });

  group('KT-8 & KT-9: Partisi Disk, Integritas CRC32, CAS & Konkurensi', () {
    test('KT-8 & KT-9: Persistensi partisi disk bertahan restart & deteksi tamper CRC32', () async {
      final tempDir = await Directory.systemTemp.createTemp('obatsaku_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final repo1 = PartitionedLocalStoreRepository(directory: tempDir);
      final ctrl1 = PharmacyController(repository: repo1, clock: fixedClock);
      await ctrl1.init();
      await ctrl1.unlockWithPin('1122');

      await ctrl1.checkoutSale(
        items: const [
          CartItemInput(
            drugId: 'OBT-006',
            unitMode: SaleUnitMode.pack,
            quantity: 1,
          ),
        ],
        paymentMethod: PaymentMethod.qris,
        paidIdr: 8500,
      );

      // Verifikasi partisi file benar-benar terpisah
      expect(File('${tempDir.path}${Platform.pathSeparator}catalog.json').existsSync(), isTrue);
      expect(File('${tempDir.path}${Platform.pathSeparator}batches.json').existsSync(), isTrue);
      expect(File('${tempDir.path}${Platform.pathSeparator}sales.json').existsSync(), isTrue);
      expect(File('${tempDir.path}${Platform.pathSeparator}stock_journal.jsonl').existsSync(), isTrue);

      // Restart controller dari direktori yang sama
      final repo2 = PartitionedLocalStoreRepository(directory: tempDir);
      final ctrl2 = PharmacyController(repository: repo2, clock: fixedClock);
      await ctrl2.init();
      expect(ctrl2.state.sales.length, 2);
      expect(ctrl2.state.outbox.where((o) => o.status == 'PENDING').length, 1);
      expect((await ctrl2.verifyJournalIntegrity()).isValid, isTrue);

      // Sinkron outbox ke status SYNCED
      await ctrl2.unlockWithPin(SeedData.demoAdminPin);
      final synced = await ctrl2.syncOutboxBatch();
      expect(synced, 1);
      expect(ctrl2.state.outbox.every((o) => o.status == 'SYNCED'), isTrue);

      // Uji CAS conflict langsung di repository
      final snap = await repo2.loadState();
      await expectLater(
        () => repo2.saveState(
          snap.copyWith(revision: snap.revision + 1),
          expectedRevision: snap.revision - 1,
        ),
        throwsA(isA<ConcurrencyConflictException>()),
      );

      // Uji deteksi tamper 1 baris di stock_journal.jsonl + fail-closed loadState
      final journalFile = File('${tempDir.path}${Platform.pathSeparator}stock_journal.jsonl');
      final original = await journalFile.readAsString();
      await journalFile.writeAsString(original.replaceFirst('SALE_FEFO_DEDUCT', 'TAMPERED_ACTION_'));

      final checkAfterTamper = await repo2.verifyJournalIntegrity();
      expect(checkAfterTamper.isValid, isFalse);
      expect(checkAfterTamper.brokenAtSeq, isNotNull);
      await expectLater(
        () => repo2.loadState(),
        throwsA(isA<DomainException>()),
      );
    });

    test('Lockout PIN persisten bertahan melewati restart repository', () async {
      final tempDir = await Directory.systemTemp.createTemp('obatsaku_lock_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final now = DateTime(2026, 11, 30, 15, 0);
      final ctrl1 = PharmacyController(
        repository: PartitionedLocalStoreRepository(directory: tempDir),
        clock: () => now,
      );
      await ctrl1.init();
      for (var i = 0; i < 5; i++) {
        await expectLater(
          () => ctrl1.unlockWithPin('000000'),
          throwsA(isA<DomainException>()),
        );
      }

      // Buat controller baru pasca restart -> harus tetap terkunci!
      final ctrl2 = PharmacyController(
        repository: PartitionedLocalStoreRepository(directory: tempDir),
        clock: () => now.add(const Duration(seconds: 10)),
      );
      await ctrl2.init();
      expect(ctrl2.remainingLockoutSeconds(), greaterThan(0));
      await expectLater(
        () => ctrl2.unlockWithPin('135790'),
        throwsA(isA<DomainException>()),
      );
    });

    test('Konkurensi mutasi paralel tereksekusi serial tanpa stok negatif', () async {
      final ctrl = await createInMemoryController();
      await ctrl.unlockWithPin('1122');

      // OBT-004 Antasida hanya tersisa 8 tablet di BTH-006.
      // Jalankan 2 checkout paralel masing-masing minta 5 tablet -> hanya 1 boleh sukses!
      final results = await Future.wait<Object>([
        ctrl.checkoutSale(
          items: const [
            CartItemInput(
              drugId: 'OBT-004',
              unitMode: SaleUnitMode.base,
              quantity: 5,
            ),
          ],
          paymentMethod: PaymentMethod.tunai,
          paidIdr: 3000,
        ).then<Object>((v) => v).catchError((Object e) => e),
        ctrl.checkoutSale(
          items: const [
            CartItemInput(
              drugId: 'OBT-004',
              unitMode: SaleUnitMode.base,
              quantity: 5,
            ),
          ],
          paymentMethod: PaymentMethod.tunai,
          paidIdr: 3000,
        ).then<Object>((v) => v).catchError((Object e) => e),
      ]);

      final successes = results.whereType<SaleTransaction>().length;
      final errors = results.whereType<DomainException>().length;
      expect(successes, 1);
      expect(errors, 1);
      expect(ctrl.safeStockBaseForDrug('OBT-004'), 3);
    });
  });
}
