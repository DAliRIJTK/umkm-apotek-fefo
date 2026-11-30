import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:umkm_app/domain/models.dart';
import 'package:umkm_app/state/pharmacy_controller.dart';
import 'package:umkm_app/ui/theme/app_theme.dart';
import 'package:umkm_app/ui/widgets/pin_dialogs.dart';
import 'package:umkm_app/ui/widgets/shared_widgets.dart';

enum _InventoryFilter {
  all('Semua'),
  warning30d('H-30'),
  critical7d('Kritis H-7'),
  expired('ED Terkunci'),
  lowStock('Stok Menipis');

  final String label;
  const _InventoryFilter(this.label);
}

class InventoryScreen extends StatefulWidget {
  final PharmacyController controller;

  const InventoryScreen({super.key, required this.controller});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  _InventoryFilter _filter = _InventoryFilter.all;
  String? _actionFeedback;

  Future<bool> _ensureRole(AuthRole minimum) async {
    final ctrl = widget.controller;
    final hasAccess = minimum == AuthRole.apotekerAdmin
        ? ctrl.isAdminUnlocked
        : ctrl.isAuthenticated;
    if (hasAccess) return true;

    final reason = minimum == AuthRole.apotekerAdmin
        ? 'Masukkan PIN Apoteker / Admin untuk melanjutkan aksi ini.'
        : 'Masukkan PIN Kasir atau Apoteker untuk melanjutkan aksi ini.';
    await showPinUnlockDialog(context, ctrl, reason: reason);
    if (!mounted) return false;

    final granted = minimum == AuthRole.apotekerAdmin
        ? ctrl.isAdminUnlocked
        : ctrl.isAuthenticated;
    if (!granted && ctrl.isAuthenticated) {
      setState(() {
        _actionFeedback =
            'Aksi ini membutuhkan otorisasi PIN Apoteker / Admin.';
      });
    }
    return granted;
  }

  Future<void> _openReceiveBatch(DrugProduct drug) async {
    if (!await _ensureRole(AuthRole.kasir)) return;
    if (!mounted) return;
    setState(() => _actionFeedback = null);
    await showDialog<DrugBatch>(
      context: context,
      builder: (_) => _ReceiveBatchDialog(
        controller: widget.controller,
        drug: drug,
      ),
    );
  }

  Future<void> _openUpdatePricing(DrugProduct drug) async {
    if (!await _ensureRole(AuthRole.apotekerAdmin)) return;
    if (!mounted) return;
    setState(() => _actionFeedback = null);
    await showDialog<DrugProduct>(
      context: context,
      builder: (_) => _UpdatePricingDialog(
        controller: widget.controller,
        drug: drug,
      ),
    );
  }

  Future<void> _openOpname(DrugProduct drug, DrugBatch batch) async {
    if (!await _ensureRole(AuthRole.apotekerAdmin)) return;
    if (!mounted) return;
    setState(() => _actionFeedback = null);
    await showDialog<DrugBatch>(
      context: context,
      builder: (_) => _OpnameDialog(
        controller: widget.controller,
        drug: drug,
        batch: batch,
      ),
    );
  }

  Future<void> _openDisposeExpired(DrugProduct drug, DrugBatch batch) async {
    if (!await _ensureRole(AuthRole.apotekerAdmin)) return;
    if (!mounted) return;
    setState(() => _actionFeedback = null);
    await showDialog<DrugBatch>(
      context: context,
      builder: (_) => _DisposeExpiredDialog(
        controller: widget.controller,
        drug: drug,
        batch: batch,
      ),
    );
  }

