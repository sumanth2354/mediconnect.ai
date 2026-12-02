String localDay(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

int minuteOfDay(DateTime date) => date.hour * 60 + date.minute;

enum DoseStatus {
  taken('Taken'),
  missed('Missed');

  const DoseStatus(this.label);
  final String label;
}

typedef MedicineInput = ({String name, String doseLabel, List<int> times});

class Medicine {
  const Medicine({
    required this.id,
    required this.name,
    required this.doseLabel,
    required this.createdAt,
    required this.updatedAt,
    this.archivedAt,
  });

  final String id;
  final String name;
  final String doseLabel;
  // The starter did not record timestamps.
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? archivedAt;

  factory Medicine.fromJson(Map<String, dynamic> json) => Medicine(
        id: json['id'] as String,
        name: json['name'] as String,
        doseLabel: (json['doseLabel'] ?? json['dose']) as String,
        createdAt: _parseTimestamp(json['createdAt']),
        updatedAt: _parseTimestamp(json['updatedAt']),
        archivedAt: _parseTimestamp(json['archivedAt']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'doseLabel': doseLabel,
        'createdAt': createdAt?.toIso8601String(),
        'updatedAt': updatedAt?.toIso8601String(),
        'archivedAt': archivedAt?.toIso8601String(),
      };
}

DateTime? _parseTimestamp(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

class ScheduleSlot {
  const ScheduleSlot({
    required this.id,
    required this.medicineId,
    required this.minutes,
    required this.name,
    required this.doseLabel,
    this.effectiveFrom,
    this.effectiveTo,
  });

  final String id;
  final String medicineId;
  final int minutes;
  final String name;
  final String doseLabel;
  // Boundaries use a local date and a zero-padded minute of day.
  // They remain stable if the phone changes time zone.
  final String? effectiveFrom;
  final String? effectiveTo;

  static String boundary(String day, int minutes) =>
      '$day/${minutes.toString().padLeft(4, '0')}';

  bool occursOn(String day) {
    final occurrence = boundary(day, minutes);
    return (effectiveFrom?.compareTo(occurrence) ?? -1) <= 0 &&
        (effectiveTo?.compareTo(occurrence) ?? 1) > 0;
  }

  ScheduleSlot closeAt(String boundary) => ScheduleSlot(
        id: id,
        medicineId: medicineId,
        minutes: minutes,
        name: name,
        doseLabel: doseLabel,
        effectiveFrom: effectiveFrom,
        effectiveTo: boundary,
      );

  factory ScheduleSlot.fromJson(Map<String, dynamic> json) => ScheduleSlot(
        id: json['id'] as String,
        medicineId: json['medicineId'] as String,
        minutes: json['minutes'] as int,
        name: json['name'] as String,
        doseLabel: json['doseLabel'] as String,
        effectiveFrom: json['effectiveFrom'] as String?,
        effectiveTo: json['effectiveTo'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'medicineId': medicineId,
        'minutes': minutes,
        'name': name,
        'doseLabel': doseLabel,
        'effectiveFrom': effectiveFrom,
        'effectiveTo': effectiveTo,
      };
}

class ScheduledDose {
  const ScheduledDose({
    required this.slotId,
    required this.medicineId,
    required this.day,
    required this.minutes,
    required this.name,
    required this.doseLabel,
  });

  final String slotId;
  final String medicineId;
  final String day;
  final int minutes;
  final String name;
  final String doseLabel;

  String get id => '$day/$slotId';

  factory ScheduledDose.fromSlot(ScheduleSlot slot, String day) =>
      ScheduledDose(
        slotId: slot.id,
        medicineId: slot.medicineId,
        day: day,
        minutes: slot.minutes,
        name: slot.name,
        doseLabel: slot.doseLabel,
      );
}

class DoseEntry {
  const DoseEntry(this.dose, this.status, this.recordedAt);

  final ScheduledDose dose;
  final DoseStatus status;
  final DateTime? recordedAt;

  factory DoseEntry.fromJson(Map<String, dynamic> json) => DoseEntry(
        ScheduledDose(
          slotId: json['slotId'] as String,
          medicineId: json['medicineId'] as String,
          day: json['day'] as String,
          minutes: json['minutes'] as int,
          name: json['name'] as String,
          doseLabel: json['doseLabel'] as String,
        ),
        DoseStatus.values.byName(json['status'] as String),
        _parseTimestamp(json['recordedAt']),
      );

  Map<String, dynamic> toJson() => {
        'slotId': dose.slotId,
        'medicineId': dose.medicineId,
        'day': dose.day,
        'minutes': dose.minutes,
        'name': dose.name,
        'doseLabel': dose.doseLabel,
        'status': status.name,
        'recordedAt': recordedAt?.toIso8601String(),
      };
}

class TrackerData {
  TrackerData({
    Iterable<Medicine> medicines = const [],
    Iterable<ScheduleSlot> slots = const [],
    Map<String, DoseEntry> entries = const {},
  })  : medicines = List.unmodifiable(medicines),
        slots = List.unmodifiable(slots),
        entries = Map.unmodifiable(entries);

  final List<Medicine> medicines;
  final List<ScheduleSlot> slots;
  final Map<String, DoseEntry> entries;

  List<ScheduleSlot> activeSlots(Medicine medicine) => slots
      .where(
        (slot) => slot.medicineId == medicine.id && slot.effectiveTo == null,
      )
      .toList()
    ..sort((a, b) => a.minutes.compareTo(b.minutes));

  List<ScheduledDose> dosesOn(String day) {
    final logged = entries.values
        .where((entry) => entry.dose.day == day)
        .map((entry) => entry.dose)
        .toList();
    final loggedTimes = {
      for (final dose in logged) (dose.medicineId, dose.minutes),
    };
    final active = {
      for (final medicine in medicines)
        if (medicine.archivedAt == null) medicine.id,
    };
    return [
      ...logged,
      for (final slot in slots)
        if (active.contains(slot.medicineId) &&
            slot.occursOn(day) &&
            !loggedTimes.contains((slot.medicineId, slot.minutes)))
          ScheduledDose.fromSlot(slot, day),
    ]..sort((a, b) => a.minutes.compareTo(b.minutes));
  }

  TrackerData saveMedicine(MedicineInput input, DateTime now, {Medicine? old}) {
    final times = input.times.toSet();
    if (input.name.trim().isEmpty ||
        input.doseLabel.trim().isEmpty ||
        times.isEmpty ||
        times.length != input.times.length ||
        times.any((time) => time < 0 || time >= 1440)) {
      throw ArgumentError('Enter a name, dose, and distinct daily times.');
    }
    final revision = now.microsecondsSinceEpoch.toString();
    final medicine = Medicine(
      id: old?.id ?? revision,
      name: input.name.trim(),
      doseLabel: input.doseLabel.trim(),
      createdAt: old == null ? now : old.createdAt,
      updatedAt: now,
    );
    final day = localDay(now);
    final cutoff = ScheduleSlot.boundary(
      day,
      old == null ? 0 : minuteOfDay(now),
    );
    // Keep slot IDs when only other times change.
    final retained = {
      if (old != null &&
          old.name == medicine.name &&
          old.doseLabel == medicine.doseLabel)
        for (final slot in activeSlots(old))
          if (times.contains(slot.minutes)) slot,
    };
    final retainedTimes = retained.map((slot) => slot.minutes).toSet();
    return TrackerData(
      medicines: [
        for (final item in medicines)
          if (item.id == medicine.id) medicine else item,
        if (old == null) medicine,
      ],
      slots: [
        for (final slot in slots)
          if (slot.medicineId == medicine.id &&
              slot.effectiveTo == null &&
              !retained.contains(slot))
            slot.closeAt(cutoff)
          else
            slot,
        for (final minutes in times.difference(retainedTimes))
          ScheduleSlot(
            id: '${medicine.id}/$revision/$minutes',
            medicineId: medicine.id,
            minutes: minutes,
            name: medicine.name,
            doseLabel: medicine.doseLabel,
            effectiveFrom: cutoff,
          ),
      ],
      entries: entries,
    );
  }

  TrackerData archive(Medicine medicine, DateTime now) => TrackerData(
        medicines: [
          for (final item in medicines)
            if (item.id == medicine.id)
              Medicine(
                id: item.id,
                name: item.name,
                doseLabel: item.doseLabel,
                createdAt: item.createdAt,
                updatedAt: now,
                archivedAt: now,
              )
            else
              item,
        ],
        slots: [
          for (final slot in slots)
            if (slot.medicineId == medicine.id && slot.effectiveTo == null)
              slot.closeAt(
                  ScheduleSlot.boundary(localDay(now), minuteOfDay(now)))
            else
              slot,
        ],
        entries: entries,
      );

  TrackerData record(ScheduledDose dose, DoseStatus? status, DateTime now) {
    final next = {...entries};
    if (status == null) {
      next.remove(dose.id);
    } else {
      next[dose.id] = DoseEntry(dose, status, now);
    }
    return TrackerData(medicines: medicines, slots: slots, entries: next);
  }
}
