import 'package:umkm_app/domain/models.dart';
import 'package:umkm_app/domain/security.dart';

class SeedData {
  static const String demoKasirPin = '1122';
  static const String demoAdminPin = '135790';

  static PharmacyState createInitialState({DateTime? now}) {
    final ts = now ?? DateTime(2026, 11, 30, 8, 0);
    final kasirSalt = PinSecurityService.generateSaltHex();
    final adminSalt = PinSecurityService.generateSaltHex();

    final config = PharmacyConfig(
      pharmacyName: 'Apotek Rakyat Sehat Sentosa',
      siaNumber: 'SIA-442/APT-UMKM/2026',
      phone: '0812-8899-4411',
      address: 'Jl. Melati Raya No. 18, Bandung',
      kasirPinSalt: kasirSalt,
      kasirPinHash: PinSecurityService.hashPin(demoKasirPin, kasirSalt),
      adminPinSalt: adminSalt,
      adminPinHash: PinSecurityService.hashPin(demoAdminPin, adminSalt),
      seededAt: ts,
    );

    final drugs = <DrugProduct>[
      DrugProduct(
        id: 'OBT-001',
        sku: 'PCT-500',
        name: 'Paracetamol 500 mg',
        genericName: 'Paracetamol',
        category: DrugCategory.obatBebas,
        baseUnit: 'tablet',
        packUnit: 'strip',
        unitsPerPack: 10,
        packsPerBox: 10,
        sellPriceBaseIdr: 600,
        sellPricePackIdr: 4500,
        minStockBase: 30,
        updatedAt: ts,
      ),
      DrugProduct(
        id: 'OBT-002',
        sku: 'AMX-500',
        name: 'Amoxicillin 500 mg',
        genericName: 'Amoxicillin Penisilin',
        category: DrugCategory.obatKeras,
        baseUnit: 'kaplet',
        packUnit: 'strip',
        unitsPerPack: 10,
        packsPerBox: 10,
        sellPriceBaseIdr: 1200,
        sellPricePackIdr: 9500,
        minStockBase: 20,
        updatedAt: ts,
      ),
      DrugProduct(
        id: 'OBT-003',
        sku: 'OBH-100',
        name: 'OBH Combi Batuk 100 ml',
        genericName: 'Succus Liquiritiae',
        category: DrugCategory.obatBebasTerbatas,
        baseUnit: 'botol',
        packUnit: 'botol',
        unitsPerPack: 1,
        packsPerBox: 12,
        sellPriceBaseIdr: 21000,
        sellPricePackIdr: 21000,
        minStockBase: 5,
        updatedAt: ts,
      ),
      DrugProduct(
        id: 'OBT-004',
        sku: 'ANT-100',
        name: 'Antasida Doen Kunyah',
        genericName: 'Aluminium Hidroksida',
        category: DrugCategory.obatBebas,
        baseUnit: 'tablet',
        packUnit: 'strip',
        unitsPerPack: 10,
        packsPerBox: 10,
        sellPriceBaseIdr: 500,
        sellPricePackIdr: 4000,
        minStockBase: 20,
        updatedAt: ts,
      ),
      DrugProduct(
        id: 'OBT-005',
        sku: 'CTZ-010',
        name: 'Cetirizine 10 mg',
        genericName: 'Cetirizine HCl',
        category: DrugCategory.obatKeras,
        baseUnit: 'tablet',
        packUnit: 'strip',
        unitsPerPack: 10,
        packsPerBox: 10,
        sellPriceBaseIdr: 1000,
        sellPricePackIdr: 8000,
        minStockBase: 20,
        updatedAt: ts,
      ),
      DrugProduct(
        id: 'OBT-006',
        sku: 'HNS-010',
        name: 'Plester Kain Elastis 10s',
        genericName: 'Plester Luka',
        category: DrugCategory.alkesHerbal,
        baseUnit: 'lembar',
        packUnit: 'amplop',
        unitsPerPack: 10,
        packsPerBox: 10,
        sellPriceBaseIdr: 1000,
        sellPricePackIdr: 8500,
        minStockBase: 20,
        updatedAt: ts,
      ),
    ];

    final batches = <DrugBatch>[
      DrugBatch(
        id: 'BTH-001',
        drugId: 'OBT-001',
        batchNo: 'KF2512A',
        supplierName: 'PT Kimia Farma Trading',
        expiryDate: DateTime(2026, 12, 20), // H-20 warning
        receivedAt: DateTime(2026, 2, 10),
        costPerBaseIdr: 260,
        initialQtyBase: 35,
        qtyRemainingBase: 25, // 10 terjual pada transaksi contoh
        status: BatchStatus.active,
      ),
      DrugBatch(
        id: 'BTH-002',
        drugId: 'OBT-001',
        batchNo: 'KF2606B',
        supplierName: 'PT Kimia Farma Trading',
        expiryDate: DateTime(2027, 9, 15),
        receivedAt: DateTime(2026, 7, 12),
        costPerBaseIdr: 250,
        initialQtyBase: 120,
        qtyRemainingBase: 120,
        status: BatchStatus.active,
      ),
      DrugBatch(
        id: 'BTH-003',
        drugId: 'OBT-002',
        batchNo: 'DX2505A',
        supplierName: 'PT Anugrah Argon Medica',
        expiryDate: DateTime(2026, 11, 15), // Expired!
        receivedAt: DateTime(2025, 11, 1),
        costPerBaseIdr: 550,
        initialQtyBase: 18,
        qtyRemainingBase: 18,
        status: BatchStatus.active,
      ),
      DrugBatch(
        id: 'BTH-004',
        drugId: 'OBT-002',
        batchNo: 'DX2608C',
        supplierName: 'PT Anugrah Argon Medica',
        expiryDate: DateTime(2027, 6, 30),
        receivedAt: DateTime(2026, 8, 15),
        costPerBaseIdr: 580,
        initialQtyBase: 80,
        qtyRemainingBase: 80,
        status: BatchStatus.active,
      ),
      DrugBatch(
        id: 'BTH-005',
        drugId: 'OBT-003',
        batchNo: 'CB2601X',
        supplierName: 'PT Combiphar Distribusi',
        expiryDate: DateTime(2026, 12, 5), // H-5 Kritis!
        receivedAt: DateTime(2026, 1, 20),
        costPerBaseIdr: 15500,
        initialQtyBase: 9,
        qtyRemainingBase: 9,
        status: BatchStatus.active,
      ),
      DrugBatch(
        id: 'BTH-006',
        drugId: 'OBT-004',
        batchNo: 'ER2604D',
        supplierName: 'PT Bina San Prima',
        expiryDate: DateTime(2027, 4, 10),
        receivedAt: DateTime(2026, 5, 2),
        costPerBaseIdr: 210,
        initialQtyBase: 8,
        qtyRemainingBase: 8, // Stok menipis (<20)
        status: BatchStatus.active,
      ),
      DrugBatch(
        id: 'BTH-007',
        drugId: 'OBT-005',
        batchNo: 'HJ2607M',
        supplierName: 'PT Enseval Putera Megatrading',
        expiryDate: DateTime(2027, 7, 22),
        receivedAt: DateTime(2026, 8, 4),
        costPerBaseIdr: 420,
        initialQtyBase: 60,
        qtyRemainingBase: 60,
        status: BatchStatus.active,
      ),
      DrugBatch(
        id: 'BTH-008',
        drugId: 'OBT-006',
        batchNo: 'BS2603P',
        supplierName: 'PT Beiersdorf Indonesia',
        expiryDate: DateTime(2028, 3, 1),
        receivedAt: DateTime(2026, 4, 10),
        costPerBaseIdr: 520,
        initialQtyBase: 60,
        qtyRemainingBase: 50, // 10 terjual pada transaksi contoh
        status: BatchStatus.active,
      ),
    ];

    final patients = <PatientProfile>[
      PatientProfile(
        id: 'PAT-001',
        name: 'Ibu Siti Aminah',
        phone: '081234567890',
        allergyKeywords: const ['amoxicillin', 'penisilin'],
        notes: 'Riwayat ruam berat bila minum antibiotik penisilin',
        visitCount: 2,
        lastVisitAt: ts,
      ),
      const PatientProfile(
        id: 'PAT-002',
        name: 'Pak Hendra Wijaya',
        phone: '081398765432',
        allergyKeywords: ['ibuprofen'],
        notes: 'Sensitif lambung terhadap NSAID',
        visitCount: 1,
      ),
      const PatientProfile(
        id: 'PAT-003',
        name: 'Mbak Rina Kartika',
        phone: '085611223344',
        allergyKeywords: [],
        notes: 'Pelanggan rutin vitamin & P3K',
        visitCount: 3,
      ),
    ];

    final shift = CashierShift(
      id: 'SHF-001',
      shiftCode: 'SHF-20261130-01',
      cashierName: 'Dewi Lestari',
      status: ShiftStatus.open,
      openingCashIdr: 300000,
      openedAt: ts,
      expectedCashIdr: 313000,
      expectedQrisIdr: 0,
      expectedTransferIdr: 0,
    );

    final initialSale = SaleTransaction(
      id: 'TRX-001',
      invoiceNo: 'APTK-20261130-001',
      shiftId: shift.id,
      cashierName: 'Dewi Lestari',
      patientId: 'PAT-003',
      patientNameSnapshot: 'Mbak Rina Kartika',
      lines: [
        SaleLine(
          drugId: 'OBT-001',
          drugNameSnapshot: 'Paracetamol 500 mg',
          categorySnapshot: DrugCategory.obatBebas,
          unitMode: SaleUnitMode.pack,
          unitLabel: 'strip',
          unitQty: 1,
          conversionToBase: 10,
          baseQtyDeducted: 10,
          unitSellPriceIdr: 4500,
          lineSubtotalIdr: 4500,
          lineCogsIdr: 2600,
          allocations: [
            BatchAllocation(
              batchId: 'BTH-001',
              batchNo: 'KF2512A',
              expiryDate: DateTime(2026, 12, 20),
              qtyBase: 10,
              costPerBaseIdr: 260,
            ),
          ],
        ),
        SaleLine(
          drugId: 'OBT-006',
          drugNameSnapshot: 'Plester Kain Elastis 10s',
          categorySnapshot: DrugCategory.alkesHerbal,
          unitMode: SaleUnitMode.pack,
          unitLabel: 'amplop',
          unitQty: 1,
          conversionToBase: 10,
          baseQtyDeducted: 10,
          unitSellPriceIdr: 8500,
          lineSubtotalIdr: 8500,
          lineCogsIdr: 5200,
          allocations: [
            BatchAllocation(
              batchId: 'BTH-008',
              batchNo: 'BS2603P',
              expiryDate: DateTime(2028, 3, 1),
              qtyBase: 10,
              costPerBaseIdr: 520,
            ),
          ],
        ),
      ],
      totalSellIdr: 13000,
      totalCogsIdr: 7800,
      grossMarginIdr: 5200,
      paymentMethod: PaymentMethod.tunai,
      paidIdr: 20000,
      changeIdr: 7000,
      createdAt: ts.add(const Duration(minutes: 15)),
    );

    final journal = <StockJournalEntry>[];
    var prev = Crc32Digest.genesisCrc32;
    void append({
      required JournalActionType actionType,
      String? drugId,
      String? batchId,
      required int deltaQtyBase,
      required AuthRole actorRole,
      required String actorName,
      required String referenceId,
      required String note,
      required DateTime occurredAt,
    }) {
      final seq = journal.length + 1;
      final sealed = Crc32Digest.sealEntry(
        seq: seq,
        entryId: 'JRN-${seq.toString().padLeft(4, '0')}',
        actionType: actionType,
        drugId: drugId,
        batchId: batchId,
        deltaQtyBase: deltaQtyBase,
        actorRole: actorRole,
        actorName: actorName,
        referenceId: referenceId,
        note: note,
        occurredAt: occurredAt,
        prevCrc32: prev,
      );
      journal.add(sealed);
      prev = sealed.crc32;
    }

    append(
      actionType: JournalActionType.shiftOpen,
      deltaQtyBase: 0,
      actorRole: AuthRole.kasir,
      actorName: 'Dewi Lestari',
      referenceId: shift.shiftCode,
      note: 'Buka shift pagi dengan modal Rp 300.000',
      occurredAt: ts,
    );
    append(
      actionType: JournalActionType.saleFefoDeduct,
      drugId: 'OBT-001',
      batchId: 'BTH-001',
      deltaQtyBase: -10,
      actorRole: AuthRole.kasir,
      actorName: 'Dewi Lestari',
      referenceId: initialSale.invoiceNo,
      note: 'FEFO 1 strip Paracetamol 500 mg (KF2512A)',
      occurredAt: initialSale.createdAt,
    );
    append(
      actionType: JournalActionType.saleFefoDeduct,
      drugId: 'OBT-006',
      batchId: 'BTH-008',
      deltaQtyBase: -10,
      actorRole: AuthRole.kasir,
      actorName: 'Dewi Lestari',
      referenceId: initialSale.invoiceNo,
      note: 'FEFO 1 amplop Plester Kain (BS2603P)',
      occurredAt: initialSale.createdAt,
    );

    return PharmacyState(
      revision: 1,
      config: config,
      drugs: drugs,
      batches: batches,
      patients: patients,
      shifts: [shift],
      sales: [initialSale],
      journal: journal,
      outbox: const [],
    );
  }
}
