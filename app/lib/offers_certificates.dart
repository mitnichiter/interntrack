import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core.dart';
import 'date_pickers.dart';
import 'models_extra.dart';
import 'notifications.dart';
import 'repository.dart';
import 'widgets.dart';
import 'ui.dart';

const String kVerifyPageUrl = String.fromEnvironment('VERIFY_PAGE_URL');

/// Text a QR code or share sheet encodes for a certificate. When the build
/// provides VERIFY_PAGE_URL this is a link to the public verification page;
/// otherwise it is a self-describing token string.
String certificateQrPayload(String token) {
  if (token.isEmpty) return '';
  if (kVerifyPageUrl.isEmpty) return 'INTERNTRACK-CERT:$token';
  final base = kVerifyPageUrl.endsWith('/')
      ? kVerifyPageUrl
      : '$kVerifyPageUrl/';
  return '$base$token';
}

// ---------------------------------------------------------------------------
// Student: offers
// ---------------------------------------------------------------------------

class StudentOffersScreen extends ConsumerStatefulWidget {
  const StudentOffersScreen({super.key});

  @override
  ConsumerState<StudentOffersScreen> createState() =>
      _StudentOffersScreenState();
}

class _StudentOffersScreenState extends ConsumerState<StudentOffersScreen> {
  int _reloadKey = 0;

  void _reload() => setState(() => _reloadKey++);

