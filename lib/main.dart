import 'dart:io';

import 'package:flutter/material.dart';

import 'package:umkm_app/data/pharmacy_store_repository.dart';
import 'package:umkm_app/domain/models.dart';
import 'package:umkm_app/state/pharmacy_controller.dart';
import 'package:umkm_app/ui/screens/inventory_screen.dart';
import 'package:umkm_app/ui/screens/management_screen.dart';
import 'package:umkm_app/ui/screens/pos_screen.dart';
import 'package:umkm_app/ui/screens/shift_ledger_screen.dart';
import 'package:umkm_app/ui/theme/app_theme.dart';
import 'package:umkm_app/ui/widgets/pin_dialogs.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ObatSakuApp());
}

class ObatSakuApp extends StatefulWidget {
  final PharmacyController? controller;
  final ThemeMode initialThemeMode;

  const ObatSakuApp({
    super.key,
    this.controller,
    this.initialThemeMode = ThemeMode.light,
  });

  @override
  State<ObatSakuApp> createState() => _ObatSakuAppState();
}

class _ObatSakuAppState extends State<ObatSakuApp> {
  late final PharmacyController _controller;
  late final bool _ownsController;
  late ThemeMode _themeMode;
  bool _ready = false;
  String? _bootError;

  @override
  void initState() {
    super.initState();
    _themeMode = widget.initialThemeMode;
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      final baseDir = Platform.environment['LOCALAPPDATA'] ??
          Platform.environment['HOME'] ??
          Directory.current.path;
      final dataDir = Directory(
        '$baseDir${Platform.pathSeparator}.obatsaku_local_store',
      );
      _controller = PharmacyController(
        repository: PartitionedLocalStoreRepository(directory: dataDir),
      );
      _ownsController = true;
    }
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      if (!_controller.isInitialized) {
        await _controller.init();
      }
      if (!mounted) return;
      setState(() => _ready = true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _bootError = e.toString());
    }
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ObatSaku',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _themeMode,
      home: _bootError != null
          ? Scaffold(
              body: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Gagal memuat penyimpanan ObatSaku:\n$_bootError',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            )
          : !_ready
              ? const Scaffold(
                  body: SafeArea(
                    child: Center(child: CircularProgressIndicator()),
                  ),
                )
              : _ObatSakuShell(
                  controller: _controller,
                  themeMode: _themeMode,
                  onThemeModeChanged: (mode) => setState(() => _themeMode = mode),
                ),
    );
  }
}

class _ObatSakuShell extends StatefulWidget {
  final PharmacyController controller;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  const _ObatSakuShell({
    required this.controller,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  @override
  State<_ObatSakuShell> createState() => _ObatSakuShellState();
}

class _ObatSakuShellState extends State<_ObatSakuShell> {
  int _tabIndex = 0;

  static const _titles = <String>[
    'ObatSaku • Kasir FEFO',
    'ObatSaku • Rak & Batch',
    'ObatSaku • Shift & Kartu Stok',
    'ObatSaku • Kelola & Keamanan',
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final body = IndexedStack(
      index: _tabIndex,
      children: [
        PosScreen(controller: widget.controller),
        InventoryScreen(controller: widget.controller),
        ShiftLedgerScreen(controller: widget.controller),
        ManagementScreen(
          controller: widget.controller,
          themeMode: widget.themeMode,
          onThemeModeChanged: widget.onThemeModeChanged,
        ),
      ],
    );

    final size = MediaQuery.sizeOf(context);
    final useRail = size.width >= 600 && size.height >= 480;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _titles[_tabIndex],
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final tokens = context.tokens;
              final role = widget.controller.sessionRole;
              final isBrightAppBar =
                  Theme.of(context).brightness == Brightness.light;
              final pillBg =
                  isBrightAppBar ? tokens.primaryContainer : tokens.surfaceAlt;
              final pillFg =
                  isBrightAppBar ? tokens.onPrimaryContainer : tokens.textPrimary;
              final pillBorder = isBrightAppBar
                  ? tokens.primaryContainer
                  : tokens.controlBorder;

              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Semantics(
                  button: true,
                  label:
                      'Status sesi akses ${role.label}. Ketuk untuk ganti atau buka PIN.',
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(minWidth: 48, minHeight: 48),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () =>
                          showPinUnlockDialog(context, widget.controller),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: pillBg,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: pillBorder),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ExcludeSemantics(
                                child: Icon(
                                  role == AuthRole.apotekerAdmin
                                      ? Icons.verified_user
                                      : role == AuthRole.kasir
                                          ? Icons.badge
                                          : Icons.lock_outline,
                                  size: 16,
                                  color: pillFg,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                role.label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: pillFg,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: useRail
            ? Row(
                children: [
                  SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: size.height -
                            kToolbarHeight -
                            MediaQuery.paddingOf(context).vertical,
                      ),
                      child: IntrinsicHeight(
                        child: NavigationRail(
                          selectedIndex: _tabIndex,
                          labelType: NavigationRailLabelType.all,
                          onDestinationSelected: (i) =>
                              setState(() => _tabIndex = i),
                          destinations: const [
                            NavigationRailDestination(
                              icon: Icon(Icons.point_of_sale_outlined),
                              selectedIcon: Icon(Icons.point_of_sale),
                              label: Text('Kasir'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.inventory_2_outlined),
                              selectedIcon: Icon(Icons.inventory_2),
                              label: Text('Rak'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.receipt_long_outlined),
                              selectedIcon: Icon(Icons.receipt_long),
                              label: Text('Shift'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.admin_panel_settings_outlined),
                              selectedIcon: Icon(Icons.admin_panel_settings),
                              label: Text('Kelola'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  VerticalDivider(width: 1, color: t.border),
                  Expanded(child: body),
                ],
              )
            : body,
      ),
      bottomNavigationBar: useRail
          ? null
          : NavigationBar(
              selectedIndex: _tabIndex,
              onDestinationSelected: (i) => setState(() => _tabIndex = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.point_of_sale_outlined),
                  selectedIcon: Icon(Icons.point_of_sale),
                  label: 'Kasir',
                ),
                NavigationDestination(
                  icon: Icon(Icons.inventory_2_outlined),
                  selectedIcon: Icon(Icons.inventory_2),
                  label: 'Rak',
                ),
                NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(Icons.receipt_long),
                  label: 'Shift',
                ),
                NavigationDestination(
                  icon: Icon(Icons.admin_panel_settings_outlined),
                  selectedIcon: Icon(Icons.admin_panel_settings),
                  label: 'Kelola',
                ),
              ],
            ),
    );
  }
}
