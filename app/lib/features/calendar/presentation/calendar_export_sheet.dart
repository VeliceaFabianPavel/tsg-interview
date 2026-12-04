import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/typography.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/time/formatting.dart';
import '../../news/domain/story.dart';
import '../application/calendar_export.dart';
import '../domain/calendar_entry.dart';
import '../domain/calendar_gateway.dart';
import '../domain/reading_slot.dart';

/// Opens the export sheet for [stories] and, once the events are saved,
/// shows the confirmation the brief asks for.
Future<void> exportToCalendar(BuildContext context, List<Story> stories) async {
  if (stories.isEmpty) return;
  final result = await showModalBottomSheet<CalendarSaveResult>(
    context: context,
    // Above the navigation as well, so the whole window is dimmed.
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (_) => CalendarExportSheet(stories: stories),
  );
  if (result != null && context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (_) => ExportConfirmationDialog(result: result),
    );
  }
}

/// The export flow: shows when each story will be placed, asks for
/// calendar access, lets the user pick a calendar and saves the events.
class CalendarExportSheet extends ConsumerStatefulWidget {
  const CalendarExportSheet({super.key, required this.stories});

  final List<Story> stories;

  @override
  ConsumerState<CalendarExportSheet> createState() => _CalendarExportSheetState();
}

enum _Step { loading, needsPermission, denied, ready, saving }

class _CalendarExportSheetState extends ConsumerState<CalendarExportSheet> {
  CalendarPlan? _plan;
  var _step = _Step.loading;
  List<WritableCalendar> _calendars = const [];
  WritableCalendar? _calendar;
  String? _error;

