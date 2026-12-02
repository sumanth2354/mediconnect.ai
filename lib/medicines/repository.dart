import 'dart:convert';

import 'models.dart';
import 'storage_io.dart' if (dart.library.js_interop) 'storage_web.dart';

class MedicineRepository {
  MedicineRepository({MedicineStorage? storage})
      : _storage = storage ?? MedicineStorage();

  final MedicineStorage _storage;

  Future<TrackerData> load() async {
    final contents = await _storage.read();
    if (contents == null) return TrackerData();
    final json = jsonDecode(contents) as Map<String, dynamic>;

    final medicines = [
      for (final item in json['medicines'] as List)
        Medicine.fromJson(item as Map<String, dynamic>),
    ];
    if (json['version'] == null) return _readStarter(json, medicines);
    if (json['version'] != 1) {
      throw const FormatException('Unknown data version');
    }
    final entries = [
      for (final item in json['entries'] as List)
        DoseEntry.fromJson(item as Map<String, dynamic>),
    ];
    return TrackerData(
      medicines: medicines,
      slots: [
        for (final item in json['slots'] as List)
          ScheduleSlot.fromJson(item as Map<String, dynamic>),
      ],
      entries: {for (final entry in entries) entry.dose.id: entry},
    );
  }

  TrackerData _readStarter(
    Map<String, dynamic> json,
    List<Medicine> medicines,
  ) {
    final byId = {for (final medicine in medicines) medicine.id: medicine};
    final slots = [
      for (final item in json['medicines'] as List)
        for (final minutes in (item['times'] as List).cast<int>().toSet())
          ScheduleSlot(
            id: '${item['id']}/$minutes',
            medicineId: item['id'] as String,
            minutes: minutes,
            name: item['name'] as String,
            doseLabel: item['dose'] as String,
          ),
    ];
    final entries = <String, DoseEntry>{};
    for (final item in (json['history'] as Map<String, dynamic>).entries) {
      final [day, medicineId, time] = item.key.split('/');
      final medicine = byId[medicineId]!;
      final dose = ScheduledDose(
        slotId: '$medicineId/$time',
        medicineId: medicineId,
        day: day,
        minutes: int.parse(time),
        name: medicine.name,
        doseLabel: medicine.doseLabel,
      );
      final status = DoseStatus.values.singleWhere(
        (status) => status.label == item.value,
      );
      entries[dose.id] = DoseEntry(dose, status, null);
    }
    return TrackerData(medicines: medicines, slots: slots, entries: entries);
  }

  Future<void> save(TrackerData data) => _storage.write(jsonEncode({
        'version': 1,
        'medicines':
            data.medicines.map((medicine) => medicine.toJson()).toList(),
        'slots': data.slots.map((slot) => slot.toJson()).toList(),
        'entries': data.entries.values.map((entry) => entry.toJson()).toList(),
      }));
}