  bool _matchesFilter(DrugProduct drug, DateTime today) {
    final batches = widget.controller.batchesForDrug(drug.id);
    switch (_filter) {
      case _InventoryFilter.all:
        return true;
      case _InventoryFilter.warning30d:
        return batches.any(
          (b) =>
              b.status != BatchStatus.disposed &&
              b.qtyRemainingBase > 0 &&
              b.expiryTierOn(today) == ExpiryTier.warning30d,
        );
      case _InventoryFilter.critical7d:
        return batches.any(
          (b) =>
              b.status != BatchStatus.disposed &&
              b.qtyRemainingBase > 0 &&
              b.expiryTierOn(today) == ExpiryTier.critical7d,
        );
      case _InventoryFilter.expired:
        return widget.controller.expiredStockBaseForDrug(drug.id) > 0;
      case _InventoryFilter.lowStock:
        return widget.controller.safeStockBaseForDrug(drug.id) <=
            drug.minStockBase;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        if (!widget.controller.isInitialized) {
          return const Center(child: CircularProgressIndicator());
        }

        final state = widget.controller.state;
        final today = widget.controller.clock();
        final activeDrugs =
            state.drugs.where((d) => d.isActive).toList(growable: false);

        var criticalCount = 0;
        var warning30Count = 0;
        var expiredCount = 0;
        for (final b in state.batches) {
          if (b.status == BatchStatus.disposed || b.qtyRemainingBase <= 0) {
            continue;
          }
          switch (b.expiryTierOn(today)) {
            case ExpiryTier.critical7d:
              criticalCount += 1;
            case ExpiryTier.warning30d:
              warning30Count += 1;
            case ExpiryTier.expired:
              expiredCount += 1;
            case ExpiryTier.safe:
              break;
          }
        }

        final filteredDrugs = activeDrugs
            .where((d) => _matchesFilter(d, today))
            .toList(growable: false);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SectionHeader(
              title: 'Inventori & Batch FEFO',
              subtitle: 'Pantau masa kedaluwarsa, opname fisik, dan penerimaan PBF',
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final tileWidth = constraints.maxWidth >= 340
                    ? (constraints.maxWidth - 8) / 2
                    : constraints.maxWidth;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SizedBox(
                      width: tileWidth,
                      child: MetricTile(
                        label: 'Total SKU',
                        value: '${activeDrugs.length}',
                      ),
                    ),
                    SizedBox(
                      width: tileWidth,
                      child: MetricTile(
                        label: 'Batch Kritis H-7',
                        value: '$criticalCount',
                        valueColor:
                            criticalCount > 0 ? t.danger : t.textPrimary,
                      ),
                    ),
                    SizedBox(
                      width: tileWidth,
                      child: MetricTile(
                        label: 'Batch H-30',
                        value: '$warning30Count',
                        valueColor:
                            warning30Count > 0 ? t.warning : t.textPrimary,
                      ),
                    ),
                    SizedBox(
                      width: tileWidth,
                      child: MetricTile(
                        label: 'Batch ED Terkunci',
                        value: '$expiredCount',
                        valueColor:
                            expiredCount > 0 ? t.danger : t.textPrimary,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in _InventoryFilter.values)
                  FilterChip(
                    label: Text(f.label),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    selected: _filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
              ],
            ),
            LiveErrorText(message: _actionFeedback),
            const SizedBox(height: 12),
            if (filteredDrugs.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'Tidak ada obat pada filter "${_filter.label}".',
                    style: TextStyle(color: t.textSecondary),
                  ),
                ),
              )
            else
              for (final drug in filteredDrugs) ...[
                _InventoryDrugCard(
                  drug: drug,
                  today: today,
                  safeStockBase:
                      widget.controller.safeStockBaseForDrug(drug.id),
                  expiredStockBase:
                      widget.controller.expiredStockBaseForDrug(drug.id),
                  batches: widget.controller.batchesForDrug(drug.id),
                  onReceiveBatch: () => _openReceiveBatch(drug),
                  onUpdatePricing: () => _openUpdatePricing(drug),
                  onOpname: (batch) => _openOpname(drug, batch),
                  onDisposeExpired: (batch) => _openDisposeExpired(drug, batch),
                ),
                const SizedBox(height: 12),
              ],
          ],
        );
      },
    );
  }
}

class _InventoryDrugCard extends StatelessWidget {
  final DrugProduct drug;
  final DateTime today;
  final int safeStockBase;
  final int expiredStockBase;
  final List<DrugBatch> batches;
  final VoidCallback onReceiveBatch;
  final VoidCallback onUpdatePricing;
  final void Function(DrugBatch batch) onOpname;
  final void Function(DrugBatch batch) onDisposeExpired;

