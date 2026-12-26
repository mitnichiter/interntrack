import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'assessments.dart';
import 'core.dart';
import 'interviews.dart';
import 'legal.dart';
import 'models.dart';
import 'models_extra.dart';
import 'notifications.dart';
import 'offers_certificates.dart';
import 'repository.dart';
import 'ui.dart';
import 'widgets.dart';

final _studentApplicationsRevision = StateProvider<int>((ref) => 0);

class StudentShell extends ConsumerStatefulWidget {
  const StudentShell({super.key, required this.bootstrap});

  final Bootstrap bootstrap;

  @override
  ConsumerState<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends ConsumerState<StudentShell> {
  int _index = 0;

  Future<void> _signOut() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Sign out?',
      message:
          'You will need to sign in again to apply and track applications.',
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
    const titles = ['Home', 'Applications', 'Career', 'Profile'];
    final pages = IndexedStack(
      index: _index,
      children: [
        _ExploreTab(
          hasResume: widget.bootstrap.studentProfile?.hasResume ?? true,
        ),
        const _ApplicationsTab(),
        const _CareerTab(),
        _ProfileTab(bootstrap: widget.bootstrap),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          titles[_index],
          style: Theme.of(context).textTheme.headlineMedium,
        ),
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
      body: SafeArea(child: pages),
      bottomNavigationBar: FloatingDock(
        selectedIndex: _index,
        onSelected: (index) => setState(() => _index = index),
        destinations: const [
          DockDestination(icon: Icons.explore_outlined, label: 'Explore'),
          DockDestination(
            icon: Icons.assignment_outlined,
            label: 'Applications',
          ),
          DockDestination(icon: Icons.emoji_events_outlined, label: 'Career'),
          DockDestination(icon: Icons.person_outline, label: 'Profile'),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Career tab: tests, interviews, offers, certificates
// ---------------------------------------------------------------------------

class _CareerTab extends ConsumerWidget {
  const _CareerTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final destinations = <Widget>[
      _CareerDestination(
        icon: Icons.quiz_outlined,
        color: AppPalette.lavender,
        title: 'Practice tests',
        subtitle:
            'Build confidence with assessments. Review your results and rank.',
        action: 'Explore tests',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('Practice tests')),
              body: const SafeArea(child: StudentTestsTab()),
            ),
          ),
        ),
      ),
      _CareerDestination(
        icon: Icons.event_available_outlined,
        color: AppPalette.yellow,
        title: 'Interviews',
        subtitle:
            'Book a mock session or join your scheduled internship interviews.',
        action: 'Open interviews',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const StudentInterviewsScreen()),
        ),
      ),
      _CareerDestination(
        icon: Icons.local_offer_outlined,
        color: AppPalette.coral,
        title: 'Offers',
        subtitle:
            'Review the details and accept or decline your internship offers.',
        action: 'View offers',
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const StudentOffersScreen())),
      ),
      _CareerDestination(
        icon: Icons.workspace_premium_outlined,
        color: AppPalette.lavender,
        title: 'Certificates',
        subtitle:
            'Keep your completed internship credentials ready to view and share.',
        action: 'View certificates',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const StudentCertificatesScreen()),
        ),
      ),
    ];
    return _StudentPage(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('Prepare, meet, and take your next step.'),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth >= 680
                  ? (constraints.maxWidth - 16) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  for (final destination in destinations)
                    SizedBox(width: width, child: destination),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          SectionCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: const Icon(Icons.verified_user_outlined),
              title: const Text('Verify a certificate'),
              subtitle: const Text(
                'Check the authenticity of a certificate token.',
              ),
              trailing: const Icon(Icons.arrow_forward_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PublicVerifyScreen()),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Explore tab
// ---------------------------------------------------------------------------

class _ExploreTab extends ConsumerStatefulWidget {
  const _ExploreTab({required this.hasResume});

  final bool hasResume;

  @override
  ConsumerState<_ExploreTab> createState() => _ExploreTabState();
}

class _ExploreTabState extends ConsumerState<_ExploreTab> {
  static const int _pageSize = 20;

  final _searchController = TextEditingController();
  final _cityController = TextEditingController();

  String? _workMode;
  String? _commitment;
  bool _savedOnly = false;
  bool _showFilters = false;

  List<InternshipSummary> _items = [];
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _cityController.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    final requestId = ++_requestId;
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() {
        _loadingMore = true;
      });
    }
    try {
      final repo = ref.read(repositoryProvider);
      final result = await repo.searchInternships(
        query: _searchController.text.trim(),
        city: _cityController.text.trim(),
        workMode: _workMode,
        commitment: _commitment,
        savedOnly: _savedOnly,
        limit: _pageSize,
        offset: reset ? 0 : _items.length,
      );
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _items = reset ? result.items : [..._items, ...result.items];
        _total = result.total;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (reset) _error = friendlyError(error);
      });
      if (!reset) showMessage(context, friendlyError(error), error: true);
    }
  }

  void _applyFilters() {
    _load(reset: true);
  }

  Future<void> _openInternship(InternshipSummary item) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InternshipDetailScreen(
          internshipId: item.id,
          hasResume: widget.hasResume,
        ),
      ),
    );
    if (!mounted) return;
    _load(reset: true);
  }

  Widget _buildFilters() {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeading(title: 'Refine your search'),
          const SizedBox(height: 16),
          TextField(
            controller: _cityController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _applyFilters(),
            decoration: const InputDecoration(
              labelText: 'City (optional)',
              prefixIcon: Icon(Icons.place_outlined),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Work arrangement',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilterChip(
                label: const Text('All work modes'),
                selected: _workMode == null,
                onSelected: (_) {
                  setState(() => _workMode = null);
                  _applyFilters();
                },
              ),
              for (final entry in workModeLabels.entries)
                FilterChip(
                  label: Text(entry.value),
                  selected: _workMode == entry.key,
                  onSelected: (_) {
                    setState(() => _workMode = entry.key);
                    _applyFilters();
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Commitment & shortlist',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilterChip(
                avatar: const Icon(Icons.bookmark_outline_rounded, size: 18),
                label: const Text('Saved only'),
                selected: _savedOnly,
                onSelected: (value) {
                  setState(() => _savedOnly = value);
                  _applyFilters();
                },
              ),
              for (final entry in commitmentLabels.entries)
                FilterChip(
                  label: Text(entry.value),
                  selected: _commitment == entry.key,
                  onSelected: (value) {
                    setState(() => _commitment = value ? entry.key : null);
                    _applyFilters();
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _applyFilters,
            icon: const Icon(Icons.search_rounded),
            label: const Text('Search internships'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasMore = _items.length < _total;
    return _StudentPage(
      child: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          itemCount:
              1 +
              (_items.isEmpty ? 1 : _items.length) +
              (hasMore && _items.isNotEmpty ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _OpportunitySearch(
                    controller: _searchController,
                    onSearch: _applyFilters,
                    onChanged: (value) {
                      if (value.isEmpty) _applyFilters();
                    },
                  ),
                  const SizedBox(height: 16),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final width = (constraints.maxWidth - 12) / 2;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: width,
                            child: _StudentShortcut(
                              icon: _savedOnly
                                  ? Icons.bookmark_rounded
                                  : Icons.bookmark_border_rounded,
                              label: _savedOnly
                                  ? 'All internships'
                                  : 'Saved internships',
                              selected: _savedOnly,
                              onTap: () {
                                setState(() => _savedOnly = !_savedOnly);
                                _applyFilters();
                              },
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: _StudentShortcut(
                              icon: Icons.tune_rounded,
                              label: 'Search filters',
                              selected: _showFilters,
                              onTap: () =>
                                  setState(() => _showFilters = !_showFilters),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  if (_showFilters) ...[
                    const SizedBox(height: 16),
                    _buildFilters(),
                  ],
                  const SizedBox(height: 24),
                  SectionHeading(
                    title: _savedOnly ? 'Saved opportunities' : 'Opportunities',
                    subtitle: _loading
                        ? 'Updating your results…'
                        : '$_total ${_total == 1 ? 'internship' : 'internships'} matching your search',
                  ),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: LinearProgressIndicator(),
                    ),
                  const SizedBox(height: 16),
                ],
              );
            }
            if (_items.isEmpty) {
              if (_loading) {
                return const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (_error != null) {
                return ErrorView(
                  error: _error!,
                  onRetry: () => _load(reset: true),
                );
              }
              return EmptyView(
                icon: _savedOnly
                    ? Icons.bookmark_border_rounded
                    : Icons.search_off_rounded,
                title: _savedOnly
                    ? 'Your shortlist starts here'
                    : 'No internships found',
                message: _savedOnly
                    ? 'Save an internship from its detail page, or turn off Saved only to explore more.'
                    : 'Try another city, work arrangement or search term.',
              );
            }
            final itemIndex = index - 1;
            if (itemIndex < _items.length) {
              final item = _items[itemIndex];
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: _InternshipCard(
                  item: item,
                  featured: itemIndex == 0,
                  stacked: _items.length >= 3,
                  onTap: () => _openInternship(item),
                ),
              );
            }
            return OutlinedButton(
              onPressed: _loadingMore ? null : () => _load(),
              child: _loadingMore
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Load more opportunities'),
            );
          },
        ),
      ),
    );
  }
}

