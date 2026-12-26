import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core.dart';
import 'models_extra.dart';
import 'repository.dart';
import 'widgets.dart';
import 'ui.dart';

// ---------------------------------------------------------------------------
// Shared legal page layout
// ---------------------------------------------------------------------------

class _LegalPage extends StatelessWidget {
  const _LegalPage({
    required this.title,
    required this.updated,
    required this.sections,
  });

  final String title;
  final String updated;
  final List<(String, List<String>)> sections;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
          children: [
            _LegalWidth(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: AppPalette.lavender,
                    foregroundColor: AppPalette.ink,
                    child: Icon(
                      title == 'Privacy Policy'
                          ? Icons.privacy_tip_outlined
                          : Icons.description_outlined,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: theme.textTheme.headlineMedium),
                        const SizedBox(height: 8),
                        Text(
                          'Last updated: $updated',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            for (var index = 0; index < sections.length; index++) ...[
              _LegalWidth(
                child: SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant,
                              ),
                            ),
                            child: Text(
                              (index + 1).toString().padLeft(2, '0'),
                              style: theme.textTheme.labelLarge,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                sections[index].$1,
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      for (
                        var paragraph = 0;
                        paragraph < sections[index].$2.length;
                        paragraph++
                      ) ...[
                        if (paragraph > 0) const SizedBox(height: 16),
                        Text(
                          sections[index].$2[paragraph],
                          style: theme.textTheme.bodyLarge?.copyWith(
                            height: 1.65,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ],
        ),
      ),
    );
  }
}

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _LegalPage(
      title: 'Privacy Policy',
      updated: '26 December 2026',
      sections: [
        (
          'What we collect',
          [
            'Account details you provide when you sign up: name, email address, role, phone number, and the education, skills and resume information you add to your profile.',
            'For recruiters and companies: company name, website, sector, size, location, about text and the verification documents you submit.',
            'Activity you generate on the platform: applications, assessment attempts and answers, interview bookings and feedback, offers, certificates and notification read state.',
            'Basic technical events (for example page visits and feature usage) linked to your account so we can improve the product.',
          ],
        ),
        (
          'How we use it',
          [
            'To operate your account and show you the right experience for your role (student, recruiter or administrator).',
            'To evaluate eligibility for internships, deliver assessments and interviews, issue certificates and let employers review your application.',
            'To send transactional notifications about applications, interviews, offers and certificates.',
            'To keep the platform safe: reviewing reported internships, moderating content and maintaining an audit log of administrator actions.',
          ],
        ),
        (
          'Who can see your data',
          [
            'Students can see their own profile, applications, test results, interviews, offers and certificates.',
            'Recruiters can see the profiles and application materials of students who applied to their internships, plus test scores and interview feedback tied to those applications.',
            'Administrators can see verification submissions, reports and audit logs as needed to operate the platform.',
            'Public certificate verification only reveals the certificate holder name, internship title, company, dates and validity status for a specific verification token.',
          ],
        ),
        (
          'Storage and security',
          [
            'Data is stored in a managed PostgreSQL database with row-level security so each role only reads the rows it is allowed to see.',
            'Files such as resumes and education proofs are stored in private storage buckets and shared through short-lived signed links.',
            'Passwords are handled by our authentication provider; we never store or display them.',
          ],
        ),
        (
          'Retention and deletion',
          [
            'You can delete your account from Profile > Account. Deleting your account removes your profile, files and personal data and signs you out.',
            'Records kept for legal or audit reasons, such as issued certificates and audit logs, may be retained with personal identifiers minimised.',
          ],
        ),
        (
          'Your choices',
          [
            'You can update your profile information at any time and upload or replace your education proofs.',
            'You can report an internship that looks fraudulent, misleading or discriminatory from its detail page.',
            'Contact the platform administrator if you need a copy of your data or have a question about this policy.',
          ],
        ),
      ],
    );
  }
}

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _LegalPage(
      title: 'Terms of Use',
      updated: '26 December 2026',
      sections: [
        (
          'Using InternTrack',
          [
            'InternTrack connects students with internship providers and gives administrators tools to verify companies, moderate listings and manage assessments and mock interviews.',
            'You must provide accurate information: your real name, education details and genuine proof documents. Impersonation or forged documents may lead to account removal.',
          ],
        ),
        (
          'Students',
          [
            'Eligibility is determined by the rules each internship sets (course, year, skills, minimum CGPA and verified education where required).',
            'Assessments must be completed by you alone. Sharing questions, using another person or automated tools to answer is not allowed.',
            'Offers are binding once accepted: accepting an offer confirms you intend to start the internship on the stated start date.',
            'Certificates are issued after an internship is completed and signed off by the recruiter. A certificate can be revoked if it was issued in error.',
          ],
        ),
        (
          'Recruiters and companies',
          [
            'Company accounts may be asked to verify their identity before their internships become visible to students.',
            'Internship listings must be genuine, non-discriminatory and describe the actual role. Misleading listings can be paused or removed.',
            'You may only use applicant data to evaluate applications for your internships.',
          ],
        ),
        (
          'Interviews and assessments',
          [
            'Mock interviews are practice sessions booked with administrators; feedback is provided after the session.',
            'Recruitment interviews are scheduled by recruiters for shortlisted applicants. No-shows and cancellations may be recorded on the application.',
          ],
        ),
        (
          'Reports and moderation',
          [
            'Anyone can report an internship. Administrators review reports and may pause, remove or restore a listing and record the outcome in the audit log.',
          ],
        ),
        (
          'Changes and termination',
          [
            'These terms may be updated as the platform evolves; the updated date above shows the latest revision.',
            'Accounts that break these terms may be restricted or removed.',
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Permanent account deletion
// ---------------------------------------------------------------------------

Future<void> confirmDeleteAccount(BuildContext context, WidgetRef ref) async {
  final controller = TextEditingController();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) {
          final matches = controller.text.trim().toUpperCase() == 'DELETE';
          return AlertDialog(
            icon: const CircleAvatar(
              backgroundColor: AppPalette.coral,
              foregroundColor: AppPalette.ink,
              child: Icon(Icons.delete_forever_outlined),
            ),
            title: const Text('Delete your account?'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionHeading(title: 'Permanent account removal'),
                    const SizedBox(height: 16),
                    const Text(
                      'This permanently removes your profile, resume, education proofs, applications and notifications. '
                      'This action cannot be undone.',
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: controller,
                      textCapitalization: TextCapitalization.characters,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Type DELETE to confirm',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppPalette.coral,
                  foregroundColor: AppPalette.ink,
                ),
                onPressed: matches ? () => Navigator.of(ctx).pop(true) : null,
                child: const Text('Delete account'),
              ),
            ],
          );
        },
      );
    },
  );
  controller.dispose();
  if (confirmed != true || !context.mounted) return;
  final repo = ref.read(repositoryProvider);
  try {
    await repo.deleteMyAccount();
    ref.read(bootstrapRevisionProvider.notifier).state++;
  } catch (error) {
    if (context.mounted) {
      showMessage(context, friendlyError(error), error: true);
    }
  }
}