  const _InventoryDrugCard({
    required this.drug,
    required this.today,
    required this.safeStockBase,
    required this.expiredStockBase,
    required this.batches,
    required this.onReceiveBatch,
    required this.onUpdatePricing,
    required this.onOpname,
    required this.onDisposeExpired,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final isLow = safeStockBase <= drug.minStockBase;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      drug.name,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: t.textPrimary,
                      ),
                    ),
                    Text(
                      '${drug.genericName} • ${drug.sku}',
                      style: TextStyle(fontSize: 12, color: t.textSecondary),
                    ),
                  ],
                ),
                StatusBadge.forCategory(context, drug.category),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Stok Aman: $safeStockBase ${drug.baseUnit} (Min ${drug.minStockBase})',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isLow ? t.warning : t.accent,
                      ),
                    ),
                    if (isLow)
                      StatusBadge(
                        label: 'Stok Tipis',
                        background: t.warningContainer,
                        foreground: t.warning,
                        borderColor: t.warning,
                        icon: Icons.trending_down,
                      ),
                  ],
                ),
                if (expiredStockBase > 0)
                  Text(
                    'ED Terkunci: $expiredStockBase ${drug.baseUnit}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: t.danger,
                    ),
                  ),
                Text(
                  'Jual: ${formatIdr(drug.sellPriceBaseIdr)}/${drug.baseUnit}'
                  '${drug.unitsPerPack > 1 ? ' • ${formatIdr(drug.sellPricePackIdr)}/${drug.packUnit}' : ''}',
                  style: TextStyle(fontSize: 13, color: t.textPrimary),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: onReceiveBatch,
                  icon: const Icon(Icons.add_box_outlined),
                  label: const Text('+ Terima Batch PBF'),
                ),
                OutlinedButton.icon(
                  onPressed: onUpdatePricing,
                  icon: const Icon(Icons.sell_outlined),
                  label: const Text('Ubah Harga'),
                ),
              ],
            ),
            const Divider(height: 22),
            Text(
              'Daftar Batch FEFO (${batches.length})',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: t.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            if (batches.isEmpty)
              Text(
                'Belum ada batch tercatat untuk produk ini.',
                style: TextStyle(fontSize: 13, color: t.textSecondary),
              )
            else
              for (var i = 0; i < batches.length; i++) ...[
                _BatchTile(
                  drug: drug,
                  batch: batches[i],
                  today: today,
                  onOpname: () => onOpname(batches[i]),
                  onDisposeExpired: () => onDisposeExpired(batches[i]),
                ),
                if (i < batches.length - 1) const SizedBox(height: 8),
              ],
          ],
        ),
      ),
    );
  }
}

class _BatchTile extends StatelessWidget {
  final DrugProduct drug;
  final DrugBatch batch;
  final DateTime today;
  final VoidCallback onOpname;
  final VoidCallback onDisposeExpired;