  CalendarExportService get _service => ref.read(calendarExportServiceProvider);

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      final plan = await _service.plan(widget.stories);
      if (!mounted) return;
      setState(() => _plan = plan);
      if (plan.kind == CalendarDestinationKind.icsFile) {
        setState(() => _step = _Step.ready);
        return;
      }
      final permission = await _service.checkPermission();
      if (permission == CalendarPermission.granted) {
        await _loadCalendars();
      } else if (mounted) {
        setState(() => _step = _Step.needsPermission);
      }
    } on Exception catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  /// Shows the system prompt for calendar access.
  Future<void> _requestPermission() async {
    setState(() => _step = _Step.loading);
    final permission = await _service.requestPermission();
    if (!mounted) return;
    if (permission == CalendarPermission.granted) {
      await _loadCalendars();
    } else {
      setState(() => _step = _Step.denied);
    }
  }

  Future<void> _loadCalendars() async {
    final calendars = await _service.calendars();
    if (!mounted) return;
    setState(() {
      _calendars = calendars;
      _calendar = calendars.isEmpty ? null : calendars.first;
      _step = _Step.ready;
      _error = calendars.isEmpty
          ? 'No calendar on this device accepts new events. Add an account with a calendar in the system settings.'
          : null;
    });
  }

  Future<void> _save() async {
    final plan = _plan;
    if (plan == null) return;
    setState(() {
      _step = _Step.saving;
      _error = null;
    });
    try {
      final result = await _service.save(plan, calendar: _calendar);
      if (mounted) Navigator.of(context).pop(result);
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _step = _Step.ready;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final palette = context.palette;
    final plan = _plan;
    final exported = ref.watch(exportedStoriesProvider);
    final isFile = plan?.kind == CalendarDestinationKind.icsFile;
    final count = widget.stories.length;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              container: true,
              child: Text('Add to calendar', style: text.headlineSmall),
            ),
            const SizedBox(height: 4),
            Text(
              plan == null
                  ? Formatting.plural(count, 'story', 'stories')
                  : '${Formatting.plural(count, 'story', 'stories')} · times in ${plan.zoneName}',
              style: text.bodySmall,
            ),
            const SizedBox(height: 16),
            const _RuleTable(),
            const SizedBox(height: 16),
            if (plan == null && _error == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (plan != null)
              Flexible(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: palette.line),
                    borderRadius: BorderRadius.circular(6),
                    color: palette.surface,
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: plan.entries.length,
                    separatorBuilder: (_, _) => Divider(color: palette.line),
                    itemBuilder: (context, i) => _EntryRow(
                      entry: plan.entries[i],
                      alreadyExported: exported.containsKey(plan.entries[i].story.id),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            ..._destination(context, isFile),
            if (_error != null) ...[
              const SizedBox(height: 12),
              _Message(text: _error!, isError: true),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _step == _Step.ready && plan != null && (isFile || _calendar != null)
                  ? _save
                  : null,
              icon: _step == _Step.saving
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: palette.onAccent),
                    )
                  : Icon(
                      isFile ? Icons.download_rounded : Icons.event_available_outlined,
                      size: 20,
                    ),
              label: Text(
                isFile
                    ? 'Download calendar file'
                    : 'Add ${Formatting.plural(count, 'event')} to calendar',
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _destination(BuildContext context, bool isFile) {
    if (_plan == null) return const [];
    if (isFile) {
      return const [
        _Message(
          text: 'A browser cannot write into your calendar. Dispatch saves the events in a calendar file (.ics); open it to add them to Google Calendar, Outlook or Apple Calendar.',
        ),
      ];
    }
    return switch (_step) {
      _Step.needsPermission => [
        const _Message(
          text: 'Dispatch needs access to your calendar to add these events. It only adds events; it does not read your appointments.',
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _requestPermission,
          icon: const Icon(Icons.lock_open_rounded, size: 20),
          label: const Text('Allow calendar access'),
        ),
      ],
      _Step.denied => [
        const _Message(
          isError: true,
          text: 'Calendar access was refused. Allow it in the system settings (Settings › Apps › Dispatch › Permissions on Android, Settings › Privacy › Calendars on iOS), then try again.',
        ),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: _requestPermission, child: const Text('Try again')),
      ],
      _Step.ready || _Step.saving when _calendars.isNotEmpty => [
        DropdownButtonFormField<WritableCalendar>(
          initialValue: _calendar,
          decoration: const InputDecoration(labelText: 'Calendar'),
          items: [
            for (final c in _calendars)
              DropdownMenuItem(
                value: c,
                child: Text(
                  c.accountName == null || c.accountName == c.name
                      ? c.name
                      : '${c.name} · ${c.accountName}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: _step == _Step.saving ? null : (c) => setState(() => _calendar = c),
        ),
      ],
      _ => const [],
    };
  }
}

/// The rule of the brief, shown where it applies.
class _RuleTable extends StatelessWidget {
  const _RuleTable();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final palette = context.palette;
    const policy = ReadingSlotPolicy();
    TableRow row(DayKind kind) {
      final w = policy.windowOf(kind);
      return TableRow(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(kind.days, style: text.bodySmall?.copyWith(color: palette.ink)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(
              '${Formatting.hour(w.startHour)}–${Formatting.hour(w.endHour)}',
              textAlign: TextAlign.right,
              style: text.labelSmall?.copyWith(color: palette.ink),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Each story goes on the day it was published, in the window for that day:',
          style: text.bodySmall,
        ),
        const SizedBox(height: 6),
        Table(
          columnWidths: const {1: IntrinsicColumnWidth()},
          children: [row(DayKind.odd), row(DayKind.even), row(DayKind.weekend)],
        ),
      ],
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry, required this.alreadyExported});

  final CalendarEntry entry;
  final bool alreadyExported;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final palette = context.palette;
    final slot = entry.slot;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  Formatting.shortDay(slot.day),
                  style: text.bodySmall?.copyWith(color: palette.ink, fontWeight: FontWeight.w600),
                ),
                Text(
                  '${Formatting.hour(slot.window.startHour)}–${Formatting.hour(slot.window.endHour)}',
                  style: text.labelSmall,
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(fontFamily: Fonts.serif, height: 1.3),
                ),
                if (alreadyExported)
                  Text(
                    'Already in a calendar: the event is updated, not duplicated',
                    style: text.bodySmall?.copyWith(fontSize: 12),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.isError = false});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isError ? palette.dangerWash : palette.raised,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: isError ? palette.danger : palette.ink),
      ),
    );
  }
}

/// The confirmation after saving.
class ExportConfirmationDialog extends StatelessWidget {
  const ExportConfirmationDialog({super.key, required this.result});

  final CalendarSaveResult result;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isFile = result.destination.endsWith('.ics');
    final lines = <String>[
      if (isFile)
        '${result.destination} was downloaded with ${Formatting.plural(result.saved, 'event')}. Open it to add them to your calendar.'
      else ...[
        if (result.created > 0)
          '${Formatting.plural(result.created, 'event')} added to “${result.destination}”.',
        if (result.updated > 0)
          '${Formatting.plural(result.updated, 'event')} already there ${result.updated == 1 ? 'was' : 'were'} updated instead of duplicated.',
      ],
      if (result.failedStoryIds.isNotEmpty)
        '${Formatting.plural(result.failedStoryIds.length, 'story', 'stories')} could not be added.',
    ];
    return AlertDialog(
      icon: Icon(Icons.check_circle_outline_rounded, color: palette.success, size: 32),
      title: Text(isFile ? 'Calendar file ready' : 'Saved to your calendar'),
      content: Text(lines.join('\n\n')),
      actions: [
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
      ],
    );
  }
}
