import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:umkm_app/domain/models.dart';
import 'package:umkm_app/state/pharmacy_controller.dart';
import 'package:umkm_app/ui/theme/app_theme.dart';
import 'package:umkm_app/ui/widgets/pin_dialogs.dart';
import 'package:umkm_app/ui/widgets/shared_widgets.dart';

class PosScreen extends StatefulWidget {
  final PharmacyController controller;

  const PosScreen({super.key, required this.controller});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _rxNoCtrl = TextEditingController();
  final TextEditingController _doctorCtrl = TextEditingController();
  final TextEditingController _allergyOverrideCtrl = TextEditingController();
  final TextEditingController _paidCtrl = TextEditingController();

  DrugCategory? _selectedCategory;
  final List<_CartLineKey> _cart = [];
  String? _selectedPatientId;
  PaymentMethod _paymentMethod = PaymentMethod.tunai;
  bool _cartExpanded = false;
  bool _paidEditedManually = false;
  bool _submitting = false;
  String? _posError;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _rxNoCtrl.dispose();
    _doctorCtrl.dispose();
    _allergyOverrideCtrl.dispose();
    _paidCtrl.dispose();
    super.dispose();
  }

  List<CartItemInput> _cartInputs() => _cart
      .map(
        (e) => CartItemInput(
          drugId: e.drugId,
          unitMode: e.unitMode,
          quantity: e.quantity,
        ),
      )
      .toList(growable: false);

  void _syncPaidField(int totalSellIdr) {
    if (_paymentMethod != PaymentMethod.tunai || !_paidEditedManually) {
      _paidCtrl.text = totalSellIdr > 0 ? totalSellIdr.toString() : '';
    }
  }

  void _addUnit(DrugProduct drug, SaleUnitMode mode) {
    final nextCart = List<_CartLineKey>.from(_cart);
    final idx = nextCart.indexWhere(
      (e) => e.drugId == drug.id && e.unitMode == mode,
    );
    if (idx >= 0) {
      nextCart[idx] = nextCart[idx].copyWith(quantity: nextCart[idx].quantity + 1);
    } else {
      nextCart.add(_CartLineKey(drugId: drug.id, unitMode: mode, quantity: 1));
    }

    try {
      final (_, summary) = widget.controller.previewCart(
        items: nextCart
            .map(
              (e) => CartItemInput(
                drugId: e.drugId,
                unitMode: e.unitMode,
                quantity: e.quantity,
              ),
            )
            .toList(growable: false),
        patientId: _selectedPatientId,
      );
      setState(() {
        _cart
          ..clear()
          ..addAll(nextCart);
        _cartExpanded = true;
        _posError = null;
        _syncPaidField(summary.totalSellIdr);
      });
    } on DomainException catch (e) {
      setState(() {
        _posError = e.message;
      });
    }
  }

  void _updateCartQty(int index, int delta) {
    final nextCart = List<_CartLineKey>.from(_cart);
    final current = nextCart[index];
    final nextQty = current.quantity + delta;
    if (nextQty <= 0) {
      nextCart.removeAt(index);
    } else {
      nextCart[index] = current.copyWith(quantity: nextQty);
    }

    try {
      final (_, summary) = widget.controller.previewCart(
        items: nextCart
            .map(
              (e) => CartItemInput(
                drugId: e.drugId,
                unitMode: e.unitMode,
                quantity: e.quantity,
              ),
            )
            .toList(growable: false),
        patientId: _selectedPatientId,
      );
      setState(() {
        _cart
          ..clear()
          ..addAll(nextCart);
        _posError = null;
        if (nextCart.isEmpty) {
          _paidEditedManually = false;
        }
        _syncPaidField(summary.totalSellIdr);
      });
    } on DomainException catch (e) {
      setState(() {
        _posError = e.message;
      });
    }
  }

  void _removeCartLine(int index) {
    final nextCart = List<_CartLineKey>.from(_cart)..removeAt(index);
    var nextTotal = 0;
    try {
      final (_, summary) = widget.controller.previewCart(
        items: nextCart
            .map(
              (e) => CartItemInput(
                drugId: e.drugId,
                unitMode: e.unitMode,
                quantity: e.quantity,
              ),
            )
            .toList(growable: false),
        patientId: _selectedPatientId,
      );
      nextTotal = summary.totalSellIdr;
    } on DomainException {
      nextTotal = 0;
    }
    setState(() {
      _cart
        ..clear()
        ..addAll(nextCart);
      _posError = null;
      if (nextCart.isEmpty) {
        _paidEditedManually = false;
      }
      _syncPaidField(nextTotal);
    });
  }

  Future<void> _handleOpenShiftFlow() async {
    if (!widget.controller.isAuthenticated) {
      await showPinUnlockDialog(
        context,
        widget.controller,
        reason: 'Verifikasi PIN Kasir atau Apoteker untuk membuka shift.',
      );
      if (!mounted || !widget.controller.isAuthenticated) return;
    }

    await showDialog<CashierShift>(
      context: context,
      builder: (_) => _OpenShiftDialog(controller: widget.controller),
    );
  }

  Future<void> _checkout(CartSafetySummary summary) async {
    if (!widget.controller.isAuthenticated) {
      await showPinUnlockDialog(
        context,
        widget.controller,
        reason: 'Masukkan PIN Kasir atau Apoteker untuk memproses pembayaran.',
      );
      if (!mounted || !widget.controller.isAuthenticated) return;
    }

    final paidIdr = _paymentMethod == PaymentMethod.tunai
        ? (int.tryParse(_paidCtrl.text.trim()) ?? 0)
        : summary.totalSellIdr;

    setState(() {
      _submitting = true;
      _posError = null;
    });

    try {
      final tx = await widget.controller.checkoutSale(
        items: _cartInputs(),
        patientId: _selectedPatientId,
        prescriptionNo: summary.requiresPrescription ? _rxNoCtrl.text : null,
        doctorName: summary.requiresPrescription ? _doctorCtrl.text : null,
        allergyOverrideReason:
            summary.hasAllergyConflict ? _allergyOverrideCtrl.text : null,
        paymentMethod: _paymentMethod,
        paidIdr: paidIdr,
      );
      if (!mounted) return;
      setState(() {
        _cart.clear();
        _rxNoCtrl.clear();
        _doctorCtrl.clear();
        _allergyOverrideCtrl.clear();
        _paidCtrl.clear();
        _paidEditedManually = false;
        _submitting = false;
        _posError = null;
      });
      await showDialog<void>(
        context: context,
        builder: (_) => _ReceiptDialog(
          tx: tx,
          config: widget.controller.state.config,
        ),
      );
    } on DomainException catch (e) {
      if (!mounted) return;
      setState(() {
        _posError = e.message;
        _submitting = false;
      });
    }
  }

  List<DrugProduct> _filterDrugs(List<DrugProduct> drugs) {
    final q = _searchCtrl.text.trim().toLowerCase();
    return drugs.where((d) {
      if (!d.isActive) return false;
      if (_selectedCategory != null && d.category != _selectedCategory) {
        return false;
      }
      if (q.isEmpty) return true;
      return d.name.toLowerCase().contains(q) ||
          d.genericName.toLowerCase().contains(q) ||
          d.sku.toLowerCase().contains(q);
    }).toList(growable: false);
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
        final activeShift = widget.controller.activeShift;
        final filteredDrugs = _filterDrugs(state.drugs);

        List<CartLinePreview> previews = const [];
        CartSafetySummary? summary;
        String? previewError;
        if (_cart.isNotEmpty) {
          try {
            final res = widget.controller.previewCart(
              items: _cartInputs(),
              patientId: _selectedPatientId,
            );
            previews = res.$1;
            summary = res.$2;
          } on DomainException catch (e) {
            previewError = e.message;
          }
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _ShiftBanner(
              shift: activeShift,
              isAuthenticated: widget.controller.isAuthenticated,
              actorName: widget.controller.activeActorName,
              onOpenShift: _handleOpenShiftFlow,
              onUnlockPin: () => showPinUnlockDialog(context, widget.controller),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Cari Obat / Alkes',
                hintText: 'Nama dagang, generik, atau SKU...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchCtrl.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Bersihkan pencarian',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.clear),
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterChip(
                  label: const Text('Semua'),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  selected: _selectedCategory == null,
                  onSelected: (_) => setState(() => _selectedCategory = null),
                ),
                FilterChip(
                  label: const Text('Obat Bebas'),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  selected: _selectedCategory == DrugCategory.obatBebas,
                  onSelected: (_) => setState(
                    () => _selectedCategory = DrugCategory.obatBebas,
                  ),
                ),
                FilterChip(
                  label: const Text('Terbatas'),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  selected: _selectedCategory == DrugCategory.obatBebasTerbatas,
                  onSelected: (_) => setState(
                    () => _selectedCategory = DrugCategory.obatBebasTerbatas,
                  ),
                ),
                FilterChip(
                  label: const Text('Obat Keras'),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  selected: _selectedCategory == DrugCategory.obatKeras,
                  onSelected: (_) => setState(
                    () => _selectedCategory = DrugCategory.obatKeras,
                  ),
                ),
                FilterChip(
                  label: const Text('Alkes'),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  selected: _selectedCategory == DrugCategory.alkesHerbal,
                  onSelected: (_) => setState(
                    () => _selectedCategory = DrugCategory.alkesHerbal,
                  ),
                ),
              ],
            ),
            LiveErrorText(message: _posError ?? previewError),
            const SizedBox(height: 12),
            _buildCartCard(
              context: context,
              t: t,
              previews: previews,
              summary: summary,
              patients: state.patients,
            ),
            const SizedBox(height: 16),
            SectionHeader(
              title: 'Katalog Obat FEFO',
              subtitle: '${filteredDrugs.length} produk siap jual',
            ),
            const SizedBox(height: 10),
            if (filteredDrugs.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'Tidak ada obat yang cocok dengan filter pencarian.',
                    style: TextStyle(color: t.textSecondary),
                  ),
                ),
              )
            else
              for (final drug in filteredDrugs) ...[
                _DrugPosCard(
                  drug: drug,
                  today: widget.controller.clock(),
                  safeStockBase: widget.controller.safeStockBaseForDrug(drug.id),
                  expiredStockBase:
                      widget.controller.expiredStockBaseForDrug(drug.id),
                  nextBatch: widget.controller.nextFefoBatchForDrug(drug.id),
                  onAddUnit: (mode) => _addUnit(drug, mode),
                ),
                const SizedBox(height: 10),
              ],
          ],
        );
      },
    );
  }

  Widget _buildCartCard({
    required BuildContext context,
    required ObatSakuTokens t,
    required List<CartLinePreview> previews,
    required CartSafetySummary? summary,
    required List<PatientProfile> patients,
  }) {
    final totalItems = _cart.fold<int>(0, (sum, e) => sum + e.quantity);
    final estMargin = summary == null
        ? 0
        : summary.totalSellIdr - summary.totalEstimatedCogsIdr;

    return Card(
      color: t.surface,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Keranjang & Checkout FEFO',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: t.textPrimary,
                        ),
                      ),
                      Text(
                        _cart.isEmpty
                            ? 'Belum ada item dipilih'
                            : '$totalItems satuan • Total ${formatIdr(summary?.totalSellIdr ?? 0)}',
                        style: TextStyle(
                          fontSize: 13,
                          color: t.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: _cartExpanded
                      ? 'Ciutkan keranjang'
                      : 'Tampilkan keranjang',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: () => setState(() => _cartExpanded = !_cartExpanded),
                  icon: Icon(
                    _cartExpanded ? Icons.expand_less : Icons.expand_more,
                  ),
                ),
              ],
            ),
            if (_cartExpanded) ...[
              const Divider(height: 20),
              if (_cart.isEmpty)
                Text(
                  'Pilih satuan pada daftar obat di bawah untuk menambahkan ke keranjang.',
                  style: TextStyle(fontSize: 13, color: t.textSecondary),
                )
              else ...[
                for (var i = 0; i < previews.length; i++) ...[
                  _CartLineTile(
                    preview: previews[i],
                    onDecrement: () => _updateCartQty(i, -1),
                    onIncrement: () => _updateCartQty(i, 1),
                    onRemove: () => _removeCartLine(i),
                  ),
                  if (i < previews.length - 1) const Divider(height: 16),
                ],
                const Divider(height: 20),
                if (summary != null) ...[
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Subtotal Penjualan',
                            style: TextStyle(
                              fontSize: 12,
                              color: t.textSecondary,
                            ),
                          ),
                          Text(
                            formatIdr(summary.totalSellIdr),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: t.primary,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Est. Margin Kotor',
                            style: TextStyle(
                              fontSize: 12,
                              color: t.textSecondary,
                            ),
                          ),
                          Text(
                            formatIdr(estMargin),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: t.accent,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _selectedPatientId,
                    decoration: const InputDecoration(
                      labelText: 'Profil Pasien (Opsional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Umum / Tanpa Profil'),
                      ),
                      for (final p in patients)
                        DropdownMenuItem<String?>(
                          value: p.id,
                          child: Text(
                            p.allergyKeywords.isEmpty
                                ? '${p.name} (${p.phone})'
                                : '${p.name} • Alergi: ${p.allergyKeywords.join(', ')}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (val) {
                      setState(() {
                        _selectedPatientId = val;
                        _posError = null;
                      });
                    },
                  ),
                  if (summary.hasAllergyConflict) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: t.dangerContainer,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: t.danger, width: 1.5),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ExcludeSemantics(
                              child: Icon(
                                Icons.warning_amber_rounded,
                                color: t.danger,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'PERINGATAN ALERGI PASIEN',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: t.danger,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Terdeteksi kecocokan alergi: ${summary.matchedAllergies.join(', ')}. Membutuhkan otorisasi PIN Apoteker / Admin.',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: t.danger,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _allergyOverrideCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Alasan Override Alergi (Min. 5 karakter)',
                        hintText: 'Wajib PIN Apoteker / Admin',
                        helperText:
                            'Hanya dapat diproses dengan sesi APOTEKER_ADMIN.',
                      ),
                    ),
                  ],
                  if (summary.requiresPrescription) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _rxNoCtrl,
                      decoration: const InputDecoration(
                        labelText: 'No. Resep (Wajib untuk Obat Keras)',
                        hintText: 'Contoh: R/2026-1130-01',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _doctorCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama Dokter Penulis Resep',
                        hintText: 'Contoh: dr. Siti Aminah',
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'Metode Pembayaran',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: t.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final method in PaymentMethod.values)
                        ChoiceChip(
                          label: Text(method.label),
                          materialTapTargetSize:
                              MaterialTapTargetSize.padded,
                          selected: _paymentMethod == method,
                          onSelected: (_) {
                            setState(() {
                              _paymentMethod = method;
                              if (method != PaymentMethod.tunai) {
                                _paidEditedManually = false;
                                _paidCtrl.text =
                                    summary.totalSellIdr.toString();
                              } else if (!_paidEditedManually) {
                                _paidCtrl.text =
                                    summary.totalSellIdr.toString();
                              }
                            });
                          },
                        ),
                    ],
                  ),
                  if (_paymentMethod == PaymentMethod.tunai) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: 180,
                            maxWidth: 260,
                          ),
                          child: TextField(
                            controller: _paidCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            onChanged: (_) => _paidEditedManually = true,
                            decoration: const InputDecoration(
                              labelText: 'Nominal Bayar Tunai (Rp)',
                            ),
                          ),
                        ),
                        OutlinedButton(
                          onPressed: () {
                            setState(() {
                              _paidEditedManually = false;
                              _paidCtrl.text = summary.totalSellIdr.toString();
                            });
                          },
                          child: const Text('Uang Pas'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _submitting ? null : () => _checkout(summary),
                      icon: _submitting
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: t.onPrimary,
                              ),
                            )
                          : const Icon(Icons.point_of_sale),
                      label: const Text('Bayar & Potong FEFO'),
                    ),
                  ),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _CartLineKey {
  final String drugId;
  final SaleUnitMode unitMode;
  final int quantity;

  const _CartLineKey({
    required this.drugId,
    required this.unitMode,
    required this.quantity,
  });

  _CartLineKey copyWith({int? quantity}) => _CartLineKey(
        drugId: drugId,
        unitMode: unitMode,
        quantity: quantity ?? this.quantity,
      );
}

