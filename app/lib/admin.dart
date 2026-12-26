import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'assessments.dart';
import 'core.dart';
import 'date_pickers.dart';
import 'interviews.dart';
import 'models.dart';
import 'models_extra.dart';
import 'notifications.dart';
import 'offers_certificates.dart';
import 'repository.dart';
import 'widgets.dart';
import 'ui.dart';

class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({super.key, required this.bootstrap});

  final Bootstrap bootstrap;

  @override
  ConsumerState<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends ConsumerState<AdminShell> {
  Future<void> _signOut() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Sign out?',
      message: 'You will need to sign in again to view the dashboard.',
      confirmLabel: 'Sign out',
    );
    if (!confirmed) return;
    try {
      await ref.read(repositoryProvider).signOut();
    } catch (error) {
      if (!mounted) return;
      showMessage(context, friendlyError(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(repositoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Operations'),
        titleTextStyle: Theme.of(context).textTheme.headlineLarge,
        actions: [
          const _CircleAction(child: NotificationBell()),
          _CircleAction(
            child: IconButton(
              tooltip: 'Sign out',
              icon: const Icon(Icons.logout_rounded),
              onPressed: _signOut,
            ),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        child: AsyncView<AdminDashboard>(
          loader: repo.getAdminDashboard,
          builder: (context, dashboard, reload) {
            return RefreshIndicator(
              onRefresh: reload,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  _AdminContent(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Hello, ${widget.bootstrap.profile.displayName}',
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                          ),
                          _CircleAction(
                            child: IconButton(
                              tooltip: 'Refresh overview',
                              onPressed: reload,
                              icon: const Icon(Icons.refresh_rounded),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      _PlatformSummary(counts: dashboard.counts),
                      const SizedBox(height: 24),
                      const _AdminOperationsCard(),
                      const SizedBox(height: 32),
                      _AdminColumns(
                        children: [
                          _StatusBreakdown(counts: dashboard.counts),
                          Column(
                            children: [
                              _RecentCompanies(
                                companies: dashboard.recentCompanies,
                              ),
                              const SizedBox(height: 24),
                              _RecentInternships(
                                internships: dashboard.recentInternships,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AdminContent extends StatelessWidget {
  const _AdminContent({
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(20, 16, 20, 32),
  });

  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _AdminColumns extends StatelessWidget {
  const _AdminColumns({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 800;
        final width = wide
            ? (constraints.maxWidth - 16) / 2
            : constraints.maxWidth;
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

class _CircleAction extends StatelessWidget {
  const _CircleAction({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: child,
    );
  }
}

class _PlatformSummary extends StatelessWidget {
  const _PlatformSummary({required this.counts});

  final AdminCounts counts;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Platform now', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 16),
          _SummaryLine(label: 'Students', value: '${counts.students}'),
          _SummaryLine(label: 'Recruiters', value: '${counts.recruiters}'),
          _SummaryLine(label: 'Administrators', value: '${counts.admins}'),
          const Divider(height: 24),
          _SummaryLine(label: 'Companies', value: '${counts.companies}'),
          _SummaryLine(
            label: 'Published internships',
            value: '${counts.publishedInternships}',
          ),
          _SummaryLine(
            label: 'Draft internships',
            value: '${counts.draftInternships}',
          ),
          _SummaryLine(label: 'Applications', value: '${counts.applications}'),
        ],
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Text(value, style: theme.textTheme.titleMedium),
        ],
      ),
    );
  }
}

class _TimelineEvent extends StatelessWidget {
  const _TimelineEvent({
    required this.title,
    required this.subtitle,
    this.pending = false,
    this.last = false,
  });

  final String title;
  final String subtitle;
  final bool pending;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      children: [
        if (!last)
          Positioned(
            left: 5,
            top: 16,
            bottom: 0,
            child: ColoredBox(
              color: theme.colorScheme.outlineVariant,
              child: const SizedBox(width: 1),
            ),
          ),
        Padding(
          padding: EdgeInsets.only(bottom: last ? 0 : 24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: pending ? null : AppPalette.lavender,
                    border: Border.all(color: AppPalette.lavender, width: 2),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.bodyLarge),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReviewProgress extends StatelessWidget {
  const _ReviewProgress({
    required this.submitted,
    required this.date,
    this.pending = 'Decision pending',
  });

  final String submitted;
  final DateTime? date;
  final String pending;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TimelineEvent(title: submitted, subtitle: dateTimeLabel(date)),
        _TimelineEvent(
          title: pending,
          subtitle: 'Awaiting administrator review',
          pending: true,
          last: true,
        ),
      ],
    );
  }
}

class _AdminRecordHeader extends StatelessWidget {
  const _AdminRecordHeader({
    required this.title,
    required this.icon,
    this.subtitle,
    this.status,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Widget? status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: const BoxDecoration(
            color: Color(0xFFF8F7F2),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: AppPalette.ink, size: 24),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (status != null) ...[const SizedBox(height: 8), status!],
            ],
          ),
        ),
      ],
    );
  }
}

const _statusOrder = <String>[
  'submitted',
  'under_review',
  'shortlisted',
  'interview_scheduled',
  'selected',
  'offer_sent',
  'rejected',
  'withdrawn',
];

class _StatusBreakdown extends StatelessWidget {
  const _StatusBreakdown({required this.counts});

  final AdminCounts counts;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = counts.applicationsByStatus.entries.toList();
    entries.sort((a, b) {
      final ai = _statusOrder.indexOf(a.key);
      final bi = _statusOrder.indexOf(b.key);
      if (ai == -1 && bi == -1) return a.key.compareTo(b.key);
      if (ai == -1) return 1;
      if (bi == -1) return -1;
      return ai.compareTo(bi);
    });
    return SectionCard(
      title: 'Application stages',
      child: entries.isEmpty
          ? const EmptyView(
              icon: Icons.account_tree_outlined,
              title: 'No applications yet',
              message: 'Application stages will appear as students apply.',
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    '${counts.applications} applications across the platform',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                for (final entry in entries)
                  _SummaryLine(
                    label: applicationStatusLabel(entry.key),
                    value: '${entry.value}',
                  ),
              ],
            ),
    );
  }
}

class _RecentCompanies extends StatelessWidget {
  const _RecentCompanies({required this.companies});

  final List<AdminCompany> companies;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'New company activity',
      child: companies.isEmpty
          ? const EmptyView(
              icon: Icons.business_outlined,
              title: 'No companies yet',
              message: 'New employers will appear here when they join.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final company in companies) ...[
                  _AdminRecordHeader(
                    title: company.name,
                    icon: Icons.business_outlined,
                    subtitle: [
                      if (company.sector != null) company.sector!,
                      if (company.location != null) company.location!,
                      'Joined ${formatDate(company.createdAt)}',
                    ].join(' · '),
                    status: StatusChip(
                      label: verificationLabel(company.verificationStatus),
                      color: statusColor(company.verificationStatus),
                    ),
                  ),
                  if (company != companies.last)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Divider(),
                    ),
                ],
              ],
            ),
    );
  }
}

class _RecentInternships extends StatelessWidget {
  const _RecentInternships({required this.internships});

  final List<AdminInternship> internships;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'Latest opportunities',
      child: internships.isEmpty
          ? const EmptyView(
              icon: Icons.work_outline_rounded,
              title: 'No internships yet',
              message: 'Recently created opportunities will appear here.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final internship in internships) ...[
                  _AdminRecordHeader(
                    title: internship.title,
                    icon: Icons.work_outline_rounded,
                    subtitle: internship.companyName,
                    status: StatusChip(
                      label: internshipStatusLabel(internship.status),
                      color: statusColor(internship.status),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    internship.applicationDeadline == null
                        ? 'No application deadline'
                        : 'Deadline ${formatDate(internship.applicationDeadline)} · ${formatDeadline(internship.applicationDeadline)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (internship != internships.last)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Divider(),
                    ),
                ],
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Admin operations hub
// ---------------------------------------------------------------------------

class _AdminOperationsCard extends StatelessWidget {
  const _AdminOperationsCard();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeading(title: 'Your workspaces'),
        const SizedBox(height: 16),
        _AdminColumns(
          children: [
            _OperationCard(
              icon: Icons.verified_user_outlined,
              title: 'Review queue',
              description: 'Education proofs, employers and reported listings.',
              action: 'Review requests',
              color: AppPalette.lavender,
              destination: const _AdminTrustScreen(),
            ),
            _OperationCard(
              icon: Icons.quiz_outlined,
              title: 'Assessments',
              description: 'Tests, questions and student attempts.',
              action: 'Manage assessments',
              color: AppPalette.yellow,
              destination: const AssessmentsAdminScreen(),
            ),
            _OperationCard(
              icon: Icons.event_available_outlined,
              title: 'Mock interviews',
              description: 'Practice slots and availability.',
              action: 'Manage availability',
              color: AppPalette.coral,
              destination: const AdminInterviewSlotsScreen(),
            ),
            _OperationCard(
              icon: Icons.workspace_premium_outlined,
              title: 'Certificates',
              description: 'Issued credentials and revocation.',
              action: 'Review certificates',
              destination: const AdminCertificatesScreen(),
            ),
            _OperationCard(
              icon: Icons.history_rounded,
              title: 'Audit log',
              description: 'Recorded decisions and system activity.',
              action: 'Explore activity',
              destination: const _AdminAuditScreen(),
            ),
          ],
        ),
      ],
    );
  }
}

class _OperationCard extends StatelessWidget {
  const _OperationCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.action,
    required this.destination,
    this.color,
  });

  final IconData icon;
  final String title;
  final String description;
  final String action;
  final Widget destination;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final content = Builder(
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const SizedBox(width: 8),
              Icon(icon),
            ],
          ),
          const SizedBox(height: 8),
          Text(description),
          const SizedBox(height: 24),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => destination)),
              icon: const Icon(Icons.arrow_forward_rounded),
              label: Text(action),
            ),
          ),
        ],
      ),
    );
    return color == null
        ? SectionCard(child: content)
        : AccentCard(color: color, child: content);
  }
}

