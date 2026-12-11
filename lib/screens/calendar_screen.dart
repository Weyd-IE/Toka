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
import 'event_editor_modal.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  final String myUid;
  final Future<void> Function()? onRefresh;

  const CalendarScreen({
    super.key,
    required this.myUid,
    this.onRefresh,
  });

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  static final DateFormat _monthTitleFmt = DateFormat('MMMM y');
  static final DateFormat _selectedDayFmt = DateFormat('EEEE, MMM d');
  static final DateFormat _detailDateFmt = DateFormat('EEE, MMM d, y');
  static final DateFormat _detailTimeFmt = DateFormat('h:mm a');

  late DateTime _focusedMonth;
  late DateTime _selectedDay;
  bool _agendaOnlyMode = false;
  EventCategory? _categoryFilter;

  // Memoized month expansion so 1-minute ticks don't re-expand the month grid.
  List<CalendarEvent>? _cachedAllEvents;
  EventCategory? _cachedCategoryFilter;
  DateTime? _cachedMonth;
  List<EventOccurrence> _cachedMonthOccurrences = const [];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _focusedMonth = DateTime(now.year, now.month, 1);
    _selectedDay = DateTime(now.year, now.month, now.day);
  }

  void _shiftMonth(int delta) {
    setState(() {
      _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + delta, 1);
    });
  }

  void _jumpToday() {
    final now = DateTime.now();
    setState(() {
      _focusedMonth = DateTime(now.year, now.month, 1);
      _selectedDay = DateTime(now.year, now.month, now.day);
    });
  }

  void _openEditor(
    BuildContext context, {
    required Household household,
    required List<Member> members,
    required bool isAdmin,
    CalendarEvent? existingEvent,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => EventEditorModal(
        household: household,
        members: members,
        myUid: widget.myUid,
        isAdmin: isAdmin,
        initialDate: _selectedDay,
        existingEvent: existingEvent,
      ),
    );
  }

  void _openEventDetails(
    BuildContext context, {
    required Household household,
    required List<Member> members,
    required bool isAdmin,
    required EventOccurrence occurrence,
  }) {
    final event = occurrence.event;
    final memberNames = {for (final m in members) m.uid: m.username};
    final canEdit = event.canEdit(widget.myUid, isAdmin: isAdmin);
    final canDelete = event.canDelete(widget.myUid, isAdmin: isAdmin);
    final myStatus = event.attendance[widget.myUid];
    final dateFmt = _detailDateFmt;
    final timeFmt = _detailTimeFmt;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: event.displayColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      event.category.icon,
                      color: event.displayColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          event.title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          '${event.category.label} · ${event.visibility.label}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _DetailRow(
                icon: Icons.schedule_rounded,
                text: event.isAllDay
                    ? (event.isMultiDay
                        ? '${dateFmt.format(occurrence.startAt)} – ${dateFmt.format(occurrence.endAt)} (All day)'
                        : '${dateFmt.format(occurrence.startAt)} · All day')
                    : '${dateFmt.format(occurrence.startAt)} · '
                        '${timeFmt.format(occurrence.startAt)} – ${timeFmt.format(occurrence.endAt)}',
              ),
              if (event.location.isNotEmpty)
                _DetailRow(
                  icon: Icons.location_on_outlined,
                  text: event.location,
                ),
              if (event.recurrence != EventRecurrence.none)
                _DetailRow(
                  icon: Icons.repeat_rounded,
                  text: 'Repeats ${event.recurrence.label}',
                ),
              _DetailRow(
                icon: Icons.groups_rounded,
                text: event.visibility == EventVisibility.private
                    ? 'Personal event (only visible to you)'
                    : (event.participantUids.isEmpty
                        ? 'Whole family'
                        : event.participantUids
                            .map((u) => memberNames[u] ?? 'Member')
                            .join(', ')),
              ),
              if (event.description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  event.description,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
              if (event.notes.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: TokaColors.surfaceContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Notes: ${event.notes}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: TokaColors.ink,
                        ),
                  ),
                ),
              ],
              if (event.visibility != EventVisibility.private) ...[
                const SizedBox(height: 16),
                Text(
                  'Your Attendance',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: AttendanceStatus.values.map((status) {
                    final selected = myStatus == status;
                    return ChoiceChip(
                      avatar: Icon(
                        status.icon,
                        size: 16,
                        color: selected ? Colors.white : TokaColors.inkMuted,
                      ),
                      label: Text(status.label),
                      selected: selected,
                      selectedColor: status == AttendanceStatus.going
                          ? TokaColors.success
                          : (status == AttendanceStatus.declined
                              ? TokaColors.danger
                              : TokaColors.warning),
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : TokaColors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) async {
                        await ref.read(calendarServiceProvider).setAttendance(
                              householdId: household.id,
                              eventId: event.id,
                              memberUid: widget.myUid,
                              status: status,
                            );
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                    );
                  }).toList(),
                ),
                if (event.attendance.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: event.attendance.entries.map((entry) {
                      final name = memberNames[entry.key] ?? 'Member';
                      return Chip(
                        visualDensity: VisualDensity.compact,
                        avatar: Icon(entry.value.icon, size: 16),
                        label: Text('$name: ${entry.value.label}'),
                      );
                    }).toList(),
                  ),
                ],
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  if (canEdit)
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openEditor(
                            context,
                            household: household,
                            members: members,
                            isAdmin: isAdmin,
                            existingEvent: event,
                          );
                        },
                        icon: const Icon(Icons.edit_rounded),
                        label: const Text('Edit Event'),
                      ),
                    ),
                  if (canEdit && canDelete) const SizedBox(width: 10),
                  if (canDelete)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: TokaColors.danger,
                      ),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await ref
                            .read(calendarServiceProvider)
                            .deleteEvent(household.id, event.id);
                      },
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Delete'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final household = ref.watch(householdStreamProvider).value;
    final members = ref.watch(membersStreamProvider).value ?? const <Member>[];
    final eventsAsync = ref.watch(calendarEventsStreamProvider);
    final allEvents = eventsAsync.value ?? const <CalendarEvent>[];
    final now = ref.watch(minuteTickProvider).value ?? DateTime.now();

    if (household == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final me = members.where((m) => m.uid == widget.myUid).firstOrNull;
    final isAdmin = me?.isAdmin ?? false;
    final memberNames = {for (final m in members) m.uid: m.username};

    final filteredEvents = _categoryFilter == null
        ? allEvents
        : allEvents.where((e) => e.category == _categoryFilter).toList();

    if (!identical(_cachedAllEvents, allEvents) ||
        _cachedCategoryFilter != _categoryFilter ||
        _cachedMonth != _focusedMonth) {
      final monthStart = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
      final monthEnd = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0);
      _cachedMonthOccurrences = CalendarLogic.expandEventsForRange(
        filteredEvents,
        monthStart,
        monthEnd,
      );
      _cachedAllEvents = allEvents;
      _cachedCategoryFilter = _categoryFilter;
      _cachedMonth = _focusedMonth;
    }

    final monthOccurrences = _cachedMonthOccurrences;
    final selectedDayEvents =
        CalendarLogic.occurrencesOnDay(monthOccurrences, _selectedDay);
    final upcomingEvents = CalendarLogic.upcomingOccurrences(
      filteredEvents,
      now,
      daysAhead: 45,
      limit: 30,
    );

    final monthTitle = _monthTitleFmt.format(_focusedMonth);
    final selectedDayTitle = _selectedDayFmt.format(_selectedDay);

    return RefreshIndicator(
      onRefresh: widget.onRefresh ?? () async {},
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
        Row(
          children: [
            Expanded(
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: Text('Month'),
                    icon: Icon(Icons.calendar_view_month_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text('Upcoming'),
                    icon: Icon(Icons.view_agenda_rounded, size: 18),
                  ),
                ],
                selected: {_agendaOnlyMode},
                onSelectionChanged: (s) =>
                    setState(() => _agendaOnlyMode = s.first),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: _jumpToday,
              child: const Text('Today'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  label: const Text('All'),
                  selected: _categoryFilter == null,
                  onSelected: (_) => setState(() => _categoryFilter = null),
                ),
              ),
              ...EventCategory.values.take(7).map(
                    (cat) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        avatar: Icon(cat.icon, size: 15, color: cat.color),
                        label: Text(cat.label),
                        selected: _categoryFilter == cat,
                        onSelected: (sel) => setState(
                          () => _categoryFilter = sel ? cat : null,
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (!_agendaOnlyMode) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        tooltip: 'Previous month',
                        onPressed: () => _shiftMonth(-1),
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Text(
                        monthTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      IconButton(
                        tooltip: 'Next month',
                        onPressed: () => _shiftMonth(1),
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  _MonthGrid(
                    month: _focusedMonth,
                    selectedDay: _selectedDay,
                    occurrences: monthOccurrences,
                    onSelectDay: (d) => setState(() => _selectedDay = d),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          TokaSectionHeader(
            title: selectedDayTitle,
            count: selectedDayEvents.length,
            icon: Icons.event_note_rounded,
          ),
          if (selectedDayEvents.isEmpty)
            TokaEmptyState(
              icon: Icons.calendar_today_rounded,
              title: 'No plans for this day',
              subtitle:
                  'Add a family outing, appointment, or shared reminder so everyone stays in sync.',
              actionLabel: 'Add Event',
              onAction: () => _openEditor(
                context,
                household: household,
                members: members,
                isAdmin: isAdmin,
              ),
            )
          else
            ...selectedDayEvents.map(
              (occ) => _EventCard(
                occurrence: occ,
                myUid: widget.myUid,
                memberNames: memberNames,
                now: now,
                onTap: () => _openEventDetails(
                  context,
                  household: household,
                  members: members,
                  isAdmin: isAdmin,
                  occurrence: occ,
                ),
              ),
            ),
        ] else ...[
          TokaSectionHeader(
            title: 'Upcoming Family Plans',
            count: upcomingEvents.length,
            icon: Icons.upcoming_rounded,
          ),
          if (upcomingEvents.isEmpty)
            TokaEmptyState(
              icon: Icons.celebration_rounded,
              title: 'Your family calendar is clear',
              subtitle:
                  'Create a shared event once and every family member will see it automatically.',
              actionLabel: 'Add Event',
              onAction: () => _openEditor(
                context,
                household: household,
                members: members,
                isAdmin: isAdmin,
              ),
            )
          else
            ...upcomingEvents.map(
              (occ) => _EventCard(
                occurrence: occ,
                myUid: widget.myUid,
                memberNames: memberNames,
                now: now,
                showDate: true,
                onTap: () => _openEventDetails(
                  context,
                  household: household,
                  members: members,
                  isAdmin: isAdmin,
                  occurrence: occ,
                ),
              ),
            ),
        ],
      ],
      ),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  final DateTime month;
  final DateTime selectedDay;
  final List<EventOccurrence> occurrences;
  final ValueChanged<DateTime> onSelectDay;

  const _MonthGrid({
    required this.month,
    required this.selectedDay,
    required this.occurrences,
    required this.onSelectDay,
  });

  @override
  Widget build(BuildContext context) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final firstOfMonth = DateTime(month.year, month.month, 1);
    final leadingBlanks = firstOfMonth.weekday - 1;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;
    final today = CalendarLogic.dateOnly(DateTime.now());

    return Column(
      children: [
        Row(
          children: weekdays
              .map(
                (w) => Expanded(
                  child: Center(
                    child: Text(
                      w,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: TokaColors.inkMuted,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 2,
            childAspectRatio: 1.0,
          ),
          itemCount: totalCells,
          itemBuilder: (ctx, idx) {
            final dayNum = idx - leadingBlanks + 1;
            if (dayNum < 1 || dayNum > daysInMonth) {
              return const SizedBox.shrink();
            }
            final cellDate = DateTime(month.year, month.month, dayNum);
            final isSelected = cellDate == CalendarLogic.dateOnly(selectedDay);
            final isToday = cellDate == today;
            final dayOccs =
                CalendarLogic.occurrencesOnDay(occurrences, cellDate);

            return InkWell(
              onTap: () => onSelectDay(cellDate),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                decoration: BoxDecoration(
                  color: isSelected
                      ? TokaColors.primary
                      : (isToday
                          ? TokaColors.surfaceContainerHigh
                          : Colors.transparent),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$dayNum',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: (isSelected || isToday)
                            ? FontWeight.w800
                            : FontWeight.w500,
                        color: isSelected
                            ? Colors.white
                            : (isToday ? TokaColors.primary : TokaColors.ink),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: dayOccs
                          .take(3)
                          .map(
                            (o) => Container(
                              width: 5,
                              height: 5,
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 1),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? Colors.white
                                    : o.event.displayColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _EventCard extends StatelessWidget {
  final EventOccurrence occurrence;
  final String myUid;
  final Map<String, String> memberNames;
  final DateTime now;
  final bool showDate;
  final VoidCallback onTap;

  const _EventCard({
    required this.occurrence,
    required this.myUid,
    required this.memberNames,
    required this.now,
    required this.onTap,
    this.showDate = false,
  });

  @override
  Widget build(BuildContext context) {
    final ev = occurrence.event;
    final dateFmt = DateFormat('EEE, MMM d');
    final timeFmt = DateFormat('h:mm a');
    final timeLabel = ev.isAllDay
        ? 'All day'
        : '${timeFmt.format(occurrence.startAt)} – ${timeFmt.format(occurrence.endAt)}';
    final subtitle = showDate
        ? '${dateFmt.format(occurrence.startAt)} · $timeLabel'
        : timeLabel;

    final isOngoing =
        !now.isBefore(occurrence.startAt) && !now.isAfter(occurrence.endAt);
    final isEnded = now.isAfter(occurrence.endAt);
    final isSoon = !isOngoing &&
        !isEnded &&
        occurrence.startAt.difference(now).inMinutes <=
            (ev.reminderMinutesBefore ?? 60);

    final goingCount = ev.attendance.values
        .where((s) => s == AttendanceStatus.going)
        .length;
    final myStatus = ev.attendance[myUid];

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 4,
                height: 52,
                decoration: BoxDecoration(
                  color: ev.displayColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          ev.category.icon,
                          size: 16,
                          color: ev.displayColor,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            ev.title,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        if (isOngoing || isSoon || isEnded)
                          Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isOngoing
                                  ? TokaColors.successContainer
                                  : (isSoon
                                      ? TokaColors.warningContainer
                                      : TokaColors.surfaceContainer),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              isOngoing
                                  ? 'Ongoing'
                                  : (isSoon ? 'Soon' : 'Ended'),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: isOngoing
                                    ? TokaColors.success
                                    : (isSoon
                                        ? TokaColors.warning
                                        : TokaColors.inkMuted),
                              ),
                            ),
                          ),
                        if (ev.visibility == EventVisibility.private)
                          const Icon(
                            Icons.lock_outline_rounded,
                            size: 16,
                            color: TokaColors.inkMuted,
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (ev.location.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: TokaColors.inkMuted,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              ev.location,
                              style: Theme.of(context).textTheme.bodySmall,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (ev.visibility != EventVisibility.private &&
                        (goingCount > 0 || myStatus != null)) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          if (goingCount > 0)
                            Text(
                              '$goingCount going',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: TokaColors.success,
                              ),
                            ),
                          if (myStatus != null) ...[
                            if (goingCount > 0) const Text(' · '),
                            Text(
                              'You: ${myStatus.label}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: TokaColors.inkMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _DetailRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: TokaColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
