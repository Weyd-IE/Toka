import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logic/chore_presets.dart';
import '../logic/recurrence_engine.dart';
import '../models/chore_task.dart';
import '../models/household.dart';
import '../models/member.dart';
import '../providers/app_providers.dart';

class TaskEditorModal extends ConsumerStatefulWidget {
  final Household household;
  final List<Member> members;
  final String adminUid;
  final ChoreTask? existingTask;

  const TaskEditorModal({
    super.key,
    required this.household,
    required this.members,
    required this.adminUid,
    this.existingTask,
  });

  @override
  ConsumerState<TaskEditorModal> createState() => _TaskEditorModalState();
}

class _TaskEditorModalState extends ConsumerState<TaskEditorModal> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _perkCtrl = TextEditingController();
  final _roundsLabelsCtrl = TextEditingController();
  final _criteriaCtrl = TextEditingController();

  late String _assignedTo;
  late AllAssignmentMode _allMode;
  late ScheduleType _scheduleType;
  late TimeMode _timeMode;
  late TaskStrictness _strictness;
  late RotationMode _rotationMode;
  late int _dailyTargetCount;
  late List<int> _daysOfWeek;
  late List<String> _criteria;
  late List<String> _rotationUids;
  late Map<int, String> _weekdayAssignees;
  TimeOfDay _startTime = const TimeOfDay(hour: 16, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 19, minute: 0);
  int _rewardPoints = 10;
  int _penaltyPoints = 15;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final t = widget.existingTask;
    if (t != null) {
      _titleCtrl.text = t.title;
      _descCtrl.text = t.description;
      _perkCtrl.text = t.afterCompletionNote ?? '';
      _assignedTo = t.assignedTo;
      _allMode = t.allMode;
      _scheduleType = t.scheduleType;
      _timeMode = t.timeMode;
      _strictness = t.strictness;
      _rotationMode = t.rotationMode;
      _dailyTargetCount = t.dailyTargetCount;
      _roundsLabelsCtrl.text = t.roundLabels.join(', ');
      _daysOfWeek = [...t.daysOfWeek];
      _criteria = [...t.completionCriteria];
      _rotationUids = [...t.rotationUids];
      _weekdayAssignees = {...t.weekdayAssignees};
      _rewardPoints = t.rewardPoints;
      _penaltyPoints = t.penaltyPoints;
      if (t.windowStart != null) _startTime = _parseTod(t.windowStart!);
      if (t.windowEnd != null) _endTime = _parseTod(t.windowEnd!);
    } else {
      _assignedTo = ChoreTask.assignAll;
      _allMode = AllAssignmentMode.anyOne;
      _scheduleType = ScheduleType.daily;
      _timeMode = TimeMode.anytimeToday;
      _strictness = TaskStrictness.flexible;
      _rotationMode = RotationMode.none;
      _dailyTargetCount = 1;
      _daysOfWeek = [1, 3, 5];
      _criteria = [];
      _rotationUids = widget.members.map((m) => m.uid).toList();
      _weekdayAssignees = {};
    }
  }

  TimeOfDay _parseTod(String hhmm) {
    final parts = hhmm.split(':');
    return TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 17,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
    );
  }

  String _formatTod(TimeOfDay tod) =>
      '${tod.hour.toString().padLeft(2, '0')}:${tod.minute.toString().padLeft(2, '0')}';

  void _applyPreset(ChorePreset preset) {
    setState(() {
      _titleCtrl.text = preset.title;
      _descCtrl.text = preset.description;
      _scheduleType = preset.scheduleType;
      _timeMode = preset.timeMode;
      _strictness = preset.strictness;
      _dailyTargetCount = preset.dailyTargetCount;
      _roundsLabelsCtrl.text = preset.roundLabels.join(', ');
      _criteria = [...preset.completionCriteria];
      if (preset.windowStart != null) _startTime = _parseTod(preset.windowStart!);
      if (preset.windowEnd != null) _endTime = _parseTod(preset.windowEnd!);
    });
  }

  Future<void> _save() async {
    if (_titleCtrl.text.trim().isEmpty) return;
    setState(() => _saving = true);

    final now = DateTime.now();
    final dueDateStr = widget.existingTask?.dueDateStr ??
        RecurrenceEngine.formatDate(now);
    final winStart =
        _timeMode == TimeMode.timeWindow ? _formatTod(_startTime) : null;
    final winEnd =
        _timeMode == TimeMode.timeWindow ? _formatTod(_endTime) : null;
    final deadlineAt = RecurrenceEngine.computeDeadlineAt(
      dueDateStr,
      _timeMode,
      winEnd,
    );

    final labels = _roundsLabelsCtrl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    var effectiveAssignedTo = _assignedTo;
    if (_rotationMode == RotationMode.byWeekday &&
        _weekdayAssignees.isNotEmpty) {
      effectiveAssignedTo =
          _weekdayAssignees[now.weekday] ?? widget.members.first.uid;
    } else if (_rotationMode == RotationMode.eachOccurrence &&
        _rotationUids.isNotEmpty) {
      effectiveAssignedTo = _rotationUids.first;
    }

    final task = ChoreTask(
      id: widget.existingTask?.id ?? '',
      title: _titleCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      assignedTo: effectiveAssignedTo,
      allMode: _allMode,
      createdBy: widget.existingTask?.createdBy ?? widget.adminUid,
      scheduleType: _scheduleType,
      daysOfWeek: _scheduleType == ScheduleType.weekly ? _daysOfWeek : const [],
      timeMode: _timeMode,
      dueDateStr: dueDateStr,
      windowStart: winStart,
      windowEnd: winEnd,
      deadlineAt: deadlineAt,
      strictness: _strictness,
      completionCriteria: _criteria,
      afterCompletionNote:
          _perkCtrl.text.trim().isEmpty ? null : _perkCtrl.text.trim(),
      dailyTargetCount: _dailyTargetCount,
      roundLabels: labels,
      roundCompletions: widget.existingTask?.roundCompletions ?? const [],
      extraCountToday: widget.existingTask?.extraCountToday ?? 0,
      rotationMode: _rotationMode,
      rotationUids: _rotationUids,
      rotationIndex: widget.existingTask?.rotationIndex ?? 0,
      weekdayAssignees: _weekdayAssignees,
      rewardPoints: _rewardPoints,
      penaltyPoints: _penaltyPoints,
      status: widget.existingTask?.status ?? TaskStatus.pending,
    );

    await ref.read(taskServiceProvider).saveTask(widget.household.id, task);
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _perkCtrl.dispose();
    _roundsLabelsCtrl.dispose();
    _criteriaCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingTask != null;
    const dayLabels = {
      1: 'Mon',
      2: 'Tue',
      3: 'Wed',
      4: 'Thu',
      5: 'Fri',
      6: 'Sat',
      7: 'Sun',
    };

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        maxChildSize: 0.96,
        builder: (ctx, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isEdit ? 'Edit Chore' : 'New Chore',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                if (isEdit)
                  IconButton(
                    color: Theme.of(context).colorScheme.error,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      await ref.read(taskServiceProvider).deleteTask(
                            widget.household.id,
                            widget.existingTask!.id,
                          );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  ),
              ],
            ),
            if (!isEdit) ...[
              const SizedBox(height: 8),
              const Text(
                'Quick presets (1-tap fill):',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: kChorePresets
                      .map(
                        (p) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(
                            label: Text(p.title),
                            onPressed: () => _applyPreset(p),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Chore Title',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descCtrl,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<RotationMode>(
              initialValue: _rotationMode,
              decoration: const InputDecoration(
                labelText: 'Assignment / Rotation',
                border: OutlineInputBorder(),
              ),
              items: RotationMode.values
                  .map((r) => DropdownMenuItem(value: r, child: Text(r.label)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _rotationMode = v);
              },
            ),
            const SizedBox(height: 12),
            if (_rotationMode == RotationMode.none) ...[
              DropdownButtonFormField<String>(
                initialValue: _assignedTo,
                decoration: const InputDecoration(
                  labelText: 'Assigned To',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem(
                    value: ChoreTask.assignAll,
                    child: Text('Everyone'),
                  ),
                  const DropdownMenuItem(
                    value: ChoreTask.assignUnassigned,
                    child: Text('Unassigned'),
                  ),
                  ...widget.members.map(
                    (m) => DropdownMenuItem(
                      value: m.uid,
                      child: Text(m.username),
                    ),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _assignedTo = v);
                },
              ),
              if (_assignedTo == ChoreTask.assignAll) ...[
                const SizedBox(height: 8),
                SegmentedButton<AllAssignmentMode>(
                  segments: const [
                    ButtonSegment(
                      value: AllAssignmentMode.anyOne,
                      label: Text('First to finish'),
                    ),
                    ButtonSegment(
                      value: AllAssignmentMode.everyone,
                      label: Text('Everyone does it'),
                    ),
                  ],
                  selected: {_allMode},
                  onSelectionChanged: (s) =>
                      setState(() => _allMode = s.first),
                ),
              ],
            ] else if (_rotationMode == RotationMode.byWeekday) ...[
              const Text(
                'Assign member per weekday (e.g. Mon–Tue Kid 1, Wed–Thu Kid 2):',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 6),
              for (var day = 1; day <= 7; day++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      SizedBox(width: 44, child: Text(dayLabels[day]!)),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _weekdayAssignees[day] ??
                              (widget.members.isNotEmpty
                                  ? widget.members.first.uid
                                  : ChoreTask.assignUnassigned),
                          isDense: true,
                          items: widget.members
                              .map(
                                (m) => DropdownMenuItem(
                                  value: m.uid,
                                  child: Text(m.username),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _weekdayAssignees[day] = v);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<ScheduleType>(
              initialValue: _scheduleType,
              decoration: const InputDecoration(
                labelText: 'Schedule',
                border: OutlineInputBorder(),
              ),
              items: ScheduleType.values
                  .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _scheduleType = v);
              },
            ),
            if (_scheduleType == ScheduleType.weekly) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  for (var d = 1; d <= 7; d++)
                    FilterChip(
                      label: Text(dayLabels[d]!),
                      selected: _daysOfWeek.contains(d),
                      onSelected: (sel) {
                        setState(() {
                          if (sel) {
                            _daysOfWeek.add(d);
                          } else if (_daysOfWeek.length > 1) {
                            _daysOfWeek.remove(d);
                          }
                        });
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text('Daily Rounds Required: $_dailyTargetCount'),
                ),
                IconButton(
                  onPressed: _dailyTargetCount > 1
                      ? () => setState(() => _dailyTargetCount--)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                IconButton(
                  onPressed: _dailyTargetCount < 6
                      ? () => setState(() => _dailyTargetCount++)
                      : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            if (_dailyTargetCount > 1) ...[
              TextField(
                controller: _roundsLabelsCtrl,
                decoration: const InputDecoration(
                  labelText: 'Round Labels (comma-separated)',
                  hintText: 'Breakfast, Lunch, Dinner',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
            ],
            SegmentedButton<TimeMode>(
              segments: const [
                ButtonSegment(
                  value: TimeMode.anytimeToday,
                  label: Text('Anytime Today'),
                ),
                ButtonSegment(
                  value: TimeMode.timeWindow,
                  label: Text('Time Window'),
                ),
              ],
              selected: {_timeMode},
              onSelectionChanged: (s) => setState(() => _timeMode = s.first),
            ),
            if (_timeMode == TimeMode.timeWindow) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: _startTime,
                        );
                        if (picked != null) setState(() => _startTime = picked);
                      },
                      child: Text('Start: ${_formatTod(_startTime)}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: _endTime,
                        );
                        if (picked != null) setState(() => _endTime = picked);
                      },
                      child: Text('End: ${_formatTod(_endTime)}'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            SegmentedButton<TaskStrictness>(
              segments: const [
                ButtonSegment(
                  value: TaskStrictness.flexible,
                  label: Text('Flexible (Late OK)'),
                ),
                ButtonSegment(
                  value: TaskStrictness.strict,
                  label: Text('Strict Deadline'),
                ),
              ],
              selected: {_strictness},
              onSelectionChanged: (s) => setState(() => _strictness = s.first),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _criteriaCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Add Completion Condition (optional)',
                      hintText: 'e.g. Sink must be clean',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  icon: const Icon(Icons.add),
                  onPressed: () {
                    final text = _criteriaCtrl.text.trim();
                    if (text.isEmpty) return;
                    setState(() {
                      _criteria.add(text);
                      _criteriaCtrl.clear();
                    });
                  },
                ),
              ],
            ),
            if (_criteria.isNotEmpty)
              Wrap(
                spacing: 6,
                children: _criteria
                    .map(
                      (c) => Chip(
                        label: Text(c),
                        onDeleted: () => setState(() => _criteria.remove(c)),
                      ),
                    )
                    .toList(),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _perkCtrl,
              decoration: const InputDecoration(
                labelText: 'After Completion Note (optional)',
                hintText: 'e.g. After finishing, you can play games',
                border: OutlineInputBorder(),
              ),
            ),
            if (widget.household.enablePoints) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text('Reward: +$_rewardPoints pts'),
                  ),
                  Expanded(
                    child: Text('Penalty: -$_penaltyPoints pts'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const CircularProgressIndicator()
                  : Text(isEdit ? 'Save Changes' : 'Create Chore'),
            ),
          ],
        ),
      ),
    );
  }
}
