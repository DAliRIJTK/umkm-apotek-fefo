import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:umkm_app/domain/models.dart';
import 'package:umkm_app/state/pharmacy_controller.dart';
import 'package:umkm_app/ui/theme/app_theme.dart';

class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      header: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: t.textPrimary,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(fontSize: 13, color: t.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

class LiveErrorText extends StatelessWidget {
  final String? message;

  const LiveErrorText({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    if (message == null || message!.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    final t = context.tokens;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: t.dangerContainer,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: t.danger),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(Icons.error_outline, size: 18, color: t.danger),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message!,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: t.danger,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  final String label;
  final Color background;
  final Color foreground;
  final IconData icon;
  final Color? borderColor;

  const StatusBadge({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    required this.icon,
    this.borderColor,
  });

  factory StatusBadge.forCategory(BuildContext context, DrugCategory cat) {
    final t = context.tokens;
    switch (cat) {
      case DrugCategory.obatBebas:
        return StatusBadge(
          label: 'Bebas',
          background: t.accentContainer,
          foreground: t.onAccentContainer,
          borderColor: t.accent,
          icon: Icons.circle,
        );
      case DrugCategory.obatBebasTerbatas:
        return StatusBadge(
          label: 'Terbatas',
          background: t.infoContainer,
          foreground: t.info,
          borderColor: t.info,
          icon: Icons.info_outline,
        );
      case DrugCategory.obatKeras:
        return StatusBadge(
          label: 'Keras · Wajib Resep',
          background: t.dangerContainer,
          foreground: t.danger,
          borderColor: t.danger,
          icon: Icons.local_hospital,
        );
      case DrugCategory.alkesHerbal:
        return StatusBadge(
          label: 'Alkes/Herbal',
          background: t.primaryContainer,
          foreground: t.onPrimaryContainer,
          borderColor: t.primary,
          icon: Icons.medical_services_outlined,
        );
    }
  }

  factory StatusBadge.forExpiryTier(
    BuildContext context,
    ExpiryTier tier,
    int daysRemaining,
  ) {
    final t = context.tokens;
    switch (tier) {
      case ExpiryTier.expired:
        return StatusBadge(
          label: 'ED Terkunci',
          background: t.danger,
          foreground: t.onDanger,
          borderColor: t.danger,
          icon: Icons.block,
        );
      case ExpiryTier.critical7d:
        return StatusBadge(
          label: 'Kritis H-$daysRemaining',
          background: t.dangerContainer,
          foreground: t.danger,
          borderColor: t.danger,
          icon: Icons.warning_amber_rounded,
        );
      case ExpiryTier.warning30d:
        return StatusBadge(
          label: 'H-$daysRemaining',
          background: t.warningContainer,
          foreground: t.warning,
          borderColor: t.warning,
          icon: Icons.schedule,
        );
      case ExpiryTier.safe:
        return StatusBadge(
          label: 'Aman (>30H)',
          background: t.accentContainer,
          foreground: t.onAccentContainer,
          borderColor: t.accent,
          icon: Icons.verified_outlined,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor ?? foreground),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: Icon(icon, size: 14, color: foreground)),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: t.surfaceAlt,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: t.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: t.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: valueColor ?? t.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void showAppSnackBar(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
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

Future<CashierShift?> showOpenShiftDialog(
  BuildContext context,
  PharmacyController controller,
) {
  return showDialog<CashierShift>(
    context: context,
    builder: (_) => _SharedOpenShiftDialog(controller: controller),
  );
}

class _SharedOpenShiftDialog extends StatefulWidget {
  final PharmacyController controller;

  const _SharedOpenShiftDialog({required this.controller});

  @override
  State<_SharedOpenShiftDialog> createState() => _SharedOpenShiftDialogState();
}

class _SharedOpenShiftDialogState extends State<_SharedOpenShiftDialog> {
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
      title: const Text('Buka Shift Kasir'),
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
                hintText: 'Contoh: Dewi (Shift Pagi)',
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
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: context.tokens.textSecondary,
                    semanticsLabel: 'Memproses',
                  ),
                )
              : const Text('Buka Shift'),
        ),
      ],
    );
  }
}

Future<void> showReceiptDialog(
  BuildContext context, {
  required SaleTransaction tx,
  required PharmacyConfig config,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _SharedReceiptDialog(tx: tx, config: config),
  );
}

class _SharedReceiptDialog extends StatefulWidget {
  final SaleTransaction tx;
  final PharmacyConfig config;

  const _SharedReceiptDialog({required this.tx, required this.config});

  @override
  State<_SharedReceiptDialog> createState() => _SharedReceiptDialogState();
}

class _SharedReceiptDialogState extends State<_SharedReceiptDialog> {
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
