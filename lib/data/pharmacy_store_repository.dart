import 'dart:convert';
import 'dart:io';

import 'package:umkm_app/domain/models.dart';
import 'package:umkm_app/domain/security.dart';
import 'package:umkm_app/domain/seed_data.dart';

abstract class PharmacyStoreRepository {
  Future<PharmacyState> loadState();

  Future<PharmacyState> saveState(
    PharmacyState nextState, {
    required int expectedRevision,
    List<StockJournalEntry> newJournalEntries = const [],
  });

  Future<JournalIntegrityResult> verifyJournalIntegrity();
}

class InMemoryPharmacyStore implements PharmacyStoreRepository {
  PharmacyState? _state;

  InMemoryPharmacyStore({PharmacyState? initialState}) : _state = initialState;

  @override
  Future<PharmacyState> loadState() async {
    _state ??= SeedData.createInitialState();
    return _state!;
  }

  @override
  Future<PharmacyState> saveState(
    PharmacyState nextState, {
    required int expectedRevision,
    List<StockJournalEntry> newJournalEntries = const [],
  }) async {
    final current = await loadState();
    if (current.revision != expectedRevision) {
      throw ConcurrencyConflictException(
        expectedRevision: expectedRevision,
        actualRevision: current.revision,
      );
    }
    final mergedJournal = newJournalEntries.isEmpty
        ? nextState.journal
        : <StockJournalEntry>[...current.journal, ...newJournalEntries];
    final updated = nextState.copyWith(
      revision: expectedRevision + 1,
      journal: mergedJournal,
    );
    _state = updated;
    return updated;
  }

  @override
  Future<JournalIntegrityResult> verifyJournalIntegrity() async {
    final current = await loadState();
    if (current.journal.isEmpty &&
        (current.shifts.isNotEmpty || current.sales.isNotEmpty)) {
      return const JournalIntegrityResult(
        isValid: false,
        totalEntries: 0,
        brokenAtSeq: 1,
        reason: 'Jurnal stok kosong padahal transaksi atau shift aktif tercatat.',
      );
    }
    return Crc32Digest.verifyEntries(current.journal);
  }
}

class PartitionedLocalStoreRepository implements PharmacyStoreRepository {
  final Directory directory;
  final DateTime Function()? seedClock;

  PartitionedLocalStoreRepository({
    required this.directory,
    this.seedClock,
  });

  File _file(String name) =>
      File('${directory.path}${Platform.pathSeparator}$name');

  File get _lockFile => _file('.store.lock');
  File get _revisionFile => _file('revision.lock');
  File get _configFile => _file('config.json');
  File get _catalogFile => _file('catalog.json');
  File get _batchesFile => _file('batches.json');
  File get _patientsFile => _file('patients.json');
  File get _shiftsFile => _file('shifts.json');
  File get _salesFile => _file('sales.json');
  File get _outboxFile => _file('sync_outbox.json');
  File get _journalFile => _file('stock_journal.jsonl');

  Future<T> _withFileLock<T>(Future<T> Function() action) async {
    await directory.create(recursive: true);
    final raf = await _lockFile.open(mode: FileMode.write);
    try {
      await raf.lock(FileLock.exclusive);
      return await action();
    } finally {
      try {
        await raf.unlock();
      } catch (_) {}
      await raf.close();
    }
  }

  Future<void> _atomicWriteString(File target, String content) async {
    final tmp = File(
      '${target.path}.tmp.${pid}_${DateTime.now().microsecondsSinceEpoch}',
    );
    await tmp.writeAsString(content, flush: true);
    try {
      await tmp.rename(target.path);
    } on FileSystemException {
      final bak = File('${target.path}.bak');
      if (await target.exists()) {
        if (await bak.exists()) await bak.delete();
        await target.rename(bak.path);
      }
      await tmp.rename(target.path);
      if (await bak.exists()) {
        await bak.delete();
      }
    }
  }

  Future<int> _readRevision() async {
    if (!await _revisionFile.exists()) return 0;
    final raw = (await _revisionFile.readAsString()).trim();
    return int.tryParse(raw) ?? 0;
  }

  Future<List<T>> _readJsonList<T>(
    File file,
    T Function(Map<String, Object?>) fromJson,
  ) async {
    if (!await file.exists()) return <T>[];
    final raw = await file.readAsString();
    if (raw.trim().isEmpty) return <T>[];
    final decoded = jsonDecode(raw) as List<Object?>;
    return decoded
        .map((e) => fromJson(Map<String, Object?>.from(e! as Map)))
        .toList(growable: false);
  }

  (List<StockJournalEntry>, JournalIntegrityResult) _parseJournalLines(
    String rawContent,
  ) {
    final lines = const LineSplitter()
        .convert(rawContent)
        .where((l) => l.trim().isNotEmpty)
        .toList(growable: false);
    final entries = <StockJournalEntry>[];
    for (var i = 0; i < lines.length; i++) {
      try {
        final decoded = jsonDecode(lines[i]);
        if (decoded is! Map) {
          return (
            entries,
            JournalIntegrityResult(
              isValid: false,
              totalEntries: lines.length,
              brokenAtSeq: i + 1,
              reason: 'Baris jurnal #${i + 1} bukan objek JSON valid.',
            ),
          );
        }
        entries.add(
          StockJournalEntry.fromJson(Map<String, Object?>.from(decoded)),
        );
      } catch (e) {
        return (
          entries,
          JournalIntegrityResult(
            isValid: false,
            totalEntries: lines.length,
            brokenAtSeq: i + 1,
            reason: 'Baris jurnal #${i + 1} rusak dan gagal di-parse ($e).',
          ),
        );
      }
    }
    return (entries, Crc32Digest.verifyEntries(entries));
  }

