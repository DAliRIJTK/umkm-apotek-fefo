import 'dart:convert';

class DomainException implements Exception {
  final String message;
  const DomainException(this.message);

  @override
  String toString() => message;
}

class ConcurrencyConflictException extends DomainException {
  final int expectedRevision;
  final int actualRevision;
  const ConcurrencyConflictException({
    required this.expectedRevision,
    required this.actualRevision,
  }) : super(
          'Konflik revisi penyimpanan (harapan #$expectedRevision, aktual #$actualRevision). Muat ulang state terlebih dahulu.',
        );
}

enum DrugCategory {
  obatBebas('OBAT_BEBAS', 'Obat Bebas', false),
  obatBebasTerbatas('OBAT_BEBAS_TERBATAS', 'Bebas Terbatas', false),
  obatKeras('OBAT_KERAS', 'Obat Keras · Wajib Resep', true),
  alkesHerbal('ALKES_HERBAL', 'Alkes & Herbal', false);

  final String code;
  final String label;
  final bool requiresPrescription;
  const DrugCategory(this.code, this.label, this.requiresPrescription);

  static DrugCategory fromCode(String code) => values.firstWhere(
        (e) => e.code == code,
        orElse: () => throw DomainException('Kategori obat tidak dikenal: $code'),
      );
}

enum SaleUnitMode {
  base('BASE'),
  pack('PACK'),
  box('BOX');

  final String code;
  const SaleUnitMode(this.code);

  static SaleUnitMode fromCode(String code) => values.firstWhere(
        (e) => e.code == code,
        orElse: () => throw DomainException('Satuan jual tidak dikenal: $code'),
      );
}

enum ExpiryTier {
  expired('EXPIRED', 'Kadaluwarsa · Terkunci'),
  critical7d('CRITICAL_7D', 'Kritis H-7'),
  warning30d('WARNING_30D', 'Peringatan H-30'),
  safe('SAFE', 'Aman >30H');

  final String code;
  final String label;
  const ExpiryTier(this.code, this.label);
}

enum AuthRole {
  locked('LOCKED', 'Terkunci'),
  kasir('KASIR', 'Kasir'),
  apotekerAdmin('APOTEKER_ADMIN', 'Apoteker / Admin');

  final String code;
  final String label;
  const AuthRole(this.code, this.label);

  static AuthRole fromCode(String code) => values.firstWhere(
        (e) => e.code == code,
        orElse: () => throw DomainException('Peran akses tidak valid: $code'),
      );
}

enum BatchStatus {
  active('ACTIVE'),
  depleted('DEPLETED'),
  disposed('DISPOSED');

  final String code;
  const BatchStatus(this.code);

  static BatchStatus fromCode(String code) => values.firstWhere(
        (e) => e.code == code,
        orElse: () => throw DomainException('Status batch tidak valid: $code'),
      );
}

enum PaymentMethod {
  tunai('TUNAI', 'Tunai'),
  qris('QRIS', 'QRIS'),
  transfer('TRANSFER', 'Transfer');

  final String code;
  final String label;
  const PaymentMethod(this.code, this.label);

  static PaymentMethod fromCode(String code) => values.firstWhere(
        (e) => e.code == code,
        orElse: () => throw DomainException('Metode bayar tidak valid: $code'),
      );
}

enum ShiftStatus {
  open('OPEN', 'Shift Buka'),
  closed('CLOSED', 'Shift Tutup');

  final String code;
  final String label;
  const ShiftStatus(this.code, this.label);

  static ShiftStatus fromCode(String code) => values.firstWhere(
        (e) => e.code == code,
        orElse: () => throw DomainException('Status shift tidak valid: $code'),
      );
}

enum JournalActionType {
  receiveBatch('RECEIVE_BATCH'),
  saleFefoDeduct('SALE_FEFO_DEDUCT'),
  opnameAdjust('OPNAME_ADJUST'),
  disposeExpired('DISPOSE_EXPIRED'),
  catalogUpsert('CATALOG_UPSERT'),
  shiftOpen('SHIFT_OPEN'),
  shiftClose('SHIFT_CLOSE'),
  authEvent('AUTH_EVENT');

  final String code;
  const JournalActionType(this.code);

  static JournalActionType fromCode(String code) => values.firstWhere(
        (e) => e.code == code,
        orElse: () => throw DomainException('Aksi jurnal tidak valid: $code'),
      );
}

DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

String formatDateIso(DateTime dt) {
  final d = dateOnly(dt);
  final mm = d.month.toString().padLeft(2, '0');
  final dd = d.day.toString().padLeft(2, '0');
  return '${d.year}-$mm-$dd';
}