class _ShiftBanner extends StatelessWidget {
  final CashierShift? shift;
  final bool isAuthenticated;
  final String actorName;
  final VoidCallback onOpenShift;
  final VoidCallback onUnlockPin;

  const _ShiftBanner({
    required this.shift,
    required this.isAuthenticated,
    required this.actorName,
    required this.onOpenShift,
    required this.onUnlockPin,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hasShift = shift != null;
    final bg = hasShift ? t.primaryContainer : t.warningContainer;
    final fg = hasShift ? t.onPrimaryContainer : t.warning;
    final border = hasShift ? t.primary : t.warning;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Icon(
                  hasShift ? Icons.storefront : Icons.warning_amber_rounded,
                  color: fg,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasShift
                          ? '${shift!.shiftCode} • Kasir: ${shift!.cashierName}'
                          : 'Belum ada Shift Kasir OPEN',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    Text(
                      hasShift
                          ? (isAuthenticated
                              ? 'Sesi aktif: $actorName'
                              : 'Sesi terkunci — verifikasi PIN saat checkout')
                          : 'Buka shift terlebih dahulu sebelum memproses transaksi.',
                      style: TextStyle(fontSize: 12, color: fg),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!hasShift)
            FilledButton.icon(
              onPressed: onOpenShift,
              icon: const Icon(Icons.lock_open),
              label: const Text('Buka Shift'),
            )
          else if (!isAuthenticated)
            OutlinedButton.icon(
              onPressed: onUnlockPin,
              icon: const Icon(Icons.pin),
              label: const Text('Buka PIN'),
            ),
        ],
      ),
    );
  }
}

