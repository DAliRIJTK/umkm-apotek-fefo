import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:umkm_app/domain/models.dart';
import 'package:umkm_app/state/pharmacy_controller.dart';
import 'package:umkm_app/ui/theme/app_theme.dart';
import 'package:umkm_app/ui/widgets/pin_dialogs.dart';
import 'package:umkm_app/ui/widgets/shared_widgets.dart';

class ShiftLedgerScreen extends StatefulWidget {
  final PharmacyController controller;

  const ShiftLedgerScreen({super.key, required this.controller});

  @override
  State<ShiftLedgerScreen> createState() => _ShiftLedgerScreenState();
}

class _ShiftLedgerScreenState extends State<ShiftLedgerScreen> {
  void _showSnack(String message, {bool isError = false}) {
    final t = context.tokens;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: TextStyle(color: isError ? t.onDanger : t.onPrimary),
          ),
          backgroundColor: isError ? t.danger : t.primary,
        ),
      );
  }

  String _formatDateTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${formatDateIso(dt)} $hh:$mm';
  }

  Future<void> _handleOpenShift() async {
    final ctrl = widget.controller;
    if (!ctrl.isAuthenticated) {
      final role = await showPinUnlockDialog(
        context,
        ctrl,
        reason: 'Masukkan PIN Kasir atau Apoteker untuk membuka shift baru.',
      );
      if (!mounted || role == null || role == AuthRole.locked) return;
    }

    final opened = await showDialog<CashierShift>(
      context: context,
      builder: (_) => _OpenShiftDialog(controller: ctrl),
    );
    if (!mounted || opened == null) return;
    _showSnack('Shift ${opened.shiftCode} (${opened.cashierName}) dibuka.');
  }

  Future<void> _handleCloseShift(CashierShift active) async {
    final ctrl = widget.controller;
    if (!ctrl.isAdminUnlocked) {
      final role = await showPinUnlockDialog(
        context,
        ctrl,
        reason:
            'Otorisasi PIN Apoteker / Admin diperlukan untuk menutup & merekonsiliasi shift.',
      );
      if (!mounted || role == null) return;
      if (!ctrl.isAdminUnlocked) {
        _showSnack(
          'Penutupan shift membutuhkan otorisasi PIN Apoteker / Admin.',
          isError: true,
        );
        return;
      }
    }

    final closed = await showDialog<CashierShift>(
      context: context,
      builder: (_) => _CloseShiftDialog(
        controller: ctrl,
        activeShift: active,
      ),
    );
    if (!mounted || closed == null) return;
    final variance = closed.cashVarianceIdr ?? 0;
    _showSnack(
      'Shift ${closed.shiftCode} ditutup. Selisih kas: ${formatIdr(variance)}.',
    );
  }

  Future<void> _copyWaReceipt(SaleTransaction tx) async {
    final text = whatsappReceiptText(tx, widget.controller.state.config);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    _showSnack('Struk WA ${tx.invoiceNo} disalin ke clipboard.');
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        if (!ctrl.isInitialized) {
          return const Center(child: CircularProgressIndicator());
        }

        final t = context.tokens;
        final active = ctrl.activeShift;
        final closedShifts = ctrl.state.shifts
            .where((s) => s.status == ShiftStatus.closed)
            .toList()
            .reversed
            .toList(growable: false);
        final recentSales =
            ctrl.state.sales.reversed.toList(growable: false);
        final journalEntries =
            ctrl.state.journal.reversed.take(25).toList(growable: false);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildActiveShiftCard(t, active),
            if (closedShifts.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildClosedShiftsSection(t, closedShifts),
            ],
            const SizedBox(height: 16),
            _buildSalesSection(t, recentSales),
            const SizedBox(height: 16),
            _buildJournalSection(t, journalEntries),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }

  Widget _buildActiveShiftCard(ObatSakuTokens t, CashierShift? active) {
    if (active == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(
                title: 'Shift Kasir Aktif',
                subtitle: 'Belum ada shift berstatus OPEN saat ini.',
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.surfaceAlt,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: t.border),
                ),
                child: Text(
                  'Buka shift terlebih dahulu sebelum melakukan transaksi penjualan di kasir.',
                  style: TextStyle(fontSize: 13, color: t.textSecondary),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _handleOpenShift,
                  icon: const Icon(Icons.lock_open_rounded),
                  label: const Text('Buka Shift Baru'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final cashSales = active.expectedCashIdr - active.openingCashIdr;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusBadge(
                  label: active.status.label,
                  background: t.accentContainer,
                  foreground: t.onAccentContainer,
                  borderColor: t.accent,
                  icon: Icons.point_of_sale_rounded,
                ),
                Text(
                  active.shiftCode,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: t.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Kasir: ${active.cashierName} • Dibuka ${_formatDateTime(active.openedAt)}',
              style: TextStyle(fontSize: 13, color: t.textSecondary),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                MetricTile(
                  label: 'Modal Awal',
                  value: formatIdr(active.openingCashIdr),
                ),
                MetricTile(
                  label: 'Kas Tunai',
                  value: formatIdr(cashSales),
                ),
                MetricTile(
                  label: 'QRIS',
                  value: formatIdr(active.expectedQrisIdr),
                ),
                MetricTile(
                  label: 'Transfer',
                  value: formatIdr(active.expectedTransferIdr),
                ),
                MetricTile(
                  label: 'Expected Laci',
                  value: formatIdr(active.expectedCashIdr),
                  valueColor: t.primary,
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _handleCloseShift(active),
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('Tutup & Rekonsiliasi Shift'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildClosedShiftsSection(
    ObatSakuTokens t,
    List<CashierShift> closedShifts,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: 'Riwayat Shift Tertutup',
              subtitle: '${closedShifts.length} shift telah direkonsiliasi',
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < closedShifts.length; i++) ...[
              if (i > 0) const Divider(height: 20),
              _buildClosedShiftItem(t, closedShifts[i]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildClosedShiftItem(ObatSakuTokens t, CashierShift shift) {
    final variance = shift.cashVarianceIdr ?? 0;
    final varianceColor = variance == 0
        ? t.accent
        : (variance > 0 ? t.info : t.danger);
    final varianceBg = variance == 0
        ? t.accentContainer
        : (variance > 0 ? t.infoContainer : t.dangerContainer);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              shift.shiftCode,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: t.textPrimary,
              ),
            ),
            StatusBadge(
              label: 'Selisih ${formatIdr(variance)}',
              background: varianceBg,
              foreground: variance == 0 ? t.onAccentContainer : varianceColor,
              borderColor: varianceColor,
              icon: variance == 0
                  ? Icons.check_circle_outline
                  : Icons.compare_arrows_rounded,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Kasir: ${shift.cashierName}'
          '${shift.closedAt != null ? ' • Tutup ${_formatDateTime(shift.closedAt!)}' : ''}',
          style: TextStyle(fontSize: 13, color: t.textSecondary),
        ),
        const SizedBox(height: 4),
        Text(
          'Expected Laci: ${formatIdr(shift.expectedCashIdr)} • Aktual: ${formatIdr(shift.actualCashIdr ?? 0)}',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: t.textPrimary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (shift.closingNote != null && shift.closingNote!.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Catatan: ${shift.closingNote}',
              style: TextStyle(fontSize: 12, color: t.textSecondary),
            ),
          ),
      ],
    );
  }

  Widget _buildSalesSection(
    ObatSakuTokens t,
    List<SaleTransaction> sales,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: 'Transaksi Penjualan Terbaru',
              subtitle: '${sales.length} nota tercatat',
            ),
            const SizedBox(height: 12),
            if (sales.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.surfaceAlt,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: t.border),
                ),
                child: Text(
                  'Belum ada transaksi penjualan.',
                  style: TextStyle(fontSize: 13, color: t.textSecondary),
                ),
              )
            else
              for (var i = 0; i < sales.length; i++) ...[
                if (i > 0) const Divider(height: 20),
                _buildSaleItem(t, sales[i]),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildSaleItem(ObatSakuTokens t, SaleTransaction tx) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              tx.invoiceNo,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: t.textPrimary,
              ),
            ),
            StatusBadge(
              label: tx.paymentMethod.label,
              background: t.primaryContainer,
              foreground: t.onPrimaryContainer,
              borderColor: t.primary,
              icon: Icons.payments_outlined,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '${_formatDateTime(tx.createdAt)} • Kasir: ${tx.cashierName}',
          style: TextStyle(fontSize: 12, color: t.textSecondary),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(
              'Total: ${formatIdr(tx.totalSellIdr)}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: t.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              'Margin: ${formatIdr(tx.grossMarginIdr)}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: t.accent,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _copyWaReceipt(tx),
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: const Text('Salin Struk WA'),
        ),
      ],
    );
  }

  Widget _buildJournalSection(
    ObatSakuTokens t,
    List<StockJournalEntry> entries,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(
              title: 'Kartu Stok & Jurnal CRC32',
              subtitle: '25 entri audit terbaru (hash berantai)',
            ),
            const SizedBox(height: 12),
            if (entries.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.surfaceAlt,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: t.border),
                ),
                child: Text(
                  'Belum ada entri jurnal.',
                  style: TextStyle(fontSize: 13, color: t.textSecondary),
                ),
              )
            else
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0) const Divider(height: 20),
                _buildJournalItem(t, entries[i]),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildJournalItem(ObatSakuTokens t, StockJournalEntry entry) {
    final deltaText = entry.deltaQtyBase > 0
        ? '+${entry.deltaQtyBase}'
        : '${entry.deltaQtyBase}';
    final deltaColor = entry.deltaQtyBase > 0
        ? t.accent
        : (entry.deltaQtyBase < 0 ? t.danger : t.textSecondary);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '#${entry.seq} • ${entry.actionType.code}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: t.textPrimary,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: t.surfaceAlt,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: t.border),
              ),
              child: Text(
                'Δ $deltaText',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: deltaColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: t.primaryContainer,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: t.primary),
              ),
              child: Text(
                'CRC32 ${entry.crc32}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: t.onPrimaryContainer,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Ref: ${entry.referenceId} • Aktor: ${entry.actorName}',
          style: TextStyle(fontSize: 12, color: t.textSecondary),
        ),
        const SizedBox(height: 2),
        Text(
          entry.note,
          style: TextStyle(fontSize: 13, color: t.textPrimary),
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
  final TextEditingController _openingCashCtrl = TextEditingController(
    text: '200000',
  );
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _cashierCtrl.dispose();
    _openingCashCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final openingCash = int.tryParse(_openingCashCtrl.text.trim());
    if (openingCash == null) {
      setState(() => _error = 'Nominal modal awal wajib berupa angka bulat.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final shift = await widget.controller.openShift(
        cashierName: _cashierCtrl.text,
        openingCashIdr: openingCash,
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
      title: const Text('Buka Shift Baru'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _cashierCtrl,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Nama Kasir',
                hintText: 'Contoh: Sari',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _openingCashCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Modal Awal Laci (Rp)',
                hintText: '200000',
              ),
              onSubmitted: (_) => _submitting ? null : _submit(),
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
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Buka Shift'),
        ),
      ],
    );
  }
}

