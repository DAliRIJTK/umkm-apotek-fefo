import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_app/data/pharmacy_store_repository.dart';
import 'package:umkm_app/domain/models.dart';
import 'package:umkm_app/domain/seed_data.dart';
import 'package:umkm_app/state/pharmacy_controller.dart';

void main() {
  DateTime fixedClock() => DateTime(2026, 11, 30, 14, 0);

  Future<PharmacyController> createCtrl({DateTime Function()? clock}) async {
    final ctrl = PharmacyController(
      repository: InMemoryPharmacyStore(),
      clock: clock ?? fixedClock,
    );
    await ctrl.init();
    return ctrl;
  }

  group('Putaran 1 — Edge Case UMKM Apotek & Validasi Ketat', () {
    test('Batas tanggal ED: expired tepat hari ini diblokir, besok (H-1) masih aman', () async {
      final ctrl = await createCtrl();
      await ctrl.unlockWithPin(SeedData.demoAdminPin);

      // Tambah produk baru tanpa batch awal
      final drug = await ctrl.addDrugProduct(
        sku: 'VIT-C01',
        name: 'Vitamin C 500 mg',
        genericName: 'Asam Askorbat',
        category: DrugCategory.obatBebas,
        baseUnit: 'tablet',
        packUnit: 'strip',
        unitsPerPack: 10,
        packsPerBox: 10,
        sellPriceBaseIdr: 800,
        sellPricePackIdr: 6500,
        minStockBase: 10,
      );

      // Terima batch dengan ED tepat hari ini -> harus ditolak
      await expectLater(
        () => ctrl.receiveBatch(
          drugId: drug.id,
          batchNo: 'VC-TODAY',
          supplierName: 'PT Tempo Scan',
          expiryDate: DateTime(2026, 11, 30),
          inputUnitMode: SaleUnitMode.pack,
          quantity: 1,
          totalPurchaseCostIdr: 3000,
        ),
        throwsA(isA<DomainException>()),
      );

      // Terima batch dengan ED besok (2026-12-01, H-1) -> diterima & kritis
      final h1 = await ctrl.receiveBatch(
        drugId: drug.id,
        batchNo: 'VC-H1',
        supplierName: 'PT Tempo Scan',
        expiryDate: DateTime(2026, 12, 1),
        inputUnitMode: SaleUnitMode.pack,
        quantity: 1,
        totalPurchaseCostIdr: 3000,
      );
      expect(h1.expiryTierOn(fixedClock()), ExpiryTier.critical7d);
      expect(ctrl.safeStockBaseForDrug(drug.id), 10);

      // Duplikat batchNo aktif pada produk yang sama -> wajib ditolak
      await expectLater(
        () => ctrl.receiveBatch(
          drugId: drug.id,
          batchNo: ' vc-h1 ',
          supplierName: 'PT Tempo Scan',
          expiryDate: DateTime(2027, 1, 10),
          inputUnitMode: SaleUnitMode.pack,
          quantity: 1,
          totalPurchaseCostIdr: 3000,
        ),
        throwsA(isA<DomainException>()),
      );
    });

    test('Input kotor pembayaran, nominal 0/negatif, QRIS non-pas & resep spasi', () async {
      final ctrl = await createCtrl();
      await ctrl.unlockWithPin(SeedData.demoKasirPin);

      // Kuantitas 0 / negatif ditolak
      await expectLater(
        () => ctrl.checkoutSale(
          items: const [
            CartItemInput(
              drugId: 'OBT-001',
              unitMode: SaleUnitMode.base,
              quantity: 0,
            ),
          ],
          paymentMethod: PaymentMethod.tunai,
          paidIdr: 1000,
        ),
        throwsA(isA<DomainException>()),
      );

      // Tunai kurang dari tagihan ditolak
      await expectLater(
        () => ctrl.checkoutSale(
          items: const [
            CartItemInput(
              drugId: 'OBT-001',
              unitMode: SaleUnitMode.pack,
              quantity: 1, // Rp 4.500
            ),
          ],
          paymentMethod: PaymentMethod.tunai,
          paidIdr: 4000,
        ),
        throwsA(isA<DomainException>()),
      );

      // QRIS tidak boleh lebih bayar
      await expectLater(
        () => ctrl.checkoutSale(
          items: const [
            CartItemInput(
              drugId: 'OBT-001',
              unitMode: SaleUnitMode.pack,
              quantity: 1,
            ),
          ],
          paymentMethod: PaymentMethod.qris,
          paidIdr: 5000,
        ),
        throwsA(isA<DomainException>()),
      );

      // Obat keras dengan resep spasi saja ditolak
      await expectLater(
        () => ctrl.checkoutSale(
          items: const [
            CartItemInput(
              drugId: 'OBT-005',
              unitMode: SaleUnitMode.base,
              quantity: 2,
            ),
          ],
          prescriptionNo: '   ',
          doctorName: 'dr. Adi',
          paymentMethod: PaymentMethod.transfer,
          paidIdr: 2000,
        ),
        throwsA(isA<DomainException>()),
      );
    });

    test('Keranjang dua baris SKU sama memotong FEFO secara agregat & konsisten', () async {
      final ctrl = await createCtrl();
      await ctrl.unlockWithPin(SeedData.demoKasirPin);

      // OBT-001: BTH-001 sisa 25 tab; BTH-002 sisa 120 tab.
      // Beli 2 strip (20 tab) + 10 tablet (10 tab) = 30 tab -> 25 dari BTH-001, 5 dari BTH-002.
      final items = const [
        CartItemInput(
          drugId: 'OBT-001',
          unitMode: SaleUnitMode.pack,
          quantity: 2,
        ),
        CartItemInput(
          drugId: 'OBT-001',
          unitMode: SaleUnitMode.base,
          quantity: 10,
        ),
      ];
      final (previews, summary) = ctrl.previewCart(items: items);
      expect(summary.totalSellIdr, 9000 + 6000);
      expect(previews[0].allocations.single.batchId, 'BTH-001');
      expect(previews[0].allocations.single.qtyBase, 20);
      expect(previews[1].allocations.length, 2);
      expect(previews[1].allocations[0].batchId, 'BTH-001');
      expect(previews[1].allocations[0].qtyBase, 5);
      expect(previews[1].allocations[1].batchId, 'BTH-002');
      expect(previews[1].allocations[1].qtyBase, 5);

      final tx = await ctrl.checkoutSale(
        items: items,
        paymentMethod: PaymentMethod.qris,
        paidIdr: 15000,
      );
      expect(tx.totalCogsIdr, 25 * 260 + 5 * 250);
      expect(ctrl.safeStockBaseForDrug('OBT-001'), 115);
    });

    test('Ganti PIN saat sesi terkunci tetap mencatat actorRole APOTEKER_ADMIN & menolak PIN kembar', () async {
      final ctrl = await createCtrl();
      expect(ctrl.sessionRole, AuthRole.locked);

      // PIN Kasir tidak boleh sama dengan PIN Apoteker
      await expectLater(
        () => ctrl.changePin(
          targetRole: AuthRole.kasir,
          currentAdminPin: SeedData.demoAdminPin,
          newPin: SeedData.demoAdminPin,
        ),
        throwsA(isA<DomainException>()),
      );

      await ctrl.changePin(
        targetRole: AuthRole.kasir,
        currentAdminPin: SeedData.demoAdminPin,
        newPin: '2468',
      );

      final lastEntry = ctrl.state.journal.last;
      expect(lastEntry.actionType, JournalActionType.authEvent);
      expect(lastEntry.actorRole, AuthRole.apotekerAdmin);
      expect((await ctrl.verifyJournalIntegrity()).isValid, isTrue);

      // PIN lama ditolak, PIN baru diterima
      await expectLater(
        () => ctrl.unlockWithPin(SeedData.demoKasirPin),
        throwsA(isA<DomainException>()),
      );
      final unlockedRole = await ctrl.unlockWithPin('2468');
      expect(unlockedRole, AuthRole.kasir);
    });

    test('Deteksi penghapusan/pemotongan seluruh isi stock_journal.jsonl di disk', () async {
      final tempDir = await Directory.systemTemp.createTemp('obatsaku_trunc_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final repo = PartitionedLocalStoreRepository(directory: tempDir);
      final ctrl = PharmacyController(repository: repo, clock: fixedClock);
      await ctrl.init();
      expect((await ctrl.verifyJournalIntegrity()).isValid, isTrue);

      // Truncate journal to 0 bytes -> harus terdeteksi gagal!
      final journalFile = File(
        '${tempDir.path}${Platform.pathSeparator}stock_journal.jsonl',
      );
      await journalFile.writeAsString('');

      final res = await ctrl.verifyJournalIntegrity();
      expect(res.isValid, isFalse);
      expect(res.brokenAtSeq, 1);
    });
  });
}
