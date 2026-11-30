import 'package:umkm_app/domain/models.dart';

class FefoAllocator {
  static List<DrugBatch> sortedEligibleBatches(
    List<DrugBatch> batches,
    String drugId,
    DateTime today,
  ) {
    final eligible = batches
        .where((b) => b.drugId == drugId && b.isEligibleForSaleOn(today))
        .toList();
    eligible.sort((a, b) {
      final expCmp = dateOnly(a.expiryDate).compareTo(dateOnly(b.expiryDate));
      if (expCmp != 0) return expCmp;
      final recCmp = a.receivedAt.compareTo(b.receivedAt);
      if (recCmp != 0) return recCmp;
      return a.id.compareTo(b.id);
    });
    return eligible;
  }

  static int safeStockBase(
    List<DrugBatch> batches,
    String drugId,
    DateTime today,
  ) {
    var total = 0;
    for (final b in batches) {
      if (b.drugId == drugId && b.isEligibleForSaleOn(today)) {
        total += b.qtyRemainingBase;
      }
    }
    return total;
  }

  static int expiredStockBase(
    List<DrugBatch> batches,
    String drugId,
    DateTime today,
  ) {
    var total = 0;
    for (final b in batches) {
      if (b.drugId == drugId &&
          b.status == BatchStatus.active &&
          b.qtyRemainingBase > 0 &&
          b.isExpiredOn(today)) {
        total += b.qtyRemainingBase;
      }
    }
    return total;
  }

  static List<BatchAllocation> allocate({
    required DrugProduct drug,
    required List<DrugBatch> batches,
    required int neededBaseQty,
    required DateTime today,
  }) {
    if (neededBaseQty <= 0) {
      throw const DomainException('Jumlah permintaan harus lebih dari 0.');
    }

    final candidates = sortedEligibleBatches(batches, drug.id, today);
    final totalAvailable = candidates.fold<int>(0, (s, b) => s + b.qtyRemainingBase);
    final expiredHeld = expiredStockBase(batches, drug.id, today);

    if (totalAvailable < neededBaseQty) {
      final expiredNote = expiredHeld > 0
          ? ' ($expiredHeld ${drug.baseUnit} kadaluwarsa terkunci tidak boleh dijual)'
          : '';
      throw DomainException(
        'Stok aman ${drug.name} hanya $totalAvailable ${drug.baseUnit}, kurang dari $neededBaseQty ${drug.baseUnit}$expiredNote.',
      );
    }

    var remaining = neededBaseQty;
    final allocations = <BatchAllocation>[];
    for (final batch in candidates) {
      if (remaining == 0) break;
      final take =
          batch.qtyRemainingBase >= remaining ? remaining : batch.qtyRemainingBase;
      allocations.add(
        BatchAllocation(
          batchId: batch.id,
          batchNo: batch.batchNo,
          expiryDate: batch.expiryDate,
          qtyBase: take,
          costPerBaseIdr: batch.costPerBaseIdr,
        ),
      );
      remaining -= take;
    }
    return allocations;
  }
}

class SafetyPolicyEngine {
  static List<String> detectAllergyMatches({
    required PatientProfile? patient,
    required List<DrugProduct> cartDrugs,
  }) {
    if (patient == null || patient.allergyKeywords.isEmpty) return const [];
    final hits = <String>[];
    for (final drug in cartDrugs) {
      final hay = '${drug.name} ${drug.genericName} ${drug.sku}'.toLowerCase();
      for (final keyword in patient.allergyKeywords) {
        final clean = keyword.trim().toLowerCase();
        if (clean.isNotEmpty && hay.contains(clean)) {
          final label = '${drug.name} (alergi "$keyword")';
          if (!hits.contains(label)) {
            hits.add(label);
          }
        }
      }
    }
    return hits;
  }

  static void enforceCheckoutSafety({
    required List<DrugProduct> cartDrugs,
    required PatientProfile? patient,
    required String? prescriptionNo,
    required String? doctorName,
    required AuthRole sessionRole,
    required String? allergyOverrideReason,
  }) {
    final needsRx = cartDrugs.any((d) => d.category.requiresPrescription);
    if (needsRx) {
      if (prescriptionNo == null || prescriptionNo.trim().length < 3) {
        throw const DomainException(
          'Keranjang memuat Obat Keras: nomor resep wajib diisi (min. 3 karakter).',
        );
      }
      if (doctorName == null || doctorName.trim().length < 3) {
        throw const DomainException(
          'Keranjang memuat Obat Keras: nama dokter penulis resep wajib diisi (min. 3 karakter).',
        );
      }
    }

    final allergyHits = detectAllergyMatches(
      patient: patient,
      cartDrugs: cartDrugs,
    );
    if (allergyHits.isNotEmpty) {
      if (sessionRole != AuthRole.apotekerAdmin) {
        throw DomainException(
          'Peringatan Alergi (${allergyHits.join(', ')}): hanya Apoteker/Admin yang berwenang melakukan override.',
        );
      }
      if (allergyOverrideReason == null ||
          allergyOverrideReason.trim().length < 5) {
        throw DomainException(
          'Peringatan Alergi (${allergyHits.join(', ')}): wajib isi alasan klinis override Apoteker (min. 5 karakter).',
        );
      }
    }
  }
}