  Future<void> _writeAllPartitions(PharmacyState state) async {
    await _atomicWriteString(_configFile, jsonEncode(state.config.toJson()));
    await _atomicWriteString(
      _catalogFile,
      jsonEncode(state.drugs.map((e) => e.toJson()).toList(growable: false)),
    );
    await _atomicWriteString(
      _batchesFile,
      jsonEncode(state.batches.map((e) => e.toJson()).toList(growable: false)),
    );
    await _atomicWriteString(
      _patientsFile,
      jsonEncode(state.patients.map((e) => e.toJson()).toList(growable: false)),
    );
    await _atomicWriteString(
      _shiftsFile,
      jsonEncode(state.shifts.map((e) => e.toJson()).toList(growable: false)),
    );
    await _atomicWriteString(
      _salesFile,
      jsonEncode(state.sales.map((e) => e.toJson()).toList(growable: false)),
    );
    await _atomicWriteString(
      _outboxFile,
      jsonEncode(state.outbox.map((e) => e.toJson()).toList(growable: false)),
    );
    await _atomicWriteString(_revisionFile, '${state.revision}');
  }

  @override
  Future<PharmacyState> loadState() => _withFileLock(() async {
        final hasAnyDataFile = await _batchesFile.exists() ||
            await _salesFile.exists() ||
            await _journalFile.exists() ||
            await _revisionFile.exists();

        if (!await _configFile.exists()) {
          if (hasAnyDataFile) {
            throw const DomainException(
              'Partisi config.json hilang padahal data transaksi/jurnal sudah ada. Pulihkan cadangan sebelum melanjutkan.',
            );
          }
          final initial = SeedData.createInitialState(now: seedClock?.call());
          final journalLines = initial.journal
              .map((e) => jsonEncode(e.toJson()))
              .join('\n');
          await _atomicWriteString(
            _journalFile,
            journalLines.isEmpty ? '' : '$journalLines\n',
          );
          await _writeAllPartitions(initial);
          return initial;
        }

        final revision = await _readRevision();
        final config = PharmacyConfig.fromJson(
          Map<String, Object?>.from(
            jsonDecode(await _configFile.readAsString()) as Map,
          ),
        );
        final drugs = await _readJsonList(_catalogFile, DrugProduct.fromJson);
        final batches = await _readJsonList(_batchesFile, DrugBatch.fromJson);
        final patients =
            await _readJsonList(_patientsFile, PatientProfile.fromJson);
        final shifts = await _readJsonList(_shiftsFile, CashierShift.fromJson);
        final sales = await _readJsonList(_salesFile, SaleTransaction.fromJson);
        final outbox =
            await _readJsonList(_outboxFile, SyncOutboxRecord.fromJson);

        if (!await _journalFile.exists()) {
          throw const DomainException(
            'Berkas stock_journal.jsonl hilang saat config.json aktif.',
          );
        }
        final journalRaw = await _journalFile.readAsString();
        final (journal, integrity) = _parseJournalLines(journalRaw);
        if (!integrity.isValid ||
            (journal.isEmpty && (shifts.isNotEmpty || sales.isNotEmpty))) {
          throw DomainException(
            'Gagal memuat penyimpanan karena integritas jurnal rusak: ${integrity.reason}',
          );
        }

        return PharmacyState(
          revision: revision,
          config: config,
          drugs: drugs,
          batches: batches,
          patients: patients,
          shifts: shifts,
          sales: sales,
          journal: journal,
          outbox: outbox,
        );
      });

  @override
  Future<PharmacyState> saveState(
    PharmacyState nextState, {
    required int expectedRevision,
    List<StockJournalEntry> newJournalEntries = const [],
  }) =>
      _withFileLock(() async {
        final actualRevision = await _readRevision();
        if (actualRevision != expectedRevision) {
          throw ConcurrencyConflictException(
            expectedRevision: expectedRevision,
            actualRevision: actualRevision,
          );
        }

        final updated = nextState.copyWith(
          revision: expectedRevision + 1,
          journal: newJournalEntries.isEmpty
              ? nextState.journal
              : <StockJournalEntry>[...nextState.journal, ...newJournalEntries],
        );

        // Append jurnal terlebih dahulu dan flush sebelum menaikkan revision.lock
        if (newJournalEntries.isNotEmpty) {
          final chunk = newJournalEntries
              .map((e) => jsonEncode(e.toJson()))
              .join('\n');
          await _journalFile.writeAsString(
            '$chunk\n',
            mode: FileMode.append,
            flush: true,
          );
        }
        await _writeAllPartitions(updated);
        return updated;
      });

  @override
  Future<JournalIntegrityResult> verifyJournalIntegrity() =>
      _withFileLock(() async {
        if (!await _journalFile.exists()) {
          return const JournalIntegrityResult(
            isValid: false,
            totalEntries: 0,
            brokenAtSeq: 1,
            reason: 'Berkas stock_journal.jsonl tidak ditemukan.',
          );
        }
        final raw = await _journalFile.readAsString();
        final (entries, result) = _parseJournalLines(raw);
        if (result.isValid && entries.isEmpty && await _configFile.exists()) {
          return const JournalIntegrityResult(
            isValid: false,
            totalEntries: 0,
            brokenAtSeq: 1,
            reason:
                'Jurnal stok kosong atau terpotong padahal data apotek aktif.',
          );
        }
        return result;
      });
}
