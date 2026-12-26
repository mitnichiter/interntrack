import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core.dart';
import 'date_pickers.dart';
import 'models_extra.dart';
import 'repository.dart';
import 'ui.dart';
import 'widgets.dart';

// ---------------------------------------------------------------------------
// Student: interviews (mock slots + my interviews)
// ---------------------------------------------------------------------------

class StudentInterviewsScreen extends StatelessWidget {
  const StudentInterviewsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Interviews'),
          bottom: const TabBar(
            dividerColor: Colors.transparent,
            tabs: [
              Tab(text: 'Book a mock'),
              Tab(text: 'My interviews'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [_OpenSlotsTab(), _MyInterviewsTab(recruiterMode: false)],
        ),
      ),
    );
  }
}

class _OpenSlotsTab extends ConsumerStatefulWidget {
  const _OpenSlotsTab();

  @override
  ConsumerState<_OpenSlotsTab> createState() => _OpenSlotsTabState();
}

class _OpenSlotsTabState extends ConsumerState<_OpenSlotsTab> {
  String? _bookingId;

  Future<void> _book(InterviewSlot slot, Future<void> Function() reload) async {
    if (_bookingId != null) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Book mock interview?',
      message:
          '${slot.interviewerName}${slot.interviewerTitle == null ? '' : ' (${slot.interviewerTitle})'} on ${dateTimeLabel(slot.startsAt)} for ${slot.durationMinutes} minutes.',
      confirmLabel: 'Book',
    );
    if (ok != true || !mounted) return;
    setState(() => _bookingId = slot.id);
    try {
      await ref.read(repositoryProvider).bookInterviewSlot(slot.id);
      if (!mounted) return;
      showMessage(context, 'Mock interview booked.');
      await reload();
    } catch (error) {
      if (!mounted) return;
      showMessage(context, friendlyError(error), error: true);
    } finally {
      if (mounted) setState(() => _bookingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<InterviewSlot>>(
      loader: () => ref.read(repositoryProvider).listOpenInterviewSlots(),
      builder: (context, slots, reload) {
        if (slots.isEmpty) {
          return const EmptyView(
            icon: Icons.event_available_outlined,
            title: 'No open slots',
            message:
                'New mock interview slots are published by the platform. Check back soon.',
          );
        }
        return RefreshIndicator(
          onRefresh: reload,
          child: _InterviewList(
            intro: PageIntro(
              eyebrow: '',
              title: 'Find a practice slot',
              subtitle:
                  '${slots.length} available · Choose a host and time. All times are local.',
            ),
            itemCount: slots.length,
            itemBuilder: (context, index) {
              final slot = slots[index];
              return SectionCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _InterviewPerson(
                      name: slot.interviewerName,
                      subtitle: slot.interviewerTitle ?? 'Mock interview host',
                    ),
                    const SizedBox(height: 24),
                    _InterviewSchedule(
                      startsAt: slot.startsAt,
                      duration: slot.durationMinutes,
                    ),
                    if ((slot.notes ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        slot.notes!.trim(),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                    const SizedBox(height: 24),
                    LoadingButton(
                      label: 'Book this slot',
                      icon: Icons.event_available_outlined,
                      loading: _bookingId == slot.id,
                      onPressed: _bookingId == null
                          ? () => _book(slot, reload)
                          : null,
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _InterviewList extends StatelessWidget {
  const _InterviewList({
    required this.intro,
    required this.itemCount,
    required this.itemBuilder,
    this.bottomPadding = 32,
  });

  final Widget intro;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, 24, 16, bottomPadding),
      itemCount: itemCount + 1,
      separatorBuilder: (_, __) => const SizedBox(height: 16),
      itemBuilder: (context, index) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: SizedBox(
            width: double.infinity,
            child: index == 0 ? intro : itemBuilder(context, index - 1),
          ),
        ),
      ),
    );
  }
}

class _InterviewPerson extends StatelessWidget {
  const _InterviewPerson({required this.name, required this.subtitle});

  final String name;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 24,
          backgroundColor: AppPalette.lavender,
          foregroundColor: AppPalette.ink,
          child: Text(
            name.trim().isEmpty
                ? '?'
                : name.trim().characters.first.toUpperCase(),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InterviewSchedule extends StatelessWidget {
  const _InterviewSchedule({required this.startsAt, required this.duration});

  final DateTime? startsAt;
  final int duration;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AccentCard(
      color: AppPalette.yellow,
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.calendar_month_outlined, color: AppPalette.ink),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dateTimeLabel(startsAt),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppPalette.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$duration minutes · Local time',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppPalette.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InterviewDateField extends StatelessWidget {
  const _InterviewDateField({required this.value, required this.onPressed});

  final DateTime? value;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.all(16),
          alignment: Alignment.centerLeft,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        child: Row(
          children: [
            const Icon(Icons.calendar_month_outlined),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value == null ? 'Choose date & time' : dateTimeLabel(value),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value == null
                        ? 'Use your local timezone'
                        : 'Local time · Tap to change',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.edit_calendar_outlined, size: 20),
          ],
        ),
      ),
    );
  }
}

Widget _interviewKindChip(InterviewRecord item) {
  return StatusChip(
    label: item.isMock ? 'Mock interview' : 'Recruitment interview',
    color: item.isMock ? AppPalette.violet : AppPalette.coral,
  );
}

Widget _feedbackBlock(BuildContext context, InterviewFeedback feedback) {
  return Padding(
    padding: const EdgeInsets.only(top: 24),
    child: AccentCard(
      color: AppPalette.yellow,
      child: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Your feedback', style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              const Text(
                'Use these notes to prepare for your next conversation.',
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    label: 'Rating: ${feedback.rating} out of 5',
                    child: ExcludeSemantics(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 1; i <= 5; i++)
                            Icon(
                              i <= feedback.rating
                                  ? Icons.star_rounded
                                  : Icons.star_border_rounded,
                              size: 24,
                              color: AppPalette.ink,
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (feedback.finalScore != null)
                    Text(
                      '${feedback.finalScore!.toStringAsFixed(1)} / 100',
                      style: theme.textTheme.titleMedium,
                    ),
                ],
              ),
              if (feedback.recommendation != null) ...[
                const SizedBox(height: 8),
                Text(feedback.recommendationLabel),
              ],
              if ((feedback.strengths ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('What went well', style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(feedback.strengths!.trim()),
              ],
              if ((feedback.improvements ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('Focus for next time', style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(feedback.improvements!.trim()),
              ],
            ],
          );
        },
      ),
    ),
  );
}

class _InterviewTimeline extends StatelessWidget {
  const _InterviewTimeline({required this.item});

  final InterviewRecord item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stopped = item.status == 'cancelled' || item.status == 'no_show';
    final steps = <(String, String, bool, bool)>[
      ('Scheduled', dateTimeLabel(item.scheduledAt), true, false),
      if (stopped)
        (
          interviewStatusLabels[item.status] ?? item.status,
          item.status == 'cancelled'
              ? 'This interview was cancelled.'
              : 'Attendance was recorded as a no-show.',
          false,
          true,
        )
      else ...[
        (
          item.isCompleted ? 'Conversation completed' : 'Conversation',
          item.isCompleted
              ? '${item.durationMinutes}-minute session completed'
              : 'Awaiting the interview',
          item.isCompleted,
          item.isScheduled,
        ),
        (
          'Feedback',
          item.hasFeedback
              ? 'Feedback is available below'
              : item.isCompleted
              ? 'Not published yet'
              : 'Available after the interview',
          item.hasFeedback,
          item.isCompleted && !item.hasFeedback,
        ),
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Interview progress', style: theme.textTheme.titleMedium),
        const SizedBox(height: 16),
        for (var index = 0; index < steps.length; index++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 24,
                  child: Column(
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        margin: const EdgeInsets.only(top: 4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: steps[index].$3
                              ? AppPalette.lavender
                              : steps[index].$4 && stopped
                              ? AppPalette.coral
                              : theme.colorScheme.surface,
                          border: Border.all(
                            color: steps[index].$3 || steps[index].$4
                                ? stopped && index > 0
                                      ? AppPalette.coral
                                      : AppPalette.lavender
                                : theme.colorScheme.outline,
                            width: 2,
                          ),
                        ),
                      ),
                      if (index < steps.length - 1)
                        Expanded(
                          child: Container(
                            width: 1,
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            color: steps[index].$3
                                ? AppPalette.lavender
                                : theme.colorScheme.outlineVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: index < steps.length - 1 ? 24 : 0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          steps[index].$1,
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          steps[index].$2,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _MyInterviewsTab extends ConsumerStatefulWidget {
  const _MyInterviewsTab({this.recruiterMode = false});

  final bool recruiterMode;

  @override
  ConsumerState<_MyInterviewsTab> createState() => _MyInterviewsTabState();
}

class _MyInterviewsTabState extends ConsumerState<_MyInterviewsTab> {
  String? _busyId;

  Future<void> _cancel(
    InterviewRecord item,
    Future<void> Function() reload,
  ) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Cancel interview?',
      message: 'This frees the slot for someone else.',
      confirmLabel: 'Cancel interview',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    setState(() => _busyId = item.id);
    try {
      await ref.read(repositoryProvider).cancelInterview(item.id);
      if (!mounted) return;
      showMessage(context, 'Interview cancelled.');
      await reload();
    } catch (error) {
      if (!mounted) return;
      showMessage(context, friendlyError(error), error: true);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<InterviewRecord>>(
      loader: () => ref.read(repositoryProvider).listMyInterviews(),
      builder: (context, items, reload) {
        if (items.isEmpty) {
          return EmptyView(
            icon: Icons.video_call_outlined,
            title: 'No interviews yet',
            message: widget.recruiterMode
                ? 'Schedule an interview from a shortlisted applicant.'
                : 'Book a mock interview or wait for a recruiter to schedule one.',
          );
        }
        return RefreshIndicator(
          onRefresh: reload,
          child: _InterviewList(
            intro: PageIntro(
              eyebrow: '',
              title: 'Your schedule',
              subtitle:
                  '${items.where((item) => item.isScheduled).length} scheduled · ${items.where((item) => item.isCompleted).length} completed. Meeting details and feedback stay together.',
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final title = item.isRecruitment
                  ? item.internshipTitle ?? 'Recruitment interview'
                  : 'Practice with ${item.interviewerName}';
              return SectionCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _interviewKindChip(item),
                        StatusChip(
                          label:
                              interviewStatusLabels[item.status] ?? item.status,
                          color: statusColor(item.status),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(title, style: Theme.of(context).textTheme.titleLarge),
                    if (item.companyName != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.companyName!,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                    const SizedBox(height: 24),
                    _InterviewSchedule(
                      startsAt: item.scheduledAt,
                      duration: item.durationMinutes,
                    ),
                    const SizedBox(height: 16),
                    _InterviewPerson(
                      name: item.interviewerName,
                      subtitle: 'Interviewer',
                    ),
                    const SizedBox(height: 24),
                    _InterviewTimeline(item: item),
                    if (item.meetingRoom.trim().isNotEmpty) ...[
                      const SizedBox(height: 24),
                      const SectionHeading(
                        title: 'Meeting room',
                        subtitle:
                            'Keep this room information handy for your interview.',
                      ),
                      const SizedBox(height: 8),
                      SelectableText(
                        item.meetingRoom,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                    if (item.isScheduled &&
                        (item.isMock || widget.recruiterMode)) ...[
                      const SizedBox(height: 24),
                      OutlinedButton.icon(
                        onPressed: _busyId == item.id
                            ? null
                            : () => _cancel(item, reload),
                        icon: const Icon(Icons.event_busy_outlined),
                        label: Text(
                          _busyId == item.id
                              ? 'Cancelling…'
                              : 'Cancel interview',
                        ),
                      ),
                    ],
                    if (item.isCompleted && item.feedback != null)
                      _feedbackBlock(context, item.feedback!),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Admin: mock interview slots
// ---------------------------------------------------------------------------

class AdminInterviewSlotsScreen extends ConsumerStatefulWidget {
  const AdminInterviewSlotsScreen({super.key});

  @override
  ConsumerState<AdminInterviewSlotsScreen> createState() =>
      _AdminInterviewSlotsScreenState();
}

class _AdminInterviewSlotsScreenState
    extends ConsumerState<AdminInterviewSlotsScreen> {
  int _revision = 0;

  void _bump() => setState(() => _revision++);

  Future<void> _addSlot() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => const _SlotDialog(),
    );
    if (saved == true && mounted) _bump();
  }

  Future<void> _cancelSlot(InterviewSlot slot) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Cancel slot?',
      message:
          '${slot.interviewerName} · ${dateTimeLabel(slot.startsAt)} will be removed from booking.',
      confirmLabel: 'Cancel slot',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(repositoryProvider).adminCancelInterviewSlot(slot.id);
      if (!mounted) return;
      showMessage(context, 'Slot cancelled.');
      _bump();
    } catch (error) {
      if (mounted) showMessage(context, friendlyError(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mock interview slots'),
        actions: [
          IconButton.outlined(
            onPressed: _addSlot,
            tooltip: 'Add slot',
            icon: const Icon(Icons.add),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: AsyncView<List<InterviewSlot>>(
        key: ValueKey('slots-$_revision'),
        loader: () => ref.read(repositoryProvider).adminListInterviewSlots(),
        builder: (context, slots, reload) {
          if (slots.isEmpty) {
            return const EmptyView(
              icon: Icons.event_available_outlined,
              title: 'No mock slots',
              message:
                  'Add interview slots so students can book mock interviews.',
            );
          }
          return RefreshIndicator(
            onRefresh: reload,
            child: _InterviewList(
              bottomPadding: 112,
              intro: PageIntro(
                eyebrow: '',
                title: 'Practice schedule',
                subtitle:
                    '${slots.length} ${slots.length == 1 ? 'slot' : 'slots'} · ${slots.where((slot) => slot.status == 'open').length} open · ${slots.where((slot) => slot.status == 'booked').length} booked.',
              ),
              itemCount: slots.length,
              itemBuilder: (context, index) {
                final slot = slots[index];
                return SectionCard(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: StatusChip(
                          label: slot.status.replaceAll('_', ' '),
                          color: statusColor(slot.status),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _InterviewPerson(
                        name: slot.interviewerName,
                        subtitle:
                            slot.interviewerTitle ?? 'Mock interview host',
                      ),
                      const SizedBox(height: 24),
                      _InterviewSchedule(
                        startsAt: slot.startsAt,
                        duration: slot.durationMinutes,
                      ),
                      if ((slot.notes ?? '').trim().isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          slot.notes!.trim(),
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                      if (slot.status == 'booked' &&
                          slot.studentName != null) ...[
                        const SizedBox(height: 16),
                        InfoRow(
                          icon: Icons.person_outline,
                          text: 'Booked by ${slot.studentName}',
                        ),
                      ],
                      if (slot.status == 'open') ...[
                        const SizedBox(height: 24),
                        OutlinedButton.icon(
                          onPressed: () => _cancelSlot(slot),
                          icon: const Icon(Icons.event_busy_outlined),
                          label: const Text('Cancel slot'),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _SlotDialog extends ConsumerStatefulWidget {
  const _SlotDialog();

  @override
  ConsumerState<_SlotDialog> createState() => _SlotDialogState();
}

class _SlotDialogState extends ConsumerState<_SlotDialog> {
  final _name = TextEditingController();
  final _title = TextEditingController();
  final _notes = TextEditingController();
  DateTime? _startsAt;
  int _duration = 30;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_name.text.trim().length < 2) {
      setState(() => _error = 'Enter the interviewer name.');
      return;
    }
    if (_startsAt == null) {
      setState(() => _error = 'Pick a start date and time.');
      return;
    }
    if (!_startsAt!.isAfter(DateTime.now())) {
      setState(() => _error = 'Start time must be in the future.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(repositoryProvider)
          .adminCreateInterviewSlot(
            interviewerName: _name.text,
            interviewerTitle: _title.text,
            startsAt: _startsAt!,
            durationMinutes: _duration,
            notes: _notes.text,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      icon: const CircleAvatar(
        backgroundColor: AppPalette.lavender,
        foregroundColor: AppPalette.ink,
        child: Icon(Icons.add),
      ),
      title: const Text('New interview slot'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeading(
                title: 'Introduce your interviewer',
                subtitle:
                    'Students see these details before booking a mock interview.',
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Interviewer name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _title,
                decoration: const InputDecoration(
                  labelText: 'Interviewer title (optional)',
                ),
              ),
              const SizedBox(height: 24),
              const SectionHeading(
                title: 'Set availability',
                subtitle:
                    'Choose a future start time and the length of the session.',
              ),
              const SizedBox(height: 16),
              _InterviewDateField(
                value: _startsAt,
                onPressed: () async {
                  final picked = await pickDateTime(
                    context,
                    initial: _startsAt,
                  );
                  if (picked != null) setState(() => _startsAt = picked);
                },
              ),
              const SizedBox(height: 16),
              InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Session duration',
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: _duration,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: 15, child: Text('15 minutes')),
                      DropdownMenuItem(value: 30, child: Text('30 minutes')),
                      DropdownMenuItem(value: 45, child: Text('45 minutes')),
                      DropdownMenuItem(value: 60, child: Text('60 minutes')),
                      DropdownMenuItem(value: 90, child: Text('90 minutes')),
                      DropdownMenuItem(value: 120, child: Text('120 minutes')),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _duration = value);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _notes,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes for students (optional)',
                  hintText: 'Topics to prepare or anything to bring',
                  alignLabelWithHint: true,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Semantics(
                  liveRegion: true,
                  child: Text(_error!, style: TextStyle(color: scheme.error)),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Add slot'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Recruiter dialogs: schedule and complete an interview
// ---------------------------------------------------------------------------

Future<bool> showScheduleInterviewDialog(
  BuildContext context, {
  required String applicationId,
  String? candidateName,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _ScheduleInterviewDialog(
      applicationId: applicationId,
      candidateName: candidateName,
    ),
  );
  return result == true;
}

class _ScheduleInterviewDialog extends ConsumerStatefulWidget {
  const _ScheduleInterviewDialog({
    required this.applicationId,
    this.candidateName,
  });

  final String applicationId;
  final String? candidateName;

  @override
  ConsumerState<_ScheduleInterviewDialog> createState() =>
      _ScheduleInterviewDialogState();
}

class _ScheduleInterviewDialogState
    extends ConsumerState<_ScheduleInterviewDialog> {
  final _interviewer = TextEditingController();
  DateTime? _scheduledAt;
  int _duration = 30;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _interviewer.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_scheduledAt == null) {
      setState(() => _error = 'Pick a date and time.');
      return;
    }
    if (!_scheduledAt!.isAfter(DateTime.now())) {
      setState(() => _error = 'Pick a future date and time.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(repositoryProvider)
          .scheduleRecruitmentInterview(
            applicationId: widget.applicationId,
            scheduledAt: _scheduledAt!,
            durationMinutes: _duration,
            interviewerName: _interviewer.text,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      icon: const CircleAvatar(
        backgroundColor: AppPalette.yellow,
        foregroundColor: AppPalette.ink,
        child: Icon(Icons.event_available_outlined),
      ),
      title: const Text('Schedule interview'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.candidateName != null) ...[
                _InterviewPerson(
                  name: widget.candidateName!,
                  subtitle: 'Candidate · Recruitment interview',
                ),
                const SizedBox(height: 24),
              ],
              const SectionHeading(
                title: 'Plan the conversation',
                subtitle:
                    'Choose a future time. All times use your local timezone.',
              ),
              const SizedBox(height: 16),
              _InterviewDateField(
                value: _scheduledAt,
                onPressed: () async {
                  final picked = await pickDateTime(
                    context,
                    initial: _scheduledAt,
                  );
                  if (picked != null) setState(() => _scheduledAt = picked);
                },
              ),
              const SizedBox(height: 16),
              InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Session duration',
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: _duration,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: 15, child: Text('15 minutes')),
                      DropdownMenuItem(value: 30, child: Text('30 minutes')),
                      DropdownMenuItem(value: 45, child: Text('45 minutes')),
                      DropdownMenuItem(value: 60, child: Text('60 minutes')),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _duration = value);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _interviewer,
                decoration: const InputDecoration(
                  labelText: 'Interviewer name (optional)',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 24),
              const AccentCard(
                color: AppPalette.lavender,
                padding: EdgeInsets.all(16),
                child: Text(
                  'Scheduling notifies the candidate, moves the application to Interview scheduled and creates a video room.',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Semantics(
                  liveRegion: true,
                  child: Text(_error!, style: TextStyle(color: scheme.error)),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Schedule interview'),
        ),
      ],
    );
  }
}

Future<bool> showCompleteInterviewDialog(
  BuildContext context, {
  required InterviewRecord interview,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _CompleteInterviewDialog(interview: interview),
  );
  return result == true;
}

class _CompleteInterviewDialog extends ConsumerStatefulWidget {
  const _CompleteInterviewDialog({required this.interview});

  final InterviewRecord interview;

  @override
  ConsumerState<_CompleteInterviewDialog> createState() =>
      _CompleteInterviewDialogState();
}

class _CompleteInterviewDialogState
    extends ConsumerState<_CompleteInterviewDialog> {
  String _outcome = 'completed';
  int _rating = 4;
  String _recommendation = 'select';
  final _strengths = TextEditingController();
  final _improvements = TextEditingController();
  final _score = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _strengths.dispose();
    _improvements.dispose();
    _score.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final isRecruitment = widget.interview.isRecruitment;
    double? finalScore;
    if (_outcome == 'completed') {
      final rawScore = _score.text.trim();
      if (rawScore.isNotEmpty) {
        finalScore = double.tryParse(rawScore);
        if (finalScore == null || finalScore < 0 || finalScore > 100) {
          setState(() => _error = 'Score must be between 0 and 100.');
          return;
        }
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(repositoryProvider)
          .completeInterview(
            interviewId: widget.interview.id,
            status: _outcome,
            rating: _outcome == 'completed' ? _rating : null,
            strengths: _outcome == 'completed' ? _strengths.text : null,
            improvements: _outcome == 'completed' ? _improvements.text : null,
            finalScore: _outcome == 'completed' ? finalScore : null,
            recommendation: _outcome == 'completed'
                ? (isRecruitment
                      ? _recommendation
                      : (_recommendation == 'none' ? null : _recommendation))
                : null,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isRecruitment = widget.interview.isRecruitment;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      icon: const CircleAvatar(
        backgroundColor: AppPalette.coral,
        foregroundColor: AppPalette.ink,
        child: Icon(Icons.rate_review_outlined),
      ),
      title: const Text('Record interview outcome'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _InterviewSchedule(
                startsAt: widget.interview.scheduledAt,
                duration: widget.interview.durationMinutes,
              ),
              const SizedBox(height: 16),
              InfoRow(
                icon: Icons.person_outline,
                text: 'Interviewer: ${widget.interview.interviewerName}',
              ),
              const SizedBox(height: 24),
              const SectionHeading(
                title: 'Attendance & outcome',
                subtitle: 'Record what happened before adding your feedback.',
              ),
              const SizedBox(height: 16),
              InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Interview outcome',
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _outcome,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(
                        value: 'completed',
                        child: Text('Completed'),
                      ),
                      DropdownMenuItem(
                        value: 'no_show',
                        child: Text('Candidate did not attend'),
                      ),
                      DropdownMenuItem(
                        value: 'cancelled',
                        child: Text('Cancelled'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _outcome = value);
                    },
                  ),
                ),
              ),
              if (_outcome == 'completed') ...[
                const SizedBox(height: 24),
                SectionHeading(
                  title: 'Overall rating',
                  subtitle: '$_rating out of 5 · Shared with the candidate',
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 4,
                  children: [
                    for (var i = 1; i <= 5; i++)
                      IconButton(
                        tooltip: '$i star${i == 1 ? '' : 's'}',
                        isSelected: i <= _rating,
                        onPressed: () => setState(() => _rating = i),
                        icon: Icon(
                          i <= _rating
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: AppPalette.amber,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _strengths,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Strengths',
                    hintText: 'What did the candidate do well?',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _improvements,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Areas to improve',
                    hintText: 'Suggest a useful next step',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _score,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Final score (optional)',
                    suffixText: '/ 100',
                  ),
                ),
                const SizedBox(height: 16),
                InputDecorator(
                  decoration: InputDecoration(
                    labelText: isRecruitment
                        ? 'Application decision'
                        : 'Recommendation (optional)',
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _recommendation,
                      isExpanded: true,
                      items: [
                        if (!isRecruitment)
                          const DropdownMenuItem(
                            value: 'none',
                            child: Text('No recommendation'),
                          ),
                        const DropdownMenuItem(
                          value: 'select',
                          child: Text('Select'),
                        ),
                        if (!isRecruitment)
                          const DropdownMenuItem(
                            value: 'hold',
                            child: Text('Hold'),
                          ),
                        const DropdownMenuItem(
                          value: 'reject',
                          child: Text('Reject'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _recommendation = value);
                        }
                      },
                    ),
                  ),
                ),
                if (isRecruitment) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Select moves the application to Selected (next: send an offer). Reject marks it Not selected. Feedback is shared with the candidate.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
              if (_error != null) ...[
                const SizedBox(height: 16),
                Semantics(
                  liveRegion: true,
                  child: Text(_error!, style: TextStyle(color: scheme.error)),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save outcome'),
        ),
      ],
    );
  }
}
