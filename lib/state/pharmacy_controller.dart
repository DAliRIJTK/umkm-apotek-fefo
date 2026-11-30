import 'package:flutter/foundation.dart';

import 'package:umkm_app/data/pharmacy_store_repository.dart';
import 'package:umkm_app/domain/fefo_engine.dart';
import 'package:umkm_app/domain/models.dart';
import 'package:umkm_app/domain/security.dart';

class PharmacyController extends ChangeNotifier {
  final PharmacyStoreRepository repository;
  final DateTime Function() clock;
  final PinRateLimiter _rateLimiter;

  PharmacyState? _state;
  AuthRole _sessionRole = AuthRole.locked;
  String _activeActorName = 'Terkunci';
  JournalIntegrityResult? _lastIntegrity;
  Future<void> _mutationQueue = Future<void>.value();
  int _idNonce = 0;

  PharmacyController({
    required this.repository,
    DateTime Function()? clock,
    PinRateLimiter? rateLimiter,
  })  : clock = clock ?? DateTime.now,
        _rateLimiter = rateLimiter ?? PinRateLimiter();

  bool get isInitialized => _state != null;

  PharmacyState get state {
    final s = _state;
    if (s == null) {
      throw const DomainException('Controller belum diinisialisasi.');
    }
    return s;
  }

  AuthRole get sessionRole => _sessionRole;
  String get activeActorName => _activeActorName;
  bool get isAuthenticated => _sessionRole != AuthRole.locked;
  bool get isAdminUnlocked => _sessionRole == AuthRole.apotekerAdmin;
  JournalIntegrityResult? get lastIntegrity => _lastIntegrity;

  CashierShift? get activeShift {
    for (final s in state.shifts) {
      if (s.status == ShiftStatus.open) return s;
    }
    return null;
  }