class _DrugPosCard extends StatelessWidget {
  final DrugProduct drug;
  final DateTime today;
  final int safeStockBase;
  final int expiredStockBase;
  final DrugBatch? nextBatch;
  final void Function(SaleUnitMode mode) onAddUnit;

  const _DrugPosCard({
    required this.drug,
    required this.today,
    required this.safeStockBase,
    required this.expiredStockBase,
    required this.nextBatch,
    required this.onAddUnit,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final modes = drug.availableUnitModes();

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
                        fontSize: 15,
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
                Text(
                  'Stok Aman: $safeStockBase ${drug.baseUnit}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: safeStockBase > 0 ? t.accent : t.danger,
                  ),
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
                  'Harga: ${formatIdr(drug.sellPriceBaseIdr)}/${drug.baseUnit}'
                  '${drug.unitsPerPack > 1 ? ' • ${formatIdr(drug.sellPricePackIdr)}/${drug.packUnit}' : ''}',
                  style: TextStyle(fontSize: 13, color: t.textPrimary),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (nextBatch != null)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'FEFO: ${nextBatch!.batchNo} • ED ${formatDateIso(nextBatch!.expiryDate)}',
                    style: TextStyle(fontSize: 12, color: t.textSecondary),
                  ),
                  StatusBadge.forExpiryTier(
                    context,
                    nextBatch!.expiryTierOn(today),
                    nextBatch!.daysUntilExpiry(today),
                  ),
                ],
              )
            else
              Text(
                'Tidak ada batch aman tersedia',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: t.danger,
                ),
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final mode in modes)
                  OutlinedButton(
                    onPressed:
                        safeStockBase >= drug.conversionToBase(mode)
                            ? () => onAddUnit(mode)
                            : null,
                    child: Text(
                      '+1 ${drug.unitLabel(mode)} (${formatIdr(drug.priceForUnit(mode))})',
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CartLineTile extends StatelessWidget {
  final CartLinePreview preview;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;
  final VoidCallback onRemove;

  const _CartLineTile({
    required this.preview,
    required this.onDecrement,
    required this.onIncrement,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final allocLabel = preview.allocations
        .map((a) => '${a.batchNo}: ${a.qtyBase}')
        .join(', ');

    return Column(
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
                  '${preview.drug.name} (${preview.unitQty} ${preview.drug.unitLabel(preview.unitMode)})',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: t.textPrimary,
                  ),
                ),
                Text(
                  'Batch FEFO: $allocLabel',
                  style: TextStyle(fontSize: 12, color: t.textSecondary),
                ),
              ],
            ),
            Text(
              formatIdr(preview.subtotalIdr),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: t.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              tooltip: 'Kurangi kuantitas ${preview.drug.name}',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: onDecrement,
              icon: const Icon(Icons.remove_circle_outline),
            ),
            Text(
              '${preview.unitQty}',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: t.textPrimary,
              ),
            ),
            IconButton(
              tooltip: 'Tambah kuantitas ${preview.drug.name}',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: onIncrement,
              icon: const Icon(Icons.add_circle_outline),
            ),
            IconButton(
              tooltip: 'Hapus ${preview.drug.name} dari keranjang',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: onRemove,
              icon: Icon(Icons.delete_outline, color: t.danger),
            ),
          ],
        ),
      ],
    );
  }
}