  const _BatchTile({
    required this.drug,
    required this.batch,
    required this.today,
    required this.onOpname,
    required this.onDisposeExpired,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final tier = batch.expiryTierOn(today);
    final days = batch.daysUntilExpiry(today);
    final isDisposed = batch.status == BatchStatus.disposed;
    final isExpired = batch.isExpiredOn(today);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: t.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Batch ${batch.batchNo} • ${batch.supplierName}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: t.textPrimary,
                    ),
                  ),
                  Text(
                    'ED: ${formatDateIso(batch.expiryDate)} • HPP: ${formatIdr(batch.costPerBaseIdr)}/${drug.baseUnit}',
                    style: TextStyle(fontSize: 12, color: t.textSecondary),
                  ),
                ],
              ),
              if (isDisposed)
                StatusBadge(
                  label: 'Dimusnahkan',
                  background: t.surface,
                  foreground: t.textSecondary,
                  borderColor: t.controlBorder,
                  icon: Icons.delete_sweep_outlined,
                )
              else
                StatusBadge.forExpiryTier(context, tier, days),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Sisa: ${batch.qtyRemainingBase} / ${batch.initialQtyBase} ${drug.baseUnit}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: t.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (!isDisposed && !isExpired)
                OutlinedButton.icon(
                  onPressed: onOpname,
                  icon: const Icon(Icons.fact_check_outlined, size: 18),
                  label: const Text('Opname'),
                ),
              if (!isDisposed && isExpired)
                OutlinedButton.icon(
                  onPressed: onDisposeExpired,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: t.danger,
                    side: BorderSide(color: t.danger, width: 1.2),
                  ),
                  icon: const Icon(Icons.delete_forever_outlined, size: 18),
                  label: const Text('Musnahkan ED'),
                ),
            ],
          ),
          if (isDisposed &&
              batch.disposalNote != null &&
              batch.disposalNote!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Berita Acara: ${batch.disposalNote}',
              style: TextStyle(fontSize: 12, color: t.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReceiveBatchDialog extends StatefulWidget {
  final PharmacyController controller;
  final DrugProduct drug;

  const _ReceiveBatchDialog({
    required this.controller,
    required this.drug,
  });

  @override
  State<_ReceiveBatchDialog> createState() => _ReceiveBatchDialogState();
}

class _ReceiveBatchDialogState extends State<_ReceiveBatchDialog> {
  final TextEditingController _batchNoCtrl = TextEditingController();
  final TextEditingController _supplierCtrl = TextEditingController();
  final TextEditingController _expiryCtrl = TextEditingController();
  final TextEditingController _qtyCtrl = TextEditingController();
  final TextEditingController _costCtrl = TextEditingController();

  late SaleUnitMode _inputUnit;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final modes = widget.drug.availableUnitModes();
    _inputUnit = modes.contains(SaleUnitMode.pack)
        ? SaleUnitMode.pack
        : SaleUnitMode.base;
    final defaultExp = widget.controller.clock().add(const Duration(days: 365));
    _expiryCtrl.text = formatDateIso(defaultExp);
  }

  @override
  void dispose() {
    _batchNoCtrl.dispose();
    _supplierCtrl.dispose();
    _expiryCtrl.dispose();
    _qtyCtrl.dispose();
    _costCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = dateOnly(widget.controller.clock());
    final initial = DateTime.tryParse(_expiryCtrl.text.trim()) ??
        today.add(const Duration(days: 365));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(today)
          ? initial
          : today.add(const Duration(days: 1)),
      firstDate: today.add(const Duration(days: 1)),
      lastDate: today.add(const Duration(days: 3650)),
    );
    if (!mounted || picked == null) return;
    _expiryCtrl.text = formatDateIso(picked);
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final expiryDate = parseDateOnly(_expiryCtrl.text);
      final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
      final totalCost = int.tryParse(_costCtrl.text.trim()) ?? -1;

      final batch = await widget.controller.receiveBatch(
        drugId: widget.drug.id,
        batchNo: _batchNoCtrl.text,
        supplierName: _supplierCtrl.text,
        expiryDate: expiryDate,
        inputUnitMode: _inputUnit,
        quantity: qty,
        totalPurchaseCostIdr: totalCost,
      );
      if (!mounted) return;
      Navigator.of(context).pop(batch);
    } on DomainException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final modes = widget.drug.availableUnitModes();
    return AlertDialog(
      title: Text('Terima Batch PBF • ${widget.drug.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<SaleUnitMode>(
              isExpanded: true,
              initialValue: _inputUnit,
              decoration: const InputDecoration(labelText: 'Satuan Terima'),
              items: [
                for (final m in modes)
                  DropdownMenuItem(
                    value: m,
                    child: Text(
                      '${widget.drug.unitLabel(m)} (${widget.drug.conversionToBase(m)} ${widget.drug.baseUnit})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (val) {
                if (val != null) setState(() => _inputUnit = val);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _batchNoCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Nomor Batch',
                hintText: 'Contoh: KF2612A',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _supplierCtrl,
              decoration: const InputDecoration(
                labelText: 'Nama PBF / Supplier',
                hintText: 'Contoh: PBF Kimia Farma',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _expiryCtrl,
              decoration: InputDecoration(
                labelText: 'Tanggal ED',
                helperText: 'Format YYYY-MM-DD',
                hintText: '2027-12-31',
                suffixIcon: IconButton(
                  tooltip: 'Pilih tanggal kedaluwarsa',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _qtyCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Jumlah (${widget.drug.unitLabel(_inputUnit)})',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _costCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Total Beli (Rp)',
                helperText: 'Total faktur PBF untuk batch ini',
              ),
            ),
            LiveErrorText(message: _error),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: const Text('Simpan Batch'),
        ),
      ],
    );
  }
}

class _UpdatePricingDialog extends StatefulWidget {
  final PharmacyController controller;
  final DrugProduct drug;

  const _UpdatePricingDialog({
    required this.controller,
    required this.drug,
  });

  @override
  State<_UpdatePricingDialog> createState() => _UpdatePricingDialogState();
}

class _UpdatePricingDialogState extends State<_UpdatePricingDialog> {
  late final TextEditingController _basePriceCtrl;
  late final TextEditingController _packPriceCtrl;
  late final TextEditingController _minStockCtrl;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _basePriceCtrl = TextEditingController(
      text: widget.drug.sellPriceBaseIdr.toString(),
    );
    _packPriceCtrl = TextEditingController(
      text: widget.drug.sellPricePackIdr.toString(),
    );
    _minStockCtrl = TextEditingController(
      text: widget.drug.minStockBase.toString(),
    );
  }

  @override
  void dispose() {
    _basePriceCtrl.dispose();
    _packPriceCtrl.dispose();
    _minStockCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final basePrice = int.tryParse(_basePriceCtrl.text.trim()) ?? 0;
      final packPrice = int.tryParse(_packPriceCtrl.text.trim()) ?? 0;
      final minStock = int.tryParse(_minStockCtrl.text.trim()) ?? -1;

      final updated = await widget.controller.updateDrugPricing(
        drugId: widget.drug.id,
        sellPriceBaseIdr: basePrice,
        sellPricePackIdr: packPrice,
        minStockBase: minStock,
      );
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } on DomainException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Ubah Harga • ${widget.drug.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _basePriceCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Harga Jual / ${widget.drug.baseUnit} (Rp)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _packPriceCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Harga Jual / ${widget.drug.packUnit} (Rp)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _minStockCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Batas Stok Minimum (${widget.drug.baseUnit})',
              ),
            ),
            LiveErrorText(message: _error),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: const Text('Simpan Harga'),
        ),
      ],
    );
  }
}