  int remainingLockoutSeconds() => _rateLimiter.remainingLockSeconds(clock());

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final next = _mutationQueue.then((_) => action());
    _mutationQueue = next.then((_) {}, onError: (_) {});
    return next;
  }

  String _nextId(String prefix) {
    _idNonce += 1;
    final rev = _state?.revision ?? 0;
    return '$prefix-r$rev-$_idNonce';
  }

  Future<void> init() => _enqueue(() async {
        final loaded = await repository.loadState();
        _state = loaded;
        _rateLimiter.hydrate(
          failedAttempts: loaded.config.failedPinAttempts,
          lockedUntil: loaded.config.pinLockedUntil,
        );
        _lastIntegrity = await repository.verifyJournalIntegrity();
        notifyListeners();
      });

  List<DrugBatch> batchesForDrug(String drugId) {
    final list = state.batches.where((b) => b.drugId == drugId).toList();
    list.sort((a, b) {
      final expCmp = dateOnly(a.expiryDate).compareTo(dateOnly(b.expiryDate));
      if (expCmp != 0) return expCmp;
      return a.receivedAt.compareTo(b.receivedAt);
    });
    return list;
  }

  int safeStockBaseForDrug(String drugId) =>
      FefoAllocator.safeStockBase(state.batches, drugId, clock());

  int expiredStockBaseForDrug(String drugId) =>
      FefoAllocator.expiredStockBase(state.batches, drugId, clock());

  DrugBatch? nextFefoBatchForDrug(String drugId) {
    final sorted =
        FefoAllocator.sortedEligibleBatches(state.batches, drugId, clock());
    return sorted.isEmpty ? null : sorted.first;
  }

  ({
    List<DrugBatch> nextBatches,
    List<SaleLine> lines,
    List<CartLinePreview> previews,
    List<DrugProduct> cartDrugs,
    int totalSell,
    int totalCogs,
  }) _allocateWorkingCart({
    required PharmacyState current,
    required List<CartItemInput> items,
    required DateTime today,
  }) {
    final workingBatches = List<DrugBatch>.from(current.batches);
    final lines = <SaleLine>[];
    final previews = <CartLinePreview>[];
    final cartDrugs = <DrugProduct>[];
    var totalSell = 0;
    var totalCogs = 0;

    for (final item in items) {
      if (item.quantity <= 0) {
        throw const DomainException('Kuantitas item harus lebih dari 0.');
      }
      final drug = current.drugs.firstWhere(
        (d) => d.id == item.drugId,
        orElse: () =>
            throw DomainException('Obat ${item.drugId} tidak ditemukan.'),
      );
      if (!drug.isActive) {
        throw DomainException('${drug.name} sedang dinonaktifkan.');
      }
      final conv = drug.conversionToBase(item.unitMode);
      final neededBase = item.quantity * conv;
      final allocations = FefoAllocator.allocate(
        drug: drug,
        batches: workingBatches,
        neededBaseQty: neededBase,
        today: today,
      );
      for (final alloc in allocations) {
        final idx = workingBatches.indexWhere((b) => b.id == alloc.batchId);
        final target = workingBatches[idx];
        final nextQty = target.qtyRemainingBase - alloc.qtyBase;
        workingBatches[idx] = target.copyWith(
          qtyRemainingBase: nextQty,
          status: nextQty == 0 ? BatchStatus.depleted : BatchStatus.active,
        );
      }

      final unitPrice = drug.priceForUnit(item.unitMode);
      final subtotal = item.quantity * unitPrice;
      final cogs = allocations.fold<int>(0, (sum, a) => sum + a.cogsIdr);
      lines.add(
        SaleLine(
          drugId: drug.id,
          drugNameSnapshot: drug.name,
          categorySnapshot: drug.category,
          unitMode: item.unitMode,
          unitLabel: drug.unitLabel(item.unitMode),
          unitQty: item.quantity,
          conversionToBase: conv,
          baseQtyDeducted: neededBase,
          unitSellPriceIdr: unitPrice,
          lineSubtotalIdr: subtotal,
          lineCogsIdr: cogs,
          allocations: allocations,
        ),
      );
      previews.add(
        CartLinePreview(
          drug: drug,
          unitMode: item.unitMode,
          unitQty: item.quantity,
          baseQtyNeeded: neededBase,
          unitPriceIdr: unitPrice,
          subtotalIdr: subtotal,
          estimatedCogsIdr: cogs,
          allocations: allocations,
        ),
      );
      cartDrugs.add(drug);
      totalSell += subtotal;
      totalCogs += cogs;
    }

    return (
      nextBatches: workingBatches,
      lines: lines,
      previews: previews,
      cartDrugs: cartDrugs,
      totalSell: totalSell,
      totalCogs: totalCogs,
    );
  }

  (List<CartLinePreview>, CartSafetySummary) previewCart({
    required List<CartItemInput> items,
    String? patientId,
  }) {
    final current = state;
    final allocated = _allocateWorkingCart(
      current: current,
      items: items,
      today: clock(),
    );

    PatientProfile? patient;
    if (patientId != null && patientId.isNotEmpty) {
      patient = current.patients.firstWhere(
        (p) => p.id == patientId,
        orElse: () =>
            throw const DomainException('Profil pasien tidak ditemukan.'),
      );
    }

    final allergyHits = SafetyPolicyEngine.detectAllergyMatches(
      patient: patient,
      cartDrugs: allocated.cartDrugs,
    );
    final summary = CartSafetySummary(
      requiresPrescription:
          allocated.cartDrugs.any((d) => d.category.requiresPrescription),
      matchedAllergies: allergyHits,
      totalSellIdr: allocated.totalSell,
      totalEstimatedCogsIdr: allocated.totalCogs,
    );
    return (allocated.previews, summary);
  }

  Future<void> _persistPinLockState() async {
    final current = state;
    final nextCfg = current.config.copyWith(
      failedPinAttempts: _rateLimiter.failedAttempts,
      pinLockedUntil: _rateLimiter.lockedUntil,
      clearPinLock: _rateLimiter.lockedUntil == null,
    );
    _state = await repository.saveState(
      current.copyWith(config: nextCfg),
      expectedRevision: current.revision,
    );
  }

  Future<AuthRole> unlockWithPin(String pin) => _enqueue(() async {
        final now = clock();
        _rateLimiter.ensureNotLocked(now);
        if (!PinSecurityService.isValidPinFormat(pin)) {
          _rateLimiter.recordFailure(now);
          await _persistPinLockState();
          notifyListeners();
          throw const DomainException('Format PIN wajib 4–8 digit angka.');
        }

        final cfg = state.config;
        AuthRole matched = AuthRole.locked;
        if (PinSecurityService.verifyPin(
          pin,
          cfg.adminPinSalt,
          cfg.adminPinHash,
        )) {
          matched = AuthRole.apotekerAdmin;
        } else if (PinSecurityService.verifyPin(
          pin,
          cfg.kasirPinSalt,
          cfg.kasirPinHash,
        )) {
          matched = AuthRole.kasir;
        }

        if (matched == AuthRole.locked) {
          _rateLimiter.recordFailure(now);
          await _persistPinLockState();
          notifyListeners();
          final lockedNow = _rateLimiter.isLocked(now);
          throw DomainException(
            lockedNow
                ? 'PIN salah 5× berturut-turut. Sesi dikunci ${_rateLimiter.remainingLockSeconds(now)} detik.'
                : 'PIN salah. Periksa kembali PIN Kasir atau PIN Apoteker.',
          );
        }

        _rateLimiter.reset();
        await _persistPinLockState();
        _sessionRole = matched;
        _activeActorName = matched == AuthRole.apotekerAdmin
            ? 'Apt. Rahma (Admin)'
            : (activeShift?.cashierName ?? 'Kasir Shift');
        notifyListeners();
        return matched;
      });

  Future<void> lockSession() => _enqueue(() async {
        _sessionRole = AuthRole.locked;
        _activeActorName = 'Terkunci';
        notifyListeners();
      });

  void _requireRole(AuthRole minimum) {
    if (_sessionRole == AuthRole.locked) {
      throw const DomainException('Buka kunci PIN terlebih dahulu.');
    }
    if (minimum == AuthRole.apotekerAdmin &&
        _sessionRole != AuthRole.apotekerAdmin) {
      throw const DomainException(
        'Aksi ini membutuhkan otorisasi PIN Apoteker / Admin.',
      );
    }
  }

  StockJournalEntry _buildJournalEntry({
    required int seq,
    required JournalActionType actionType,
    String? drugId,
    String? batchId,
    required int deltaQtyBase,
    required String referenceId,
    required String note,
    required String prevCrc32,
    AuthRole? actorRoleOverride,
    String? actorNameOverride,
  }) {
    final role = actorRoleOverride ?? _sessionRole;
    final name = actorNameOverride ?? _activeActorName;
    return Crc32Digest.sealEntry(
      seq: seq,
      entryId: 'JRN-${seq.toString().padLeft(4, '0')}',
      actionType: actionType,
      drugId: drugId,
      batchId: batchId,
      deltaQtyBase: deltaQtyBase,
      actorRole: role,
      actorName: name,
      referenceId: referenceId,
      note: note,
      occurredAt: clock(),
      prevCrc32: prevCrc32,
    );
  }

  String _lastCrc32(PharmacyState current) => current.journal.isEmpty
      ? Crc32Digest.genesisCrc32
      : current.journal.last.crc32;

  SyncOutboxRecord _buildOutbox(
    String collection,
    String docId,
    String operation,
    int revision,
    Map<String, Object?> payload,
  ) {
    return SyncOutboxRecord(
      id: _nextId('OUT'),
      collection: collection,
      documentId: docId,
      operation: operation,
      revision: revision,
      payload: payload,
      status: 'PENDING',
      queuedAt: clock(),
    );
  }

  Future<SaleTransaction> checkoutSale({
    required List<CartItemInput> items,
    String? patientId,
    String? prescriptionNo,
    String? doctorName,
    String? allergyOverrideReason,
    required PaymentMethod paymentMethod,
    required int paidIdr,
  }) =>
      _enqueue(() async {
        _requireRole(AuthRole.kasir);
        if (items.isEmpty) {
          throw const DomainException('Keranjang penjualan masih kosong.');
        }

        final current = state;
        final shift = current.shifts.firstWhere(
          (s) => s.status == ShiftStatus.open,
          orElse: () => throw const DomainException(
            'Belum ada shift kasir OPEN. Buka shift terlebih dahulu.',
          ),
        );

        final today = clock();
        final patient = (patientId != null && patientId.isNotEmpty)
            ? current.patients.firstWhere(
                (p) => p.id == patientId,
                orElse: () =>
                    throw const DomainException('Profil pasien tidak ditemukan.'),
              )
            : null;

        final allocated = _allocateWorkingCart(
          current: current,
          items: items,
          today: today,
        );
        final workingBatches = allocated.nextBatches;
        final lines = allocated.lines;
        final cartDrugs = allocated.cartDrugs;
        final totalSell = allocated.totalSell;
        final totalCogs = allocated.totalCogs;

        SafetyPolicyEngine.enforceCheckoutSafety(
          cartDrugs: cartDrugs,
          patient: patient,
          prescriptionNo: prescriptionNo,
          doctorName: doctorName,
          sessionRole: _sessionRole,
          allergyOverrideReason: allergyOverrideReason,
        );

        if (paymentMethod == PaymentMethod.tunai) {
          if (paidIdr < totalSell) {
            throw DomainException(
              'Uang tunai (${formatIdr(paidIdr)}) kurang dari total (${formatIdr(totalSell)}).',
            );
          }
        } else if (paidIdr != totalSell) {
          throw DomainException(
            'Pembayaran ${paymentMethod.label} harus pas sebesar ${formatIdr(totalSell)}.',
          );
        }

        final changeIdr =
            paymentMethod == PaymentMethod.tunai ? paidIdr - totalSell : 0;
        final invoiceSeq = (current.sales.length + 1).toString().padLeft(3, '0');
        final dateTag = formatDateIso(today).replaceAll('-', '');
        final invoiceNo = 'APTK-$dateTag-$invoiceSeq';

        final tx = SaleTransaction(
          id: _nextId('TRX'),
          invoiceNo: invoiceNo,
          shiftId: shift.id,
          cashierName: shift.cashierName,
          patientId: patient?.id,
          patientNameSnapshot: patient?.name,
          prescriptionNo: prescriptionNo?.trim().isEmpty == true
              ? null
              : prescriptionNo?.trim(),
          doctorName:
              doctorName?.trim().isEmpty == true ? null : doctorName?.trim(),
          allergyOverrideReason: allergyOverrideReason?.trim().isEmpty == true
              ? null
              : allergyOverrideReason?.trim(),
          lines: lines,
          totalSellIdr: totalSell,
          totalCogsIdr: totalCogs,
          grossMarginIdr: totalSell - totalCogs,
          paymentMethod: paymentMethod,
          paidIdr: paidIdr,
          changeIdr: changeIdr,
          createdAt: today,
        );

        final nextShifts = current.shifts.map((s) {
          if (s.id != shift.id) return s;
          return s.copyWith(
            expectedCashIdr: s.expectedCashIdr +
                (paymentMethod == PaymentMethod.tunai ? totalSell : 0),
            expectedQrisIdr: s.expectedQrisIdr +
                (paymentMethod == PaymentMethod.qris ? totalSell : 0),
            expectedTransferIdr: s.expectedTransferIdr +
                (paymentMethod == PaymentMethod.transfer ? totalSell : 0),
          );
        }).toList(growable: false);

        final nextPatients = patient == null
            ? current.patients
            : current.patients
                .map(
                  (p) => p.id == patient.id
                      ? p.copyWith(
                          visitCount: p.visitCount + 1,
                          lastVisitAt: today,
                        )
                      : p,
                )
                .toList(growable: false);

        final overrideNote =
            (allergyOverrideReason != null && allergyOverrideReason.trim().isNotEmpty)
                ? ' [Override Alergi: ${allergyOverrideReason.trim()}]'
                : '';
        final newEntries = <StockJournalEntry>[];
        var prev = _lastCrc32(current);
        var nextSeq = current.journal.length;
        for (final line in lines) {
          for (final alloc in line.allocations) {
            nextSeq += 1;
            final entry = _buildJournalEntry(
              seq: nextSeq,
              actionType: JournalActionType.saleFefoDeduct,
              drugId: line.drugId,
              batchId: alloc.batchId,
              deltaQtyBase: -alloc.qtyBase,
              referenceId: invoiceNo,
              note:
                  'FEFO ${line.drugNameSnapshot} (${alloc.batchNo} ED ${formatDateIso(alloc.expiryDate)})$overrideNote',
              prevCrc32: prev,
            );
            newEntries.add(entry);
            prev = entry.crc32;
          }
        }

        final nextRev = current.revision + 1;
        final nextOutbox = <SyncOutboxRecord>[
          ...current.outbox,
          _buildOutbox('sales', tx.id, 'INSERT', nextRev, tx.toJson()),
        ];

        final saved = await repository.saveState(
          current.copyWith(
            batches: workingBatches,
            patients: nextPatients,
            shifts: nextShifts,
            sales: [...current.sales, tx],
            outbox: nextOutbox,
          ),
          expectedRevision: current.revision,
          newJournalEntries: newEntries,
        );
        _state = saved;
        _lastIntegrity = await repository.verifyJournalIntegrity();
        notifyListeners();
        return tx;
      });

  Future<DrugBatch> receiveBatch({
    required String drugId,
    required String batchNo,
    required String supplierName,
    required DateTime expiryDate,
    required SaleUnitMode inputUnitMode,
    required int quantity,
    required int totalPurchaseCostIdr,
  }) =>
      _enqueue(() async {
        _requireRole(AuthRole.kasir);
        final current = state;
        final drug = current.drugs.firstWhere(
          (d) => d.id == drugId,
          orElse: () => throw DomainException('Obat $drugId tidak ditemukan.'),
        );
        final cleanBatchNo = batchNo.trim().toUpperCase();
        if (cleanBatchNo.isEmpty || supplierName.trim().isEmpty) {
          throw const DomainException('Nomor batch dan nama PBF wajib diisi.');
        }
        if (current.batches.any(
          (b) => b.drugId == drug.id && b.batchNo == cleanBatchNo,
        )) {
          throw DomainException(
            'Nomor batch $cleanBatchNo sudah tercatat untuk ${drug.name}.',
          );
        }
        if (quantity <= 0) {
          throw const DomainException('Jumlah penerimaan batch harus > 0.');
        }
        if (totalPurchaseCostIdr <= 0) {
          throw const DomainException('Total harga beli PBF harus lebih dari Rp 0.');
        }
        final today = clock();
        if (!dateOnly(expiryDate).isAfter(dateOnly(today))) {
          throw const DomainException(
            'Batch yang sudah melewati/sama dengan tanggal hari ini tidak boleh diterima.',
          );
        }

        final qtyBase = quantity * drug.conversionToBase(inputUnitMode);
        final costPerBase = (totalPurchaseCostIdr / qtyBase).round();
        if (costPerBase <= 0) {
          throw const DomainException('HPP per satuan dasar harus lebih dari Rp 0.');
        }

        final batch = DrugBatch(
          id: _nextId('BTH'),
          drugId: drug.id,
          batchNo: cleanBatchNo,
          supplierName: supplierName.trim(),
          expiryDate: dateOnly(expiryDate),
          receivedAt: today,
          costPerBaseIdr: costPerBase,
          initialQtyBase: qtyBase,
          qtyRemainingBase: qtyBase,
          status: BatchStatus.active,
        );

        final entry = _buildJournalEntry(
          seq: current.journal.length + 1,
          actionType: JournalActionType.receiveBatch,
          drugId: drug.id,
          batchId: batch.id,
          deltaQtyBase: qtyBase,
          referenceId: batch.batchNo,
          note:
              'Terima $quantity ${drug.unitLabel(inputUnitMode)} ($qtyBase ${drug.baseUnit}) dari ${batch.supplierName}',
          prevCrc32: _lastCrc32(current),
        );

        final nextRev = current.revision + 1;
        final saved = await repository.saveState(
          current.copyWith(
            batches: [...current.batches, batch],
            outbox: [
              ...current.outbox,
              _buildOutbox('batches', batch.id, 'INSERT', nextRev, batch.toJson()),
            ],
          ),
          expectedRevision: current.revision,
          newJournalEntries: [entry],
        );
        _state = saved;
        _lastIntegrity = await repository.verifyJournalIntegrity();
        notifyListeners();
        return batch;
      });

  Future<DrugBatch> adjustStockOpname({
    required String batchId,
    required int countedQtyBase,
    required String reason,
  }) =>
      _enqueue(() async {
        _requireRole(AuthRole.apotekerAdmin);
        if (countedQtyBase < 0) {
          throw const DomainException('Hasil hitung fisik opname tidak boleh negatif.');
        }
        if (reason.trim().length < 4) {
          throw const DomainException('Alasan opname wajib diisi (min. 4 karakter).');
        }
        final current = state;
        final idx = current.batches.indexWhere((b) => b.id == batchId);
        if (idx < 0) {
          throw DomainException('Batch $batchId tidak ditemukan.');
        }
        final target = current.batches[idx];
        if (target.status == BatchStatus.disposed) {
          throw const DomainException('Batch yang sudah dimusnahkan tidak dapat di-opname.');
        }
        final delta = countedQtyBase - target.qtyRemainingBase;
        final updated = target.copyWith(
          qtyRemainingBase: countedQtyBase,
          status: countedQtyBase == 0 ? BatchStatus.depleted : BatchStatus.active,
        );
        final nextBatches = List<DrugBatch>.from(current.batches)
          ..[idx] = updated;

        final entry = _buildJournalEntry(
          seq: current.journal.length + 1,
          actionType: JournalActionType.opnameAdjust,
          drugId: target.drugId,
          batchId: target.id,
          deltaQtyBase: delta,
          referenceId: target.batchNo,
          note: 'Opname fisik ($countedQtyBase): ${reason.trim()}',
          prevCrc32: _lastCrc32(current),
        );

        final nextRev = current.revision + 1;
        final saved = await repository.saveState(
          current.copyWith(
            batches: nextBatches,
            outbox: [
              ...current.outbox,
              _buildOutbox('batches', updated.id, 'UPDATE', nextRev, updated.toJson()),
            ],
          ),
          expectedRevision: current.revision,
          newJournalEntries: [entry],
        );
        _state = saved;
        _lastIntegrity = await repository.verifyJournalIntegrity();
        notifyListeners();
        return updated;
      });

  Future<DrugBatch> disposeExpiredBatch({
    required String batchId,
    required String note,
  }) =>
      _enqueue(() async {
        _requireRole(AuthRole.apotekerAdmin);
        if (note.trim().length < 4) {
          throw const DomainException('Nomor berita acara / catatan pemusnahan wajib diisi.');
        }
        final current = state;
        final idx = current.batches.indexWhere((b) => b.id == batchId);
        if (idx < 0) {
          throw DomainException('Batch $batchId tidak ditemukan.');
        }
        final target = current.batches[idx];
        if (target.status == BatchStatus.disposed) {
          throw const DomainException('Batch ini sudah berstatus dimusnahkan.');
        }
        if (!target.isExpiredOn(clock())) {
          throw const DomainException(
            'Hanya batch kadaluwarsa yang dapat dimusnahkan langsung; gunakan Opname untuk batch aktif.',
          );
        }

        final disposed = target.copyWith(
          qtyRemainingBase: 0,
          status: BatchStatus.disposed,
          disposalNote: note.trim(),
        );
        final nextBatches = List<DrugBatch>.from(current.batches)
          ..[idx] = disposed;

        final entry = _buildJournalEntry(
          seq: current.journal.length + 1,
          actionType: JournalActionType.disposeExpired,
          drugId: target.drugId,
          batchId: target.id,
          deltaQtyBase: -target.qtyRemainingBase,
          referenceId: target.batchNo,
          note: 'Pemusnahan ED ${formatDateIso(target.expiryDate)}: ${note.trim()}',
          prevCrc32: _lastCrc32(current),
        );

        final nextRev = current.revision + 1;
        final saved = await repository.saveState(
          current.copyWith(
            batches: nextBatches,
            outbox: [
              ...current.outbox,
              _buildOutbox('batches', disposed.id, 'DISPOSE', nextRev, disposed.toJson()),
            ],
          ),
          expectedRevision: current.revision,
          newJournalEntries: [entry],
        );
        _state = saved;
        _lastIntegrity = await repository.verifyJournalIntegrity();
        notifyListeners();
        return disposed;
      });

  Future<CashierShift> openShift({
    required String cashierName,
    required int openingCashIdr,
  }) =>
      _enqueue(() async {
        _requireRole(AuthRole.kasir);
        if (cashierName.trim().isEmpty) {
          throw const DomainException('Nama kasir wajib diisi.');
        }
        if (openingCashIdr < 0) {
          throw const DomainException('Modal awal laci tidak boleh negatif.');
        }
        final current = state;
        if (current.shifts.any((s) => s.status == ShiftStatus.open)) {
          throw const DomainException('Masih ada shift yang berstatus OPEN.');
        }
        final today = clock();
        final seqNum = (current.shifts.length + 1).toString().padLeft(2, '0');
        final shiftCode = 'SHF-${formatDateIso(today).replaceAll('-', '')}-$seqNum';
        final shift = CashierShift(
          id: _nextId('SHF'),
          shiftCode: shiftCode,
          cashierName: cashierName.trim(),
          status: ShiftStatus.open,
          openingCashIdr: openingCashIdr,
          openedAt: today,
          expectedCashIdr: openingCashIdr,
          expectedQrisIdr: 0,
          expectedTransferIdr: 0,
        );

        final entry = _buildJournalEntry(
          seq: current.journal.length + 1,
          actionType: JournalActionType.shiftOpen,
          deltaQtyBase: 0,
          referenceId: shift.shiftCode,
          note: 'Buka shift ${shift.cashierName} (modal ${formatIdr(openingCashIdr)})',
          prevCrc32: _lastCrc32(current),
        );
        final nextRev = current.revision + 1;
        final saved = await repository.saveState(
          current.copyWith(
            shifts: [...current.shifts, shift],
            outbox: [
              ...current.outbox,
              _buildOutbox('cashier_shifts', shift.id, 'INSERT', nextRev, shift.toJson()),
            ],
          ),
          expectedRevision: current.revision,
          newJournalEntries: [entry],
        );
        _state = saved;
        if (_sessionRole == AuthRole.kasir) {
          _activeActorName = shift.cashierName;
        }
        _lastIntegrity = await repository.verifyJournalIntegrity();
        notifyListeners();
        return shift;
      });

  Future<CashierShift> closeActiveShift({
    required int actualCashIdr,
    required String note,
  }) =>
      _enqueue(() async {
        _requireRole(AuthRole.apotekerAdmin);
        if (actualCashIdr < 0) {
          throw const DomainException('Nominal uang fisik laci tidak boleh negatif.');
        }
        final current = state;
        final idx = current.shifts.indexWhere((s) => s.status == ShiftStatus.open);
        if (idx < 0) {
          throw const DomainException('Tidak ada shift OPEN yang bisa ditutup.');
        }
        final open = current.shifts[idx];
        final variance = actualCashIdr - open.expectedCashIdr;
        if (variance != 0 && note.trim().length < 4) {
          throw const DomainException(
            'Terdapat selisih kas laci: wajib isi catatan penyebab selisih (min. 4 karakter).',
          );
        }
        final closed = open.copyWith(
          status: ShiftStatus.closed,
          closedAt: clock(),
          closedByRole: _sessionRole,
          actualCashIdr: actualCashIdr,
          cashVarianceIdr: variance,
          closingNote: note.trim(),
        );
        final nextShifts = List<CashierShift>.from(current.shifts)
          ..[idx] = closed;

        final entry = _buildJournalEntry(
          seq: current.journal.length + 1,
          actionType: JournalActionType.shiftClose,
          deltaQtyBase: 0,
          referenceId: closed.shiftCode,
          note:
              'Tutup shift (Aktual ${formatIdr(actualCashIdr)}, Selisih ${formatIdr(variance)}): ${note.trim()}',
          prevCrc32: _lastCrc32(current),
        );
        final nextRev = current.revision + 1;
        final saved = await repository.saveState(
          current.copyWith(
            shifts: nextShifts,
            outbox: [
              ...current.outbox,
              _buildOutbox('cashier_shifts', closed.id, 'CLOSE', nextRev, closed.toJson()),
            ],
          ),
          expectedRevision: current.revision,
          newJournalEntries: [entry],
        );
        _state = saved;
        _lastIntegrity = await repository.verifyJournalIntegrity();
        notifyListeners();
        return closed;
      });

  Future<DrugProduct> updateDrugPricing({
    required String drugId,
    required int sellPriceBaseIdr,
    required int sellPricePackIdr,
    required int minStockBase,
  }) =>
      _enqueue(() async {
        _requireRole(AuthRole.apotekerAdmin);
        if (sellPriceBaseIdr <= 0 || sellPricePackIdr <= 0 || minStockBase < 0) {
          throw const DomainException('Harga jual harus > 0 dan stok minimum >= 0.');
        }
        final current = state;
        final idx = current.drugs.indexWhere((d) => d.id == drugId);
        if (idx < 0) {
          throw DomainException('Obat $drugId tidak ditemukan.');
        }
        final updated = current.drugs[idx].copyWith(
          sellPriceBaseIdr: sellPriceBaseIdr,
          sellPricePackIdr: sellPricePackIdr,
          minStockBase: minStockBase,
          updatedAt: clock(),
        );
        final nextDrugs = List<DrugProduct>.from(current.drugs)..[idx] = updated;
        final entry = _buildJournalEntry(
          seq: current.journal.length + 1,
          actionType: JournalActionType.catalogUpsert,
          drugId: updated.id,
          deltaQtyBase: 0,
          referenceId: updated.sku,
          note:
              'Ubah tarif ${updated.name}: ${formatIdr(sellPriceBaseIdr)}/${updated.baseUnit}, ${formatIdr(sellPricePackIdr)}/${updated.packUnit}',
          prevCrc32: _lastCrc32(current),
        );
        final nextRev = current.revision + 1;
        final saved = await repository.saveState(
          current.copyWith(
            drugs: nextDrugs,
            outbox: [
              ...current.outbox,
              _buildOutbox('drugs', updated.id, 'UPDATE', nextRev, updated.toJson()),
            ],
          ),
          expectedRevision: current.revision,
          newJournalEntries: [entry],
        );
        _state = saved;
        _lastIntegrity = await repository.verifyJournalIntegrity();
        notifyListeners();
        return updated;
      });

  Future<DrugProduct> addDrugProduct({
    required String sku,
    required String name,
    required String genericName,
    required DrugCategory category,
    required String baseUnit,
    required String packUnit,
    required int unitsPerPack,
    required int packsPerBox,
    required int sellPriceBaseIdr,
    required int sellPricePackIdr,
    required int minStockBase,
  }) =>
      _enqueue(() async {
        _requireRole(AuthRole.apotekerAdmin);
        final cleanSku = sku.trim().toUpperCase();
        if (cleanSku.isEmpty || name.trim().isEmpty || genericName.trim().isEmpty) {
          throw const DomainException('SKU, nama obat, dan nama generik wajib diisi.');
        }
        if (unitsPerPack < 1 ||
            packsPerBox < 1 ||
            sellPriceBaseIdr <= 0 ||
            sellPricePackIdr <= 0 ||
            minStockBase < 0) {
          throw const DomainException('Angka satuan dan harga harus valid (> 0).');
        }
        final current = state;
        if (current.drugs.any((d) => d.sku == cleanSku)) {
          throw DomainException('SKU $cleanSku sudah terdaftar di katalog.');
        }
        final product = DrugProduct(
          id: _nextId('OBT'),
          sku: cleanSku,
          name: name.trim(),
          genericName: genericName.trim(),
          category: category,
          baseUnit: baseUnit.trim(),
          packUnit: packUnit.trim(),
          unitsPerPack: unitsPerPack,
          packsPerBox: packsPerBox,
          sellPriceBaseIdr: sellPriceBaseIdr,
          sellPricePackIdr: sellPricePackIdr,
          minStockBase: minStockBase,
          updatedAt: clock(),
        );
        final entry = _buildJournalEntry(
          seq: current.journal.length + 1,
          actionType: JournalActionType.catalogUpsert,
          drugId: product.id,
          deltaQtyBase: 0,
          referenceId: product.sku,
          note: 'Tambah obat baru ${product.name} (${product.category.label})',
          prevCrc32: _lastCrc32(current),
        );
        final nextRev = current.revision + 1;
        final saved = await repository.saveState(
          current.copyWith(
            drugs: [...current.drugs, product],
            outbox: [
              ...current.outbox,
              _buildOutbox('drugs', product.id, 'INSERT', nextRev, product.toJson()),
            ],
          ),
          expectedRevision: current.revision,
          newJournalEntries: [entry],
        );
        _state = saved;
        _lastIntegrity = await repository.verifyJournalIntegrity();
        notifyListeners();
        return product;
      });

  Future<PatientProfile> upsertPatient({
    String? id,
    required String name,
    required String phone,
    required List<String> allergyKeywords,
    String notes = '',
  }) =>
      _enqueue(() async {
        _requireRole(AuthRole.apotekerAdmin);
        if (name.trim().isEmpty || phone.trim().length < 8) {
          throw const DomainException('Nama pasien dan nomor HP (min. 8 digit) wajib diisi.');
        }
        final cleanAllergies = allergyKeywords
            .map((e) => e.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toSet()
            .toList(growable: false);

        final current = state;
        final List<PatientProfile> nextPatients;
        final PatientProfile target;
        if (id != null && current.patients.any((p) => p.id == id)) {
          final idx = current.patients.indexWhere((p) => p.id == id);
          target = current.patients[idx].copyWith(
            name: name.trim(),
            phone: phone.trim(),
            allergyKeywords: cleanAllergies,
            notes: notes.trim(),
          );
          nextPatients = List<PatientProfile>.from(current.patients)
            ..[idx] = target;
        } else {
          target = PatientProfile(
            id: _nextId('PAT'),
            name: name.trim(),
            phone: phone.trim(),
            allergyKeywords: cleanAllergies,
            notes: notes.trim(),
          );
          nextPatients = [...current.patients, target];
        }

        final nextRev = current.revision + 1;
        final saved = await repository.saveState(
          current.copyWith(
            patients: nextPatients,
            outbox: [
              ...current.outbox,
              _buildOutbox('patients', target.id, 'UPSERT', nextRev, target.toJson()),
            ],
          ),
          expectedRevision: current.revision,
        );
        _state = saved;
        notifyListeners();
        return target;
      });

  Future<void> changePin({
    required AuthRole targetRole,
    required String currentAdminPin,
    required String newPin,
  }) =>
      _enqueue(() async {
        if (targetRole == AuthRole.locked) {
          throw const DomainException('Pilih peran PIN yang valid.');
        }
        final now = clock();
        _rateLimiter.ensureNotLocked(now);
        final current = state;
        if (!PinSecurityService.verifyPin(
          currentAdminPin,
          current.config.adminPinSalt,
          current.config.adminPinHash,
        )) {
          _rateLimiter.recordFailure(now);
          _sessionRole = AuthRole.locked;
          _activeActorName = 'Terkunci';
          notifyListeners();
          throw const DomainException('PIN Apoteker saat ini tidak cocok.');
        }
        if (!PinSecurityService.isValidPinFormat(newPin)) {
          throw const DomainException('PIN baru wajib 4–8 digit angka.');
        }

        final newSalt = PinSecurityService.generateSaltHex();
        final newHash = PinSecurityService.hashPin(newPin, newSalt);

        // Pastikan PIN Kasir dan PIN Apoteker tidak identik
        if (targetRole == AuthRole.kasir &&
            PinSecurityService.verifyPin(
              newPin,
              current.config.adminPinSalt,
              current.config.adminPinHash,
            )) {
          throw const DomainException('PIN Kasir tidak boleh sama dengan PIN Apoteker.');
        }
        if (targetRole == AuthRole.apotekerAdmin &&
            PinSecurityService.verifyPin(
              newPin,
              current.config.kasirPinSalt,
              current.config.kasirPinHash,
            )) {
          throw const DomainException('PIN Apoteker tidak boleh sama dengan PIN Kasir.');
        }

        final nextConfig = targetRole == AuthRole.apotekerAdmin
            ? current.config.copyWith(adminPinSalt: newSalt, adminPinHash: newHash)
            : current.config.copyWith(kasirPinSalt: newSalt, kasirPinHash: newHash);

        final entry = _buildJournalEntry(
          seq: current.journal.length + 1,
          actionType: JournalActionType.authEvent,
          deltaQtyBase: 0,
          referenceId: targetRole.code,
          note: 'Pembaruan kredensial PIN ${targetRole.label}',
          prevCrc32: _lastCrc32(current),
          actorRoleOverride: AuthRole.apotekerAdmin,
          actorNameOverride: 'Apt. Rahma (Admin)',
        );
        final saved = await repository.saveState(
          current.copyWith(config: nextConfig),
          expectedRevision: current.revision,
          newJournalEntries: [entry],
        );
        _state = saved;
        _rateLimiter.reset();
        _lastIntegrity = await repository.verifyJournalIntegrity();
        notifyListeners();
      });

  Future<JournalIntegrityResult> verifyJournalIntegrity() => _enqueue(() async {
        final result = await repository.verifyJournalIntegrity();
        _lastIntegrity = result;
        notifyListeners();
        return result;
      });

  Future<int> syncOutboxBatch() => _enqueue(() async {
        _requireRole(AuthRole.apotekerAdmin);
        final current = state;
        final pendingCount =
            current.outbox.where((o) => o.status == 'PENDING').length;
        if (pendingCount == 0) return 0;

        final nextOutbox = current.outbox
            .map(
              (o) => o.status == 'PENDING' ? o.copyWith(status: 'SYNCED') : o,
            )
            .toList(growable: false);
        _state = await repository.saveState(
          current.copyWith(outbox: nextOutbox),
          expectedRevision: current.revision,
        );
        notifyListeners();
        return pendingCount;
      });
}