class _InternshipCard extends StatelessWidget {
  const _InternshipCard({
    required this.item,
    required this.onTap,
    this.featured = false,
    this.stacked = false,
  });

  final InternshipSummary item;
  final VoidCallback onTap;
  final bool featured;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final content = Builder(
      builder: (context) {
        final theme = Theme.of(context);
        final shownSkills = item.skills.take(4);
        final extraSkills = item.skills.length - shownSkills.length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CompanyIdentity(name: item.company.name),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.company.name,
                        style: theme.textTheme.titleMedium,
                      ),
                      if (item.company.isVerified) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Verified company',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'View opportunity',
                  onPressed: onTap,
                  icon: const Icon(Icons.north_east_rounded),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(item.title, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 12),
            Text(
              '${item.locationLabel} · ${workModeLabel(item.workMode)}',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Text(
              '${commitmentLabel(item.commitment)} · ${item.durationWeeks} weeks',
              style: theme.textTheme.bodyMedium,
            ),
            if (shownSkills.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                [
                  ...shownSkills,
                  if (extraSkills > 0) '+$extraSkills more',
                ].join(' · '),
                style: theme.textTheme.bodyMedium,
              ),
            ],
            const SizedBox(height: 24),
            Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatStipendShort(
                        item.stipendAmountPaise,
                        item.stipendPeriod,
                      ),
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text('Stipend', style: theme.textTheme.bodySmall),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatDate(item.applicationDeadline),
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatDeadline(item.applicationDeadline),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: onTap,
              icon: const Icon(Icons.arrow_forward_rounded),
              label: const Text('View opportunity'),
            ),
          ],
        );
      },
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: featured
            ? AccentCard(stacked: stacked, child: content)
            : SectionCard(child: content),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Internship detail
// ---------------------------------------------------------------------------

class InternshipDetailScreen extends ConsumerStatefulWidget {
  const InternshipDetailScreen({
    super.key,
    required this.internshipId,
    this.hasResume = true,
  });

  final String internshipId;
  final bool hasResume;

  @override
  ConsumerState<InternshipDetailScreen> createState() =>
      _InternshipDetailScreenState();
}