class _OpnameDialog extends StatefulWidget {
  final PharmacyController controller;
  final DrugProduct drug;
  final DrugBatch batch;

  const _OpnameDialog({
    required this.controller,
    required this.drug,
    required this.batch,
  });

  @override
  State<_OpnameDialog> createState() => _OpnameDialogState();
}

class _OpnameDialogState extends State<_OpnameDialog> {
  late final TextEditingController _qtyCtrl;
  final TextEditingController _reasonCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _qtyCtrl = TextEditingController(
      text: widget.batch.qtyRemainingBase.toString(),
    );
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final counted = int.tryParse(_qtyCtrl.text.trim()) ?? -1;
      final updated = await widget.controller.adjustStockOpname(
        batchId: widget.batch.id,
        countedQtyBase: counted,
        reason: _reasonCtrl.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } on DomainException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AlertDialog(
      title: Text('Opname Batch ${widget.batch.batchNo}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.drug.name} • Stok tercatat: ${widget.batch.qtyRemainingBase} ${widget.drug.baseUnit}',
              style: TextStyle(fontSize: 13, color: t.textSecondary),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _qtyCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Hitung Fisik (${widget.drug.baseUnit})',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'Alasan Opname',
                helperText: 'Minimal 4 karakter',
                hintText: 'Contoh: Selisih hitung rak etalase',
              ),
            ),
            LiveErrorText(message: _error),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: const Text('Simpan Opname'),
        ),
      ],
    );
  }
}

class _DisposeExpiredDialog extends StatefulWidget {
  final PharmacyController controller;
  final DrugProduct drug;
  final DrugBatch batch;

  const _DisposeExpiredDialog({
    required this.controller,
    required this.drug,
    required this.batch,
  });

  @override
  State<_DisposeExpiredDialog> createState() => _DisposeExpiredDialogState();
}

class _DisposeExpiredDialogState extends State<_DisposeExpiredDialog> {
  final TextEditingController _noteCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final disposed = await widget.controller.disposeExpiredBatch(
        batchId: widget.batch.id,
        note: _noteCtrl.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(disposed);
    } on DomainException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AlertDialog(
      title: Text('Musnahkan Batch ED ${widget.batch.batchNo}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.drug.name} • ED ${formatDateIso(widget.batch.expiryDate)} • Sisa ${widget.batch.qtyRemainingBase} ${widget.drug.baseUnit} akan dihapusbukukan.',
              style: TextStyle(fontSize: 13, color: t.danger),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Nomor Berita Acara',
                helperText: 'Minimal 4 karakter',
                hintText: 'Contoh: BA-ED-2026-11-01',
              ),
            ),
            LiveErrorText(message: _error),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: t.danger,
            foregroundColor: t.onDanger,
          ),
          child: const Text('Musnahkan ED'),
        ),
      ],
    );
  }
}
