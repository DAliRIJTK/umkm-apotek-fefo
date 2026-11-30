import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_app/data/pharmacy_store_repository.dart';
import 'package:umkm_app/domain/seed_data.dart';
import 'package:umkm_app/main.dart';
import 'package:umkm_app/state/pharmacy_controller.dart';

void main() {
  DateTime fixedClock() => DateTime(2026, 11, 30, 11, 0);

  Future<PharmacyController> createReadyController() async {
    final ctrl = PharmacyController(
      repository: InMemoryPharmacyStore(),
      clock: fixedClock,
    );
    await ctrl.init();
    return ctrl;
  }

  Widget wrapViewport({
    required PharmacyController controller,
    required Size size,
    ThemeMode themeMode = ThemeMode.light,
    double textScale = 1.0,
  }) {
    return MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
      ),
      child: ObatSakuApp(
        controller: controller,
        initialThemeMode: themeMode,
      ),
    );
  }

  testWidgets('Navigasi 4 tab berfungsi mulus tanpa overflow di 390px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ctrl = await createReadyController();
    await tester.pumpWidget(
      ObatSakuApp(controller: ctrl, initialThemeMode: ThemeMode.light),
    );
    await tester.pumpAndSettle();

    expect(find.text('ObatSaku • Kasir FEFO'), findsOneWidget);

    await tester.tap(find.text('Rak'));
    await tester.pumpAndSettle();
    expect(find.text('ObatSaku • Rak & Batch'), findsOneWidget);

    await tester.tap(find.text('Shift'));
    await tester.pumpAndSettle();
    expect(find.text('ObatSaku • Shift & Kartu Stok'), findsOneWidget);
    expect(find.textContaining('SHF-20261130-01'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Lihat Nota'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Lihat Nota'), findsOneWidget);

    await tester.tap(find.text('Kelola'));
    await tester.pumpAndSettle();
    expect(find.text('ObatSaku • Kelola & Keamanan'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Ibu Siti Aminah'),
      200,
      scrollable: find.descendant(
        of: find.byType(IndexedStack),
        matching: find.byType(Scrollable),
      ).last,
    );
    expect(find.text('Ibu Siti Aminah'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tablet 800x600 menampilkan NavigationRail dengan benar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ctrl = await createReadyController();
    await tester.pumpWidget(ObatSakuApp(controller: ctrl));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Alur PIN unlock, tambah keranjang, & checkout cetak nota WA', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ctrl = await createReadyController();
    await tester.pumpWidget(ObatSakuApp(controller: ctrl));
    await tester.pumpAndSettle();

    // Unlock via AppBar status pill
    await tester.tap(find.text('Terkunci'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      SeedData.demoKasirPin,
    );
    await tester.tap(find.text('Buka Sesi'));
    await tester.pumpAndSettle();
    expect(find.text('Kasir'), findsWidgets);

    // Scroll ke daftar obat lalu tambah 1 strip Paracetamol
    await tester.drag(find.byType(ListView).first, const Offset(0, -220));
    await tester.pumpAndSettle();
    final stripButtons = find.textContaining('+1 strip');
    expect(stripButtons, findsWidgets);
    await tester.tap(stripButtons.first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Bayar & Potong FEFO'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Bayar & Potong FEFO'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bayar & Potong FEFO'));
    await tester.pumpAndSettle();
    expect(find.text('Salin Nota WA'), findsOneWidget);
    expect(ctrl.state.sales.length, 2);
  });

  testWidgets('UI Kasir memunculkan gerbang Obat Keras & Peringatan Alergi pasien', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(440, 920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ctrl = await createReadyController();
    await ctrl.unlockWithPin(SeedData.demoKasirPin);
    await tester.pumpWidget(ObatSakuApp(controller: ctrl));
    await tester.pumpAndSettle();

    // Filter Obat Keras dan tambahkan Amoxicillin 1 strip
    await tester.tap(find.text('Obat Keras'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -240));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('+1 strip (Rp 9.500)').first);
    await tester.pumpAndSettle();

    // Pastikan kolom Resep & Dokter muncul di keranjang
    await tester.scrollUntilVisible(
      find.text('No. Resep (Wajib untuk Obat Keras)'),
      -150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('No. Resep (Wajib untuk Obat Keras)'), findsOneWidget);

    // Pilih pasien Ibu Siti Aminah -> muncul peringatan alergi amoxicillin!
    await tester.scrollUntilVisible(
      find.byType(DropdownButtonFormField<String?>),
      -120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byType(DropdownButtonFormField<String?>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Ibu Siti Aminah').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Terdeteksi kecocokan alergi'), findsOneWidget);
  });

  testWidgets('Aksesibilitas WCAG Light & Dark Mode lolos pedoman Flutter di seluruh 4 tab', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final ctrl = await createReadyController();
      await tester.pumpWidget(
        ObatSakuApp(controller: ctrl, initialThemeMode: mode),
      );
      await tester.pumpAndSettle();

      final handle = tester.ensureSemantics();
      for (final tab in ['Kasir', 'Rak', 'Shift', 'Kelola']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }
      // Uji WCAG dialog PIN unlock pada kedua mode tema
      await tester.tap(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Terkunci'),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      handle.dispose();
    }
  });

  testWidgets('Responsif skala teks 1.6x (375px) & lanskap (667x375) bebas overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ctrl = await createReadyController();
    await tester.pumpWidget(
      wrapViewport(
        controller: ctrl,
        size: const Size(375, 760),
        textScale: 1.6,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    for (final tab in ['Rak', 'Shift', 'Kelola']) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    // Landscape 667x375 at 1.6x text scale across all tabs
    tester.view.physicalSize = const Size(667, 375);
    await tester.pumpWidget(
      wrapViewport(
        controller: ctrl,
        size: const Size(667, 375),
        textScale: 1.6,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final tab in ['Kasir', 'Rak', 'Shift', 'Kelola']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
