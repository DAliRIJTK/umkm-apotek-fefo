import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:umkm_app/domain/models.dart';
import 'package:umkm_app/state/pharmacy_controller.dart';
import 'package:umkm_app/ui/theme/app_theme.dart';
import 'package:umkm_app/ui/widgets/pin_dialogs.dart';
import 'package:umkm_app/ui/widgets/shared_widgets.dart';

class ManagementScreen extends StatefulWidget {
  final PharmacyController controller;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  const ManagementScreen({
    super.key,
    required this.controller,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  @override
  State<ManagementScreen> createState() => _ManagementScreenState();
}

class _ManagementScreenState extends State<ManagementScreen> {
  Future<bool> _ensureAdminRole(String reason) async {
    final ctrl = widget.controller;
    if (ctrl.isAdminUnlocked) return true;
    final role = await showPinUnlockDialog(context, ctrl, reason: reason);
    if (!mounted || role == null) return false;
    if (!ctrl.isAdminUnlocked) {
      showAppSnackBar(
        context,
        'Aksi ini membutuhkan otorisasi PIN Apoteker / Admin.',
        isError: true,
      );
      return false;
    }
    return true;
  }

  Future<void> _handleUnlockSession() async {
    final role = await showPinUnlockDialog(context, widget.controller);
    if (!mounted || role == null) return;
    showAppSnackBar(
      context,
      'Sesi aktif: ${role.label} (${widget.controller.activeActorName}).',
    );
  }

  Future<void> _handleChangePin() async {
    final changed = await showChangePinDialog(context, widget.controller);
    if (!mounted || changed != true) return;
    showAppSnackBar(context, 'PIN akses berhasil diperbarui.');
  }

  Future<void> _handleAddDrug() async {
    final ok = await _ensureAdminRole(
      'Masukkan PIN Apoteker / Admin untuk menambah obat baru ke katalog.',
    );
    if (!mounted || !ok) return;

    final created = await showDialog<DrugProduct>(
      context: context,
      builder: (_) => _AddDrugDialog(controller: widget.controller),
    );
    if (!mounted || created == null) return;
    showAppSnackBar(context, 'Obat ${created.name} (${created.sku}) ditambahkan.');
  }

  Future<void> _handleUpsertPatient([PatientProfile? existing]) async {
    final ok = await _ensureAdminRole(
      'Masukkan PIN Apoteker / Admin untuk mengelola profil & alergi pasien.',
    );
    if (!mounted || !ok) return;

    final saved = await showDialog<PatientProfile>(
      context: context,
      builder: (_) => _PatientUpsertDialog(
        controller: widget.controller,
        existing: existing,
      ),
    );
    if (!mounted || saved == null) return;
    showAppSnackBar(
      context,
      existing == null
          ? 'Pasien ${saved.name} ditambahkan.'
          : 'Profil pasien ${saved.name} diperbarui.',
    );
  }

  Future<void> _handleVerifyIntegrity() async {
    final result = await widget.controller.verifyJournalIntegrity();
    if (!mounted) return;
    showAppSnackBar(context, result.reason, isError: !result.isValid);
  }

  Future<void> _handleSyncOutbox() async {
    final ok = await _ensureAdminRole(
      'Masukkan PIN Apoteker / Admin untuk menandai sinkronisasi Outbox MongoDB 7.',
    );
    if (!mounted || !ok) return;
    final count = await widget.controller.syncOutboxBatch();
    if (!mounted) return;
    showAppSnackBar(
      context,
      count == 0
          ? 'Tidak ada antrean outbox PENDING.'
          : '$count entri outbox ditandai SYNCED ke MongoDB 7.',
    );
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
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildAuthSessionCard(t, ctrl),
            const SizedBox(height: 16),
            _buildAppearanceCard(t),
            const SizedBox(height: 16),
            _buildCatalogCard(t, ctrl),
            const SizedBox(height: 16),
            _buildPatientsCard(t, ctrl),
            const SizedBox(height: 16),
            _buildIntegrityAndOutboxCard(t, ctrl),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }

  Widget _buildAuthSessionCard(ObatSakuTokens t, PharmacyController ctrl) {
    final role = ctrl.sessionRole;
    final badgeBg = role == AuthRole.apotekerAdmin
        ? t.accentContainer
        : (role == AuthRole.kasir ? t.primaryContainer : t.dangerContainer);
    final badgeFg = role == AuthRole.apotekerAdmin
        ? t.onAccentContainer
        : (role == AuthRole.kasir ? t.onPrimaryContainer : t.danger);
    final badgeBorder = role == AuthRole.apotekerAdmin
        ? t.accent
        : (role == AuthRole.kasir ? t.primary : t.danger);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(
              title: 'Sesi Akses & Keamanan PIN',
              subtitle: 'Kontrol akses Kasir dan Apoteker / Admin',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusBadge(
                  label: role.label,
                  background: badgeBg,
                  foreground: badgeFg,
                  borderColor: badgeBorder,
                  icon: ctrl.isAuthenticated
                      ? Icons.verified_user_outlined
                      : Icons.lock_outline,
                ),
                Text(
                  ctrl.activeActorName,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: t.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _handleUnlockSession,
                  icon: const Icon(Icons.key_rounded, size: 18),
                  label: const Text('Buka / Ganti Sesi PIN'),
                ),
                OutlinedButton.icon(
                  onPressed: ctrl.isAuthenticated
                      ? () async {
                          await ctrl.lockSession();
                          if (!mounted) return;
                          showAppSnackBar(context, 'Sesi dikunci.');
                        }
                      : null,
                  icon: const Icon(Icons.lock_outline, size: 18),
                  label: const Text('Kunci Sesi'),
                ),
                OutlinedButton.icon(
                  onPressed: _handleChangePin,
                  icon: const Icon(Icons.password_rounded, size: 18),
                  label: const Text('Ganti PIN'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppearanceCard(ObatSakuTokens t) {
    const modes = <(ThemeMode, String, IconData)>[
      (ThemeMode.system, 'Ikuti Sistem', Icons.brightness_auto_outlined),
      (ThemeMode.light, 'Terang', Icons.light_mode_outlined),
      (ThemeMode.dark, 'Gelap', Icons.dark_mode_outlined),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(
              title: 'Tampilan & Tema',
              subtitle: 'Pilih mode warna aplikasi',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (mode, label, icon) in modes)
                  ChoiceChip(
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    avatar: ExcludeSemantics(
                      child: Icon(
                        icon,
                        size: 18,
                        color: widget.themeMode == mode
                            ? t.onPrimaryContainer
                            : t.textSecondary,
                      ),
                    ),
                    label: Text(label),
                    selected: widget.themeMode == mode,
                    onSelected: (_) => widget.onThemeModeChanged(mode),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCatalogCard(ObatSakuTokens t, PharmacyController ctrl) {
    final drugs = ctrl.state.drugs;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: 'Manajemen Katalog Obat',
              subtitle: '${drugs.length} produk terdaftar',
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _handleAddDrug,
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('+ Tambah Obat Baru'),
            ),
            if (drugs.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (var i = 0; i < drugs.length; i++) ...[
                if (i > 0) const Divider(height: 18),
                _buildCatalogDrugRow(t, drugs[i]),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCatalogDrugRow(ObatSakuTokens t, DrugProduct drug) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${drug.sku} • ${drug.name}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: t.textPrimary,
              ),
            ),
            StatusBadge.forCategory(context, drug.category),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '${drug.genericName} • ${formatIdr(drug.sellPriceBaseIdr)}/${drug.baseUnit} • ${formatIdr(drug.sellPricePackIdr)}/${drug.packUnit}',
          style: TextStyle(fontSize: 12, color: t.textSecondary),
        ),
      ],
    );
  }

  Widget _buildPatientsCard(ObatSakuTokens t, PharmacyController ctrl) {
    final patients = ctrl.state.patients;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: 'Pasien & Profil Alergi',
              subtitle: '${patients.length} profil pasien tersimpan',
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => _handleUpsertPatient(),
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('+ Tambah Pasien'),
            ),
            const SizedBox(height: 12),
            if (patients.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.surfaceAlt,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: t.border),
                ),
                child: Text(
                  'Belum ada data pasien.',
                  style: TextStyle(fontSize: 13, color: t.textSecondary),
                ),
              )
            else
              for (var i = 0; i < patients.length; i++) ...[
                if (i > 0) const Divider(height: 20),
                _buildPatientRow(t, patients[i]),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildPatientRow(ObatSakuTokens t, PatientProfile patient) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              patient.name,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: t.textPrimary,
              ),
            ),
            Text(
              patient.phone,
              style: TextStyle(fontSize: 13, color: t.textSecondary),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (patient.allergyKeywords.isEmpty)
          Text(
            'Tidak ada alergi obat tercatat',
            style: TextStyle(fontSize: 12, color: t.textSecondary),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final kw in patient.allergyKeywords)
                StatusBadge(
                  label: 'Alergi: $kw',
                  background: t.warningContainer,
                  foreground: t.warning,
                  borderColor: t.warning,
                  icon: Icons.warning_amber_rounded,
                ),
            ],
          ),
        if (patient.notes.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            patient.notes,
            style: TextStyle(fontSize: 12, color: t.textSecondary),
          ),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _handleUpsertPatient(patient),
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: const Text('Edit'),
        ),
      ],
    );
  }

  Widget _buildIntegrityAndOutboxCard(
    ObatSakuTokens t,
    PharmacyController ctrl,
  ) {
    final integrity = ctrl.lastIntegrity;
    final outbox = ctrl.state.outbox;
    final pendingCount = outbox.where((o) => o.status == 'PENDING').length;
    final syncedCount = outbox.length - pendingCount;
    final isValid = integrity?.isValid ?? true;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(
              title: 'Integritas Jurnal & MongoDB 7 Outbox',
              subtitle: 'Verifikasi rantai hash CRC32 & antrean sinkronisasi',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusBadge(
                  label: isValid ? 'CRC32 Valid' : 'CRC32 Bermasalah',
                  background: isValid ? t.accentContainer : t.dangerContainer,
                  foreground: isValid ? t.onAccentContainer : t.danger,
                  borderColor: isValid ? t.accent : t.danger,
                  icon: isValid
                      ? Icons.verified_outlined
                      : Icons.error_outline,
                ),
                Text(
                  '${integrity?.totalEntries ?? ctrl.state.journal.length} entri jurnal',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: t.textPrimary,
                  ),
                ),
              ],
            ),
            if (integrity != null) ...[
              const SizedBox(height: 8),
              Text(
                integrity.reason,
                style: TextStyle(fontSize: 13, color: t.textSecondary),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                MetricTile(
                  label: 'Outbox Pending',
                  value: '$pendingCount',
                  valueColor: pendingCount > 0 ? t.warning : t.accent,
                ),
                MetricTile(
                  label: 'Tersinkron',
                  value: '$syncedCount',
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _handleVerifyIntegrity,
                  icon: const Icon(Icons.security_update_good_outlined),
                  label: const Text('Verifikasi Integritas CRC32'),
                ),
                FilledButton.icon(
                  onPressed: pendingCount > 0 ? _handleSyncOutbox : null,
                  icon: const Icon(Icons.cloud_sync_outlined),
                  label: const Text('Sinkron Outbox'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AddDrugDialog extends StatefulWidget {
  final PharmacyController controller;

  const _AddDrugDialog({required this.controller});

  @override
  State<_AddDrugDialog> createState() => _AddDrugDialogState();
}

class _AddDrugDialogState extends State<_AddDrugDialog> {
  final TextEditingController _skuCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _genericCtrl = TextEditingController();
  final TextEditingController _baseUnitCtrl = TextEditingController(
    text: 'tablet',
  );
  final TextEditingController _packUnitCtrl = TextEditingController(
    text: 'strip',
  );
  final TextEditingController _unitsPerPackCtrl = TextEditingController(
    text: '10',
  );
  final TextEditingController _packsPerBoxCtrl = TextEditingController(
    text: '10',
  );
  final TextEditingController _priceBaseCtrl = TextEditingController();
  final TextEditingController _pricePackCtrl = TextEditingController();
  final TextEditingController _minStockCtrl = TextEditingController(
    text: '20',
  );

  DrugCategory _category = DrugCategory.obatBebas;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _skuCtrl.dispose();
    _nameCtrl.dispose();
    _genericCtrl.dispose();
    _baseUnitCtrl.dispose();
    _packUnitCtrl.dispose();
    _unitsPerPackCtrl.dispose();
    _packsPerBoxCtrl.dispose();
    _priceBaseCtrl.dispose();
    _pricePackCtrl.dispose();
    _minStockCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final unitsPerPack = int.tryParse(_unitsPerPackCtrl.text.trim());
    final packsPerBox = int.tryParse(_packsPerBoxCtrl.text.trim());
    final priceBase = int.tryParse(_priceBaseCtrl.text.trim());
    final pricePack = int.tryParse(_pricePackCtrl.text.trim());
    final minStock = int.tryParse(_minStockCtrl.text.trim());

    if (unitsPerPack == null ||
        packsPerBox == null ||
        priceBase == null ||
        pricePack == null ||
        minStock == null) {
      setState(() => _error = 'Isi semua kolom angka konversi, harga, dan stok minimum.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final created = await widget.controller.addDrugProduct(
        sku: _skuCtrl.text,
        name: _nameCtrl.text,
        genericName: _genericCtrl.text,
        category: _category,
        baseUnit: _baseUnitCtrl.text,
        packUnit: _packUnitCtrl.text,
        unitsPerPack: unitsPerPack,
        packsPerBox: packsPerBox,
        sellPriceBaseIdr: priceBase,
        sellPricePackIdr: pricePack,
        minStockBase: minStock,
      );
      if (!mounted) return;
      Navigator.of(context).pop(created);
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
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Tutup',
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
          title: const Text('Tambah Obat Baru'),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _skuCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'SKU',
                  hintText: 'Contoh: OBT-007',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Obat / Merek',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _genericCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Generik / Kandungan',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<DrugCategory>(
                isExpanded: true,
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Kategori Obat'),
                items: [
                  for (final cat in DrugCategory.values)
                    DropdownMenuItem(
                      value: cat,
                      child: Text(cat.label),
                    ),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _category = val);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _baseUnitCtrl,
                decoration: const InputDecoration(labelText: 'Satuan Dasar'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _packUnitCtrl,
                decoration: const InputDecoration(labelText: 'Satuan Kemasan'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _unitsPerPackCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Isi per Kemasan'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _packsPerBoxCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Kemasan per Box'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _priceBaseCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Harga Satuan Dasar (Rp)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _pricePackCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Harga Kemasan (Rp)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _minStockCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Stok Minimum',
                  helperText: 'Dalam satuan dasar',
                ),
              ),
              LiveErrorText(message: _error),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _submitting ? null : _submit,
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
                      : const Text('Simpan Obat'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PatientUpsertDialog extends StatefulWidget {
  final PharmacyController controller;
  final PatientProfile? existing;

  const _PatientUpsertDialog({
    required this.controller,
    this.existing,
  });

  @override
  State<_PatientUpsertDialog> createState() => _PatientUpsertDialogState();
}

class _PatientUpsertDialogState extends State<_PatientUpsertDialog> {
  late final TextEditingController _nameCtrl = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final TextEditingController _phoneCtrl = TextEditingController(
    text: widget.existing?.phone ?? '',
  );
  late final TextEditingController _allergyCtrl = TextEditingController(
    text: widget.existing?.allergyKeywords.join(', ') ?? '',
  );
  late final TextEditingController _notesCtrl = TextEditingController(
    text: widget.existing?.notes ?? '',
  );

  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _allergyCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    final keywords = _allergyCtrl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);

    try {
      final saved = await widget.controller.upsertPatient(
        id: widget.existing?.id,
        name: _nameCtrl.text,
        phone: _phoneCtrl.text,
        allergyKeywords: keywords,
        notes: _notesCtrl.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(saved);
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
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Edit Profil Pasien' : 'Tambah Pasien Baru'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Nama Pasien'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Nomor HP / WhatsApp',
                hintText: '0812...',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _allergyCtrl,
              decoration: const InputDecoration(
                labelText: 'Kata Kunci Alergi (pisahkan koma)',
                hintText: 'amoxicillin, sulfa, aspirin',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Catatan Klinis (Opsional)',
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
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: context.tokens.textSecondary,
                    semanticsLabel: 'Memproses',
                  ),
                )
              : const Text('Simpan'),
        ),
      ],
    );
  }
}