  Future<void> _respond(OfferRecord offer, bool accept) async {
    final ok = await showConfirmDialog(
      context,
      title: accept ? 'Accept this offer?' : 'Decline this offer?',
      message: accept
          ? 'Accepting confirms you will start the ${offer.internshipTitle} internship at ${offer.companyName} on ${dateLabel(offer.startDate)}. This cannot be undone.'
          : 'You will not be able to accept this offer after declining. You can still apply to other internships.',
      confirmLabel: accept ? 'Accept offer' : 'Decline',
      destructive: !accept,
    );
    if (!ok || !mounted) return;
    try {
      final repo = ref.read(repositoryProvider);
      await repo.respondToOffer(offerId: offer.id, accept: accept);
      await repo.trackEvent(accept ? 'offer_accepted' : 'offer_declined', {
        'offer_id': offer.id,
      });
      if (!mounted) return;
      showMessage(context, accept ? 'Offer accepted.' : 'Offer declined.');
      _reload();
    } catch (error) {
      if (mounted) showMessage(context, friendlyError(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Offers')),
      body: SafeArea(
        child: AsyncView<List<OfferRecord>>(
          key: ValueKey('offers-$_reloadKey'),
          loader: () => ref.read(repositoryProvider).listMyOffers(),
          builder: (context, offers, reload) {
            if (offers.isEmpty) {
              return const EmptyView(
                icon: Icons.local_offer_outlined,
                title: 'No offers yet',
                message:
                    'When a recruiter selects you and sends an offer, it will appear here for you to accept or decline.',
              );
            }
            return RefreshIndicator(
              onRefresh: reload,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
                itemCount: offers.length + 1,
                separatorBuilder: (_, __) => const SizedBox(height: 16),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _OutcomeWidth(
                      child: PageIntro(
                        title: 'Internship offers',
                        subtitle:
                            '${offers.length} offer${offers.length == 1 ? '' : 's'} · Review the dates and terms before responding.',
                        icon: Icons.mail_outline_rounded,
                      ),
                    );
                  }
                  final offer = offers[index - 1];
                  return _OutcomeWidth(
                    child: _OfferCard(
                      offer: offer,
                      onAccept: offer.isOpen
                          ? () => _respond(offer, true)
                          : null,
                      onDecline: offer.isOpen
                          ? () => _respond(offer, false)
                          : null,
                    ),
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

class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.offer, this.onAccept, this.onDecline});

  final OfferRecord offer;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (offer.isOpen)
            AccentCard(
              color: AppPalette.lavender,
              child: Builder(
                builder: (context) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _OutcomeIdentity(
                      name: offer.companyName,
                      subtitle: offer.companyLocation,
                      status: _DocumentStatus(
                        label: 'Awaiting response',
                        color: statusColor('pending'),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      offer.internshipTitle,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ],
                ),
              ),
            )
          else ...[
            _OutcomeIdentity(
              name: offer.companyName,
              subtitle: offer.companyLocation,
              status: _DocumentStatus(
                label: offer.statusLabel,
                color: statusColor(offer.status),
              ),
            ),
            const SizedBox(height: 16),
            Text(offer.internshipTitle, style: theme.textTheme.titleLarge),
          ],
          const SizedBox(height: 24),
          _DocumentTimeline(
            items: [
              ('Starts', dateLabel(offer.startDate)),
              ('Ends', dateLabel(offer.endDate)),
            ],
          ),
          const SizedBox(height: 16),
          _DocumentMetadata(
            items: [
              (
                'Respond by',
                offer.responseDeadline == null
                    ? 'No deadline'
                    : dateTimeLabel(offer.responseDeadline),
              ),
              if (offer.respondedAt != null)
                ('Responded', dateTimeLabel(offer.respondedAt)),
            ],
          ),
          if (offer.details.isNotEmpty) ...[
            const SizedBox(height: 24),
            const SectionHeading(title: 'Offer terms'),
            const SizedBox(height: 8),
            Text(
              offer.details,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
            ),
          ],
          if (onAccept != null || onDecline != null) ...[
            const SizedBox(height: 24),
            Text(
              'Review carefully. Your response cannot be undone.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton.icon(
                  onPressed: onAccept,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Accept offer'),
                ),
                OutlinedButton(
                  onPressed: onDecline,
                  child: const Text('Decline offer'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Certificates: shared card and detail view
// ---------------------------------------------------------------------------

class StudentCertificatesScreen extends ConsumerStatefulWidget {
  const StudentCertificatesScreen({super.key});

  @override
  ConsumerState<StudentCertificatesScreen> createState() =>
      _StudentCertificatesScreenState();
}

class _StudentCertificatesScreenState
    extends ConsumerState<StudentCertificatesScreen> {
  int _reloadKey = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Certificates')),
      body: SafeArea(
        child: AsyncView<List<CertificateRecord>>(
          key: ValueKey('certificates-$_reloadKey'),
          loader: () => ref.read(repositoryProvider).listMyCertificates(),
          builder: (context, certificates, reload) {
            if (certificates.isEmpty) {
              return const EmptyView(
                icon: Icons.workspace_premium_outlined,
                title: 'No certificates yet',
                message:
                    'Certificates are issued here once you complete an internship and your recruiter signs it off.',
              );
            }
            return RefreshIndicator(
              onRefresh: reload,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
                itemCount: certificates.length + 1,
                separatorBuilder: (_, __) => const SizedBox(height: 16),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _OutcomeWidth(
                      child: PageIntro(
                        title: 'Internship certificates',
                        subtitle:
                            '${certificates.length} certificate${certificates.length == 1 ? '' : 's'} · Open a document to view its status and share verification.',
                        icon: Icons.workspace_premium_outlined,
                      ),
                    );
                  }
                  final cert = certificates[index - 1];
                  return _OutcomeWidth(
                    child: _CertificateCard(
                      certificate: cert,
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                CertificateDetailScreen(certificate: cert),
                          ),
                        );
                        if (mounted) setState(() => _reloadKey++);
                      },
                    ),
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

class _CertificateCard extends StatelessWidget {
  const _CertificateCard({
    required this.certificate,
    this.onTap,
    this.trailing,
  });

  final CertificateRecord certificate;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cert = certificate;
    return SectionCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _OutcomeIdentity(
                name: cert.companyName,
                subtitle: cert.studentName.isEmpty ? null : cert.studentName,
                status: _DocumentStatus(
                  label: cert.statusLabel,
                  color: _certificateStatusColor(cert),
                ),
              ),
              const SizedBox(height: 20),
              Text(cert.internshipTitle, style: theme.textTheme.titleLarge),
              const SizedBox(height: 16),
              _DocumentTimeline(
                items: [
                  ('Internship ended', dateLabel(cert.endDate)),
                  ('Certificate issued', dateLabel(cert.issuedAt)),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Valid until ${dateLabel(cert.validUntil)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  if (trailing != null)
                    trailing!
                  else if (onTap != null)
                    const Icon(Icons.arrow_forward_rounded, size: 20),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CertificateDetailScreen extends ConsumerStatefulWidget {
  const CertificateDetailScreen({
    super.key,
    required this.certificate,
    this.adminMode = false,
  });

  final CertificateRecord certificate;
  final bool adminMode;

  @override
  ConsumerState<CertificateDetailScreen> createState() =>
      _CertificateDetailScreenState();
}

class _CertificateDetailScreenState
    extends ConsumerState<CertificateDetailScreen> {
  late CertificateRecord _certificate = widget.certificate;

  Future<void> _copy(String label, String value) async {
    if (value.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) showMessage(context, '$label copied.');
  }

  Future<void> _revoke() async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Revoke certificate?'),
        icon: const Icon(Icons.gpp_bad_outlined),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'The student and anyone verifying this certificate will see it as revoked.',
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: controller,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Reason',
                    helperText:
                        'A reason is required and appears in verification.',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () {
              final text = controller.text.trim();
              if (text.isEmpty) return;
              Navigator.of(ctx).pop(text);
            },
            child: const Text('Revoke'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason == null || !mounted) return;
    try {
      final updated = await ref
          .read(repositoryProvider)
          .revokeCertificate(certificateId: _certificate.id, reason: reason);
      ref.read(notificationRefreshProvider.notifier).state++;
      if (mounted) {
        setState(() => _certificate = updated);
        showMessage(context, 'Certificate revoked.');
      }
    } catch (error) {
      if (mounted) showMessage(context, friendlyError(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cert = _certificate;
    final payload = certificateQrPayload(cert.verificationToken);
    return Scaffold(
      appBar: AppBar(title: const Text('Certificate')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
          children: [
            _OutcomeWidth(
              child: PageIntro(
                title: 'Internship certificate',
                subtitle: widget.adminMode
                    ? 'Review the document and its public verification status.'
                    : 'Your completed internship and verification details.',
              ),
            ),
            const SizedBox(height: 24),
            _OutcomeWidth(
              child: AccentCard(
                color: cert.isRevoked
                    ? AppPalette.coral
                    : (cert.isValid ? AppPalette.lavender : AppPalette.yellow),
                child: Builder(
                  builder: (context) {
                    final documentTheme = Theme.of(context);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _OutcomeIdentity(
                          name: 'InternTrack',
                          subtitle: 'Certificate of internship',
                          status: _DocumentStatus(
                            label: cert.statusLabel,
                            color: _certificateStatusColor(cert),
                          ),
                        ),
                        const SizedBox(height: 32),
                        Text(
                          'This certifies that',
                          style: documentTheme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          cert.studentName.isEmpty
                              ? 'Student'
                              : cert.studentName,
                          style: documentTheme.textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'successfully completed the internship',
                          style: documentTheme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          cert.internshipTitle,
                          style: documentTheme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'at ${cert.companyName}',
                          style: documentTheme.textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 24),
                        _DocumentTimeline(
                          items: [
                            ('Started', dateLabel(cert.startDate)),
                            ('Completed', dateLabel(cert.endDate)),
                            ('Issued', dateLabel(cert.issuedAt)),
                          ],
                        ),
                        const SizedBox(height: 24),
                        _DocumentMetadata(
                          items: [
                            ('Valid until', dateLabel(cert.validUntil)),
                            if (cert.studentEmail.isNotEmpty)
                              ('Student email', cert.studentEmail),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            if (cert.isRevoked) ...[
              const SizedBox(height: 16),
              _OutcomeWidth(
                child: SectionCard(
                  title: 'Revocation record',
                  child: _DocumentMetadata(
                    items: [
                      ('Revoked on', dateTimeLabel(cert.revokedAt)),
                      if (cert.revocationReason != null)
                        ('Reason', cert.revocationReason!),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
            _OutcomeWidth(
              child: SectionCard(
                title: 'Verify & share',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Share the verification token with an employer so they can confirm this certificate from the public verification page.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Verification token',
                      style: theme.textTheme.labelMedium,
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      cert.verificationToken.isEmpty
                          ? 'Not available'
                          : cert.verificationToken,
                      style: theme.textTheme.bodyLarge,
                    ),
                    if (kVerifyPageUrl.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      SelectableText(payload, style: theme.textTheme.bodySmall),
                    ],
                    const SizedBox(height: 24),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        FilledButton.icon(
                          onPressed: () => _copy(
                            'Verification token',
                            cert.verificationToken,
                          ),
                          icon: const Icon(Icons.copy_rounded),
                          label: const Text('Copy token'),
                        ),
                        if (payload.isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: () =>
                                _copy('Verification link', payload),
                            icon: const Icon(Icons.link_rounded),
                            label: const Text('Copy verification link'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (widget.adminMode && !cert.isRevoked) ...[
              const SizedBox(height: 24),
              _OutcomeWidth(
                child: SectionCard(
                  title: 'Certificate administration',
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                      ),
                      onPressed: _revoke,
                      icon: const Icon(Icons.block),
                      label: const Text('Revoke certificate'),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Public certificate verification (also linked from the sign-in screen)
// ---------------------------------------------------------------------------

class PublicVerifyScreen extends ConsumerStatefulWidget {
  const PublicVerifyScreen({super.key, this.initialToken});

  final String? initialToken;

  @override
  ConsumerState<PublicVerifyScreen> createState() => _PublicVerifyScreenState();
}

class _PublicVerifyScreenState extends ConsumerState<PublicVerifyScreen> {
  late final TextEditingController _token = TextEditingController(
    text: widget.initialToken ?? '',
  );
  bool _loading = false;
  PublicCertificate? _result;
  Object? _error;

  @override
  void initState() {
    super.initState();
    if ((widget.initialToken ?? '').trim().isNotEmpty) _verify();
  }

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final token = _token.text.trim();
    if (token.isEmpty) {
      showMessage(context, 'Enter a verification token.', error: true);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });
    try {
      final result = await ref
          .read(repositoryProvider)
          .getPublicCertificate(token);
      if (!mounted) return;
      setState(() {
        _result = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Verify a certificate')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
          children: [
            const _OutcomeWidth(
              child: PageIntro(
                title: 'Verify a certificate',
                subtitle:
                    'Enter a certificate’s verification token to check its issuer and current status.',
              ),
            ),
            const SizedBox(height: 24),
            _OutcomeWidth(
              child: SectionCard(
                title: 'Public certificate lookup',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _token,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _verify(),
                      decoration: const InputDecoration(
                        labelText: 'Verification token',
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.verified_outlined),
                      ),
                    ),
                    const SizedBox(height: 16),
                    LoadingButton(
                      label: 'Verify certificate',
                      icon: Icons.search,
                      loading: _loading,
                      onPressed: _verify,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            if (_error != null)
              _OutcomeWidth(
                child: ErrorView(error: _error!, onRetry: _verify),
              ),
            if (result != null)
              _OutcomeWidth(child: _PublicResultCard(result: result)),
          ],
        ),
      ),
    );
  }
}

class _PublicResultCard extends StatelessWidget {
  const _PublicResultCard({required this.result});

  final PublicCertificate result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!result.found) {
      return SectionCard(
        title: 'Not found',
        child: Row(
          children: [
            Icon(Icons.error_outline, color: statusColor('rejected')),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'No certificate matches this token. Check the token and try again.',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      );
    }
    final valid = result.valid && !result.revoked;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AccentCard(
            color: result.revoked
                ? AppPalette.coral
                : (valid ? AppPalette.lavender : AppPalette.yellow),
            child: Builder(
              builder: (context) {
                final resultTheme = Theme.of(context);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _OutcomeIdentity(
                      name: result.companyName.isEmpty
                          ? 'InternTrack certificate'
                          : result.companyName,
                      subtitle: 'Issued by InternTrack',
                      status: _DocumentStatus(
                        label: valid
                            ? 'Valid'
                            : (result.revoked ? 'Revoked' : 'Expired'),
                        color: statusColor(
                          valid
                              ? 'verified'
                              : (result.revoked ? 'revoked' : 'expired'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      valid
                          ? 'Certificate is valid'
                          : (result.revoked
                                ? 'Certificate revoked'
                                : 'Certificate expired'),
                      style: resultTheme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      valid
                          ? 'This certificate was issued by InternTrack and is currently valid.'
                          : (result.revoked
                                ? 'This certificate has been revoked and is no longer valid.'
                                : 'This certificate has passed its valid-until date.'),
                      style: resultTheme.textTheme.bodyMedium,
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 24),
          _DocumentMetadata(
            items: [
              (
                'Student',
                result.studentName.isEmpty ? '—' : result.studentName,
              ),
              (
                'Internship',
                result.internshipTitle.isEmpty ? '—' : result.internshipTitle,
              ),
              (
                'Company',
                result.companyName.isEmpty ? '—' : result.companyName,
              ),
            ],
          ),
          const SizedBox(height: 24),
          _DocumentTimeline(
            items: [
              ('Started', dateLabel(result.startDate)),
              ('Completed', dateLabel(result.endDate)),
              ('Issued', dateLabel(result.issuedAt)),
            ],
          ),
          const SizedBox(height: 16),
          _DocumentMetadata(
            items: [
              ('Valid until', dateLabel(result.validUntil)),
              if (result.revoked && result.revocationReason != null)
                ('Revocation reason', result.revocationReason!),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Admin: certificates list
// ---------------------------------------------------------------------------

class AdminCertificatesScreen extends ConsumerStatefulWidget {
  const AdminCertificatesScreen({super.key});

  @override
  ConsumerState<AdminCertificatesScreen> createState() =>
      _AdminCertificatesScreenState();
}

class _AdminCertificatesScreenState
    extends ConsumerState<AdminCertificatesScreen> {
  static const _pageSize = 50;
  final List<CertificateRecord> _items = [];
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
          .adminListCertificates(
            limit: _pageSize,
            offset: reset ? 0 : _items.length,
          );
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

  Future<void> _open(CertificateRecord cert) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            CertificateDetailScreen(certificate: cert, adminMode: true),
      ),
    );
    if (mounted) await _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Certificates'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => _load(reset: true),
            icon: const Icon(Icons.refresh),
          ),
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
                icon: Icons.workspace_premium_outlined,
                title: 'No certificates issued',
                message:
                    'Certificates appear here after recruiters complete internships.',
              );
            }
            final hasMore = _items.length < _total;
            return RefreshIndicator(
              onRefresh: () => _load(reset: true),
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
                itemCount: _items.length + 1 + (hasMore ? 1 : 0),
                separatorBuilder: (_, __) => const SizedBox(height: 16),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _OutcomeWidth(
                      child: PageIntro(
                        title: 'Issued certificates',
                        subtitle:
                            '$_total certificate${_total == 1 ? '' : 's'} · Review documents, validity and revocation records.',
                        icon: Icons.workspace_premium_outlined,
                      ),
                    );
                  }
                  if (index > _items.length) {
                    return Center(
                      child: TextButton(
                        onPressed: _loadingMore ? null : () => _load(),
                        child: Text(
                          _loadingMore
                              ? 'Loading…'
                              : 'Load more (${_items.length} of $_total)',
                        ),
                      ),
                    );
                  }
                  final cert = _items[index - 1];
                  return _OutcomeWidth(
                    child: _CertificateCard(
                      certificate: cert,
                      onTap: () => _open(cert),
                    ),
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

// ---------------------------------------------------------------------------
// Recruiter dialogs: send offer, complete internship
// ---------------------------------------------------------------------------

Future<bool> showSendOfferDialog(
  BuildContext context, {
  required String applicationId,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _SendOfferDialog(applicationId: applicationId),
  );
  return ok ?? false;
}

class _SendOfferDialog extends ConsumerStatefulWidget {
  const _SendOfferDialog({required this.applicationId});

  final String applicationId;

  @override
  ConsumerState<_SendOfferDialog> createState() => _SendOfferDialogState();
}

class _SendOfferDialogState extends ConsumerState<_SendOfferDialog> {
  final _details = TextEditingController();
  DateTime? _startDate;
  DateTime? _endDate;
  late DateTime _responseDeadline = DateTime.now().add(const Duration(days: 7));
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _pickStart() async {
    final picked = await pickDate(
      context,
      initial: _startDate ?? DateTime.now().add(const Duration(days: 7)),
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
    );
    if (picked != null && mounted) setState(() => _startDate = picked);
  }

  Future<void> _pickEnd() async {
    final start = _startDate;
    if (start == null) {
      setState(() => _errorText = 'Choose a start date first.');
      return;
    }
    final picked = await pickDate(
      context,
      initial: _endDate ?? start.add(const Duration(days: 84)),
      firstDate: start,
    );
    if (picked != null && mounted) {
      setState(() {
        _endDate = picked;
        _errorText = null;
      });
    }
  }

  Future<void> _pickDeadline() async {
    final picked = await pickDateTime(
      context,
      initial: _responseDeadline,
      firstDate: DateTime.now(),
    );
    if (picked != null && mounted) setState(() => _responseDeadline = picked);
  }

  Future<void> _submit() async {
    final details = _details.text.trim();
    final start = _startDate;
    if (details.length < 10) {
      setState(
        () => _errorText = 'Describe the offer in at least 10 characters.',
      );
      return;
    }
    if (start == null) {
      setState(() => _errorText = 'Choose a start date.');
      return;
    }
    if (_endDate != null && _endDate!.isBefore(start)) {
      setState(() => _errorText = 'End date cannot be before the start date.');
      return;
    }
    if (!_responseDeadline.isAfter(DateTime.now())) {
      setState(() => _errorText = 'Response deadline must be in the future.');
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final repo = ref.read(repositoryProvider);
      await repo.sendOffer(
        applicationId: widget.applicationId,
        details: details,
        startDate: start,
        endDate: _endDate,
        responseDeadline: _responseDeadline,
      );
      await repo.trackEvent('offer_sent', {
        'application_id': widget.applicationId,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = friendlyError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      icon: const Icon(Icons.mail_outline_rounded),
      title: const Text('Send an internship offer'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'The student will see this offer and can accept or decline before the deadline.',
              ),
              const SizedBox(height: 24),
              const SectionHeading(title: 'Offer terms'),
              const SizedBox(height: 16),
              TextField(
                controller: _details,
                maxLines: 4,
                maxLength: 1200,
                decoration: const InputDecoration(
                  labelText: 'Offer details',
                  hintText:
                      'Role, team, stipend, working hours, location and any conditions.',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 24),
              const SectionHeading(title: 'Dates & response'),
              const SizedBox(height: 16),
              _DateField(
                label: 'Start date',
                value: dateLabel(_startDate),
                onTap: _pickStart,
              ),
              const SizedBox(height: 16),
              _DateField(
                label: 'End date (optional)',
                value: _endDate == null ? 'Not set' : dateLabel(_endDate),
                onTap: _pickEnd,
                onClear: _endDate == null
                    ? null
                    : () => setState(() => _endDate = null),
              ),
              const SizedBox(height: 16),
              _DateField(
                label: 'Response deadline',
                value: dateTimeLabel(_responseDeadline),
                onTap: _pickDeadline,
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorText!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Send offer'),
        ),
      ],
    );
  }
}

Future<bool> showCompleteInternshipDialog(
  BuildContext context, {
  required String applicationId,
  DateTime? defaultStart,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _CompleteInternshipDialog(
      applicationId: applicationId,
      defaultStart: defaultStart,
    ),
  );
  return ok ?? false;
}

class _CompleteInternshipDialog extends ConsumerStatefulWidget {
  const _CompleteInternshipDialog({
    required this.applicationId,
    this.defaultStart,
  });

  final String applicationId;
  final DateTime? defaultStart;

  @override
  ConsumerState<_CompleteInternshipDialog> createState() =>
      _CompleteInternshipDialogState();
}

class _CompleteInternshipDialogState
    extends ConsumerState<_CompleteInternshipDialog> {
  late DateTime _startDate =
      widget.defaultStart ?? DateTime.now().subtract(const Duration(days: 60));
  DateTime _endDate = DateTime.now();
  bool _submitting = false;
  String? _errorText;

  Future<void> _pickStart() async {
    final picked = await pickDate(
      context,
      initial: _startDate,
      firstDate: DateTime(_startDate.year - 3),
    );
    if (picked != null && mounted) {
      setState(() {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) _endDate = _startDate;
      });
    }
  }

  Future<void> _pickEnd() async {
    final picked = await pickDate(
      context,
      initial: _endDate.isBefore(_startDate) ? _startDate : _endDate,
      firstDate: _startDate,
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null && mounted) setState(() => _endDate = picked);
  }

  Future<void> _submit() async {
    if (_endDate.isBefore(_startDate)) {
      setState(() => _errorText = 'End date cannot be before the start date.');
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final repo = ref.read(repositoryProvider);
      final result = await repo.completeInternship(
        applicationId: widget.applicationId,
        startDate: _startDate,
        endDate: _endDate,
      );
      await repo.trackEvent('internship_completed', {
        'application_id': widget.applicationId,
      });
      if (!mounted) return;
      Navigator.of(context).pop(true);
      showMessage(
        context,
        'Internship completed. Certificate issued for ${result.certificate.studentName.isEmpty ? 'the student' : result.certificate.studentName}.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = friendlyError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      icon: const Icon(Icons.workspace_premium_outlined),
      title: const Text('Complete & certify'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Completing the internship marks the application as completed and issues a verifiable certificate to the student.',
              ),
              const SizedBox(height: 24),
              const SectionHeading(title: 'Confirm the internship period'),
              const SizedBox(height: 16),
              _DateField(
                label: 'Start date',
                value: dateLabel(_startDate),
                onTap: _pickStart,
              ),
              const SizedBox(height: 16),
              _DateField(
                label: 'End date',
                value: dateLabel(_endDate),
                onTap: _pickEnd,
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorText!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Complete & issue certificate'),
        ),
      ],
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          contentPadding: const EdgeInsets.all(16),
          suffixIcon: onClear != null
              ? IconButton(
                  tooltip: 'Clear',
                  onPressed: onClear,
                  icon: const Icon(Icons.clear, size: 18),
                )
              : const Icon(Icons.calendar_today_outlined, size: 18),
        ),
        child: Text(value),
      ),
    );
  }
}

class _OutcomeWidth extends StatelessWidget {
  const _OutcomeWidth({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}

class _DocumentMetadata extends StatelessWidget {
  const _DocumentMetadata({required this.items});

  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            constraints.maxWidth < 440 ||
            MediaQuery.textScalerOf(context).scale(14) > 20;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < items.length; index++) ...[
              if (index > 0) const SizedBox(height: 12),
              if (stacked)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(items[index].$1, style: theme.textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Text(items[index].$2, style: theme.textTheme.bodyLarge),
                  ],
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: constraints.maxWidth * .3,
                      child: Text(
                        items[index].$1,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        items[index].$2,
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                  ],
                ),
            ],
          ],
        );
      },
    );
  }
}

Color _certificateStatusColor(CertificateRecord certificate) => statusColor(
  certificate.isRevoked
      ? 'revoked'
      : (certificate.isValid ? 'verified' : 'expired'),
);

class _OutcomeIdentity extends StatelessWidget {
  const _OutcomeIdentity({
    required this.name,
    required this.status,
    this.subtitle,
  });

  final String name;
  final String? subtitle;
  final Widget status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final identity = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 22,
          backgroundColor: theme.colorScheme.onSurface.withValues(alpha: .08),
          foregroundColor: theme.colorScheme.onSurface,
          child: Text(
            name.trim().isEmpty
                ? 'I'
                : name.trim().characters.first.toUpperCase(),
            style: theme.textTheme.titleMedium,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: theme.textTheme.titleMedium),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 460 ||
            MediaQuery.textScalerOf(context).scale(14) > 20) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [identity, const SizedBox(height: 12), status],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: identity),
            const SizedBox(width: 16),
            Flexible(child: status),
          ],
        );
      },
    );
  }
}

class _DocumentStatus extends StatelessWidget {
  const _DocumentStatus({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: theme.colorScheme.onSurface.withValues(alpha: .24),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Flexible(child: Text(label, style: theme.textTheme.labelMedium)),
        ],
      ),
    );
  }
}

class _DocumentTimeline extends StatelessWidget {
  const _DocumentTimeline({required this.items});

  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        for (var index = 0; index < items.length; index++)
          Stack(
            children: [
              if (index < items.length - 1)
                Positioned(
                  left: 5,
                  top: 14,
                  bottom: 0,
                  child: Container(
                    width: 1,
                    color: theme.colorScheme.onSurface.withValues(alpha: .24),
                  ),
                ),
              Positioned(
                left: 2,
                top: 6,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: theme.colorScheme.onSurface,
                      width: 2,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(
                  left: 24,
                  bottom: index < items.length - 1 ? 16 : 0,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(items[index].$1, style: theme.textTheme.bodySmall),
                      const SizedBox(height: 4),
                      Text(items[index].$2, style: theme.textTheme.bodyMedium),
                    ],
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