class _OpenShiftDialog extends StatefulWidget {
  final PharmacyController controller;

  const _OpenShiftDialog({required this.controller});

  @override
  State<_OpenShiftDialog> createState() => _OpenShiftDialogState();
}

class _OpenShiftDialogState extends State<_OpenShiftDialog> {
  final TextEditingController _cashierCtrl = TextEditingController();
  final TextEditingController _openingCashCtrl =
      TextEditingController(text: '200000');
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cashierCtrl.text = widget.controller.activeActorName == 'Terkunci'
        ? ''
        : widget.controller.activeActorName;
  }

  @override
  void dispose() {
    _cashierCtrl.dispose();
    _openingCashCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final cash = int.tryParse(_openingCashCtrl.text.trim()) ?? -1;
      final shift = await widget.controller.openShift(
        cashierName: _cashierCtrl.text,
        openingCashIdr: cash,
      );
      if (!mounted) return;
      Navigator.of(context).pop(shift);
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
      title: const Text('Buka Shift Kasir'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _cashierCtrl,
              decoration: const InputDecoration(
                labelText: 'Nama Kasir',
                hintText: 'Contoh: Siti (Kasir Pagi)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _openingCashCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Modal Awal Laci (Rp)',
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
          child: const Text('Buka Shift'),
        ),
      ],
    );
  }
}

class _ReceiptDialog extends StatefulWidget {
  final SaleTransaction tx;
  final PharmacyConfig config;

  const _ReceiptDialog({required this.tx, required this.config});

  @override
  State<_ReceiptDialog> createState() => _ReceiptDialogState();
}

class _ReceiptDialogState extends State<_ReceiptDialog> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = whatsappReceiptText(widget.tx, widget.config);

    return AlertDialog(
      title: Text('Nota ${widget.tx.invoiceNo}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: t.surfaceAlt,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: t.border),
              ),
              child: SelectableText(
                text,
                style: TextStyle(
                  fontSize: 13,
                  color: t.textPrimary,
                  height: 1.4,
                ),
              ),
            ),
            if (_copied) ...[
              const SizedBox(height: 10),
              Semantics(
                liveRegion: true,
                child: Text(
                  'Teks nota WhatsApp berhasil disalin ke clipboard.',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: t.accent,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        OutlinedButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (!mounted) return;
            setState(() => _copied = true);
          },
          icon: const Icon(Icons.copy),
          label: const Text('Salin Nota WA'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Selesai'),
        ),
      ],
    );
  }
}