// ---------------------------------------------------------------------------
// Verification & moderation
// ---------------------------------------------------------------------------

class _AdminTrustScreen extends ConsumerStatefulWidget {
  const _AdminTrustScreen();

  @override
  ConsumerState<_AdminTrustScreen> createState() => _AdminTrustScreenState();
}

class _AdminTrustScreenState extends ConsumerState<_AdminTrustScreen> {
  int _reloadKey = 0;
  bool _busy = false;
  int _queue = 0;

  void _reload() => setState(() => _reloadKey++);

  Future<void> _run(Future<void> Function() action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      showMessage(context, success);
      _reload();
    } catch (error) {
      if (mounted) showMessage(context, friendlyError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askNote({
    required String title,
    String? hint,
    bool required = false,
  }) async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: SizedBox(
          width: 480,
          child: Form(
            key: formKey,
            child: TextFormField(
              controller: controller,
              minLines: 3,
              maxLines: 6,
              autofocus: true,
              validator: (value) => required && (value ?? '').trim().isEmpty
                  ? 'Enter a reason before continuing.'
                  : null,
              decoration: InputDecoration(
                labelText: required ? 'Decision reason' : 'Review note',
                helperText: required
                    ? 'A reason is required for this action.'
                    : 'Optional',
                hintText: hint,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.of(ctx).pop(controller.text.trim());
            },
            child: const Text('Confirm decision'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _viewProof(String? path) async {
    if (path == null || path.isEmpty) {
      showMessage(context, 'No proof file was uploaded.', error: true);
      return;
    }
    try {
      final url = await ref.read(repositoryProvider).proofSignedUrl(path);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Education proof'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Copy this private, temporary link into your browser to inspect the uploaded evidence.',
                  ),
                  const SizedBox(height: 16),
                  SelectableText(url),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) showMessage(context, friendlyError(error), error: true);
    }
  }

  Future<void> _reviewEducation(PendingEducation item, bool approve) async {
    String? note;
    if (!approve) {
      note = await _askNote(
        title: 'Reject education proof',
        hint: 'Tell the student what to fix or upload instead.',
        required: true,
      );
      if (note == null) return;
    }
    await _run(
      () => ref
          .read(repositoryProvider)
          .reviewEducationProof(
            educationId: item.education.id,
            approve: approve,
            note: note,
          ),
      approve ? 'Education verified.' : 'Education proof rejected.',
    );
  }

  Future<void> _reviewCompany(PendingCompany company, bool approve) async {
    String? note;
    if (!approve) {
      note = await _askNote(
        title: 'Reject company verification',
        hint: 'Explain what the company needs to correct.',
        required: true,
      );
      if (note == null) return;
    }
    await _run(
      () => ref
          .read(repositoryProvider)
          .reviewCompanyVerification(
            companyId: company.id,
            approve: approve,
            note: note,
          ),
      approve ? 'Company verified.' : 'Company verification rejected.',
    );
  }

  Future<void> _moderateReport(PendingReport report, String action) async {
    if (action == 'dismiss') {
      await _run(
        () => ref
            .read(repositoryProvider)
            .resolveReport(reportId: report.id, status: 'dismissed'),
        'Report dismissed.',
      );
      return;
    }
    final reason = await _askNote(
      title: action == 'remove'
          ? 'Remove internship listing'
          : 'Pause internship listing',
      hint: 'Reason shown in the audit log.',
      required: true,
    );
    if (reason == null || !mounted) return;
    await _run(() async {
      final repo = ref.read(repositoryProvider);
      await repo.moderateInternship(
        internshipId: report.internshipId,
        action: action,
        reason: reason,
      );
      await repo.resolveReport(
        reportId: report.id,
        status: 'resolved',
        note: reason,
      );
    }, action == 'remove' ? 'Internship removed.' : 'Internship paused.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reviews'),
        titleTextStyle: theme.textTheme.headlineLarge,
        leading: _CircleAction(
          child: IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
        ),
      ),
      body: SafeArea(
        child: AsyncView<PendingVerifications>(
          key: ValueKey('trust-$_reloadKey'),
          loader: () => ref.read(repositoryProvider).listPendingVerifications(),
          builder: (context, pending, reload) {
            final empty =
                pending.educations.isEmpty &&
                pending.companies.isEmpty &&
                pending.reports.isEmpty;
            return RefreshIndicator(
              onRefresh: reload,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  _AdminContent(
                    children: [
                      Text('Review queue', style: theme.textTheme.titleLarge),
                      const SizedBox(height: 8),
                      Text(
                        'Inspect the evidence before deciding. Rejections require a reason.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final filter in [
                            'All (${pending.educations.length + pending.companies.length + pending.reports.length})',
                            'Education (${pending.educations.length})',
                            'Companies (${pending.companies.length})',
                            'Reports (${pending.reports.length})',
                          ].asMap().entries)
                            ChoiceChip(
                              label: Text(filter.value),
                              selected: _queue == filter.key,
                              onSelected: (_) =>
                                  setState(() => _queue = filter.key),
                            ),
                        ],
                      ),
                      if (_busy) ...[
                        const SizedBox(height: 16),
                        const LinearProgressIndicator(
                          semanticsLabel: 'Saving review decision',
                        ),
                      ],
                      const SizedBox(height: 32),
                      if (empty)
                        const EmptyView(
                          icon: Icons.task_alt_rounded,
                          title: 'All caught up',
                          message:
                              'There are no education proofs, company requests or reports waiting for review. Pull down to refresh.',
                        ),
                      if (!empty &&
                          ((_queue == 1 && pending.educations.isEmpty) ||
                              (_queue == 2 && pending.companies.isEmpty) ||
                              (_queue == 3 && pending.reports.isEmpty)))
                        const EmptyView(
                          icon: Icons.inbox_outlined,
                          title: 'This queue is clear',
                          message:
                              'Choose another category to continue reviewing requests.',
                        ),
                      if ((_queue == 0 || _queue == 1) &&
                          pending.educations.isNotEmpty) ...[
                        SectionHeading(
                          title: 'Education evidence',
                          subtitle:
                              '${pending.educations.length} awaiting review',
                        ),
                        const SizedBox(height: 16),
                        for (final item in pending.educations) ...[
                          SectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _AdminRecordHeader(
                                  title: item.studentName.isEmpty
                                      ? 'Student'
                                      : item.studentName,
                                  subtitle: item.studentEmail.isEmpty
                                      ? null
                                      : item.studentEmail,
                                  icon: Icons.school_outlined,
                                  status: StatusChip(
                                    label: 'Awaiting review',
                                    color: AppPalette.lavender,
                                  ),
                                ),
                                const SizedBox(height: 24),
                                _ReviewProgress(
                                  submitted: 'Proof submitted',
                                  date: item.updatedAt,
                                ),
                                const SizedBox(height: 24),
                                _AdminColumns(
                                  children: [
                                    LabeledValue(
                                      label: 'Institution',
                                      value: item.education.institution,
                                    ),
                                    LabeledValue(
                                      label: 'Degree',
                                      value: item.education.degree,
                                    ),
                                    LabeledValue(
                                      label: 'Proof file',
                                      value:
                                          (item.education.proofFilename ?? '')
                                              .isEmpty
                                          ? 'Uploaded'
                                          : item.education.proofFilename!,
                                    ),
                                  ],
                                ),
                                const Divider(height: 32),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          _viewProof(item.education.proofPath),
                                      icon: const Icon(
                                        Icons.open_in_new_rounded,
                                      ),
                                      label: const Text('View proof link'),
                                    ),
                                    FilledButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _reviewEducation(item, true),
                                      icon: const Icon(Icons.check_rounded),
                                      label: const Text('Approve education'),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor:
                                            theme.colorScheme.error,
                                      ),
                                      onPressed: _busy
                                          ? null
                                          : () => _reviewEducation(item, false),
                                      icon: const Icon(Icons.close_rounded),
                                      label: const Text('Reject with reason'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        const SizedBox(height: 16),
                      ],
                      if ((_queue == 0 || _queue == 2) &&
                          pending.companies.isNotEmpty) ...[
                        SectionHeading(
                          title: 'Employer verification',
                          subtitle:
                              '${pending.companies.length} awaiting review',
                        ),
                        const SizedBox(height: 16),
                        for (final company in pending.companies) ...[
                          SectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _AdminRecordHeader(
                                  title: company.name,
                                  subtitle: company.sector,
                                  icon: Icons.business_outlined,
                                  status: StatusChip(
                                    label: 'Awaiting review',
                                    color: AppPalette.lavender,
                                  ),
                                ),
                                const SizedBox(height: 24),
                                _ReviewProgress(
                                  submitted: 'Verification requested',
                                  date: company.updatedAt,
                                ),
                                const SizedBox(height: 24),
                                _AdminColumns(
                                  children: [
                                    LabeledValue(
                                      label: 'Account owner',
                                      value: company.ownerName,
                                    ),
                                    LabeledValue(
                                      label: 'Owner email',
                                      value: company.ownerEmail,
                                    ),
                                    LabeledValue(
                                      label: 'Sector',
                                      value: company.sector ?? '—',
                                    ),
                                    LabeledValue(
                                      label: 'Company size',
                                      value: company.size ?? '—',
                                    ),
                                    LabeledValue(
                                      label: 'Location',
                                      value: company.location ?? '—',
                                    ),
                                    LabeledValue(
                                      label: 'Website',
                                      value: company.website ?? '—',
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                LabeledValue(
                                  label: 'About the company',
                                  value: company.about ?? '—',
                                ),
                                const Divider(height: 32),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    FilledButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _reviewCompany(company, true),
                                      icon: const Icon(Icons.verified_outlined),
                                      label: const Text('Verify company'),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor:
                                            theme.colorScheme.error,
                                      ),
                                      onPressed: _busy
                                          ? null
                                          : () =>
                                                _reviewCompany(company, false),
                                      icon: const Icon(Icons.close_rounded),
                                      label: const Text('Reject with reason'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        const SizedBox(height: 16),
                      ],
                      if ((_queue == 0 || _queue == 3) &&
                          pending.reports.isNotEmpty) ...[
                        SectionHeading(
                          title: 'Reported opportunities',
                          subtitle:
                              '${pending.reports.length} awaiting a moderation decision',
                        ),
                        const SizedBox(height: 16),
                        for (final report in pending.reports) ...[
                          SectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _AdminRecordHeader(
                                  title: report.internshipTitle,
                                  subtitle: report.companyName,
                                  icon: Icons.flag_outlined,
                                  status: StatusChip(
                                    label: internshipStatusLabel(
                                      report.internshipStatus,
                                    ),
                                    color: statusColor(report.internshipStatus),
                                  ),
                                ),
                                const SizedBox(height: 24),
                                _ReviewProgress(
                                  submitted: 'Report received',
                                  date: report.createdAt,
                                  pending: 'Moderation pending',
                                ),
                                const SizedBox(height: 24),
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: theme
                                        .colorScheme
                                        .surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        reportReasonLabels[report.reason] ??
                                            report.reason,
                                        style: theme.textTheme.titleSmall,
                                      ),
                                      if ((report.details ?? '')
                                          .isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Text(report.details!),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                                _AdminColumns(
                                  children: [
                                    LabeledValue(
                                      label: 'Reported by',
                                      value: report.reporterName.isEmpty
                                          ? 'Anonymous'
                                          : report.reporterName,
                                    ),
                                  ],
                                ),
                                const Divider(height: 32),
                                Text(
                                  'Pause or remove the listing with an audit reason, or dismiss the report without changing the listing.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _moderateReport(
                                              report,
                                              'pause',
                                            ),
                                      icon: const Icon(
                                        Icons.pause_circle_outline,
                                      ),
                                      label: const Text('Pause listing'),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor:
                                            theme.colorScheme.error,
                                      ),
                                      onPressed: _busy
                                          ? null
                                          : () => _moderateReport(
                                              report,
                                              'remove',
                                            ),
                                      icon: const Icon(Icons.delete_outline),
                                      label: const Text('Remove listing'),
                                    ),
                                    TextButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _moderateReport(
                                              report,
                                              'dismiss',
                                            ),
                                      icon: const Icon(
                                        Icons.check_circle_outline,
                                      ),
                                      label: const Text('Dismiss report'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                      ],
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Audit log
// ---------------------------------------------------------------------------

class _AdminAuditScreen extends ConsumerStatefulWidget {
  const _AdminAuditScreen();

  @override
  ConsumerState<_AdminAuditScreen> createState() => _AdminAuditScreenState();
}

class _AdminAuditScreenState extends ConsumerState<_AdminAuditScreen> {
  static const _pageSize = 50;
  final List<AuditLogEntry> _items = [];
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final page = await ref
          .read(repositoryProvider)
          .listAuditLogs(limit: _pageSize, offset: reset ? 0 : _items.length);
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(page.items);
        _total = page.total;
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Audit log'),
        titleTextStyle: theme.textTheme.headlineLarge,
        leading: _CircleAction(
          child: IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
        ),
        actions: [
          _CircleAction(
            child: IconButton(
              tooltip: 'Refresh',
              onPressed: () => _load(reset: true),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        child: Builder(
          builder: (context) {
            if (_loading) {
              return const Center(child: CircularProgressIndicator());
            }
            if (_error != null && _items.isEmpty) {
              return ErrorView(
                error: _error!,
                onRetry: () => _load(reset: true),
              );
            }
            if (_items.isEmpty) {
              return const EmptyView(
                icon: Icons.history,
                title: 'No audit entries yet',
                message:
                    'Verification, moderation and administrative actions are recorded here.',
              );
            }
            final hasMore = _items.length < _total;
            return RefreshIndicator(
              onRefresh: () => _load(reset: true),
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: _items.length + 1 + (hasMore ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _AdminContent(
                      children: [
                        Text(
                          '$_total recorded actions',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${_items.length} entries loaded',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    );
                  }
                  if (index > _items.length) {
                    return _AdminContent(
                      children: [
                        OutlinedButton.icon(
                          onPressed: _loadingMore ? null : () => _load(),
                          icon: const Icon(Icons.expand_more_rounded),
                          label: Text(
                            _loadingMore
                                ? 'Loading entries…'
                                : 'Load more (${_items.length} of $_total)',
                          ),
                        ),
                      ],
                    );
                  }
                  final entry = _items[index - 1];
                  return _AdminContent(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    children: [_AuditEntryCard(entry: entry)],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AuditEntryCard extends StatelessWidget {
  const _AuditEntryCard({required this.entry});

  final AuditLogEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AdminRecordHeader(
            title: entry.action,
            subtitle: entry.actorName.isEmpty ? 'System' : entry.actorName,
            icon: Icons.history_rounded,
            status: StatusChip(
              label: entry.entityType,
              color: AppPalette.lavender,
            ),
          ),
          const SizedBox(height: 16),
          _TimelineEvent(
            title: 'Action recorded',
            subtitle: dateTimeLabel(entry.createdAt),
            last: true,
          ),
          const SizedBox(height: 16),
          Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              title: const Text('View recorded details'),
              children: [
                if (entry.actorEmail.isNotEmpty)
                  LabeledValue(label: 'Account email', value: entry.actorEmail),
                LabeledValue(label: 'Record type', value: entry.entityType),
                if (entry.entityId != null)
                  LabeledValue(label: 'Record ID', value: '${entry.entityId}'),
                if (entry.details.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Recorded context',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final detail in entry.details.entries)
                    LabeledValue(label: detail.key, value: '${detail.value}'),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
