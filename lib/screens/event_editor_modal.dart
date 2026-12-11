import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../logic/calendar_logic.dart';
import '../models/calendar_event.dart';
import '../models/household.dart';
import '../models/member.dart';
import '../providers/app_providers.dart';
import '../theme/toka_theme.dart';
import '../widgets/toka_widgets.dart';

class EventEditorModal extends ConsumerStatefulWidget {
  final Household household;
  final List<Member> members;
  final String myUid;
  final bool isAdmin;
  final DateTime? initialDate;
  final CalendarEvent? existingEvent;

  const EventEditorModal({
    super.key,
    required this.household,
    required this.members,
    required this.myUid,
    required this.isAdmin,
    this.initialDate,
    this.existingEvent,
  });

  @override
  ConsumerState<EventEditorModal> createState() => _EventEditorModalState();
}

class _EventEditorModalState extends ConsumerState<EventEditorModal> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  late DateTime _startDate;
  late DateTime _endDate;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  late bool _isAllDay;
  late EventCategory _category;
  int? _colorHex;
  late Set<String> _participantUids;
  late bool _wholeFamilyParticipants;
  late EventRecurrence _recurrence;
  DateTime? _recurrenceUntil;
  int? _reminderMinutes;
  late EventVisibility _visibility;
  late EventEditPermission _editPermission;
  bool _saving = false;
  String? _error;

  static const List<int> _colorChoices = [
    0xFFD96500,
    0xFF2E7D5B,
    0xFF336699,
    0xFF7B4EA3,
    0xFFC62828,
    0xFF00838F,
    0xFFB86B11,
  ];

  static const Map<int?, String> _reminderOptions = {
    null: 'No reminder',
    15: '15 minutes before',
    30: '30 minutes before',
    60: '1 hour before',
    1440: '1 day before',
  };

  @override
  void initState() {
    super.initState();
    final e = widget.existingEvent;
    if (e != null) {
      _titleCtrl.text = e.title;
      _descCtrl.text = e.description;
      _locationCtrl.text = e.location;
      _notesCtrl.text = e.notes;
      _startDate = DateTime(e.startAt.year, e.startAt.month, e.startAt.day);
      _endDate = DateTime(e.endAt.year, e.endAt.month, e.endAt.day);
      _startTime = TimeOfDay(hour: e.startAt.hour, minute: e.startAt.minute);
      _endTime = TimeOfDay(hour: e.endAt.hour, minute: e.endAt.minute);
      _isAllDay = e.isAllDay;
      _category = e.category;
      _colorHex = e.colorHex;
      _wholeFamilyParticipants = e.participantUids.isEmpty;
      _participantUids = {...e.participantUids};
      _recurrence = e.recurrence;
      _recurrenceUntil = e.recurrenceUntil;
      _reminderMinutes = e.reminderMinutesBefore;
      _visibility = e.visibility;
      _editPermission = e.editPermission;
    } else {
      final base = widget.initialDate ?? DateTime.now();
      _startDate = DateTime(base.year, base.month, base.day);
      _endDate = _startDate;
      _startTime = const TimeOfDay(hour: 10, minute: 0);
      _endTime = const TimeOfDay(hour: 11, minute: 0);
      _isAllDay = false;
      _category = EventCategory.outing;
      _colorHex = null;
      _wholeFamilyParticipants = true;
      _participantUids = {};
      _recurrence = EventRecurrence.none;
      _recurrenceUntil = null;
      _reminderMinutes = 60;
      _visibility = (!widget.isAdmin && !widget.household.allowMembersCreateEvents)
          ? EventVisibility.private
          : EventVisibility.group;
      _editPermission = EventEditPermission.creatorAndAdmins;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _locationCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _applyPreset(CalendarEventPreset preset) {
    setState(() {
      _titleCtrl.text = preset.title;
      _category = preset.category;
      _isAllDay = preset.isAllDay;
      _reminderMinutes = preset.reminderMinutesBefore;
      if (!preset.isAllDay) {
        final start = DateTime(
          _startDate.year,
          _startDate.month,
          _startDate.day,
          _startTime.hour,
          _startTime.minute,
        );
        final end = start.add(preset.duration);
        _endDate = DateTime(end.year, end.month, end.day);
        _endTime = TimeOfDay(hour: end.hour, minute: end.minute);
      }
    });
  }

  List<String> _advancedHighlights() {
    final items = <String>[];
    if (_locationCtrl.text.trim().isNotEmpty) items.add('Location');
    if (_recurrence != EventRecurrence.none) items.add(_recurrence.label);
    if (_reminderMinutes != null) {
      items.add(_reminderOptions[_reminderMinutes] ?? 'Reminder');
    }
    if (_visibility != EventVisibility.group) items.add(_visibility.label);
    if (!_wholeFamilyParticipants && _participantUids.isNotEmpty) {
      items.add('${_participantUids.length} members');
    }
    if (_editPermission != EventEditPermission.creatorAndAdmins) {
      items.add(_editPermission.label);
    }
    if (_colorHex != null) items.add('Custom color');
    if (_descCtrl.text.trim().isNotEmpty || _notesCtrl.text.trim().isNotEmpty) {
      items.add('Notes');
    }
    return items;
  }

  DateTime _composeStart() => _isAllDay
      ? DateTime(_startDate.year, _startDate.month, _startDate.day, 0, 0)
      : DateTime(
          _startDate.year,
          _startDate.month,
          _startDate.day,
          _startTime.hour,
          _startTime.minute,
        );

  DateTime _composeEnd() {
    final end = _isAllDay
        ? DateTime(_endDate.year, _endDate.month, _endDate.day, 23, 59)
        : DateTime(
            _endDate.year,
            _endDate.month,
            _endDate.day,
            _endTime.hour,
            _endTime.minute,
          );
    final start = _composeStart();
    return end.isBefore(start) ? start : end;
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) _endDate = _startDate;
      } else {
        _endDate = picked.isBefore(_startDate) ? _startDate : picked;
      }
    });
  }

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _startTime : _endTime,
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startTime = picked;
        if (_startDate == _endDate &&
            (_endTime.hour < _startTime.hour ||
                (_endTime.hour == _startTime.hour &&
                    _endTime.minute <= _startTime.minute))) {
          _endTime = TimeOfDay(
            hour: (_startTime.hour + 1).clamp(0, 23),
            minute: _startTime.minute,
          );
        }
      } else {
        _endTime = picked;
      }
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Please enter an event title.');
      return;
    }

    final startAt = _composeStart();
    final endAt = _composeEnd();
    if (endAt.isBefore(startAt)) {
      setState(() => _error = 'End time must be after start time.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final existing = widget.existingEvent;
      final participants = _visibility == EventVisibility.private
          ? <String>[widget.myUid]
          : (_wholeFamilyParticipants
              ? <String>[]
              : {..._participantUids, widget.myUid}.toList());

      final event = CalendarEvent(
        id: existing?.id ?? '',
        title: title,
        description: _descCtrl.text.trim(),
        startAt: startAt,
        endAt: endAt,
        isAllDay: _isAllDay,
        category: _category,
        colorHex: _colorHex,
        location: _locationCtrl.text.trim(),
        notes: _notesCtrl.text.trim(),
        participantUids: participants,
        attendance: existing?.attendance ??
            {widget.myUid: AttendanceStatus.going},
        recurrence: _recurrence,
        recurrenceUntil:
            _recurrence == EventRecurrence.none ? null : _recurrenceUntil,
        reminderMinutesBefore: _reminderMinutes,
        visibility: _visibility,
        editPermission: _editPermission,
        createdBy: existing?.createdBy ?? widget.myUid,
        createdAt: existing?.createdAt,
      );

      await ref
          .read(calendarServiceProvider)
          .saveEvent(widget.household.id, event);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Could not save event: $e';
          _saving = false;
        });
      }
    }
  }

  Future<void> _confirmDelete() async {
    final existing = widget.existingEvent;
    if (existing == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Event?'),
        content: Text('Remove "${existing.title}" from the family calendar?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: TokaColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref
        .read(calendarServiceProvider)
        .deleteEvent(widget.household.id, existing.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingEvent != null;
    final dateFmt = DateFormat('EEE, MMM d, y');
    final canCreateShared =
        widget.isAdmin || widget.household.allowMembersCreateEvents;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.88,
        maxChildSize: 0.96,
        builder: (ctx, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    isEdit ? 'Edit Event' : 'New Family Event',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (isEdit &&
                    widget.existingEvent!.canDelete(
                      widget.myUid,
                      isAdmin: widget.isAdmin,
                    ))
                  IconButton(
                    tooltip: 'Delete event',
                    color: TokaColors.danger,
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: _confirmDelete,
                  ),
              ],
            ),
            if (!isEdit) ...[
              const SizedBox(height: 8),
              Text(
                'Quick presets',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: TokaColors.inkMuted,
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: kEventPresets
                      .map(
                        (p) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(
                            avatar: Icon(
                              p.category.icon,
                              size: 16,
                              color: p.category.color,
                            ),
                            label: Text(p.title),
                            onPressed: () => _applyPreset(p),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Event Title',
                hintText: 'e.g. Saturday Zoo Trip, Dentist, Soccer Practice',
                prefixIcon: Icon(Icons.event_rounded),
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: const Text('All-day event'),
              subtitle: const Text('Spans full calendar day(s)'),
              value: _isAllDay,
              onChanged: (v) => setState(() => _isAllDay = v),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: OutlinedButton.icon(
                    onPressed: () => _pickDate(isStart: true),
                    icon: const Icon(Icons.calendar_today_rounded, size: 18),
                    label: Text('Start: ${dateFmt.format(_startDate)}'),
                  ),
                ),
                if (!_isAllDay) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      onPressed: () => _pickTime(isStart: true),
                      icon: const Icon(Icons.schedule_rounded, size: 18),
                      label: Text(_startTime.format(context)),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: OutlinedButton.icon(
                    onPressed: () => _pickDate(isStart: false),
                    icon: const Icon(Icons.event_available_rounded, size: 18),
                    label: Text('End: ${dateFmt.format(_endDate)}'),
                  ),
                ),
                if (!_isAllDay) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      onPressed: () => _pickTime(isStart: false),
                      icon: const Icon(Icons.schedule_rounded, size: 18),
                      label: Text(_endTime.format(context)),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Category',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: TokaColors.inkMuted,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: EventCategory.values.map((cat) {
                final selected = _category == cat;
                return ChoiceChip(
                  avatar: Icon(
                    cat.icon,
                    size: 16,
                    color: selected ? Colors.white : cat.color,
                  ),
                  label: Text(cat.label),
                  selected: selected,
                  selectedColor: cat.color,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : TokaColors.ink,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                  onSelected: (_) => setState(() => _category = cat),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            TokaAdvancedSection(
              title: 'Advanced',
              subtitle:
                  'Location, repeat, reminders, participants, visibility & permissions',
              activeHighlights: _advancedHighlights(),
              children: [
                TextField(
                  controller: _locationCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Location / Address',
                    hintText: 'e.g. City Park, 123 Main St',
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    hintText: 'What is happening?',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Additional Notes',
                    hintText: 'Bring snacks, confirmation code, etc.',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<EventRecurrence>(
                  initialValue: _recurrence,
                  decoration: const InputDecoration(
                    labelText: 'Repeat',
                    prefixIcon: Icon(Icons.repeat_rounded),
                  ),
                  items: EventRecurrence.values
                      .map(
                        (r) => DropdownMenuItem(value: r, child: Text(r.label)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _recurrence = v);
                  },
                ),
                if (_recurrence != EventRecurrence.none) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _recurrenceUntil ??
                                  _startDate.add(const Duration(days: 90)),
                              firstDate: _startDate,
                              lastDate: DateTime(2040),
                            );
                            if (picked != null) {
                              setState(() => _recurrenceUntil = picked);
                            }
                          },
                          icon: const Icon(Icons.event_repeat_rounded, size: 18),
                          label: Text(
                            _recurrenceUntil == null
                                ? 'Repeat end date: Never'
                                : 'Ends ${dateFmt.format(_recurrenceUntil!)}',
                          ),
                        ),
                      ),
                      if (_recurrenceUntil != null)
                        IconButton(
                          tooltip: 'Clear repeat end date',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () =>
                              setState(() => _recurrenceUntil = null),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: _reminderMinutes,
                  decoration: const InputDecoration(
                    labelText: 'Reminder',
                    prefixIcon: Icon(Icons.notifications_active_outlined),
                  ),
                  items: _reminderOptions.entries
                      .map(
                        (e) => DropdownMenuItem<int?>(
                          value: e.key,
                          child: Text(e.value),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _reminderMinutes = v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<EventVisibility>(
                  initialValue: _visibility,
                  decoration: const InputDecoration(
                    labelText: 'Visibility',
                    prefixIcon: Icon(Icons.visibility_outlined),
                  ),
                  items: EventVisibility.values
                      .where((v) =>
                          canCreateShared || v == EventVisibility.private)
                      .map(
                        (v) => DropdownMenuItem(
                          value: v,
                          child: Text(v.label),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _visibility = v;
                        if (v == EventVisibility.selected &&
                            _wholeFamilyParticipants) {
                          _wholeFamilyParticipants = false;
                          _participantUids = {widget.myUid};
                        }
                      });
                    }
                  },
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4, left: 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _visibility.description,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
                if (_visibility != EventVisibility.private) ...[
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Whole family invited'),
                    subtitle: const Text('Turn off to pick specific members'),
                    value: _wholeFamilyParticipants &&
                        _visibility == EventVisibility.group,
                    onChanged: _visibility == EventVisibility.selected
                        ? null
                        : (v) => setState(() => _wholeFamilyParticipants = v),
                  ),
                  if (!_wholeFamilyParticipants ||
                      _visibility == EventVisibility.selected)
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: widget.members.map((m) {
                        final selected = _participantUids.contains(m.uid);
                        return FilterChip(
                          label: Text(m.username),
                          selected: selected,
                          onSelected: (sel) {
                            setState(() {
                              if (sel) {
                                _participantUids.add(m.uid);
                              } else {
                                _participantUids.remove(m.uid);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<EventEditPermission>(
                    initialValue: _editPermission,
                    decoration: const InputDecoration(
                      labelText: 'Who can edit this event',
                      prefixIcon: Icon(Icons.edit_outlined),
                    ),
                    items: EventEditPermission.values
                        .map(
                          (p) =>
                              DropdownMenuItem(value: p, child: Text(p.label)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _editPermission = v);
                    },
                  ),
                ],
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Color Label',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: TokaColors.inkMuted,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  children: [
                    ChoiceChip(
                      label: const Text('Auto'),
                      selected: _colorHex == null,
                      onSelected: (_) => setState(() => _colorHex = null),
                    ),
                    ..._colorChoices.map((hex) {
                      final selected = _colorHex == hex;
                      return InkWell(
                        onTap: () => setState(() => _colorHex = hex),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: Color(hex),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected
                                  ? TokaColors.ink
                                  : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                          child: selected
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 18,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                      );
                    }),
                  ],
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: TokaColors.danger),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(isEdit ? 'Save Event' : 'Add to Family Calendar'),
            ),
          ],
        ),
      ),
    );
  }
}