DateTime parseDateOnly(String raw) {
  final parsed = DateTime.tryParse(raw.trim());
  if (parsed == null) {
    throw DomainException('Format tanggal tidak valid: $raw');
  }
  return dateOnly(parsed);
}

String formatIdr(int amount) {
  final isNeg = amount < 0;
  final digits = amount.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final posFromRight = digits.length - i;
    if (i > 0 && posFromRight % 3 == 0) {
      buf.write('.');
    }
    buf.write(digits[i]);
  }
  return '${isNeg ? '-' : ''}Rp ${buf.toString()}';
}

class DrugProduct {
  final String id;
  final String sku;
  final String name;
  final String genericName;
  final DrugCategory category;
  final String baseUnit;
  final String packUnit;
  final int unitsPerPack;
  final int packsPerBox;
  final int sellPriceBaseIdr;
  final int sellPricePackIdr;
  final int minStockBase;
  final bool isActive;
  final DateTime updatedAt;

  const DrugProduct({
    required this.id,
    required this.sku,
    required this.name,
    required this.genericName,
    required this.category,
    required this.baseUnit,
    required this.packUnit,
    required this.unitsPerPack,
    required this.packsPerBox,
    required this.sellPriceBaseIdr,
    required this.sellPricePackIdr,
    required this.minStockBase,
    this.isActive = true,
    required this.updatedAt,
  });

  int conversionToBase(SaleUnitMode mode) {
    switch (mode) {
      case SaleUnitMode.base:
        return 1;
      case SaleUnitMode.pack:
        return unitsPerPack;
      case SaleUnitMode.box:
        return unitsPerPack * packsPerBox;
    }
  }

  int priceForUnit(SaleUnitMode mode) {
    switch (mode) {
      case SaleUnitMode.base:
        return sellPriceBaseIdr;
      case SaleUnitMode.pack:
        return sellPricePackIdr;
      case SaleUnitMode.box:
        return sellPricePackIdr * packsPerBox;
    }
  }

  String unitLabel(SaleUnitMode mode) {
    switch (mode) {
      case SaleUnitMode.base:
        return baseUnit;
      case SaleUnitMode.pack:
        return packUnit;
      case SaleUnitMode.box:
        return 'box';
    }
  }

  List<SaleUnitMode> availableUnitModes() {
    final modes = <SaleUnitMode>[SaleUnitMode.base];
    if (unitsPerPack > 1) modes.add(SaleUnitMode.pack);
    if (packsPerBox > 1) modes.add(SaleUnitMode.box);
    return modes;
  }