class _CloseShiftDialog extends StatefulWidget {
  final PharmacyController controller;
  final CashierShift activeShift;

  const _CloseShiftDialog({
    required this.controller,
    required this.activeShift,
  });

  @override
  State<_CloseShiftDialog> createState() => _CloseShiftDialogState();
}

class _CloseShiftDialogState extends State<_CloseShiftDialog> {
  late final TextEditingController _actualCashCtrl = TextEditingController(
    text: widget.activeShift.expectedCashIdr.toString(),
  );
  final TextEditingController _noteCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _actualCashCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final actualCash = int.tryParse(_actualCashCtrl.text.trim());
    if (actualCash == null) {
      setState(() => _error = 'Nominal kas fisik wajib berupa angka bulat.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final closed = await widget.controller.closeActiveShift(
        actualCashIdr: actualCash,
        note: _noteCtrl.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(closed);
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
      title: const Text('Tutup & Rekonsiliasi Shift'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: t.surfaceAlt,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: t.border),
              ),
              child: Text(
                '${widget.activeShift.shiftCode} • Expected Laci: ${formatIdr(widget.activeShift.expectedCashIdr)}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: t.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _actualCashCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Kas Fisik Aktual di Laci (Rp)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Catatan Rekonsiliasi (Opsional)',
                hintText: 'Contoh: Hitung fisik klop, serah terima shift sore',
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
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Tutup Shift'),
        ),
      ],
    );
  }
}