// ---------------------------------------------------------------------------
// Report an internship
// ---------------------------------------------------------------------------

Future<bool> showReportInternshipSheet(
  BuildContext context,
  WidgetRef ref, {
  required String internshipId,
  String? title,
}) async {
  final reason = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) =>
        _ReportInternshipForm(internshipId: internshipId, title: title),
  );
  if (reason == null) return false;
  if (context.mounted) {
    showMessage(context, 'Report submitted. An administrator will review it.');
  }
  return true;
}

class _ReportInternshipForm extends ConsumerStatefulWidget {
  const _ReportInternshipForm({required this.internshipId, this.title});

  final String internshipId;
  final String? title;

  @override
  ConsumerState<_ReportInternshipForm> createState() =>
      _ReportInternshipFormState();
}

class _ReportInternshipFormState extends ConsumerState<_ReportInternshipForm> {
  final _details = TextEditingController();
  String _reason = reportReasonLabels.keys.first;
  bool _submitting = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await ref
          .read(repositoryProvider)
          .reportInternship(
            internshipId: widget.internshipId,
            reason: _reason,
            details: _details.text,
          );
      if (mounted) Navigator.of(context).pop(_reason);
    } catch (error) {
      if (mounted) {
        setState(() => _submitting = false);
        showMessage(context, friendlyError(error), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 24, 16, 24 + inset),
        child: SingleChildScrollView(
          child: _LegalWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PageIntro(
                  eyebrow: '',
                  title: 'Report internship',
                  subtitle: widget.title != null && widget.title!.isNotEmpty
                      ? widget.title
                      : 'Tell us what looks wrong with this listing.',
                  icon: Icons.flag_outlined,
                  trailing: IconButton.outlined(
                    tooltip: 'Close report',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ),
                const SizedBox(height: 24),
                const SectionHeading(
                  title: 'What should we review?',
                  subtitle: 'An administrator will review your report.',
                ),
                const SizedBox(height: 16),
                InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Reason',
                    border: OutlineInputBorder(),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _reason,
                      isExpanded: true,
                      items: [
                        for (final entry in reportReasonLabels.entries)
                          DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _reason = value);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _details,
                  maxLines: 4,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: 'Details (optional)',
                    hintText: 'Tell us what looks wrong with this listing.',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: LoadingButton(
                    label: 'Submit report',
                    icon: Icons.flag_outlined,
                    loading: _submitting,
                    onPressed: _submit,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LegalWidth extends StatelessWidget {
  const _LegalWidth({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}