  DrugProduct copyWith({
    String? name,
    String? genericName,
    DrugCategory? category,
    int? sellPriceBaseIdr,
    int? sellPricePackIdr,
    int? minStockBase,
    bool? isActive,
    DateTime? updatedAt,
  }) {
    return DrugProduct(
      id: id,
      sku: sku,
      name: name ?? this.name,
      genericName: genericName ?? this.genericName,
      category: category ?? this.category,
      baseUnit: baseUnit,
      packUnit: packUnit,
      unitsPerPack: unitsPerPack,
      packsPerBox: packsPerBox,
      sellPriceBaseIdr: sellPriceBaseIdr ?? this.sellPriceBaseIdr,
      sellPricePackIdr: sellPricePackIdr ?? this.sellPricePackIdr,
      minStockBase: minStockBase ?? this.minStockBase,
      isActive: isActive ?? this.isActive,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toJson() => {
        '_id': id,
        'sku': sku,
        'name': name,
        'genericName': genericName,
        'category': category.code,
        'baseUnit': baseUnit,
        'packUnit': packUnit,
        'unitsPerPack': unitsPerPack,
        'packsPerBox': packsPerBox,
        'sellPriceBaseIdr': sellPriceBaseIdr,
        'sellPricePackIdr': sellPricePackIdr,
        'minStockBase': minStockBase,
        'isActive': isActive,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory DrugProduct.fromJson(Map<String, Object?> json) => DrugProduct(
        id: json['_id']! as String,
        sku: json['sku']! as String,
        name: json['name']! as String,
        genericName: json['genericName']! as String,
        category: DrugCategory.fromCode(json['category']! as String),
        baseUnit: json['baseUnit']! as String,
        packUnit: json['packUnit']! as String,
        unitsPerPack: (json['unitsPerPack']! as num).toInt(),
        packsPerBox: (json['packsPerBox']! as num).toInt(),
        sellPriceBaseIdr: (json['sellPriceBaseIdr']! as num).toInt(),
        sellPricePackIdr: (json['sellPricePackIdr']! as num).toInt(),
        minStockBase: (json['minStockBase']! as num).toInt(),
        isActive: (json['isActive'] as bool?) ?? true,
        updatedAt: DateTime.parse(json['updatedAt']! as String),
      );
}

class DrugBatch {
  final String id;
  final String drugId;
  final String batchNo;
  final String supplierName;
  final DateTime expiryDate;
  final DateTime receivedAt;
  final int costPerBaseIdr;
  final int initialQtyBase;
  final int qtyRemainingBase;
  final BatchStatus status;
  final String? disposalNote;

  const DrugBatch({
    required this.id,
    required this.drugId,
    required this.batchNo,
    required this.supplierName,
    required this.expiryDate,
    required this.receivedAt,
    required this.costPerBaseIdr,
    required this.initialQtyBase,
    required this.qtyRemainingBase,
    required this.status,
    this.disposalNote,
  });

  bool isExpiredOn(DateTime today) =>
      !dateOnly(expiryDate).isAfter(dateOnly(today));

  int daysUntilExpiry(DateTime today) =>
      dateOnly(expiryDate).difference(dateOnly(today)).inDays;

  ExpiryTier expiryTierOn(DateTime today) {
    if (status == BatchStatus.disposed) return ExpiryTier.expired;
    final days = daysUntilExpiry(today);
    if (days <= 0) return ExpiryTier.expired;
    if (days <= 7) return ExpiryTier.critical7d;
    if (days <= 30) return ExpiryTier.warning30d;
    return ExpiryTier.safe;
  }

  bool isEligibleForSaleOn(DateTime today) =>
      status == BatchStatus.active &&
      qtyRemainingBase > 0 &&
      !isExpiredOn(today);

  DrugBatch copyWith({
    int? qtyRemainingBase,
    BatchStatus? status,
    String? disposalNote,
  }) {
    return DrugBatch(
      id: id,
      drugId: drugId,
      batchNo: batchNo,
      supplierName: supplierName,
      expiryDate: expiryDate,
      receivedAt: receivedAt,
      costPerBaseIdr: costPerBaseIdr,
      initialQtyBase: initialQtyBase,
      qtyRemainingBase: qtyRemainingBase ?? this.qtyRemainingBase,
      status: status ?? this.status,
      disposalNote: disposalNote ?? this.disposalNote,
    );
  }

  Map<String, Object?> toJson() => {
        '_id': id,
        'drugId': drugId,
        'batchNo': batchNo,
        'supplierName': supplierName,
        'expiryDate': formatDateIso(expiryDate),
        'receivedAt': receivedAt.toIso8601String(),
        'costPerBaseIdr': costPerBaseIdr,
        'initialQtyBase': initialQtyBase,
        'qtyRemainingBase': qtyRemainingBase,
        'status': status.code,
        'disposalNote': disposalNote,
      };

  factory DrugBatch.fromJson(Map<String, Object?> json) => DrugBatch(
        id: json['_id']! as String,
        drugId: json['drugId']! as String,
        batchNo: json['batchNo']! as String,
        supplierName: json['supplierName']! as String,
        expiryDate: parseDateOnly(json['expiryDate']! as String),
        receivedAt: DateTime.parse(json['receivedAt']! as String),
        costPerBaseIdr: (json['costPerBaseIdr']! as num).toInt(),
        initialQtyBase: (json['initialQtyBase']! as num).toInt(),
        qtyRemainingBase: (json['qtyRemainingBase']! as num).toInt(),
        status: BatchStatus.fromCode(json['status']! as String),
        disposalNote: json['disposalNote'] as String?,
      );
}

class PatientProfile {
  final String id;
  final String name;
  final String phone;
  final List<String> allergyKeywords;
  final String notes;
  final int visitCount;
  final DateTime? lastVisitAt;

  const PatientProfile({
    required this.id,
    required this.name,
    required this.phone,
    required this.allergyKeywords,
    this.notes = '',
    this.visitCount = 0,
    this.lastVisitAt,
  });

  PatientProfile copyWith({
    String? name,
    String? phone,
    List<String>? allergyKeywords,
    String? notes,
    int? visitCount,
    DateTime? lastVisitAt,
  }) {
    return PatientProfile(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      allergyKeywords: allergyKeywords ?? this.allergyKeywords,
      notes: notes ?? this.notes,
      visitCount: visitCount ?? this.visitCount,
      lastVisitAt: lastVisitAt ?? this.lastVisitAt,
    );
  }

  Map<String, Object?> toJson() => {
        '_id': id,
        'name': name,
        'phone': phone,
        'allergyKeywords': allergyKeywords,
        'notes': notes,
        'visitCount': visitCount,
        'lastVisitAt': lastVisitAt?.toIso8601String(),
      };

  factory PatientProfile.fromJson(Map<String, Object?> json) => PatientProfile(
        id: json['_id']! as String,
        name: json['name']! as String,
        phone: json['phone']! as String,
        allergyKeywords: ((json['allergyKeywords'] as List<Object?>?) ?? const [])
            .map((e) => e.toString())
            .toList(growable: false),
        notes: (json['notes'] as String?) ?? '',
        visitCount: ((json['visitCount'] as num?) ?? 0).toInt(),
        lastVisitAt: json['lastVisitAt'] == null
            ? null
            : DateTime.parse(json['lastVisitAt']! as String),
      );
}

class BatchAllocation {
  final String batchId;
  final String batchNo;
  final DateTime expiryDate;
  final int qtyBase;
  final int costPerBaseIdr;

  const BatchAllocation({
    required this.batchId,
    required this.batchNo,
    required this.expiryDate,
    required this.qtyBase,
    required this.costPerBaseIdr,
  });

  int get cogsIdr => qtyBase * costPerBaseIdr;

  Map<String, Object?> toJson() => {
        'batchId': batchId,
        'batchNo': batchNo,
        'expiryDate': formatDateIso(expiryDate),
        'qtyBase': qtyBase,
        'costPerBaseIdr': costPerBaseIdr,
      };

  factory BatchAllocation.fromJson(Map<String, Object?> json) =>
      BatchAllocation(
        batchId: json['batchId']! as String,
        batchNo: json['batchNo']! as String,
        expiryDate: parseDateOnly(json['expiryDate']! as String),
        qtyBase: (json['qtyBase']! as num).toInt(),
        costPerBaseIdr: (json['costPerBaseIdr']! as num).toInt(),
      );
}

class SaleLine {
  final String drugId;
  final String drugNameSnapshot;
  final DrugCategory categorySnapshot;
  final SaleUnitMode unitMode;
  final String unitLabel;
  final int unitQty;
  final int conversionToBase;
  final int baseQtyDeducted;
  final int unitSellPriceIdr;
  final int lineSubtotalIdr;
  final int lineCogsIdr;
  final List<BatchAllocation> allocations;

  const SaleLine({
    required this.drugId,
    required this.drugNameSnapshot,
    required this.categorySnapshot,
    required this.unitMode,
    required this.unitLabel,
    required this.unitQty,
    required this.conversionToBase,
    required this.baseQtyDeducted,
    required this.unitSellPriceIdr,
    required this.lineSubtotalIdr,
    required this.lineCogsIdr,
    required this.allocations,
  });

  Map<String, Object?> toJson() => {
        'drugId': drugId,
        'drugNameSnapshot': drugNameSnapshot,
        'categorySnapshot': categorySnapshot.code,
        'unitMode': unitMode.code,
        'unitLabel': unitLabel,
        'unitQty': unitQty,
        'conversionToBase': conversionToBase,
        'baseQtyDeducted': baseQtyDeducted,
        'unitSellPriceIdr': unitSellPriceIdr,
        'lineSubtotalIdr': lineSubtotalIdr,
        'lineCogsIdr': lineCogsIdr,
        'allocations': allocations.map((e) => e.toJson()).toList(growable: false),
      };

  factory SaleLine.fromJson(Map<String, Object?> json) => SaleLine(
        drugId: json['drugId']! as String,
        drugNameSnapshot: json['drugNameSnapshot']! as String,
        categorySnapshot:
            DrugCategory.fromCode(json['categorySnapshot']! as String),
        unitMode: SaleUnitMode.fromCode(json['unitMode']! as String),
        unitLabel: json['unitLabel']! as String,
        unitQty: (json['unitQty']! as num).toInt(),
        conversionToBase: (json['conversionToBase']! as num).toInt(),
        baseQtyDeducted: (json['baseQtyDeducted']! as num).toInt(),
        unitSellPriceIdr: (json['unitSellPriceIdr']! as num).toInt(),
        lineSubtotalIdr: (json['lineSubtotalIdr']! as num).toInt(),
        lineCogsIdr: (json['lineCogsIdr']! as num).toInt(),
        allocations: (json['allocations']! as List<Object?>)
            .map((e) => BatchAllocation.fromJson(e! as Map<String, Object?>))
            .toList(growable: false),
      );
}

class SaleTransaction {
  final String id;
  final String invoiceNo;
  final String shiftId;
  final String cashierName;
  final String? patientId;
  final String? patientNameSnapshot;
  final String? prescriptionNo;
  final String? doctorName;
  final String? allergyOverrideReason;
  final List<SaleLine> lines;
  final int totalSellIdr;
  final int totalCogsIdr;
  final int grossMarginIdr;
  final PaymentMethod paymentMethod;
  final int paidIdr;
  final int changeIdr;
  final DateTime createdAt;

  const SaleTransaction({
    required this.id,
    required this.invoiceNo,
    required this.shiftId,
    required this.cashierName,
    this.patientId,
    this.patientNameSnapshot,
    this.prescriptionNo,
    this.doctorName,
    this.allergyOverrideReason,
    required this.lines,
    required this.totalSellIdr,
    required this.totalCogsIdr,
    required this.grossMarginIdr,
    required this.paymentMethod,
    required this.paidIdr,
    required this.changeIdr,
    required this.createdAt,
  });

  Map<String, Object?> toJson() => {
        '_id': id,
        'invoiceNo': invoiceNo,
        'shiftId': shiftId,
        'cashierName': cashierName,
        'patientId': patientId,
        'patientNameSnapshot': patientNameSnapshot,
        'prescriptionNo': prescriptionNo,
        'doctorName': doctorName,
        'allergyOverrideReason': allergyOverrideReason,
        'lines': lines.map((e) => e.toJson()).toList(growable: false),
        'totalSellIdr': totalSellIdr,
        'totalCogsIdr': totalCogsIdr,
        'grossMarginIdr': grossMarginIdr,
        'paymentMethod': paymentMethod.code,
        'paidIdr': paidIdr,
        'changeIdr': changeIdr,
        'createdAt': createdAt.toIso8601String(),
      };

  factory SaleTransaction.fromJson(Map<String, Object?> json) =>
      SaleTransaction(
        id: json['_id']! as String,
        invoiceNo: json['invoiceNo']! as String,
        shiftId: json['shiftId']! as String,
        cashierName: json['cashierName']! as String,
        patientId: json['patientId'] as String?,
        patientNameSnapshot: json['patientNameSnapshot'] as String?,
        prescriptionNo: json['prescriptionNo'] as String?,
        doctorName: json['doctorName'] as String?,
        allergyOverrideReason: json['allergyOverrideReason'] as String?,
        lines: (json['lines']! as List<Object?>)
            .map((e) => SaleLine.fromJson(e! as Map<String, Object?>))
            .toList(growable: false),
        totalSellIdr: (json['totalSellIdr']! as num).toInt(),
        totalCogsIdr: (json['totalCogsIdr']! as num).toInt(),
        grossMarginIdr: (json['grossMarginIdr']! as num).toInt(),
        paymentMethod: PaymentMethod.fromCode(json['paymentMethod']! as String),
        paidIdr: (json['paidIdr']! as num).toInt(),
        changeIdr: (json['changeIdr']! as num).toInt(),
        createdAt: DateTime.parse(json['createdAt']! as String),
      );
}

class CashierShift {
  final String id;
  final String shiftCode;
  final String cashierName;
  final ShiftStatus status;
  final int openingCashIdr;
  final DateTime openedAt;
  final DateTime? closedAt;
  final AuthRole? closedByRole;
  final int expectedCashIdr;
  final int expectedQrisIdr;
  final int expectedTransferIdr;
  final int? actualCashIdr;
  final int? cashVarianceIdr;
  final String? closingNote;

  const CashierShift({
    required this.id,
    required this.shiftCode,
    required this.cashierName,
    required this.status,
    required this.openingCashIdr,
    required this.openedAt,
    this.closedAt,
    this.closedByRole,
    required this.expectedCashIdr,
    required this.expectedQrisIdr,
    required this.expectedTransferIdr,
    this.actualCashIdr,
    this.cashVarianceIdr,
    this.closingNote,
  });

  CashierShift copyWith({
    ShiftStatus? status,
    DateTime? closedAt,
    AuthRole? closedByRole,
    int? expectedCashIdr,
    int? expectedQrisIdr,
    int? expectedTransferIdr,
    int? actualCashIdr,
    int? cashVarianceIdr,
    String? closingNote,
  }) {
    return CashierShift(
      id: id,
      shiftCode: shiftCode,
      cashierName: cashierName,
      status: status ?? this.status,
      openingCashIdr: openingCashIdr,
      openedAt: openedAt,
      closedAt: closedAt ?? this.closedAt,
      closedByRole: closedByRole ?? this.closedByRole,
      expectedCashIdr: expectedCashIdr ?? this.expectedCashIdr,
      expectedQrisIdr: expectedQrisIdr ?? this.expectedQrisIdr,
      expectedTransferIdr: expectedTransferIdr ?? this.expectedTransferIdr,
      actualCashIdr: actualCashIdr ?? this.actualCashIdr,
      cashVarianceIdr: cashVarianceIdr ?? this.cashVarianceIdr,
      closingNote: closingNote ?? this.closingNote,
    );
  }

  Map<String, Object?> toJson() => {
        '_id': id,
        'shiftCode': shiftCode,
        'cashierName': cashierName,
        'status': status.code,
        'openingCashIdr': openingCashIdr,
        'openedAt': openedAt.toIso8601String(),
        'closedAt': closedAt?.toIso8601String(),
        'closedByRole': closedByRole?.code,
        'expectedCashIdr': expectedCashIdr,
        'expectedQrisIdr': expectedQrisIdr,
        'expectedTransferIdr': expectedTransferIdr,
        'actualCashIdr': actualCashIdr,
        'cashVarianceIdr': cashVarianceIdr,
        'closingNote': closingNote,
      };

  factory CashierShift.fromJson(Map<String, Object?> json) => CashierShift(
        id: json['_id']! as String,
        shiftCode: json['shiftCode']! as String,
        cashierName: json['cashierName']! as String,
        status: ShiftStatus.fromCode(json['status']! as String),
        openingCashIdr: (json['openingCashIdr']! as num).toInt(),
        openedAt: DateTime.parse(json['openedAt']! as String),
        closedAt: json['closedAt'] == null
            ? null
            : DateTime.parse(json['closedAt']! as String),
        closedByRole: json['closedByRole'] == null
            ? null
            : AuthRole.fromCode(json['closedByRole']! as String),
        expectedCashIdr: (json['expectedCashIdr']! as num).toInt(),
        expectedQrisIdr: (json['expectedQrisIdr']! as num).toInt(),
        expectedTransferIdr: (json['expectedTransferIdr']! as num).toInt(),
        actualCashIdr: (json['actualCashIdr'] as num?)?.toInt(),
        cashVarianceIdr: (json['cashVarianceIdr'] as num?)?.toInt(),
        closingNote: json['closingNote'] as String?,
      );
}

class StockJournalEntry {
  final int seq;
  final String entryId;
  final JournalActionType actionType;
  final String? drugId;
  final String? batchId;
  final int deltaQtyBase;
  final AuthRole actorRole;
  final String actorName;
  final String referenceId;
  final String note;
  final DateTime occurredAt;
  final String prevCrc32;
  final String crc32;

  const StockJournalEntry({
    required this.seq,
    required this.entryId,
    required this.actionType,
    this.drugId,
    this.batchId,
    required this.deltaQtyBase,
    required this.actorRole,
    required this.actorName,
    required this.referenceId,
    required this.note,
    required this.occurredAt,
    required this.prevCrc32,
    required this.crc32,
  });

  String canonicalPayload() => jsonEncode({
        'seq': seq,
        'entryId': entryId,
        'actionType': actionType.code,
        'drugId': drugId,
        'batchId': batchId,
        'deltaQtyBase': deltaQtyBase,
        'actorRole': actorRole.code,
        'actorName': actorName,
        'referenceId': referenceId,
        'note': note,
        'occurredAt': occurredAt.toIso8601String(),
        'prevCrc32': prevCrc32,
      });

  Map<String, Object?> toJson() => {
        '_id': entryId,
        'seq': seq,
        'entryId': entryId,
        'actionType': actionType.code,
        'drugId': drugId,
        'batchId': batchId,
        'deltaQtyBase': deltaQtyBase,
        'actorRole': actorRole.code,
        'actorName': actorName,
        'referenceId': referenceId,
        'note': note,
        'occurredAt': occurredAt.toIso8601String(),
        'prevCrc32': prevCrc32,
        'crc32': crc32,
      };

  factory StockJournalEntry.fromJson(Map<String, Object?> json) =>
      StockJournalEntry(
        seq: (json['seq']! as num).toInt(),
        entryId: json['entryId']! as String,
        actionType: JournalActionType.fromCode(json['actionType']! as String),
        drugId: json['drugId'] as String?,
        batchId: json['batchId'] as String?,
        deltaQtyBase: (json['deltaQtyBase']! as num).toInt(),
        actorRole: AuthRole.fromCode(json['actorRole']! as String),
        actorName: json['actorName']! as String,
        referenceId: json['referenceId']! as String,
        note: json['note']! as String,
        occurredAt: DateTime.parse(json['occurredAt']! as String),
        prevCrc32: json['prevCrc32']! as String,
        crc32: json['crc32']! as String,
      );
}

class JournalIntegrityResult {
  final bool isValid;
  final int totalEntries;
  final int? brokenAtSeq;
  final String reason;

  const JournalIntegrityResult({
    required this.isValid,
    required this.totalEntries,
    this.brokenAtSeq,
    required this.reason,
  });
}

class SyncOutboxRecord {
  final String id;
  final String collection;
  final String documentId;
  final String operation;
  final int revision;
  final Map<String, Object?> payload;
  final String status;
  final DateTime queuedAt;

  const SyncOutboxRecord({
    required this.id,
    required this.collection,
    required this.documentId,
    required this.operation,
    required this.revision,
    required this.payload,
    required this.status,
    required this.queuedAt,
  });

  SyncOutboxRecord copyWith({String? status}) => SyncOutboxRecord(
        id: id,
        collection: collection,
        documentId: documentId,
        operation: operation,
        revision: revision,
        payload: payload,
        status: status ?? this.status,
        queuedAt: queuedAt,
      );

  Map<String, Object?> toJson() => {
        '_id': id,
        'collection': collection,
        'documentId': documentId,
        'operation': operation,
        'revision': revision,
        'payload': payload,
        'status': status,
        'queuedAt': queuedAt.toIso8601String(),
      };

  factory SyncOutboxRecord.fromJson(Map<String, Object?> json) =>
      SyncOutboxRecord(
        id: json['_id']! as String,
        collection: json['collection']! as String,
        documentId: json['documentId']! as String,
        operation: json['operation']! as String,
        revision: (json['revision']! as num).toInt(),
        payload: Map<String, Object?>.from(json['payload']! as Map),
        status: json['status']! as String,
        queuedAt: DateTime.parse(json['queuedAt']! as String),
      );
}

class PharmacyConfig {
  final String pharmacyName;
  final String siaNumber;
  final String phone;
  final String address;
  final String kasirPinSalt;
  final String kasirPinHash;
  final String adminPinSalt;
  final String adminPinHash;
  final int failedPinAttempts;
  final DateTime? pinLockedUntil;
  final DateTime seededAt;

  const PharmacyConfig({
    required this.pharmacyName,
    required this.siaNumber,
    required this.phone,
    required this.address,
    required this.kasirPinSalt,
    required this.kasirPinHash,
    required this.adminPinSalt,
    required this.adminPinHash,
    this.failedPinAttempts = 0,
    this.pinLockedUntil,
    required this.seededAt,
  });

  PharmacyConfig copyWith({
    String? kasirPinSalt,
    String? kasirPinHash,
    String? adminPinSalt,
    String? adminPinHash,
    int? failedPinAttempts,
    DateTime? pinLockedUntil,
    bool clearPinLock = false,
  }) {
    return PharmacyConfig(
      pharmacyName: pharmacyName,
      siaNumber: siaNumber,
      phone: phone,
      address: address,
      kasirPinSalt: kasirPinSalt ?? this.kasirPinSalt,
      kasirPinHash: kasirPinHash ?? this.kasirPinHash,
      adminPinSalt: adminPinSalt ?? this.adminPinSalt,
      adminPinHash: adminPinHash ?? this.adminPinHash,
      failedPinAttempts: failedPinAttempts ?? this.failedPinAttempts,
      pinLockedUntil:
          clearPinLock ? null : (pinLockedUntil ?? this.pinLockedUntil),
      seededAt: seededAt,
    );
  }

  Map<String, Object?> toJson() => {
        'pharmacyName': pharmacyName,
        'siaNumber': siaNumber,
        'phone': phone,
        'address': address,
        'kasirPinSalt': kasirPinSalt,
        'kasirPinHash': kasirPinHash,
        'adminPinSalt': adminPinSalt,
        'adminPinHash': adminPinHash,
        'failedPinAttempts': failedPinAttempts,
        'pinLockedUntil': pinLockedUntil?.toIso8601String(),
        'seededAt': seededAt.toIso8601String(),
      };

  factory PharmacyConfig.fromJson(Map<String, Object?> json) => PharmacyConfig(
        pharmacyName: json['pharmacyName']! as String,
        siaNumber: json['siaNumber']! as String,
        phone: json['phone']! as String,
        address: json['address']! as String,
        kasirPinSalt: json['kasirPinSalt']! as String,
        kasirPinHash: json['kasirPinHash']! as String,
        adminPinSalt: json['adminPinSalt']! as String,
        adminPinHash: json['adminPinHash']! as String,
        failedPinAttempts: ((json['failedPinAttempts'] as num?) ?? 0).toInt(),
        pinLockedUntil: json['pinLockedUntil'] == null
            ? null
            : DateTime.parse(json['pinLockedUntil']! as String),
        seededAt: DateTime.parse(json['seededAt']! as String),
      );
}

class PharmacyState {
  final int revision;
  final PharmacyConfig config;
  final List<DrugProduct> drugs;
  final List<DrugBatch> batches;
  final List<PatientProfile> patients;
  final List<CashierShift> shifts;
  final List<SaleTransaction> sales;
  final List<StockJournalEntry> journal;
  final List<SyncOutboxRecord> outbox;

  const PharmacyState({
    required this.revision,
    required this.config,
    required this.drugs,
    required this.batches,
    required this.patients,
    required this.shifts,
    required this.sales,
    required this.journal,
    required this.outbox,
  });

  PharmacyState copyWith({
    int? revision,
    PharmacyConfig? config,
    List<DrugProduct>? drugs,
    List<DrugBatch>? batches,
    List<PatientProfile>? patients,
    List<CashierShift>? shifts,
    List<SaleTransaction>? sales,
    List<StockJournalEntry>? journal,
    List<SyncOutboxRecord>? outbox,
  }) {
    return PharmacyState(
      revision: revision ?? this.revision,
      config: config ?? this.config,
      drugs: drugs ?? this.drugs,
      batches: batches ?? this.batches,
      patients: patients ?? this.patients,
      shifts: shifts ?? this.shifts,
      sales: sales ?? this.sales,
      journal: journal ?? this.journal,
      outbox: outbox ?? this.outbox,
    );
  }
}

class CartItemInput {
  final String drugId;
  final SaleUnitMode unitMode;
  final int quantity;

  const CartItemInput({
    required this.drugId,
    required this.unitMode,
    required this.quantity,
  });
}

class CartLinePreview {
  final DrugProduct drug;
  final SaleUnitMode unitMode;
  final int unitQty;
  final int baseQtyNeeded;
  final int unitPriceIdr;
  final int subtotalIdr;
  final int estimatedCogsIdr;
  final List<BatchAllocation> allocations;

  const CartLinePreview({
    required this.drug,
    required this.unitMode,
    required this.unitQty,
    required this.baseQtyNeeded,
    required this.unitPriceIdr,
    required this.subtotalIdr,
    required this.estimatedCogsIdr,
    required this.allocations,
  });
}

class CartSafetySummary {
  final bool requiresPrescription;
  final List<String> matchedAllergies;
  final int totalSellIdr;
  final int totalEstimatedCogsIdr;

  const CartSafetySummary({
    required this.requiresPrescription,
    required this.matchedAllergies,
    required this.totalSellIdr,
    required this.totalEstimatedCogsIdr,
  });

  bool get hasAllergyConflict => matchedAllergies.isNotEmpty;
}

String whatsappReceiptText(SaleTransaction tx, PharmacyConfig config) {
  final buf = StringBuffer()
    ..writeln('*${config.pharmacyName}*')
    ..writeln('${config.siaNumber} • ${config.phone}')
    ..writeln('No. Nota: ${tx.invoiceNo}')
    ..writeln('Waktu: ${tx.createdAt.toIso8601String().substring(0, 16).replaceFirst('T', ' ')}')
    ..writeln('Kasir: ${tx.cashierName}');
  if (tx.patientNameSnapshot != null) {
    buf.writeln('Pasien: ${tx.patientNameSnapshot}');
  }
  if (tx.prescriptionNo != null && tx.prescriptionNo!.isNotEmpty) {
    buf.writeln('Resep: ${tx.prescriptionNo} (${tx.doctorName ?? '-'})');
  }
  buf.writeln('---');
  for (final line in tx.lines) {
    final batchTags = line.allocations
        .map((a) => '${a.batchNo} ED ${formatDateIso(a.expiryDate)}')
        .join(', ');
    buf.writeln(
      '• ${line.drugNameSnapshot} (${line.unitQty} ${line.unitLabel}) = ${formatIdr(line.lineSubtotalIdr)}',
    );
    buf.writeln('  Batch FEFO: $batchTags');
  }
  buf
    ..writeln('---')
    ..writeln('Total: ${formatIdr(tx.totalSellIdr)}')
    ..writeln('Metode: ${tx.paymentMethod.label} | Bayar: ${formatIdr(tx.paidIdr)}');
  if (tx.changeIdr > 0) {
    buf.writeln('Kembali: ${formatIdr(tx.changeIdr)}');
  }
  buf.writeln('Terima kasih, semoga lekas sembuh.');
  return buf.toString().trimRight();
}
