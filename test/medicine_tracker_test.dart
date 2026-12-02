import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediconnect/medicines/models.dart';
import 'package:mediconnect/medicines/repository.dart';
import 'package:mediconnect/medicines/storage_io.dart';

void main() {
  late Directory directory;
  late File file;
  late MedicineRepository repository;
  final morning = DateTime(2026, 12, 2, 7);
  const input = (
    name: 'Sample medicine',
    doseLabel: 'Sample dose A',
    times: [480, 1200],
  );

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('mediconnect_test_');
    file = File('${directory.path}/medicines.json');
    repository = MedicineRepository(storage: MedicineStorage(file: file));
  });

  tearDown(() => directory.delete(recursive: true));

  test(
    'reads starter JSON and keeps old snapshots after editing and archiving',
    () async {
      await file.writeAsString(
        jsonEncode({
          'medicines': [
            {
              'id': 'legacy',
              'name': 'Sample medicine',
              'dose': 'Sample dose A',
              'times': [480, 1200],
            },
          ],
          'history': {'2026-12-01/legacy/480': 'Taken'},
        }),
      );

      final legacy = await repository.load();
      final edited = legacy.saveMedicine(
        (name: 'Sample revised', doseLabel: 'Sample dose B', times: [600]),
        morning,
        old: legacy.medicines.single,
      );
      await repository.save(edited);
      final reopened =
          await MedicineRepository(storage: MedicineStorage(file: file)).load();
      expect(reopened.dosesOn(localDay(morning)).single.minutes, 600);
      final entry = reopened.entries.values.single;
      expect(entry.dose.name, 'Sample medicine');
      expect(entry.dose.doseLabel, 'Sample dose A');
      expect(entry.dose.minutes, 480);
      expect(entry.status, DoseStatus.taken);

      await repository.save(
        reopened.archive(reopened.medicines.single, morning),
      );
      final archived = await repository.load();
      expect(archived.dosesOn(localDay(morning)), isEmpty);
      expect(archived.entries.values.single.dose.id, entry.dose.id);
    },
  );

  test('records, reloads, corrects and undoes a dose', () async {
    final added = (await repository.load()).saveMedicine(input, morning);
    final day = localDay(morning);
    final doses = added.dosesOn(day);
    expect(doses.map((dose) => dose.minutes), [480, 1200]);
    await repository.save(added.record(doses.first, DoseStatus.taken, morning));
    final reopened =
        await MedicineRepository(storage: MedicineStorage(file: file)).load();
    final logged = reopened.entries.values.single.dose;
    final corrected = reopened.record(logged, DoseStatus.missed, morning);
    expect(corrected.entries.values.single.status, DoseStatus.missed);
    await repository.save(corrected.record(logged, null, morning));
    final undone = await repository.load();
    expect(undone.entries, isEmpty);
    expect(
      undone.dosesOn(day).map((dose) => dose.id),
      doses.map((dose) => dose.id),
    );
  });

  test('an edit keeps earlier occurrences and changes future ones', () {
    final added = TrackerData().saveMedicine(input, morning);
    final edited = added.saveMedicine(
      (name: input.name, doseLabel: 'Sample dose B', times: [480, 1140]),
      DateTime(2026, 12, 2, 10),
      old: added.medicines.single,
    );
    final today = edited.dosesOn('2026-12-02');
    expect(today.map((dose) => dose.minutes), [480, 1140]);
    expect(today.map((dose) => dose.doseLabel), [
      'Sample dose A',
      'Sample dose B',
    ]);
    expect(edited.dosesOn('2026-12-03').first.doseLabel, 'Sample dose B');
  });

  test('rejects duplicate and invalid daily times', () {
    for (final times in [
      <int>[],
      [480, 480],
      [1440],
    ]) {
      expect(
        () => TrackerData().saveMedicine((
          name: input.name,
          doseLabel: input.doseLabel,
          times: times,
        ), morning),
        throwsArgumentError,
      );
    }
  });
}