class _InternshipDetailScreenState
    extends ConsumerState<InternshipDetailScreen> {
  final _noteController = TextEditingController();

  InternshipDetail? _detail;
  EligibilityReceipt? _receipt;
  bool _loading = true;
  String? _error;
  bool _saved = false;
  bool _applying = false;
  bool _applied = false;
  String? _appliedStatus;
  String? _applyError;
  String? _pendingKey;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _detail == null;
      _error = null;
    });
    try {
      final repo = ref.read(repositoryProvider);
      final detail = await repo.getInternship(widget.internshipId);
      final receipt = await repo.checkEligibility(widget.internshipId);
      Set<String> savedIds = <String>{};
      try {
        savedIds = await repo.listSavedInternshipIds();
      } catch (_) {
        // Saved toggle is optional when the table is unavailable.
      }
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _receipt = receipt;
        _saved = savedIds.contains(widget.internshipId);
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(error);
      });
    }
  }

  Future<void> _toggleSaved() async {
    final next = !_saved;
    setState(() {
      _saved = next;
    });
    try {
      await ref
          .read(repositoryProvider)
          .setSaved(internshipId: widget.internshipId, saved: next);
      if (!mounted) return;
      showMessage(
        context,
        next ? 'Saved to your list.' : 'Removed from saved.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saved = !next;
      });
      showMessage(context, friendlyError(error), error: true);
    }
  }

  Future<void> _apply() async {
    if (_applying) return;
    setState(() {
      _applying = true;
      _applyError = null;
    });
    final key = _pendingKey ??= const Uuid().v4();
    try {
      final result = await ref
          .read(repositoryProvider)
          .applyToInternship(
            internshipId: widget.internshipId,
            note: _noteController.text,
            idempotencyKey: key,
          );
      if (!mounted) return;
      setState(() {
        _applying = false;
        _applied = true;
        _appliedStatus = result.application.status;
        _pendingKey = null;
      });
      ref.read(_studentApplicationsRevision.notifier).state++;
      showMessage(
        context,
        result.idempotent
            ? 'You had already applied. Showing the existing application.'
            : 'Application submitted.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _applying = false;
        _applyError = friendlyError(error);
      });
      showMessage(context, friendlyError(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Internship'),
        actions: [
          if (detail != null)
            IconButton(
              tooltip: _saved ? 'Remove from saved' : 'Save internship',
              icon: Icon(
                _saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              ),
              onPressed: _toggleSaved,
            ),
          if (detail != null)
            IconButton(
              tooltip: 'Report internship',
              icon: const Icon(Icons.flag_outlined),
              onPressed: () => showReportInternshipSheet(
                context,
                ref,
                internshipId: detail.id,
                title: detail.title,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null || detail == null
            ? ErrorView(
                error: _error ?? 'Internship not found.',
                onRetry: _load,
              )
            : _StudentPage(
                child: RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      _DetailHeader(detail: detail),
                      const SizedBox(height: 24),
                      _StudentColumns(
                        main: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SectionCard(
                              title: 'About the internship',
                              child: Text(
                                detail.description,
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                            ),
                            if (detail.responsibilities != null) ...[
                              const SizedBox(height: 24),
                              SectionCard(
                                title: 'What you’ll do',
                                child: Text(detail.responsibilities!),
                              ),
                            ],
                            if (detail.skills.isNotEmpty) ...[
                              const SizedBox(height: 24),
                              SectionCard(
                                title: 'Skills for this role',
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final skill in detail.skills)
                                      Chip(label: Text(skill.name)),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                        aside: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _EligibilitySection(receipt: _receipt),
                            const SizedBox(height: 24),
                            _buildApplySection(detail),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildApplySection(InternshipDetail detail) {
    if (_applied) {
      return SectionCard(
        title: 'Application',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF16A34A),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Application submitted',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ApplicationStatusChip(status: _appliedStatus ?? 'submitted'),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Track updates and withdraw from the Applications tab.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }
    if (!detail.canAcceptApplications) {
      return SectionCard(
        title: 'Application',
        child: Row(
          children: [
            const Icon(Icons.lock_outline_rounded),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                detail.status != 'published' || !detail.isOpen
                    ? 'This internship is not accepting applications.'
                    : 'The application deadline has passed (${formatDate(detail.applicationDeadline)}).',
              ),
            ),
          ],
        ),
      );
    }
    final receipt = _receipt;
    if (receipt == null) {
      return const SectionCard(
        title: 'Application',
        child: Text('Checking your eligibility…'),
      );
    }
    if (!receipt.eligible) {
      return SectionCard(
        title: 'Application',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You are not eligible to apply yet.',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Update the failed criteria in your Profile (education, skills or resume), then come back and check again.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }
    final needsResume =
        !widget.hasResume ||
        receipt.criteria.any(
          (c) => c.fact == 'profile.has_resume' && !c.passed,
        );
    final scheme = Theme.of(context).colorScheme;
    return SectionCard(
      title: 'Make your application',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Introduce yourself to ${detail.company.name}. Your profile and resume support your application.',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          if (needsResume) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFD97706).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.upload_file_rounded,
                    size: 18,
                    color: Color(0xFFD97706),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Upload a PDF resume in Profile before applying.',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _noteController,
            maxLines: 3,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Note to recruiter (optional)',
              hintText: 'Why are you a good fit?',
              alignLabelWithHint: true,
            ),
          ),
          if (_applyError != null) ...[
            const SizedBox(height: 4),
            Text(
              _applyError!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
            const SizedBox(height: 8),
          ],
          LoadingButton(
            label: 'Apply now',
            icon: Icons.send_rounded,
            loading: _applying,
            onPressed: _apply,
          ),
        ],
      ),
    );
  }
}

class _DetailHeader extends StatelessWidget {
  const _DetailHeader({required this.detail});

  final InternshipDetail detail;

  @override
  Widget build(BuildContext context) => AccentCard(
    child: Builder(
      builder: (context) {
        final theme = Theme.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CompanyIdentity(name: detail.company.name),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        detail.company.name,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      StatusChip(
                        label: verificationLabel(
                          detail.company.verificationStatus,
                        ),
                        color: statusColor(detail.company.verificationStatus),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(detail.title, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _StudentTag(
                  icon: Icons.place_outlined,
                  label: detail.locationLabel,
                ),
                _StudentTag(
                  icon: Icons.laptop_rounded,
                  label: workModeLabel(detail.workMode),
                ),
                _StudentTag(
                  icon: Icons.work_outline_rounded,
                  label: commitmentLabel(detail.commitment),
                ),
                _StudentTag(
                  icon: Icons.timelapse_rounded,
                  label: '${detail.durationWeeks} weeks',
                ),
                _StudentTag(
                  icon: Icons.groups_outlined,
                  label:
                      '${detail.openings} ${detail.openings == 1 ? 'opening' : 'openings'}',
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              formatStipend(detail.stipendAmountPaise, detail.stipendPeriod),
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            _TimelineEvent(
              label: 'Apply by ${formatDate(detail.applicationDeadline)}',
              detail: formatDeadline(detail.applicationDeadline),
              color: AppPalette.ink,
              last: detail.startDate == null,
            ),
            if (detail.startDate != null)
              _TimelineEvent(
                label: 'Internship starts',
                detail: formatDate(detail.startDate),
                color: AppPalette.ink,
                last: true,
              ),
            if (!detail.canAcceptApplications) ...[
              const SizedBox(height: 16),
              StatusChip(
                label: detail.deadlinePassed
                    ? 'Applications closed'
                    : internshipStatusLabel(detail.status),
                color: statusColor('closed'),
              ),
            ],
          ],
        );
      },
    ),
  );
}

class _EligibilitySection extends StatelessWidget {
  const _EligibilitySection({required this.receipt});

  final EligibilityReceipt? receipt;

  @override
  Widget build(BuildContext context) {
    final data = receipt;
    if (data == null) {
      return const SectionCard(
        title: 'Eligibility',
        child: Text('Eligibility details are not available.'),
      );
    }
    final okColor = const Color(0xFF16A34A);
    final badColor = Theme.of(context).colorScheme.error;
    final bannerColor = data.eligible ? okColor : badColor;
    final scheme = Theme.of(context).colorScheme;
    return SectionCard(
      title: 'Eligibility',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                Icon(
                  data.eligible
                      ? Icons.verified_rounded
                      : Icons.info_outline_rounded,
                  color: bannerColor,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    data.eligible
                        ? 'You meet all eligibility criteria.'
                        : 'You do not meet all eligibility criteria yet.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: bannerColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (data.criteria.isEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'This internship is open to all students.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ] else ...[
            const SizedBox(height: 8),
            for (final criterion in data.criteria)
              Container(
                margin: const EdgeInsets.only(top: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      criterion.passed
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                      size: 18,
                      color: criterion.passed ? okColor : badColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            criterion.label,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            'Requirement: ${criterion.requirement}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          Text(
                            'Your profile: ${criterion.actualLabel}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          if (criterion.reason != null)
                            Text(
                              criterion.reason!,
                              style: Theme.of(
                                context,
                              ).textTheme.bodySmall?.copyWith(color: badColor),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Applications tab
// ---------------------------------------------------------------------------

class _ApplicationsTab extends ConsumerWidget {
  const _ApplicationsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final revision = ref.watch(_studentApplicationsRevision);
    final repo = ref.watch(repositoryProvider);
    return AsyncView<List<MyApplication>>(
      key: ValueKey('apps-$revision'),
      loader: repo.listMyApplications,
      builder: (context, applications, reload) {
        return _StudentPage(
          child: RefreshIndicator(
            onRefresh: reload,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              itemCount: applications.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${applications.length} ${applications.length == 1 ? 'application' : 'applications'} · '
                        '${applications.where((app) => app.canWithdraw).length} can be withdrawn',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 24),
                      if (applications.isEmpty)
                        const EmptyView(
                          icon: Icons.assignment_outlined,
                          title: 'No applications yet',
                          message:
                              'Find an internship in Explore and apply to see it tracked here.',
                        ),
                    ],
                  );
                }
                final app = applications[index - 1];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: _ApplicationCard(
                    key: ValueKey('${app.id}-${app.status}-${app.version}'),
                    application: app,
                    featured: index == 1,
                    stacked: applications.length >= 3,
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _ApplicationCard extends ConsumerStatefulWidget {
  const _ApplicationCard({
    super.key,
    required this.application,
    this.featured = false,
    this.stacked = false,
  });

  final MyApplication application;
  final bool featured;
  final bool stacked;

  @override
  ConsumerState<_ApplicationCard> createState() => _ApplicationCardState();
}

class _ApplicationCardState extends ConsumerState<_ApplicationCard> {
  bool _withdrawing = false;

  Future<void> _withdraw() async {
    final app = widget.application;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Withdraw application?',
      message:
          'Your application for ${app.internshipTitle} at ${app.companyName} will be withdrawn. This cannot be undone.',
      confirmLabel: 'Withdraw',
      destructive: true,
    );
    if (!confirmed) return;
    setState(() {
      _withdrawing = true;
    });
    try {
      await ref
          .read(repositoryProvider)
          .withdrawApplication(
            applicationId: app.id,
            expectedVersion: app.version,
          );
      if (!mounted) return;
      ref.read(_studentApplicationsRevision.notifier).state++;
      showMessage(context, 'Application withdrawn.');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _withdrawing = false;
      });
      showMessage(context, friendlyError(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.application;
    final content = Builder(
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        final location = [
          if (app.locationCity != null) app.locationCity!,
          workModeLabel(app.workMode),
        ].join(' · ');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CompanyIdentity(name: app.companyName),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        app.companyName,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        app.internshipTitle,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 16),
                      ApplicationStatusChip(status: app.status),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            InfoRow(icon: Icons.place_outlined, text: location),
            const SizedBox(height: 4),
            InfoRow(
              icon: Icons.send_outlined,
              text: 'Applied ${formatDate(app.submittedAt)}',
            ),
            if (app.note != null) ...[
              const SizedBox(height: 8),
              Text(
                'Your note: ${app.note}',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
            if (app.history.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(
                'Status timeline',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              for (var index = 0; index < app.history.length; index++)
                _TimelineEvent(
                  label: applicationStatusLabel(app.history[index].toStatus),
                  detail: formatDateTime(app.history[index].createdAt),
                  note: app.history[index].note,
                  color: statusColor(app.history[index].toStatus),
                  last: index == app.history.length - 1,
                ),
            ],
            if (app.canWithdraw) ...[
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _withdrawing ? null : _withdraw,
                  child: _withdrawing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Withdraw application'),
                ),
              ),
            ],
          ],
        );
      },
    );
    return widget.featured
        ? AccentCard(stacked: widget.stacked, child: content)
        : SectionCard(child: content);
  }
}

// ---------------------------------------------------------------------------
// Profile tab
// ---------------------------------------------------------------------------

class _ProfileTab extends ConsumerWidget {
  const _ProfileTab({required this.bootstrap});

  final Bootstrap bootstrap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repositoryProvider);
    return AsyncView<StudentProfileBundle>(
      loader: repo.getStudentProfile,
      builder: (context, bundle, reload) {
        return _ProfileContent(
          bundle: bundle,
          profile: bootstrap.profile,
          reload: reload,
        );
      },
    );
  }
}

class _ProfileContent extends ConsumerStatefulWidget {
  const _ProfileContent({
    required this.bundle,
    required this.profile,
    required this.reload,
  });

  final StudentProfileBundle bundle;
  final Profile profile;
  final Future<void> Function() reload;

  @override
  ConsumerState<_ProfileContent> createState() => _ProfileContentState();
}

class _ProfileContentState extends ConsumerState<_ProfileContent> {
  late final TextEditingController _headlineController;
  late final TextEditingController _locationController;
  late final TextEditingController _phoneController;

  bool _savingProfile = false;
  bool _uploadingResume = false;
  String? _uploadingProofId;

  Future<void> _pickProof(Education education) async {
    if (_uploadingProofId != null) return;
    PlatformFile? picked;
    try {
      picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg'],
      );
    } catch (error) {
      if (!mounted) return;
      showMessage(context, friendlyError(error), error: true);
      return;
    }
    final file = picked;
    if (file == null) return;
    final lower = file.name.toLowerCase();
    if (!(lower.endsWith('.pdf') ||
        lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg'))) {
      if (!mounted) return;
      showMessage(context, 'Upload a PDF or image file as proof.', error: true);
      return;
    }
    setState(() => _uploadingProofId = education.id);
    try {
      final size = file.lengthSync() ?? await file.length() ?? 0;
      if (size > 5 * 1024 * 1024) {
        if (!mounted) return;
        showMessage(context, 'Proof must be 5 MB or smaller.', error: true);
        return;
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        if (!mounted) return;
        showMessage(context, 'Proof must be 5 MB or smaller.', error: true);
        return;
      }
      await ref
          .read(repositoryProvider)
          .submitEducationProof(
            educationId: education.id,
            bytes: bytes,
            filename: file.name,
            previousPath: education.proofPath,
          );
      await widget.reload();
      if (!mounted) return;
      showMessage(context, 'Proof submitted for verification.');
    } catch (error) {
      if (!mounted) return;
      showMessage(context, friendlyError(error), error: true);
    } finally {
      if (mounted) setState(() => _uploadingProofId = null);
    }
  }

  @override
  void initState() {
    super.initState();
    final profile = widget.bundle.profile;
    _headlineController = TextEditingController(text: profile?.headline ?? '');
    _locationController = TextEditingController(text: profile?.location ?? '');
    _phoneController = TextEditingController(text: profile?.phone ?? '');
  }

  @override
  void dispose() {
    _headlineController.dispose();
    _locationController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    final headline = _headlineController.text.trim();
    final location = _locationController.text.trim();
    final phone = _phoneController.text.trim();
    if (headline.length > 120) {
      showMessage(
        context,
        'Headline must be 120 characters or fewer.',
        error: true,
      );
      return;
    }
    if (location.length > 100) {
      showMessage(
        context,
        'Location must be 100 characters or fewer.',
        error: true,
      );
      return;
    }
    if (phone.length > 30) {
      showMessage(
        context,
        'Phone must be 30 characters or fewer.',
        error: true,
      );
      return;
    }
    setState(() {
      _savingProfile = true;
    });
    try {
      await ref
          .read(repositoryProvider)
          .saveStudentProfile(
            headline: headline,
            location: location,
            phone: phone,
          );
      await widget.reload();
      if (!mounted) return;
      showMessage(context, 'Profile saved.');
    } catch (error) {
      if (!mounted) return;
      showMessage(context, friendlyError(error), error: true);
    } finally {
      if (mounted) {
        setState(() {
          _savingProfile = false;
        });
      }
    }
  }

  Future<void> _pickResume() async {
    if (_uploadingResume) return;
    PlatformFile? picked;
    try {
      picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
    } catch (error) {
      if (!mounted) return;
      showMessage(context, friendlyError(error), error: true);
      return;
    }
    final file = picked;
    if (file == null) return;
    if (!file.name.toLowerCase().endsWith('.pdf')) {
      if (!mounted) return;
      showMessage(context, 'Only PDF resumes are accepted.', error: true);
      return;
    }
    setState(() {
      _uploadingResume = true;
    });
    try {
      final size = file.lengthSync() ?? await file.length() ?? 0;
      if (size > 5 * 1024 * 1024) {
        if (!mounted) return;
        showMessage(context, 'Resume must be 5 MB or smaller.', error: true);
        return;
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        if (!mounted) return;
        showMessage(context, 'Resume must be 5 MB or smaller.', error: true);
        return;
      }
      await ref
          .read(repositoryProvider)
          .uploadResume(
            bytes: bytes,
            filename: file.name,
            previousPath: widget.bundle.profile?.resumePath,
          );
      await widget.reload();
      if (!mounted) return;
      showMessage(context, 'Resume uploaded.');
    } catch (error) {
      if (!mounted) return;
      showMessage(context, friendlyError(error), error: true);
    } finally {
      if (mounted) {
        setState(() {
          _uploadingResume = false;
        });
      }
    }
  }

  Future<void> _editEducation({Education? existing}) async {
    final draft = await showDialog<_EducationDraft>(
      context: context,
      builder: (_) => _EducationDialog(existing: existing),
    );
    if (draft == null) return;
    try {
      await ref
          .read(repositoryProvider)
          .saveEducation(
            educationId: existing?.id,
            institution: draft.institution,
            degree: draft.degree,
            fieldOfStudy: draft.fieldOfStudy,
            startYear: draft.startYear,
            endYear: draft.endYear,
            cgpa: draft.cgpa,
          );
      await widget.reload();
      if (!mounted) return;
      showMessage(
        context,
        existing == null ? 'Education added.' : 'Education updated.',
      );
    } catch (error) {
      if (!mounted) return;
      showMessage(context, friendlyError(error), error: true);
    }
  }

  Future<void> _deleteEducation(Education education) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete education?',
      message:
          '${education.institution} — ${education.degree} will be removed from your profile.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(repositoryProvider).deleteEducation(education.id);
      await widget.reload();
      if (!mounted) return;
      showMessage(context, 'Education removed.');
    } catch (error) {
      if (!mounted) return;
      showMessage(context, friendlyError(error), error: true);
    }
  }

  Future<void> _editSkills() async {
    final initial = widget.bundle.skills
        .map((skill) => skill.id)
        .where((id) => id > 0)
        .toSet();
    final selected = await showDialog<Set<int>>(
      context: context,
      builder: (_) =>
          _SkillsDialog(catalog: widget.bundle.skillCatalog, initial: initial),
    );
    if (selected == null) return;
    try {
      final ids = selected.toList()..sort();
      await ref.read(repositoryProvider).setStudentSkills(ids);
      await widget.reload();
      if (!mounted) return;
      showMessage(context, 'Skills updated.');
    } catch (error) {
      if (!mounted) return;
      showMessage(context, friendlyError(error), error: true);
    }
  }

  Widget _educationEntry(Education education) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.school_outlined, color: scheme.primary),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      education.institution,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      education.summary,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          StatusChip(
            label:
                verificationStatusLabels[education.verificationStatus] ??
                education.verificationStatus,
            color: statusColor(education.verificationStatus),
          ),
          const SizedBox(height: 16),
          Text(
            education.hasProof
                ? education.proofFilename ?? 'Proof uploaded'
                : 'Add a document to request education verification.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (education.verificationStatus == 'rejected' &&
              (education.verificationNote ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Reviewer note: ${education.verificationNote}',
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _uploadingProofId == null
                    ? () => _pickProof(education)
                    : null,
                icon: _uploadingProofId == education.id
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file_outlined),
                label: Text(
                  education.hasProof ? 'Replace proof' : 'Upload proof',
                ),
              ),
              TextButton.icon(
                onPressed: () => _editEducation(existing: education),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit'),
              ),
              TextButton.icon(
                onPressed: () => _deleteEducation(education),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Delete'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final profile = widget.bundle.profile;
    final displayName = widget.profile.displayName;
    final initials = displayName
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((part) => part.isEmpty ? '' : part[0].toUpperCase())
        .join();
    final skills = widget.bundle.skills;
    final educations = widget.bundle.educations;
    return _StudentPage(
      child: RefreshIndicator(
        onRefresh: widget.reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            const Text('Your details, documents, and skills.'),
            const SizedBox(height: 24),
            SectionCard(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: AppPalette.lavender,
                        foregroundColor: AppPalette.ink,
                        child: Text(
                          initials.isEmpty ? '?' : initials,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayName,
                              style: theme.textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              widget.profile.email,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _StudentTag(
                        icon: Icons.school_outlined,
                        label:
                            '${educations.length} education ${educations.length == 1 ? 'entry' : 'entries'}',
                      ),
                      _StudentTag(
                        icon: Icons.auto_awesome_outlined,
                        label: '${skills.length} skills',
                      ),
                      _StudentTag(
                        icon: Icons.description_outlined,
                        label: profile?.hasResume == true
                            ? 'Resume uploaded'
                            : 'Resume needed',
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            _StudentColumns(
              main: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionCard(
                    title: 'About you',
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Give recruiters a clear introduction and a way to reach you.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 24),
                            TextField(
                              controller: _headlineController,
                              maxLength: 120,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: const InputDecoration(
                                labelText: 'Headline',
                                hintText:
                                    'e.g. CSE student interested in mobile development',
                                prefixIcon: Icon(Icons.badge_outlined),
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: _locationController,
                              maxLength: 100,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'Location',
                                hintText: 'e.g. Bengaluru, Karnataka',
                                prefixIcon: Icon(Icons.place_outlined),
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: _phoneController,
                              maxLength: 30,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'Phone (optional)',
                                hintText: 'e.g. +91 98765 43210',
                                prefixIcon: Icon(Icons.phone_outlined),
                              ),
                            ),
                            const SizedBox(height: 16),
                            LoadingButton(
                              label: 'Save profile',
                              icon: Icons.check_rounded,
                              loading: _savingProfile,
                              onPressed: _saveProfile,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SectionCard(
                    title: 'Education',
                    trailing: TextButton.icon(
                      onPressed: () => _editEducation(),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add'),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Your academic details support eligibility checks. Upload a PDF or image proof up to 5 MB for verification.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (educations.isEmpty)
                          const EmptyView(
                            icon: Icons.school_outlined,
                            title: 'Add your education',
                            message:
                                'Use Add to share your institution, degree, years of study and CGPA.',
                          )
                        else
                          for (final education in educations) ...[
                            _educationEntry(education),
                            if (education != educations.last)
                              const SizedBox(height: 16),
                          ],
                      ],
                    ),
                  ),
                ],
              ),
              aside: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionCard(
                    title: 'Your resume',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Icon(
                          profile?.hasResume == true
                              ? Icons.picture_as_pdf_rounded
                              : Icons.upload_file_rounded,
                          size: 40,
                          color: scheme.primary,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          profile?.resumeFilename ??
                              'Let your experience speak.',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          profile?.resumeSizeBytes != null
                              ? '${formatFileSize(profile!.resumeSizeBytes!)} · PDF'
                              : 'Upload a PDF resume up to 5 MB to support your applications.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 24),
                        LoadingButton(
                          label: profile?.hasResume == true
                              ? 'Replace resume'
                              : 'Upload PDF resume',
                          icon: Icons.upload_rounded,
                          loading: _uploadingResume,
                          onPressed: _pickResume,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  SectionCard(
                    title: 'Skills',
                    trailing: TextButton.icon(
                      onPressed: _editSkills,
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit'),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Choose the skills that reflect what you can do.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (skills.isEmpty)
                          const Text(
                            'No skills selected yet. Tap Edit to browse the catalog.',
                          )
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final skill in skills)
                                Chip(label: Text(skill.name)),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  const SectionHeading(title: 'Account & privacy'),
                  const SizedBox(height: 16),
                  SectionCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.privacy_tip_outlined),
                          title: const Text('Privacy Policy'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const PrivacyPolicyScreen(),
                            ),
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.gavel_outlined),
                          title: const Text('Terms of Use'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const TermsScreen(),
                            ),
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.delete_forever_outlined,
                            color: scheme.error,
                          ),
                          title: Text(
                            'Delete my account',
                            style: TextStyle(color: scheme.error),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => confirmDeleteAccount(context, ref),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class _EducationDraft {
  const _EducationDraft({
    required this.institution,
    required this.degree,
    required this.fieldOfStudy,
    required this.startYear,
    required this.endYear,
    this.cgpa,
  });

  final String institution;
  final String degree;
  final String fieldOfStudy;
  final int startYear;
  final int endYear;
  final double? cgpa;
}

class _EducationDialog extends StatefulWidget {
  const _EducationDialog({this.existing});

  final Education? existing;

  @override
  State<_EducationDialog> createState() => _EducationDialogState();
}

class _EducationDialogState extends State<_EducationDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _institutionController;
  late final TextEditingController _degreeController;
  late final TextEditingController _fieldController;
  late final TextEditingController _startYearController;
  late final TextEditingController _endYearController;
  late final TextEditingController _cgpaController;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _institutionController = TextEditingController(
      text: existing?.institution ?? '',
    );
    _degreeController = TextEditingController(text: existing?.degree ?? '');
    _fieldController = TextEditingController(
      text: existing?.fieldOfStudy ?? '',
    );
    _startYearController = TextEditingController(
      text: existing?.startYear?.toString() ?? '',
    );
    _endYearController = TextEditingController(
      text: existing?.endYear?.toString() ?? '',
    );
    _cgpaController = TextEditingController(
      text: existing?.cgpa == null ? '' : existing!.cgpa.toString(),
    );
  }

  @override
  void dispose() {
    _institutionController.dispose();
    _degreeController.dispose();
    _fieldController.dispose();
    _startYearController.dispose();
    _endYearController.dispose();
    _cgpaController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final institution = _institutionController.text.trim();
    final degree = _degreeController.text.trim();
    final field = _fieldController.text.trim();
    final startYear = int.parse(_startYearController.text.trim());
    final endYear = int.parse(_endYearController.text.trim());
    final cgpaText = _cgpaController.text.trim();
    final cgpa = cgpaText.isEmpty ? null : double.tryParse(cgpaText);
    Navigator.of(context).pop(
      _EducationDraft(
        institution: institution,
        degree: degree,
        fieldOfStudy: field,
        startYear: startYear,
        endYear: endYear,
        cgpa: cgpa,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return AlertDialog(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      icon: const Icon(Icons.school_outlined),
      title: Text(editing ? 'Edit education' : 'Add education'),
      insetPadding: const EdgeInsets.all(16),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SectionHeading(
                  title: 'Academic details',
                  subtitle:
                      'Add accurate details for recruiter reviews and eligibility checks.',
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _institutionController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Institution'),
                  validator: (value) {
                    final text = (value ?? '').trim();
                    if (text.length < 2 || text.length > 160) {
                      return 'Institution must be 2–160 characters.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _degreeController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Degree',
                    hintText: 'e.g. B.Tech',
                  ),
                  validator: (value) {
                    final text = (value ?? '').trim();
                    if (text.length < 2 || text.length > 80) {
                      return 'Degree must be 2–80 characters.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _fieldController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Field of study',
                    hintText: 'e.g. Computer Science',
                  ),
                  validator: (value) {
                    final text = (value ?? '').trim();
                    if (text.length < 2 || text.length > 80) {
                      return 'Field of study must be 2–80 characters.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                const SectionHeading(title: 'Study period'),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _startYearController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Start year',
                        ),
                        validator: (value) {
                          final year = int.tryParse((value ?? '').trim());
                          if (year == null || year < 1980 || year > 2100) {
                            return '1980–2100';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _endYearController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'End year',
                        ),
                        validator: (value) {
                          final year = int.tryParse((value ?? '').trim());
                          if (year == null || year < 1980 || year > 2100) {
                            return '1980–2100';
                          }
                          final start = int.tryParse(
                            _startYearController.text.trim(),
                          );
                          if (start != null && year < start) {
                            return 'Must be ≥ start';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _cgpaController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'CGPA (optional)',
                    hintText: 'e.g. 8.4',
                  ),
                  validator: (value) {
                    final text = (value ?? '').trim();
                    if (text.isEmpty) return null;
                    final cgpa = double.tryParse(text);
                    if (cgpa == null || cgpa < 0 || cgpa > 10) {
                      return 'Enter a CGPA between 0 and 10.';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(editing ? 'Save education' : 'Add education'),
        ),
      ],
    );
  }
}

class _SkillsDialog extends StatefulWidget {
  const _SkillsDialog({required this.catalog, required this.initial});

  final List<Skill> catalog;
  final Set<int> initial;

  @override
  State<_SkillsDialog> createState() => _SkillsDialogState();
}

class _SkillsDialogState extends State<_SkillsDialog> {
  final _searchController = TextEditingController();
  late Set<int> _selected;

  @override
  void initState() {
    super.initState();
    _selected = {...widget.initial};
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim().toLowerCase();
    final catalog = widget.catalog.where((skill) {
      if (query.isEmpty) return true;
      return skill.name.toLowerCase().contains(query) ||
          skill.slug.toLowerCase().contains(query);
    }).toList();
    return AlertDialog(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      icon: const Icon(Icons.auto_awesome_outlined),
      title: const Text('Your skill set'),
      insetPadding: const EdgeInsets.all(16),
      content: SizedBox(
        width: 480,
        height: MediaQuery.sizeOf(context).height * 0.5,
        child: Column(
          children: [
            const SectionHeading(
              title: 'Choose your skills',
              subtitle:
                  'Select from the catalog. Search to find a specific skill.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Search skills',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: catalog.isEmpty
                  ? const EmptyView(
                      icon: Icons.search_off_rounded,
                      title: 'No matching skills',
                    )
                  : ListView.separated(
                      itemCount: catalog.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final skill = catalog[index];
                        return CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(skill.name),
                          value: _selected.contains(skill.id),
                          controlAffinity: ListTileControlAffinity.leading,
                          onChanged: skill.id <= 0
                              ? null
                              : (value) => setState(() {
                                  if (value == true) {
                                    _selected.add(skill.id);
                                  } else {
                                    _selected.remove(skill.id);
                                  }
                                }),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${_selected.length} selected',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_selected),
          child: Text('Save ${_selected.length} skills'),
        ),
      ],
    );
  }
}

class _StudentPage extends StatelessWidget {
  const _StudentPage({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1120),
      child: child,
    ),
  );
}

class _StudentColumns extends StatelessWidget {
  const _StudentColumns({required this.main, required this.aside});

  final Widget main;
  final Widget aside;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 800) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [main, const SizedBox(height: 24), aside],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 3, child: main),
          const SizedBox(width: 24),
          Expanded(flex: 2, child: aside),
        ],
      );
    },
  );
}

class _StudentTag extends StatelessWidget {
  const _StudentTag({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: Border.all(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.18),
        ),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Flexible(child: Text(label, style: theme.textTheme.bodySmall)),
        ],
      ),
    );
  }
}

class _CareerDestination extends StatelessWidget {
  const _CareerDestination({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.action,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AccentCard(
    color: color,
    child: Builder(
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 28),
              const Spacer(),
              IconButton(
                tooltip: action,
                onPressed: onTap,
                icon: const Icon(Icons.north_east_rounded),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: onTap,
            icon: const Icon(Icons.arrow_forward_rounded),
            label: Text(action),
          ),
        ],
      ),
    ),
  );
}

class _CircleAction extends StatelessWidget {
  const _CircleAction({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(left: 8),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: child,
  );
}

class _CompanyIdentity extends StatelessWidget {
  const _CompanyIdentity({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((word) => word.isEmpty ? '' : word[0].toUpperCase())
        .join();
    return CircleAvatar(
      radius: 24,
      backgroundColor: Colors.white,
      foregroundColor: AppPalette.ink,
      child: Text(
        initials,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _OpportunitySearch extends StatelessWidget {
  const _OpportunitySearch({
    required this.controller,
    required this.onSearch,
    required this.onChanged,
  });

  final TextEditingController controller;
  final VoidCallback onSearch;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    style: const TextStyle(color: AppPalette.ink),
    cursorColor: AppPalette.ink,
    textInputAction: TextInputAction.search,
    onSubmitted: (_) => onSearch(),
    onChanged: onChanged,
    decoration: InputDecoration(
      hintText: 'Search internships',
      hintStyle: const TextStyle(color: AppPalette.ink),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: const BorderSide(color: AppPalette.violet, width: 2),
      ),
      suffixIcon: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, child) {
              if (value.text.isEmpty) return const SizedBox.shrink();
              return IconButton(
                tooltip: 'Clear',
                color: AppPalette.ink,
                onPressed: () {
                  controller.clear();
                  onChanged('');
                  onSearch();
                },
                icon: const Icon(Icons.close_rounded),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.all(6),
            child: IconButton.filled(
              tooltip: 'Search internships',
              style: IconButton.styleFrom(
                backgroundColor: AppPalette.ink,
                foregroundColor: Colors.white,
              ),
              onPressed: onSearch,
              icon: const Icon(Icons.search_rounded),
            ),
          ),
        ],
      ),
    ),
  );
}

class _StudentShortcut extends StatelessWidget {
  const _StudentShortcut({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected
        ? Theme.of(context).colorScheme.surfaceContainerHighest
        : Theme.of(context).colorScheme.surfaceContainerLow,
    borderRadius: BorderRadius.circular(24),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: LayoutBuilder(
          builder: (context, constraints) => constraints.maxWidth < 160
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, size: 24),
                    const SizedBox(height: 8),
                    Text(label),
                  ],
                )
              : Row(
                  children: [
                    Icon(icon, size: 24),
                    const SizedBox(width: 12),
                    Expanded(child: Text(label)),
                  ],
                ),
        ),
      ),
    ),
  );
}

class _TimelineEvent extends StatelessWidget {
  const _TimelineEvent({
    required this.label,
    required this.detail,
    required this.color,
    required this.last,
    this.note,
  });

  final String label;
  final String detail;
  final String? note;
  final Color color;
  final bool last;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 20,
          child: Column(
            children: [
              Container(
                width: 12,
                height: 12,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: last ? Colors.transparent : color,
                  border: Border.all(color: color, width: last ? 3 : 1),
                ),
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 1,
                    color: color.withValues(alpha: 0.4),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: last ? 0 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.bodyLarge),
                const SizedBox(height: 4),
                Text(detail, style: Theme.of(context).textTheme.bodySmall),
                if (note != null) ...[
                  const SizedBox(height: 4),
                  Text(note!, style: Theme.of(context).textTheme.bodyMedium),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
