import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:umkm_app/domain/models.dart';
import 'package:umkm_app/domain/seed_data.dart';
import 'package:umkm_app/state/pharmacy_controller.dart';
import 'package:umkm_app/ui/theme/app_theme.dart';
import 'package:umkm_app/ui/widgets/shared_widgets.dart';

Future<AuthRole?> showPinUnlockDialog(
  BuildContext context,
  PharmacyController controller, {
  String reason = 'Masukkan PIN Kasir atau PIN Apoteker untuk membuka akses.',
}) {
  return showDialog<AuthRole>(
    context: context,
    builder: (ctx) => _PinUnlockDialog(
      controller: controller,
      reason: reason,
    ),
  );
}

class _PinUnlockDialog extends StatefulWidget {
  final PharmacyController controller;
  final String reason;

  const _PinUnlockDialog({
    required this.controller,
    required this.reason,
  });

  @override
  State<_PinUnlockDialog> createState() => _PinUnlockDialogState();
}

class _PinUnlockDialogState extends State<_PinUnlockDialog> {
  final TextEditingController _pinController = TextEditingController();
  Timer? _countdownTimer;
  bool _obscure = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _syncLockTimer();
  }

  void _syncLockTimer() {
    _countdownTimer?.cancel();
    if (widget.controller.remainingLockoutSeconds() > 0) {
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {
          if (widget.controller.remainingLockoutSeconds() <= 0) {
            _countdownTimer?.cancel();
          }
        });
      });
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final role = await widget.controller.unlockWithPin(_pinController.text);
      if (!mounted) return;
      Navigator.of(context).pop(role);
    } on DomainException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _submitting = false;
      });
      _syncLockTimer();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final lockSecs = widget.controller.remainingLockoutSeconds();
    return AlertDialog(
      title: const Text('Verifikasi PIN Akses'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.reason,
              style: TextStyle(fontSize: 13, color: t.textSecondary),
            ),
            if (kDebugMode) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: t.surfaceAlt,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: t.border),
                ),
                child: Text(
                  'Demo Lokal (Default): Kasir ${SeedData.demoKasirPin} • Apoteker ${SeedData.demoAdminPin}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: t.textPrimary,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _pinController,
              keyboardType: TextInputType.number,
              obscureText: _obscure,
              maxLength: 8,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'PIN (4–8 digit)',
                hintText: 'Masukkan angka PIN',
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Tampilkan PIN' : 'Sembunyikan PIN',
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                ),
              ),
              onSubmitted: (_) => (_submitting || lockSecs > 0) ? null : _submit(),
            ),
            if (lockSecs > 0) ...[
              const LiveErrorText(
                message: 'Sesi PIN terkunci sementara karena 5× salah.',
              ),
              const SizedBox(height: 6),
              Text(
                'Tunggu $lockSecs detik sebelum mencoba kembali.',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: t.danger,
                ),
              ),
            ] else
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
          onPressed: (_submitting || lockSecs > 0) ? null : _submit,
          child: _submitting
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: t.textSecondary,
                    semanticsLabel: 'Memproses',
                  ),
                )
              : const Text('Buka Sesi'),
        ),
      ],
    );
  }
}

Future<bool?> showChangePinDialog(
  BuildContext context,
  PharmacyController controller,
) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => _ChangePinDialog(controller: controller),
  );
}

class _ChangePinDialog extends StatefulWidget {
  final PharmacyController controller;

  const _ChangePinDialog({required this.controller});

  @override
  State<_ChangePinDialog> createState() => _ChangePinDialogState();
}

class _ChangePinDialogState extends State<_ChangePinDialog> {
  final TextEditingController _adminPinCtrl = TextEditingController();
  final TextEditingController _newPinCtrl = TextEditingController();
  AuthRole _targetRole = AuthRole.kasir;
  bool _obscureAdmin = true;
  bool _obscureNew = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _adminPinCtrl.dispose();
    _newPinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.controller.changePin(
        targetRole: _targetRole,
        currentAdminPin: _adminPinCtrl.text,
        newPin: _newPinCtrl.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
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
      title: const Text('Ganti PIN Akses'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<AuthRole>(
              isExpanded: true,
              initialValue: _targetRole,
              decoration: const InputDecoration(labelText: 'Peran yang Diubah'),
              items: const [
                DropdownMenuItem(
                  value: AuthRole.kasir,
                  child: Text('PIN Kasir'),
                ),
                DropdownMenuItem(
                  value: AuthRole.apotekerAdmin,
                  child: Text('PIN Apoteker / Admin'),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _targetRole = v);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _adminPinCtrl,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              obscureText: _obscureAdmin,
              maxLength: 8,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'PIN Apoteker Saat Ini',
                suffixIcon: IconButton(
                  tooltip: _obscureAdmin ? 'Tampilkan PIN' : 'Sembunyikan PIN',
                  onPressed: () => setState(() => _obscureAdmin = !_obscureAdmin),
                  icon: Icon(_obscureAdmin ? Icons.visibility : Icons.visibility_off),
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _newPinCtrl,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              obscureText: _obscureNew,
              maxLength: 8,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'PIN Baru (4–8 digit)',
                suffixIcon: IconButton(
                  tooltip: _obscureNew ? 'Tampilkan PIN' : 'Sembunyikan PIN',
                  onPressed: () => setState(() => _obscureNew = !_obscureNew),
                  icon: Icon(_obscureNew ? Icons.visibility : Icons.visibility_off),
                ),
              ),
              onSubmitted: (_) => _submitting ? null : _submit(),
            ),
            LiveErrorText(message: _error),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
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
              : const Text('Simpan PIN'),
        ),
      ],
    );
  }
}
