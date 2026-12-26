import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core.dart';
import 'date_pickers.dart';
import 'models_extra.dart';
import 'repository.dart';
import 'widgets.dart';
import 'ui.dart';

// ---------------------------------------------------------------------------
// Student: tests tab
// ---------------------------------------------------------------------------

class StudentTestsTab extends ConsumerWidget {
  const StudentTestsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncView<List<StudentAssessment>>(
      loader: () => ref.read(repositoryProvider).listAssessments(),
      builder: (context, items, reload) {
        if (items.isEmpty) {
          return const EmptyView(
            icon: Icons.quiz_outlined,
            title: 'No tests available',
            message:
                'Practice tests published by the platform will appear here.',
          );
        }
        return RefreshIndicator(
          onRefresh: reload,
          child: _AssessmentPage(
            children: [
              Text(
                'Assessments',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                '${items.length} available · Timed practice with answer review',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              for (final (index, item) in items.indexed) ...[
                _AssessmentCard(
                  assessment: item,
                  color: const [
                    AppPalette.lavender,
                    AppPalette.yellow,
                    AppPalette.coral,
                  ][index % 3],
                  stacked: index == 0,
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            AssessmentDetailScreen(assessment: item),
                      ),
                    );
                    await reload();
                  },
                ),
                const SizedBox(height: 16),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _AssessmentCard extends StatelessWidget {
  const _AssessmentCard({
    required this.assessment,
    required this.onTap,
    required this.color,
    this.stacked = false,
  });

  final StudentAssessment assessment;
  final VoidCallback onTap;
  final Color color;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    return AccentCard(
      color: color,
      stacked: stacked,
      padding: EdgeInsets.zero,
      child: Builder(
        builder: (context) => Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const CircleAvatar(
                        backgroundColor: Colors.white,
                        foregroundColor: AppPalette.ink,
                        child: Icon(Icons.quiz_outlined),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          assessment.title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.arrow_outward_rounded, size: 20),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _AssessmentCapsule(
                        label:
                            assessmentAvailabilityLabels[assessment
                                .availability] ??
                            assessment.availability,
                        color: AppPalette.ink,
                      ),
                      if (assessment.hasActiveAttempt)
                        const _AssessmentCapsule(
                          label: 'In progress',
                          color: AppPalette.ink,
                        ),
                    ],
                  ),
                  if (assessment.description.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      assessment.description,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      _Meta(
                        icon: Icons.timer_outlined,
                        text: '${assessment.durationMinutes} min',
                      ),
                      _Meta(
                        icon: Icons.help_outline,
                        text: '${assessment.questionCount} questions',
                      ),
                      _Meta(
                        icon: Icons.workspace_premium_outlined,
                        text:
                            'Pass ${assessment.passPercent.toStringAsFixed(0)}%',
                      ),
                      _Meta(
                        icon: Icons.replay,
                        text:
                            '${assessment.attemptsUsed}/${assessment.maxAttempts} attempts used',
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (assessment.bestPercent != null) ...[
                    Text(
                      'Best ${assessment.bestPercent!.toStringAsFixed(1)}% · ${assessment.bestPassed ? 'Passed' : 'Not passed'}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    _AssessmentProgress(
                      value: assessment.bestPercent! / 100,
                      color: AppPalette.ink,
                    ),
                    const SizedBox(height: 12),
                  ],
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppPalette.ink,
                    ),
                    onPressed: onTap,
                    icon: Icon(
                      assessment.hasActiveAttempt
                          ? Icons.play_arrow_rounded
                          : Icons.arrow_forward_rounded,
                    ),
                    label: const Text('View assessment'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AssessmentCapsule extends StatelessWidget {
  const _AssessmentCapsule({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        border: Border.all(color: color.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(40),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color),
      ),
    );
  }
}

class _AssessmentProgress extends StatelessWidget {
  const _AssessmentProgress({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: 20,
        width: double.infinity,
        child: CustomPaint(
          painter: _AssessmentProgressPainter(
            value: value.clamp(0.0, 1.0).toDouble(),
            color: color,
            remainingColor: color.withValues(alpha: 0.25),
            surface: Theme.of(context).colorScheme.surface,
          ),
        ),
      ),
    );
  }
}

class _AssessmentProgressPainter extends CustomPainter {
  const _AssessmentProgressPainter({
    required this.value,
    required this.color,
    required this.remainingColor,
    required this.surface,
  });

  final double value;
  final Color color;
  final Color remainingColor;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    const start = 7.0;
    final end = size.width - 7;
    final current = start + (end - start) * value;
    final y = size.height / 2;
    final paint = Paint()..strokeWidth = 1.5;
    paint.color = remainingColor;
    for (var x = current; x < end; x += 7) {
      canvas.drawLine(
        Offset(x, y),
        Offset((x + 3).clamp(start, end).toDouble(), y),
        paint,
      );
    }
    paint.color = color;
    canvas.drawLine(Offset(start, y), Offset(current, y), paint);
    canvas.drawCircle(Offset(start, y), 4, paint);
    paint.color = value == 1 ? color : remainingColor;
    canvas.drawCircle(Offset(end, y), 4, paint);
    paint.color = color;
    canvas.drawCircle(Offset(current, y), 7, paint);
    paint.color = surface;
    canvas.drawCircle(Offset(current, y), 3.5, paint);
  }

  @override
  bool shouldRepaint(_AssessmentProgressPainter oldDelegate) =>
      value != oldDelegate.value ||
      color != oldDelegate.color ||
      remainingColor != oldDelegate.remainingColor ||
      surface != oldDelegate.surface;
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: IconTheme.of(context).color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(text, style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }
}

class _AssessmentPage extends StatelessWidget {
  const _AssessmentPage({
    required this.children,
    this.bottomPadding = 32,
    this.maxWidth = 1120,
  });

  final List<Widget> children;
  final double bottomPadding;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, 16, 16, bottomPadding),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _AssessmentMetrics extends StatelessWidget {
  const _AssessmentMetrics({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth < 360
            ? 1
            : (constraints.maxWidth < 760 ? 2 : children.length);
        final width = (constraints.maxWidth - 16 * (columns - 1)) / columns;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final child in children) SizedBox(width: width, child: child),
          ],
        );
      },
    );
  }
}

class AssessmentDetailScreen extends ConsumerStatefulWidget {
  const AssessmentDetailScreen({super.key, required this.assessment});

