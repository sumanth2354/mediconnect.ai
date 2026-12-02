import 'dart:async';

// Keep the SDK import so the starter can still build with older Flutter SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'medicines/models.dart';
import 'medicines/repository.dart';

void main() => runApp(
      MaterialApp(
        title: 'MediConnect.ai',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: const Color(0xff176b5b)),
        home: const MedicineTracker(),
      ),
    );

TimeOfDay clockTime(int minutes) =>
    TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);

class MedicineTracker extends StatefulWidget {
  const MedicineTracker({super.key, this.repository});

  final MedicineRepository? repository;

  @override
  State<MedicineTracker> createState() => _MedicineTrackerState();
}

class _MedicineTrackerState extends State<MedicineTracker>
    with WidgetsBindingObserver {
  late final repository = widget.repository ?? MedicineRepository();
  TrackerData? data;
  bool loadFailed = false;
  bool saving = false;
  int page = 0;
  Timer? timer;
  DateTime now = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refreshClock();
    load();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refreshClock();
    } else {
      timer?.cancel();
    }
  }

  void refreshClock() {
    timer?.cancel();
    setState(() => now = DateTime.now());
    timer = Timer(
      Duration(milliseconds: 60000 - now.second * 1000 - now.millisecond),
      refreshClock,
    );
  }

  Future<void> load() async {
    setState(() => loadFailed = false);
    try {
      final loaded = await repository.load();
      if (mounted) setState(() => data = loaded);
    } catch (_) {
      if (mounted) setState(() => loadFailed = true);
    }
  }

  Future<void> save(TrackerData next) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await repository.save(next);
      if (mounted) setState(() => data = next);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> editMedicine([Medicine? medicine]) async {
    final input = await showDialog<MedicineInput>(
      context: context,
      builder: (_) => MedicineForm(
        medicine: medicine,
        initialTimes: medicine == null
            ? const []
            : data!.activeSlots(medicine).map((slot) => slot.minutes).toList(),
      ),
    );
    if (input == null || !mounted) return;
    await save(data!.saveMedicine(input, DateTime.now(), old: medicine));
  }

  Future<void> archive(Medicine medicine) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Archive ${medicine.name}?'),
        content: const Text(
          'This removes it from your active schedule and keeps your logged doses.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Archive'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await save(data!.archive(medicine, DateTime.now()));
  }

  String formatTime(int minutes) => clockTime(minutes).format(context);

  Widget doseCard(
    ScheduledDose dose, {
    bool next = false,
    bool history = false,
  }) {
    final status = data!.entries[dose.id]?.status;
    final statusLabel = status?.label ??
        (dose.minutes < minuteOfDay(now) ? 'Overdue' : 'Pending');
    void record(DoseStatus? value) {
      final timestamp = DateTime.now();
      if (!history && dose.day != localDay(timestamp)) {
        refreshClock();
        return;
      }
      save(data!.record(dose, value, timestamp));
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (next) const Text('Next pending dose'),
            Text(dose.name, style: Theme.of(context).textTheme.titleLarge),
            Text('${dose.doseLabel} · ${formatTime(dose.minutes)}'),
            Text(
              statusLabel,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Wrap(
              spacing: 8,
              children: [
                if (status == null || (history && status == DoseStatus.missed))
                  FilledButton(
                    onPressed: saving ? null : () => record(DoseStatus.taken),
                    child: const Text('Mark taken'),
                  ),
                if (status == null || (history && status == DoseStatus.taken))
                  OutlinedButton(
                    onPressed: saving ? null : () => record(DoseStatus.missed),
                    child: const Text('Mark missed'),
                  ),
                if (status != null)
                  OutlinedButton(
                    onPressed: saving ? null : () => record(null),
                    child: const Text('Undo'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> today(TrackerData data) {
    final doses = data.dosesOn(localDay(now));
    final next =
        doses.where((dose) => !data.entries.containsKey(dose.id)).firstOrNull;
    return [
      if (doses.isEmpty)
        const Text('No doses scheduled today.')
      else if (next == null)
        const Text('All doses for today are logged.'),
      for (final dose in doses) doseCard(dose, next: dose.id == next?.id),
      if (doses.isEmpty) addButton(),
    ];
  }

  List<Widget> medicines(TrackerData data) {
    final active = data.medicines.where(
      (medicine) => medicine.archivedAt == null,
    );
    return [
      if (active.isEmpty) const Text('No active medicines.'),
      for (final medicine in active)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  medicine.name,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(medicine.doseLabel),
                Text(
                  data
                      .activeSlots(medicine)
                      .map((slot) => formatTime(slot.minutes))
                      .join(', '),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: saving ? null : () => editMedicine(medicine),
                      child: const Text('Edit'),
                    ),
                    TextButton(
                      onPressed: saving ? null : () => archive(medicine),
                      child: const Text('Archive'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      addButton(),
    ];
  }

  Widget addButton() => FilledButton.icon(
        onPressed: saving ? null : () => editMedicine(),
        icon: const Icon(Icons.add),
        label: const Text('Add medicine'),
      );

  List<Widget> history(TrackerData data) {
    final days = <String, List<ScheduledDose>>{};
    for (final entry in data.entries.values) {
      final dose = entry.dose;
      days.putIfAbsent(dose.day, () => []).add(dose);
    }
    final dates = days.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      if (dates.isEmpty) const Text('Your logged doses will appear here.'),
      for (final date in dates) ...[
        Semantics(
          header: true,
          child: Text(
            MaterialLocalizations.of(context)
                .formatFullDate(DateTime.parse(date)),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        for (final dose
            in days[date]!..sort((a, b) => a.minutes.compareTo(b.minutes)))
          doseCard(dose, history: true),
        const SizedBox(height: 16),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final loaded = data;
    final titles = ['Today', 'Medicines', 'History'];
    return Scaffold(
      appBar: AppBar(title: const Text('MediConnect.ai')),
      bottomNavigationBar: NavigationBar(
        selectedIndex: page,
        onDestinationSelected: (value) => setState(() => page = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.today), label: 'Today'),
          NavigationDestination(
            icon: Icon(Icons.medication_outlined),
            label: 'Medicines',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
        ],
      ),
      body: SafeArea(
        child: loaded == null
            ? Center(
                child: loadFailed
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Could not open your medicine data.'),
                          OutlinedButton(
                            onPressed: load,
                            child: const Text('Retry'),
                          ),
                        ],
                      )
                    : const CircularProgressIndicator(
                        semanticsLabel: 'Loading medicines',
                      ),
              )
            : ListView(
                key: ValueKey(page),
                padding: const EdgeInsets.all(20),
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      titles[page],
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...switch (page) {
                    0 => today(loaded),
                    1 => medicines(loaded),
                    _ => history(loaded),
                  },
                ],
              ),
      ),
    );
  }
}

class MedicineForm extends StatefulWidget {
  const MedicineForm({super.key, this.medicine, required this.initialTimes});

  final Medicine? medicine;
  final List<int> initialTimes;

  @override
  State<MedicineForm> createState() => _MedicineFormState();
}

class _MedicineFormState extends State<MedicineForm> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.medicine?.name);
  late final dose = TextEditingController(text: widget.medicine?.doseLabel);
  late final times = [...widget.initialTimes];
  String? timeError;

  @override
  void dispose() {
    name.dispose();
    dose.dispose();
    super.dispose();
  }

  Future<void> pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 8, minute: 0),
    );
    if (time == null || !mounted) return;
    final minutes = time.hour * 60 + time.minute;
    setState(() {
      if (times.contains(minutes)) {
        timeError = 'That daily time is already on the schedule.';
      } else {
        timeError = null;
        times
          ..add(minutes)
          ..sort();
      }
    });
  }

  String? requiredField(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;

  void submit() {
    final valid = form.currentState!.validate();
    if (times.isEmpty) {
      setState(() => timeError = 'Add at least one daily time.');
    }
    if (!valid || times.isEmpty) return;
    Navigator.pop(context, (
      name: name.text,
      doseLabel: dose.text,
      times: [...times],
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.medicine == null ? 'Add medicine' : 'Edit medicine'),
        scrollable: true,
        content: Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Medicine name'),
                validator: requiredField,
              ),
              TextFormField(
                controller: dose,
                decoration: const InputDecoration(labelText: 'Prescribed dose'),
                validator: requiredField,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final minutes in times)
                    InputChip(
                      label: Text(clockTime(minutes).format(context)),
                      deleteButtonTooltipMessage:
                          'Remove ${clockTime(minutes).format(context)}',
                      onDeleted: () => setState(() {
                        times.remove(minutes);
                        timeError = null;
                      }),
                    ),
                ],
              ),
              OutlinedButton(
                onPressed: pickTime,
                child: const Text('Add daily time'),
              ),
              if (timeError case final message?)
                Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: submit, child: const Text('Save medicine')),
        ],
      );
}