  final StudentAssessment assessment;

  @override
  ConsumerState<AssessmentDetailScreen> createState() =>
      _AssessmentDetailScreenState();
}

class _AssessmentDetailScreenState
    extends ConsumerState<AssessmentDetailScreen> {
  late StudentAssessment _assessment = widget.assessment;
  bool _starting = false;
  bool _refreshing = false;

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final items = await ref.read(repositoryProvider).listAssessments();
      StudentAssessment? found;
      for (final item in items) {
        if (item.id == _assessment.id) found = item;
      }
      if (!mounted) return;
      if (found != null) setState(() => _assessment = found!);
    } catch (_) {
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _start() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      final session = await ref
          .read(repositoryProvider)
          .startAssessmentAttempt(_assessment.id);
      if (!mounted) return;
      setState(() => _starting = false);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AssessmentPlayerScreen(
            session: session,
            assessmentId: _assessment.id,
          ),
        ),
      );
      await _refresh();
    } catch (error) {
      if (!mounted) return;
      setState(() => _starting = false);
      showMessage(context, friendlyError(error), error: true);
      await _refresh();
    }
  }

  void _openLeaderboard() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LeaderboardScreen(
          assessmentId: _assessment.id,
          title: _assessment.title,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = _assessment;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(a.title)),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: _AssessmentPage(
          children: [
            AccentCard(
              color: AppPalette.lavender,
              child: Builder(
                builder: (context) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _AssessmentCapsule(
                      label:
                          assessmentAvailabilityLabels[a.availability] ??
                          a.availability,
                      color: AppPalette.ink,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      a.title,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    if (a.description.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        a.description,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            _AssessmentMetrics(
              children: [
                MetricTile(
                  label: 'Time limit',
                  value: '${a.durationMinutes} min',
                  icon: Icons.timer_outlined,
                ),
                MetricTile(
                  label: 'Questions',
                  value: '${a.questionCount}',
                  icon: Icons.help_outline,
                ),
                MetricTile(
                  label: 'Pass mark',
                  value: '${a.passPercent.toStringAsFixed(0)}%',
                  caption: '${_num(a.totalMarks)} total marks',
                  icon: Icons.workspace_premium_outlined,
                ),
                MetricTile(
                  label: 'Attempts used',
                  value: '${a.attemptsUsed} / ${a.maxAttempts}',
                  icon: Icons.replay,
                ),
              ],
            ),
            if (a.bestPercent != null) ...[
              const SizedBox(height: 24),
              FeatureBanner(
                title: 'Best ${a.bestPercent!.toStringAsFixed(1)}%',
                subtitle: a.bestPassed ? 'Passed' : 'Pass mark not reached',
                color: a.bestPassed ? AppPalette.yellow : AppPalette.coral,
                icon: a.bestPassed
                    ? Icons.verified_outlined
                    : Icons.insights_outlined,
              ),
            ],
            if (a.startsAt != null || a.endsAt != null) ...[
              const SizedBox(height: 24),
              SectionCard(
                title: 'Assessment window',
                child: Column(
                  children: [
                    LabeledValue(
                      label: 'Opens',
                      value: a.startsAt == null
                          ? 'Immediately'
                          : dateTimeLabel(a.startsAt),
                    ),
                    LabeledValue(
                      label: 'Closes',
                      value: a.endsAt == null
                          ? 'No end date'
                          : dateTimeLabel(a.endsAt),
                    ),
                  ],
                ),
              ),
            ],
            if ((a.instructions ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 24),
              SectionCard(
                title: 'Instructions',
                child: Text(
                  a.instructions!.trim(),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
            const SizedBox(height: 24),
            SectionCard(
              title: 'Before you begin',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  InfoRow(
                    icon: Icons.schedule,
                    text: 'The timer starts when you begin and does not pause.',
                  ),
                  SizedBox(height: 8),
                  InfoRow(
                    icon: Icons.save_outlined,
                    text: 'Answers save automatically as you select them.',
                  ),
                  SizedBox(height: 8),
                  InfoRow(
                    icon: Icons.gavel_outlined,
                    text:
                        'Your answers are scored on the server when you submit or when time runs out.',
                  ),
                  SizedBox(height: 8),
                  InfoRow(
                    icon: Icons.emoji_events_outlined,
                    text: 'The leaderboard opens after the test window closes.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            if (a.isUpcoming)
              _Banner(
                icon: Icons.hourglass_top,
                color: const Color(0xFFD97706),
                text: a.startsAt == null
                    ? 'This test has not opened yet.'
                    : 'This test opens on ${dateTimeLabel(a.startsAt)}.',
              )
            else if (a.availability == 'closed')
              const _Banner(
                icon: Icons.lock_outline,
                color: Color(0xFF64748B),
                text: 'This test window has closed.',
              )
            else if (!a.canAttempt)
              const _Banner(
                icon: Icons.block,
                color: Color(0xFF64748B),
                text: 'You have used all attempts for this test.',
              )
            else
              LoadingButton(
                label: a.hasActiveAttempt
                    ? 'Resume attempt'
                    : (a.attemptsUsed == 0
                          ? 'Start test'
                          : 'Start attempt ${a.attemptsUsed + 1}'),
                icon: a.hasActiveAttempt
                    ? Icons.play_arrow_rounded
                    : Icons.timer_outlined,
                loading: _starting,
                onPressed: _start,
              ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _openLeaderboard,
              icon: const Icon(Icons.leaderboard_outlined),
              label: const Text('Leaderboard'),
            ),
            if (a.isOpen && a.questionCount == 0) ...[
              const SizedBox(height: 10),
              Text(
                'This test has no questions yet.',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Student: timed attempt player
// ---------------------------------------------------------------------------

class AssessmentPlayerScreen extends ConsumerStatefulWidget {
  const AssessmentPlayerScreen({
    super.key,
    required this.session,
    this.assessmentId,
  });

  final AttemptSession session;
  final String? assessmentId;

  @override
  ConsumerState<AssessmentPlayerScreen> createState() =>
      _AssessmentPlayerScreenState();
}

class _AssessmentPlayerScreenState
    extends ConsumerState<AssessmentPlayerScreen> {
  late final Map<String, Set<String>> _answers;
  final Map<String, Timer> _saveTimers = {};
  Timer? _tick;
  late DateTime _deadline;
  Duration _remaining = Duration.zero;
  bool _submitting = false;
  bool _autoSubmitting = false;
  int _questionIndex = 0;

  @override
  void initState() {
    super.initState();
    _answers = {};
    for (final q in widget.session.questions) {
      final saved = widget.session.savedAnswers[q.id];
      if (saved != null && saved.isNotEmpty) {
        _answers[q.id] = saved.toSet();
      }
    }
    _deadline = widget.session.expiresAt.toLocal();
    _updateRemaining();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      _updateRemaining();
      if (_remaining <= Duration.zero && !_autoSubmitting && !_submitting) {
        _autoSubmit();
      }
    });
  }

  void _updateRemaining() {
    final diff = _deadline.difference(DateTime.now());
    if (!mounted) return;
    setState(() => _remaining = diff.isNegative ? Duration.zero : diff);
  }

  @override
  void dispose() {
    _tick?.cancel();
    for (final timer in _saveTimers.values) {
      timer.cancel();
    }
    super.dispose();
  }

  int get _answeredCount => widget.session.questions
      .where((q) => (_answers[q.id]?.isNotEmpty ?? false))
      .length;

  String get _timerText {
    final total = _remaining.inSeconds;
    final minutes = (total ~/ 60).toString().padLeft(2, '0');
    final seconds = (total % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  void _toggle(AttemptQuestion question, String key) {
    if (_submitting) return;
    final current = _answers[question.id] ?? <String>{};
    final next = Set<String>.from(current);
    if (question.isMulti) {
      if (next.contains(key)) {
        next.remove(key);
      } else {
        next.add(key);
      }
    } else {
      next
        ..clear()
        ..add(key);
    }
    setState(() {
      if (next.isEmpty) {
        _answers.remove(question.id);
      } else {
        _answers[question.id] = next;
      }
    });
    _scheduleSave(question);
  }

  void _scheduleSave(AttemptQuestion question) {
    _saveTimers[question.id]?.cancel();
    _saveTimers[question.id] = Timer(const Duration(milliseconds: 400), () {
      _saveAnswer(question);
    });
  }

  Future<void> _saveAnswer(AttemptQuestion question) async {
    if (_submitting) return;
    final selected = (_answers[question.id] ?? const <String>{}).toList()
      ..sort();
    try {
      final saved = await ref
          .read(repositoryProvider)
          .saveAttemptAnswer(
            attemptId: widget.session.attempt.id,
            questionId: question.id,
            selectedKeys: selected,
          );
      if (mounted && saved.length != selected.length) {
        setState(() {
          if (saved.isEmpty) {
            _answers.remove(question.id);
          } else {
            _answers[question.id] = saved.toSet();
          }
        });
      }
    } catch (error) {
      final message = friendlyError(error);
      if (message.toLowerCase().contains('time is up')) {
        if (!_autoSubmitting && !_submitting) _autoSubmit();
      } else if (mounted) {
        showMessage(context, message, error: true);
      }
    }
  }

  Future<void> _autoSubmit() async {
    if (_autoSubmitting || _submitting) return;
    _autoSubmitting = true;
    await _submit(showConfirm: false, timedOut: true);
  }

  Future<void> _submit({bool showConfirm = true, bool timedOut = false}) async {
    if (_submitting) return;
    if (showConfirm) {
      final unanswered = widget.session.questions.length - _answeredCount;
      final ok = await showConfirmDialog(
        context,
        title: 'Submit test?',
        message: unanswered > 0
            ? '$unanswered question${unanswered == 1 ? '' : 's'} unanswered. You cannot change answers after submitting.'
            : 'You cannot change answers after submitting.',
        confirmLabel: 'Submit',
      );
      if (ok != true || !mounted) return;
    }
    for (final timer in _saveTimers.values) {
      timer.cancel();
    }
    _saveTimers.clear();
    _tick?.cancel();
    setState(() => _submitting = true);

    AttemptResult? result;
    try {
      result = await ref
          .read(repositoryProvider)
          .submitAssessmentAttempt(widget.session.attempt.id);
    } catch (_) {
      try {
        result = await ref
            .read(repositoryProvider)
            .getAttemptResult(widget.session.attempt.id);
      } catch (error) {
        if (!mounted) return;
        setState(() => _submitting = false);
        _autoSubmitting = false;
        if (!_tick!.isActive) {
          _tick = Timer.periodic(const Duration(seconds: 1), (_) {
            _updateRemaining();
            if (_remaining <= Duration.zero &&
                !_autoSubmitting &&
                !_submitting) {
              _autoSubmit();
            }
          });
        }
        showMessage(context, friendlyError(error), error: true);
        return;
      }
    }
    if (!mounted) return;
    final finished = result;
    if (timedOut) {
      showMessage(context, 'Time is up. Your saved answers were submitted.');
    }
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => AttemptResultScreen(
          result: finished,
          assessmentId: widget.assessmentId,
        ),
      ),
    );
  }

  Future<void> _confirmLeave() async {
    final leave = await showConfirmDialog(
      context,
      title: 'Leave the test?',
      message:
          'Your saved answers are kept, but the timer keeps running. You can resume until time runs out.',
      confirmLabel: 'Leave',
      destructive: true,
    );
    if (leave == true && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final scheme = Theme.of(context).colorScheme;
    final lowTime = _remaining.inMinutes < 1;
    final compact = MediaQuery.sizeOf(context).height < 560;
    final question = session.questions.isEmpty
        ? null
        : session.questions[_questionIndex];
    final selected = question == null
        ? const <String>{}
        : (_answers[question.id] ?? const <String>{});
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, __) {
        if (didPop) return;
        if (!_submitting) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(session.assessmentTitle, overflow: TextOverflow.ellipsis),
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                children: [
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 24,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Attempt ${session.attempt.attemptNumber}',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.labelMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$_answeredCount / ${session.questions.length} answered',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ],
                            ),
                            Semantics(
                              label: 'Time remaining $_timerText',
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Time left',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelMedium,
                                  ),
                                  Text(
                                    _timerText,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(
                                          color: lowTime
                                              ? scheme.error
                                              : scheme.onSurface,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _AssessmentProgress(
                          value: session.questions.isEmpty
                              ? 0
                              : _answeredCount / session.questions.length,
                          color: AppPalette.lavender,
                        ),
                      ],
                    ),
                  ),
                  if (session.questions.isNotEmpty && !compact)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (
                              var index = 0;
                              index < session.questions.length;
                              index++
                            ) ...[
                              if (index > 0)
                                SizedBox(
                                  width: 12,
                                  child: Divider(
                                    color:
                                        (_answers[session
                                                    .questions[index - 1]
                                                    .id]
                                                ?.isNotEmpty ??
                                            false)
                                        ? AppPalette.lavender
                                        : scheme.outlineVariant,
                                  ),
                                ),
                              Semantics(
                                selected: _questionIndex == index,
                                child: Tooltip(
                                  message:
                                      'Question ${index + 1}${(_answers[session.questions[index].id]?.isNotEmpty ?? false) ? ', answered' : ', unanswered'}',
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(48, 48),
                                      padding: const EdgeInsets.all(12),
                                      shape: const CircleBorder(),
                                      foregroundColor: _questionIndex == index
                                          ? AppPalette.ink
                                          : scheme.onSurface,
                                      backgroundColor: _questionIndex == index
                                          ? AppPalette.lavender
                                          : Colors.transparent,
                                      side: BorderSide(
                                        color:
                                            (_answers[session
                                                        .questions[index]
                                                        .id]
                                                    ?.isNotEmpty ??
                                                false)
                                            ? AppPalette.lavender
                                            : scheme.outlineVariant,
                                      ),
                                    ),
                                    onPressed: _submitting
                                        ? null
                                        : () => setState(
                                            () => _questionIndex = index,
                                          ),
                                    child: Text('${index + 1}'),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  Expanded(
                    child: ListView(
                      key: ValueKey(_questionIndex),
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      children: [
                        if (question != null)
                          Card(
                            margin: EdgeInsets.zero,
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 16,
                                    runSpacing: 8,
                                    children: [
                                      Text(
                                        'Question ${_questionIndex + 1} of ${session.questions.length}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                      ),
                                      Text(
                                        '${_num(question.marks)} mark${question.marks == 1 ? '' : 's'}',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.labelMedium,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    question.prompt,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    question.isMulti
                                        ? 'Select all that apply'
                                        : 'Select one answer',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                  ),
                                  const SizedBox(height: 16),
                                  for (final option in question.options)
                                    _OptionTile(
                                      text: option.text,
                                      selected: selected.contains(option.key),
                                      multi: question.isMulti,
                                      onTap: _submitting
                                          ? null
                                          : () => _toggle(question, option.key),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(height: 16),
                        const InfoRow(
                          icon: Icons.save_outlined,
                          text:
                              'Answers save automatically. You can revisit any question before submitting.',
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      border: Border(
                        top: BorderSide(color: scheme.outlineVariant),
                      ),
                    ),
                    child: Column(
                      children: [
                        if (session.questions.isNotEmpty) ...[
                          OverflowBar(
                            alignment: MainAxisAlignment.spaceBetween,
                            overflowAlignment: OverflowBarAlignment.end,
                            spacing: 16,
                            overflowSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _submitting || _questionIndex == 0
                                    ? null
                                    : () => setState(() => _questionIndex--),
                                icon: const Icon(
                                  Icons.arrow_back_rounded,
                                  size: 18,
                                ),
                                label: const Text('Previous'),
                              ),
                              OutlinedButton.icon(
                                onPressed:
                                    _submitting ||
                                        _questionIndex ==
                                            session.questions.length - 1
                                    ? null
                                    : () => setState(() => _questionIndex++),
                                icon: const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 18,
                                ),
                                label: const Text('Next'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],
                        LoadingButton(
                          label: 'Submit test',
                          icon: Icons.check_circle_outline,
                          loading: _submitting,
                          onPressed: _submitting ? null : () => _submit(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.text,
    required this.selected,
    required this.multi,
    this.onTap,
  });

  final String text;
  final bool selected;
  final bool multi;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = multi
        ? (selected ? Icons.check_box : Icons.check_box_outline_blank)
        : (selected
              ? Icons.radio_button_checked
              : Icons.radio_button_unchecked);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        selected: selected,
        child: Material(
          color: selected ? AppPalette.lavender : scheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: selected ? AppPalette.lavender : scheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    icon,
                    size: 24,
                    color: selected ? AppPalette.ink : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      text,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: selected ? AppPalette.ink : scheme.onSurface,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Student: result review
// ---------------------------------------------------------------------------

class AttemptResultScreen extends StatelessWidget {
  const AttemptResultScreen({
    super.key,
    required this.result,
    this.assessmentId,
  });

  final AttemptResult result;
  final String? assessmentId;

  @override
  Widget build(BuildContext context) {
    final attempt = result.attempt;
    final passed = result.passed;
    return Scaffold(
      appBar: AppBar(title: const Text('Test result')),
      body: _AssessmentPage(
        children: [
          Text(
            result.assessmentTitle,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 24),
          FeatureBanner(
            title:
                '${result.percent.toStringAsFixed(1)}% · ${passed ? 'Passed' : 'Not passed'}',
            subtitle:
                '${_num(attempt.score ?? 0)} of ${_num(attempt.maxScore ?? 0)} marks earned. Pass mark: ${result.passPercent.toStringAsFixed(0)}%.',
            color: passed ? AppPalette.yellow : AppPalette.coral,
            icon: passed
                ? Icons.workspace_premium_outlined
                : Icons.insights_outlined,
          ),
          const SizedBox(height: 16),
          _AssessmentMetrics(
            children: [
              MetricTile(
                label: 'Attempt',
                value: '#${attempt.attemptNumber}',
                icon: Icons.replay,
              ),
              MetricTile(
                label: 'Submitted',
                value: formatDateTime(attempt.submittedAt?.toLocal()),
                icon: Icons.schedule,
              ),
            ],
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: 'Score',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _AssessmentProgress(
                  value: result.percent / 100,
                  color: passed ? AppPalette.yellow : AppPalette.coral,
                ),
                const SizedBox(height: 8),
                Text(
                  '${result.questions.where((question) => question.isCorrect).length} correct · '
                  '${result.questions.where((question) => question.selectedKeys.isEmpty).length} unanswered · '
                  '${result.questions.length} questions',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
          if (assessmentId != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LeaderboardScreen(
                      assessmentId: assessmentId!,
                      title: result.assessmentTitle,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.leaderboard_outlined),
              label: const Text('View leaderboard'),
            ),
          ],
          const SizedBox(height: 32),
          const SectionHeading(
            title: 'Answer review',
            subtitle: 'Correct answers and your selections are marked below.',
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < result.questions.length; i++)
            _ResultQuestionCard(index: i + 1, question: result.questions[i]),
        ],
      ),
    );
  }
}

String _num(double value) =>
    value % 1 == 0 ? value.toStringAsFixed(0) : value.toStringAsFixed(2);

class _ResultQuestionCard extends StatelessWidget {
  const _ResultQuestionCard({required this.index, required this.question});

  final int index;
  final ResultQuestion question;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final correct = question.isCorrect;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 16,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Question $index',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                StatusChip(
                  label: correct
                      ? 'Correct'
                      : (question.selectedKeys.isEmpty
                            ? 'Unanswered'
                            : 'Incorrect'),
                  color: correct ? AppPalette.lavender : AppPalette.coral,
                ),
                Text(
                  '${_num(question.earned)} / ${_num(question.marks)} marks',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              question.prompt,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            for (final option in question.options)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: question.correctKeys.contains(option.key)
                      ? AppPalette.lavender.withValues(alpha: 0.14)
                      : (question.selectedKeys.contains(option.key)
                            ? AppPalette.coral.withValues(alpha: 0.14)
                            : scheme.surfaceContainerLow),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      question.correctKeys.contains(option.key)
                          ? Icons.check_circle_outline
                          : (question.selectedKeys.contains(option.key)
                                ? Icons.highlight_off
                                : Icons.circle_outlined),
                      size: 24,
                      color: question.correctKeys.contains(option.key)
                          ? AppPalette.lavender
                          : (question.selectedKeys.contains(option.key)
                                ? AppPalette.coral
                                : scheme.onSurfaceVariant),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            option.text,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                          if (question.correctKeys.contains(option.key) ||
                              question.selectedKeys.contains(option.key)) ...[
                            const SizedBox(height: 4),
                            Text(
                              [
                                if (question.correctKeys.contains(option.key))
                                  'Correct answer',
                                if (question.selectedKeys.contains(option.key))
                                  'Your selection',
                              ].join(' · '),
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(
              question.selectedKeys.isEmpty
                  ? 'You did not answer this question.'
                  : 'Your answer: ${question.selectedKeys.map(question.optionText).join('; ')}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            if ((question.explanation ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 16),
              Text(
                'Why this answer',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Text(
                question.explanation!.trim(),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Student: leaderboard
// ---------------------------------------------------------------------------

class LeaderboardScreen extends ConsumerWidget {
  const LeaderboardScreen({super.key, required this.assessmentId, this.title});

  final String assessmentId;
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          title == null ? 'Leaderboard' : '$title leaderboard',
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: AsyncView<LeaderboardResult>(
        loader: () =>
            ref.read(repositoryProvider).getAssessmentLeaderboard(assessmentId),
        builder: (context, data, reload) {
          if (!data.available) {
            return EmptyView(
              icon: Icons.hourglass_top,
              title: 'Leaderboard not open yet',
              message: data.opensAt == null
                  ? 'Rankings appear after the test closes.'
                  : 'Rankings appear after the test window closes on ${dateTimeLabel(data.opensAt)}.',
            );
          }
          if (data.items.isEmpty) {
            return const EmptyView(
              icon: Icons.leaderboard_outlined,
              title: 'No attempts yet',
              message: 'Rankings will appear once students submit this test.',
            );
          }
          return RefreshIndicator(
            onRefresh: reload,
            child: _AssessmentPage(
              children: [
                Text(
                  title ?? 'Leaderboard',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  '${data.items.length} ranked students · Best score per student',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 24),
                if (data.myRank != null) ...[
                  FeatureBanner(
                    title: 'Your rank: #${data.myRank}',
                    subtitle:
                        'Personal best: ${data.myPercent == null ? '—' : '${data.myPercent!.toStringAsFixed(1)}%'}',
                    icon: Icons.emoji_events_outlined,
                    color: AppPalette.yellow,
                  ),
                  const SizedBox(height: 24),
                ],
                const SectionHeading(
                  title: 'The leaderboard',
                  subtitle: 'Best performance from each student',
                ),
                const SizedBox(height: 16),
                for (final entry in data.items)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            backgroundColor: entry.rank == 1
                                ? AppPalette.yellow
                                : entry.rank == 2
                                ? AppPalette.lavender
                                : entry.rank == 3
                                ? AppPalette.coral
                                : Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainerHighest,
                            foregroundColor: entry.rank <= 3
                                ? AppPalette.ink
                                : Theme.of(context).colorScheme.onSurface,
                            child: Text(
                              '#${entry.rank}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry.studentName,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                if (entry.submittedAt != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Submitted ${formatDateTime(entry.submittedAt!.toLocal())}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Text(
                                  '${entry.percent.toStringAsFixed(1)}%',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.headlineSmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Admin: assessments list + editor
// ---------------------------------------------------------------------------

class AssessmentsAdminScreen extends ConsumerWidget {
  const AssessmentsAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mock tests')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.white,
        foregroundColor: AppPalette.ink,
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const AssessmentEditorScreen(),
            ),
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('New test'),
      ),
      body: AsyncView<List<AdminAssessment>>(
        loader: () => ref.read(repositoryProvider).adminListAssessments(),
        builder: (context, items, reload) {
          if (items.isEmpty) {
            return const EmptyView(
              icon: Icons.quiz_outlined,
              title: 'No tests yet',
              message:
                  'Create a mock test, add questions with answer keys, then publish it for students.',
            );
          }
          return RefreshIndicator(
            onRefresh: reload,
            child: _AssessmentPage(
              bottomPadding: 112,
              children: [
                Text(
                  'Assessments',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Manage tests, question sets and publishing windows.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 24),
                _AssessmentMetrics(
                  children: [
                    MetricTile(
                      label: 'Assessments',
                      value: '${items.length}',
                      icon: Icons.quiz_outlined,
                    ),
                    MetricTile(
                      label: 'Published',
                      value:
                          '${items.where((a) => a.status == 'published').length}',
                      icon: Icons.public_outlined,
                    ),
                    MetricTile(
                      label: 'Student attempts',
                      value:
                          '${items.fold<int>(0, (total, a) => total + a.attemptCount)}',
                      icon: Icons.people_outline,
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                const SectionHeading(
                  title: 'Your assessment library',
                  subtitle:
                      'Open an assessment to manage details and questions.',
                ),
                const SizedBox(height: 16),
                for (final a in items)
                  Card(
                    margin: const EdgeInsets.only(bottom: 16),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                AssessmentEditorScreen(assessmentId: a.id),
                          ),
                        );
                        await reload();
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            StatusChip(
                              label: a.status,
                              color: a.status == 'published'
                                  ? Theme.of(context).colorScheme.primary
                                  : (a.status == 'closed'
                                        ? Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant
                                        : const Color(0xFFD97706)),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              a.title,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 16,
                              runSpacing: 8,
                              children: [
                                _Meta(
                                  icon: Icons.help_outline,
                                  text: '${a.questionCount} questions',
                                ),
                                _Meta(
                                  icon: Icons.stars_outlined,
                                  text: '${_num(a.totalMarks)} marks',
                                ),
                                _Meta(
                                  icon: Icons.timer_outlined,
                                  text: '${a.durationMinutes} min',
                                ),
                                _Meta(
                                  icon: Icons.people_outline,
                                  text: '${a.attemptCount} attempts',
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Manage assessment',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelLarge,
                                  ),
                                ),
                                Icon(
                                  Icons.arrow_forward_rounded,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class AssessmentEditorScreen extends ConsumerStatefulWidget {
  const AssessmentEditorScreen({super.key, this.assessmentId});

  final String? assessmentId;

  @override
  ConsumerState<AssessmentEditorScreen> createState() =>
      _AssessmentEditorScreenState();
}

class _AssessmentEditorScreenState
    extends ConsumerState<AssessmentEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _instructions = TextEditingController();
  final _duration = TextEditingController(text: '30');
  final _passPercent = TextEditingController(text: '40');
  final _maxAttempts = TextEditingController(text: '1');

  String? _assessmentId;
  String _status = 'draft';
  DateTime? _startsAt;
  DateTime? _endsAt;
  List<AssessmentQuestion> _questions = const [];
  bool _hasAttempts = false;
  bool _loading = false;
  bool _saving = false;
  Object? _loadError;

  @override
  void initState() {
    super.initState();
    _assessmentId = widget.assessmentId;
    if (_assessmentId != null) {
      _load();
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _instructions.dispose();
    _duration.dispose();
    _passPercent.dispose();
    _maxAttempts.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = _assessmentId;
    if (id == null) return;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final detail = await ref.read(repositoryProvider).adminGetAssessment(id);
      if (!mounted) return;
      final a = detail.assessment;
      _title.text = a.title;
      _description.text = a.description;
      _instructions.text = a.instructions ?? '';
      _duration.text = '${a.durationMinutes}';
      _passPercent.text = a.passPercent % 1 == 0
          ? a.passPercent.toStringAsFixed(0)
          : a.passPercent.toStringAsFixed(2);
      _maxAttempts.text = '${a.maxAttempts}';
      setState(() {
        _status = a.status;
        _startsAt = a.startsAt?.toLocal();
        _endsAt = a.endsAt?.toLocal();
        _questions = detail.questions;
        _hasAttempts = detail.hasAttempts;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = error;
      });
    }
  }

  Future<void> _save({String? status}) async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final duration = int.tryParse(_duration.text.trim()) ?? 0;
    final pass = double.tryParse(_passPercent.text.trim()) ?? -1;
    final attempts = int.tryParse(_maxAttempts.text.trim()) ?? 0;
    if (duration < 1 || duration > 240) {
      showMessage(
        context,
        'Duration must be between 1 and 240 minutes.',
        error: true,
      );
      return;
    }
    if (pass < 0 || pass > 100) {
      showMessage(
        context,
        'Pass percent must be between 0 and 100.',
        error: true,
      );
      return;
    }
    if (attempts < 1 || attempts > 10) {
      showMessage(
        context,
        'Max attempts must be between 1 and 10.',
        error: true,
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final saved = await ref
          .read(repositoryProvider)
          .adminSaveAssessment(
            assessmentId: _assessmentId,
            title: _title.text,
            description: _description.text,
            instructions: _instructions.text,
            durationMinutes: duration,
            passPercent: pass,
            maxAttempts: attempts,
            startsAt: _startsAt,
            endsAt: _endsAt,
            status: status ?? _status,
          );
      if (!mounted) return;
      _assessmentId = saved.id;
      setState(() {
        _status = saved.status;
        _saving = false;
      });
      showMessage(context, 'Test saved (${saved.status}).');
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showMessage(context, friendlyError(error), error: true);
    }
  }

  Future<void> _addQuestion() async {
    final id = _assessmentId;
    if (id == null) return;
    final saved = await showDialog<AssessmentQuestion>(
      context: context,
      builder: (_) => _QuestionEditorDialog(
        assessmentId: id,
        nextPosition: _questions.isEmpty ? 1 : _questions.last.position + 1,
      ),
    );
    if (saved != null && mounted) {
      await _load();
    }
  }

  Future<void> _editQuestion(AssessmentQuestion question) async {
    final id = _assessmentId;
    if (id == null) return;
    final saved = await showDialog<AssessmentQuestion>(
      context: context,
      builder: (_) => _QuestionEditorDialog(
        assessmentId: id,
        nextPosition: question.position,
        existing: question,
      ),
    );
    if (saved != null && mounted) {
      await _load();
    }
  }

  Future<void> _deleteQuestion(AssessmentQuestion question) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Delete question?',
      message: 'This removes the question from the test.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(repositoryProvider).adminDeleteQuestion(question.id);
      if (!mounted) return;
      showMessage(context, 'Question deleted.');
      await _load();
    } catch (error) {
      if (mounted) showMessage(context, friendlyError(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNew = _assessmentId == null;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(isNew ? 'New test' : 'Edit test')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? ErrorView(error: _loadError!, onRetry: _load)
          : Form(
              key: _formKey,
              child: _AssessmentPage(
                maxWidth: 760,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        isNew ? 'New assessment' : 'Assessment settings',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      _AssessmentCapsule(
                        label: _status,
                        color: _status == 'published'
                            ? AppPalette.lavender
                            : scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  SectionCard(
                    title: 'Assessment details',
                    child: Column(
                      children: [
                        TextFormField(
                          controller: _title,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Title',
                            prefixIcon: Icon(Icons.title),
                          ),
                          validator: (v) {
                            final t = (v ?? '').trim();
                            if (t.length < 2 || t.length > 140) {
                              return 'Title must be 2 to 140 characters.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _description,
                          minLines: 2,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            labelText: 'Description',
                            alignLabelWithHint: true,
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _instructions,
                          minLines: 2,
                          maxLines: 5,
                          decoration: const InputDecoration(
                            labelText: 'Instructions (optional)',
                            alignLabelWithHint: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  SectionCard(
                    title: 'Timing & scoring',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextFormField(
                          controller: _duration,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Duration (minutes)',
                            prefixIcon: Icon(Icons.timer_outlined),
                            helperText: 'Between 1 and 240 minutes',
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _passPercent,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Pass percent',
                            prefixIcon: Icon(Icons.workspace_premium_outlined),
                            suffixText: '%',
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _maxAttempts,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Max attempts',
                            prefixIcon: Icon(Icons.replay),
                            helperText: 'Between 1 and 10 attempts per student',
                          ),
                        ),
                        if (_hasAttempts) ...[
                          const SizedBox(height: 16),
                          _Banner(
                            icon: Icons.lock_outline,
                            color: scheme.onSurfaceVariant,
                            text:
                                'Students have attempted this test, so questions and scoring settings are locked.',
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  SectionCard(
                    title: 'Availability window',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dates are optional. Set a window when this assessment should open and close.',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 16),
                        _DateTimeField(
                          label: 'Opens at (optional)',
                          value: _startsAt,
                          onPick: () async {
                            final picked = await pickDateTime(
                              context,
                              initial: _startsAt,
                            );
                            if (picked != null) {
                              setState(() => _startsAt = picked);
                            }
                          },
                          onClear: () => setState(() => _startsAt = null),
                        ),
                        const SizedBox(height: 16),
                        _DateTimeField(
                          label: 'Closes at (optional)',
                          value: _endsAt,
                          onPick: () async {
                            final picked = await pickDateTime(
                              context,
                              initial: _endsAt,
                            );
                            if (picked != null) {
                              setState(() => _endsAt = picked);
                            }
                          },
                          onClear: () => setState(() => _endsAt = null),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  SectionCard(
                    title: 'Questions (${_questions.length})',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (isNew)
                          const InfoRow(
                            icon: Icons.save_outlined,
                            text:
                                'Save the test first, then add your questions and answer keys.',
                          )
                        else if (_questions.isEmpty)
                          const InfoRow(
                            icon: Icons.quiz_outlined,
                            text:
                                'No questions yet. Add at least one before publishing.',
                          )
                        else
                          for (var i = 0; i < _questions.length; i++)
                            Container(
                              margin: const EdgeInsets.only(bottom: 16),
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(24),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Question ${i + 1}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    _questions[i].prompt,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '${_questions[i].kind == 'multi' ? 'Multi-select' : 'Single choice'} · ${_num(_questions[i].marks)} marks',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Answer key: ${_questions[i].correctKeys.join(', ').toUpperCase()}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      TextButton.icon(
                                        onPressed: _hasAttempts
                                            ? null
                                            : () =>
                                                  _editQuestion(_questions[i]),
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 18,
                                        ),
                                        label: const Text('Edit'),
                                      ),
                                      TextButton.icon(
                                        onPressed: _hasAttempts
                                            ? null
                                            : () => _deleteQuestion(
                                                _questions[i],
                                              ),
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 18,
                                        ),
                                        label: const Text('Delete'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                          onPressed: (isNew || _hasAttempts)
                              ? null
                              : _addQuestion,
                          icon: const Icon(Icons.add),
                          label: const Text('Add question'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  SectionCard(
                    title: 'Save & publish',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Current status',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            StatusChip(
                              label: _status,
                              color: _status == 'published'
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                            if (_saving)
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Save a draft to keep building, or publish when your assessment is ready.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _save(status: 'published'),
                          icon: const Icon(Icons.publish_outlined),
                          label: const Text('Publish'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _save(status: 'draft'),
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('Save as draft'),
                        ),
                        if (!isNew) ...[
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _saving
                                ? null
                                : () => _save(status: 'closed'),
                            child: const Text('Close test'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _DateTimeField extends StatelessWidget {
  const _DateTimeField({
    required this.label,
    required this.value,
    required this.onPick,
    required this.onClear,
  });

  final String label;
  final DateTime? value;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: onPick,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.event_outlined, color: scheme.primary),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            value == null
                                ? 'Not set · tap to choose'
                                : dateTimeLabel(value),
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (value != null)
            IconButton(
              tooltip: 'Clear $label',
              onPressed: onClear,
              icon: const Icon(Icons.close, size: 20),
            ),
        ],
      ),
    );
  }
}

class _QuestionEditorDialog extends ConsumerStatefulWidget {
  const _QuestionEditorDialog({
    required this.assessmentId,
    required this.nextPosition,
    this.existing,
  });

  final String assessmentId;
  final int nextPosition;
  final AssessmentQuestion? existing;

  @override
  ConsumerState<_QuestionEditorDialog> createState() =>
      _QuestionEditorDialogState();
}

class _QuestionEditorDialogState extends ConsumerState<_QuestionEditorDialog> {
  static const _letters = 'abcdef';

  final _prompt = TextEditingController();
  final _marks = TextEditingController(text: '1');
  final _explanation = TextEditingController();
  final List<TextEditingController> _options = [];
  final Set<int> _correct = {};
  String _kind = 'single';
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _prompt.text = e.prompt;
      _marks.text = _num(e.marks);
      _explanation.text = e.explanation ?? '';
      _kind = e.kind;
      for (final option in e.options) {
        _options.add(TextEditingController(text: option.text));
      }
      for (var i = 0; i < e.options.length; i++) {
        if (e.correctKeys.contains(e.options[i].key)) _correct.add(i);
      }
    }
    while (_options.length < 2) {
      _options.add(TextEditingController());
    }
  }

  @override
  void dispose() {
    _prompt.dispose();
    _marks.dispose();
    _explanation.dispose();
    for (final c in _options) {
      c.dispose();
    }
    super.dispose();
  }

  void _setCorrect(int index) {
    setState(() {
      if (_kind == 'single') {
        _correct
          ..clear()
          ..add(index);
      } else {
        if (_correct.contains(index)) {
          _correct.remove(index);
        } else {
          _correct.add(index);
        }
      }
    });
  }

  void _addOption() {
    if (_options.length >= 6) return;
    setState(() => _options.add(TextEditingController()));
  }

  void _removeOption(int index) {
    if (_options.length <= 2) return;
    setState(() {
      _options.removeAt(index).dispose();
      final next = <int>{};
      for (final c in _correct) {
        if (c < index) {
          next.add(c);
        } else if (c > index) {
          next.add(c - 1);
        }
      }
      _correct
        ..clear()
        ..addAll(next);
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final prompt = _prompt.text.trim();
    final marks = double.tryParse(_marks.text.trim());
    if (prompt.length < 2) {
      setState(() => _error = 'Enter a question prompt.');
      return;
    }
    if (marks == null || marks <= 0 || marks > 100) {
      setState(() => _error = 'Marks must be between 0 and 100.');
      return;
    }
    final options = <QuestionOption>[];
    for (var i = 0; i < _options.length; i++) {
      final text = _options[i].text.trim();
      if (text.isEmpty) {
        setState(
          () => _error = 'Fill in every option or remove the empty one.',
        );
        return;
      }
      options.add(QuestionOption(key: _letters[i], text: text));
    }
    if (_correct.isEmpty) {
      setState(() => _error = 'Mark at least one correct option.');
      return;
    }
    if (_kind == 'single' && _correct.length != 1) {
      setState(
        () => _error =
            'A single-choice question needs exactly one correct option.',
      );
      return;
    }
    final keys = (_correct.toList()..sort()).map((i) => _letters[i]).toList();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await ref
          .read(repositoryProvider)
          .adminSaveQuestion(
            questionId: widget.existing?.id,
            assessmentId: widget.assessmentId,
            position: widget.nextPosition,
            prompt: prompt,
            kind: _kind,
            marks: marks,
            options: options,
            correctKeys: keys,
            explanation: _explanation.text,
          );
      if (!mounted) return;
      Navigator.of(context).pop(saved);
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
      insetPadding: const EdgeInsets.all(16),
      scrollable: true,
      title: Text(widget.existing == null ? 'New question' : 'Edit question'),
      content: SizedBox(
        width: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Write the prompt, add your options, and mark the answer key.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _prompt,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Question prompt',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 16),
            InputDecorator(
              decoration: const InputDecoration(labelText: 'Question type'),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _kind,
                  isExpanded: true,
                  isDense: true,
                  items: const [
                    DropdownMenuItem(
                      value: 'single',
                      child: Text('Single choice'),
                    ),
                    DropdownMenuItem(
                      value: 'multi',
                      child: Text('Multi-select'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _kind = value;
                      if (_kind == 'single' && _correct.length > 1) {
                        final keep = _correct.first;
                        _correct
                          ..clear()
                          ..add(keep);
                      }
                    });
                  },
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _marks,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Marks',
                prefixIcon: Icon(Icons.stars_outlined),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Options & answer key',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              _kind == 'single'
                  ? 'Mark one correct answer.'
                  : 'Mark every correct answer.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < _options.length; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _correct.contains(i)
                      ? AppPalette.lavender.withValues(alpha: 0.14)
                      : scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: _correct.contains(i)
                        ? AppPalette.lavender
                        : scheme.outlineVariant,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _options[i],
                      minLines: 1,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: 'Option ${_letters[i].toUpperCase()}',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: () => _setCorrect(i),
                          icon: Icon(
                            _kind == 'single'
                                ? (_correct.contains(i)
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_unchecked)
                                : (_correct.contains(i)
                                      ? Icons.check_box
                                      : Icons.check_box_outline_blank),
                            size: 20,
                          ),
                          label: Text(
                            _correct.contains(i)
                                ? 'Correct answer'
                                : 'Mark correct',
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove option ${_letters[i].toUpperCase()}',
                          onPressed: _options.length <= 2
                              ? null
                              : () => _removeOption(i),
                          icon: const Icon(
                            Icons.remove_circle_outline,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            if (_options.length < 6)
              OutlinedButton.icon(
                onPressed: _addOption,
                icon: const Icon(Icons.add),
                label: const Text('Add option'),
              ),
            const SizedBox(height: 24),
            TextField(
              controller: _explanation,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Explanation (optional)',
                helperText: 'Shown to students after scoring',
                alignLabelWithHint: true,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              _Banner(
                icon: Icons.error_outline,
                color: scheme.error,
                text: _error!,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save question'),
        ),
      ],
    );
  }
}
