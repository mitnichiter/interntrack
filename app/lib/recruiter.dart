import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

final _internshipsRevisionProvider = StateProvider<int>((ref) => 0);

Widget _labeledDropdown<T>({
  required String label,
  required T value,
  required Map<T, String> items,
  required ValueChanged<T?> onChanged,
}) {
  return InputDecorator(
    decoration: InputDecoration(
      labelText: label,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        isExpanded: true,
        items: items.entries
            .map(
              (entry) => DropdownMenuItem<T>(
                value: entry.key,
                child: Text(entry.value, overflow: TextOverflow.ellipsis),
              ),
            )
            .toList(),
        onChanged: onChanged,
      ),
    ),
  );
}

Future<void> _signOutFlow(BuildContext context, WidgetRef ref) async {
  final confirmed = await showConfirmDialog(
    context,
    title: 'Sign out?',
    message: 'You will need to sign in again to manage internships.',
    confirmLabel: 'Sign out',
  );
  if (!confirmed) return;
  try {
    await ref.read(repositoryProvider).signOut();
  } catch (error) {
    if (!context.mounted) return;
    showMessage(context, friendlyError(error), error: true);
  }
}

String _initialsFor(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '?';
  return trimmed
      .split(RegExp(r'\s+'))
      .take(2)
      .map((part) => part.isEmpty ? '' : part[0].toUpperCase())
      .join();
}

class _RecruiterList extends StatelessWidget {
  const _RecruiterList({required this.children, this.form = false});

  final List<Widget> children;
  final bool form;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = form ? 560.0 : 1120.0;
        final horizontal = constraints.maxWidth > maxWidth + 32
            ? (constraints.maxWidth - maxWidth) / 2
            : 16.0;
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(horizontal, 24, horizontal, 32),
          children: children,
        );
      },
    );
  }
}

class _RecruiterColumns extends StatelessWidget {
  const _RecruiterColumns({required this.children, this.minimumWidth = 320});

  final List<Widget> children;
  final double minimumWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= minimumWidth * 2 + 16
            ? (constraints.maxWidth / (minimumWidth + 16)).floor()
            : 1;
        final width = (constraints.maxWidth - (columns - 1) * 16) / columns;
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

class _RecruiterPill extends StatelessWidget {
  const _RecruiterPill(this.label, {this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: foreground.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _RecruiterShortcut extends StatelessWidget {
  const _RecruiterShortcut({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecruiterTrackEntry extends StatelessWidget {
  const _RecruiterTrackEntry({
    required this.child,
    required this.color,
    this.last = false,
  });

  final Widget child;
  final Color color;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 20,
            child: Column(
              children: [
                const SizedBox(height: 7),
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 1,
                      color: color.withValues(alpha: 0.35),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 20),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class RecruiterShell extends ConsumerStatefulWidget {
  const RecruiterShell({super.key, required this.bootstrap});

  final Bootstrap bootstrap;

  @override
  ConsumerState<RecruiterShell> createState() => _RecruiterShellState();
}

class _RecruiterShellState extends ConsumerState<RecruiterShell> {
  int _index = 0;

  Future<void> _openEditor([RecruiterInternship? existing]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _InternshipEditorScreen(existing: existing),
      ),
    );
    if (saved == true) {
      ref.read(_internshipsRevisionProvider.notifier).state++;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.bootstrap.company == null) {
      return _CompanySetupScreen(profile: widget.bootstrap.profile);
    }
    final content = IndexedStack(
      index: _index,
      children: [
        _InternshipsTab(
          onCreate: () => _openEditor(),
          onApplicants: () => setState(() => _index = 1),
        ),
        const _ApplicantsTab(),
        const _CompanyTab(),
      ],
    );
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(
          const ['Hiring', 'Applicants', 'Company'][_index],
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        actions: [
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: const NotificationBell(),
          ),
          const SizedBox(width: 8),
          IconButton.outlined(
            tooltip: _index == 0 ? 'New internship' : 'Sign out',
            icon: Icon(_index == 0 ? Icons.add_rounded : Icons.logout_rounded),
            onPressed: _index == 0
                ? () => _openEditor()
                : () => _signOutFlow(context, ref),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(child: content),
      bottomNavigationBar: FloatingDock(
        selectedIndex: _index,
        onSelected: (index) => setState(() => _index = index),
        destinations: const [
          DockDestination(icon: Icons.work_outline_rounded, label: 'Hiring'),
          DockDestination(
            icon: Icons.people_outline_rounded,
            label: 'Applicants',
          ),
          DockDestination(icon: Icons.business_outlined, label: 'Company'),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Company setup (first-time recruiter)
// ---------------------------------------------------------------------------

class _CompanySetupScreen extends ConsumerStatefulWidget {
  const _CompanySetupScreen({required this.profile});

  final Profile profile;

  @override
  ConsumerState<_CompanySetupScreen> createState() =>
      _CompanySetupScreenState();
}

class _CompanySetupScreenState extends ConsumerState<_CompanySetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _websiteController = TextEditingController();
  final _sectorController = TextEditingController();
  final _sizeController = TextEditingController();
  final _locationController = TextEditingController();
  final _aboutController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _websiteController.dispose();
    _sectorController.dispose();
    _sizeController.dispose();
    _locationController.dispose();
    _aboutController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
    });
    try {
      await ref
          .read(repositoryProvider)
          .createCompany(
            name: _nameController.text.trim(),
            website: _websiteController.text.trim(),
            sector: _sectorController.text.trim(),
            size: _sizeController.text.trim(),
            location: _locationController.text.trim(),
            about: _aboutController.text.trim(),
          );
      if (!mounted) return;
      ref.read(bootstrapRevisionProvider.notifier).state++;
      showMessage(context, 'Company profile created.');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
      });
      showMessage(context, friendlyError(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Set up your company'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => _signOutFlow(context, ref),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: _RecruiterList(
            form: true,
            children: [
              Text(
                'Company details',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'Welcome, ${widget.profile.displayName}. Add your company to start posting internships.',
              ),
              const SizedBox(height: 24),
              SectionCard(
                title: 'Company identity',
                child: Column(
                  children: [
                    TextFormField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Company name *',
                      ),
                      validator: (value) {
                        final text = (value ?? '').trim();
                        if (text.isEmpty || text.length > 120) {
                          return 'Enter a company name (1–120 characters).';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _websiteController,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Website',
                        hintText: 'https://example.com',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _sectorController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Sector',
                        hintText: 'e.g. Software',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _sizeController,
                      decoration: const InputDecoration(
                        labelText: 'Company size',
                        hintText: 'e.g. 11–50',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              SectionCard(
                title: 'Location & story',
                child: Column(
                  children: [
                    TextFormField(
                      controller: _locationController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Head office location',
                        hintText: 'e.g. Pune, Maharashtra',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _aboutController,
                      maxLines: 4,
                      maxLength: 2000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'About the company',
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              LoadingButton(
                label: 'Create company profile',
                loading: _submitting,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Internships tab
// ---------------------------------------------------------------------------

class _InternshipsTab extends ConsumerStatefulWidget {
  const _InternshipsTab({required this.onCreate, required this.onApplicants});

  final VoidCallback onCreate;
  final VoidCallback onApplicants;

  @override
  ConsumerState<_InternshipsTab> createState() => _InternshipsTabState();
}

class _InternshipsTabState extends ConsumerState<_InternshipsTab> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final revision = ref.watch(_internshipsRevisionProvider);
    final repo = ref.watch(repositoryProvider);
    return AsyncView<List<RecruiterInternship>>(
      key: ValueKey('recruiter-internships-$revision'),
      loader: repo.listRecruiterInternships,
      builder: (context, items, reload) {
        final query = _query.trim().toLowerCase();
        final visible = query.isEmpty
            ? items
            : items
                  .where((item) => item.title.toLowerCase().contains(query))
                  .toList();
        return RefreshIndicator(
          onRefresh: reload,
          child: _RecruiterList(
            children: [
              TextField(
                onChanged: (value) => setState(() => _query = value),
                style: const TextStyle(color: AppPalette.ink),
                cursorColor: AppPalette.ink,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: 'Search your postings',
                  hintStyle: TextStyle(color: Color(0xFF555555)),
                  filled: true,
                  fillColor: Colors.white,
                  prefixIconColor: AppPalette.ink,
                  prefixIcon: Icon(Icons.search_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(40)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(40)),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _RecruiterColumns(
                minimumWidth: 140,
                children: [
                  _RecruiterShortcut(
                    icon: Icons.add_rounded,
                    label: 'New internship',
                    onTap: widget.onCreate,
                  ),
                  _RecruiterShortcut(
                    icon: Icons.people_outline_rounded,
                    label: 'Review applicants',
                    onTap: widget.onApplicants,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _RecruiterPill('${items.length} postings'),
                  _RecruiterPill(
                    '${items.where((item) => item.isPublished).length} published',
                  ),
                  _RecruiterPill(
                    '${items.fold<int>(0, (total, item) => total + item.applicantCount)} applications',
                  ),
                ],
              ),
              const SizedBox(height: 24),
              SectionHeading(
                title: 'Your postings (${visible.length})',
                subtitle: query.isEmpty ? null : 'Results for “$_query”',
              ),
              const SizedBox(height: 16),
              if (items.isEmpty)
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Create your first opportunity',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Draft a role, choose skills and eligibility, then publish when you are ready.',
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: widget.onCreate,
                        child: const Text('New internship'),
                      ),
                    ],
                  ),
                )
              else if (visible.isEmpty)
                const SectionCard(
                  child: Text(
                    'No postings match this search. Try another title.',
                  ),
                )
              else
                _RecruiterColumns(
                  minimumWidth: 400,
                  children: [
                    for (var i = 0; i < visible.length; i++)
                      _RecruiterInternshipCard(
                        item: visible[i],
                        stacked: i == 0,
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

class _RecruiterInternshipCard extends ConsumerStatefulWidget {
  const _RecruiterInternshipCard({required this.item, this.stacked = false});

  final RecruiterInternship item;
  final bool stacked;

  @override
  ConsumerState<_RecruiterInternshipCard> createState() =>
      _RecruiterInternshipCardState();
}

class _RecruiterInternshipCardState
    extends ConsumerState<_RecruiterInternshipCard> {
  bool _busy = false;

  void _bump() {
    ref.read(_internshipsRevisionProvider.notifier).state++;
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _InternshipEditorScreen(existing: widget.item),
      ),
    );
    if (saved == true) _bump();
  }

  Future<void> _publish() async {
    final item = widget.item;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Publish internship?',
      message:
          '${item.title} will become visible to students and start accepting applications until the deadline.',
      confirmLabel: 'Publish',
    );
    if (!confirmed) return;
    setState(() => _busy = true);
    try {
      await ref.read(repositoryProvider).publishInternship(item.id);
      if (!mounted) return;
      _bump();
      showMessage(context, 'Internship published.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showMessage(context, friendlyError(error), error: true);
    }
  }

  Future<void> _close() async {
    final item = widget.item;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Close internship?',
      message:
          '${item.title} will stop accepting new applications. This cannot be undone.',
      confirmLabel: 'Close internship',
      destructive: true,
    );
    if (!confirmed) return;
    setState(() => _busy = true);
    try {
      await ref.read(repositoryProvider).closeInternship(item.id);
      if (!mounted) return;
      _bump();
      showMessage(context, 'Internship closed.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showMessage(context, friendlyError(error), error: true);
    }
  }

  Future<void> _viewApplicants() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ApplicantsScreen(initialInternshipId: widget.item.id),
      ),
    );
    if (mounted) _bump();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final canEdit = item.isDraft || item.isPublished;
    return AccentCard(
      color: item.isDraft
          ? AppPalette.yellow
          : item.isPublished
          ? AppPalette.lavender
          : AppPalette.coral,
      stacked: widget.stacked,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _RecruiterPill(
                internshipStatusLabel(item.status),
                color: AppPalette.ink,
              ),
              _RecruiterPill(
                '${item.applicantCount} applications',
                color: AppPalette.ink,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            item.title,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: AppPalette.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${item.stipendPeriod == 'unpaid' ? 'Unpaid' : formatStipendShort(item.stipendAmountPaise, item.stipendPeriod)} · ${item.durationWeeks} weeks · ${item.openings} openings',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppPalette.ink),
          ),
          const SizedBox(height: 24),
          _RecruiterTrackEntry(
            color: AppPalette.ink,
            child: Text(
              '${item.applicantCount} applications received',
              style: const TextStyle(color: AppPalette.ink),
            ),
          ),
          _RecruiterTrackEntry(
            color: AppPalette.ink,
            last: true,
            child: Text(
              'Apply by ${formatDate(item.applicationDeadline)}\n${formatDeadline(item.applicationDeadline)}',
              style: const TextStyle(color: AppPalette.ink),
            ),
          ),
          if (item.statusCounts.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in item.statusCounts.entries)
                  if (entry.value > 0)
                    _RecruiterPill(
                      '${applicationStatusLabel(entry.key)}: ${entry.value}',
                      color: AppPalette.ink,
                    ),
              ],
            ),
          ],
          const SizedBox(height: 24),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canEdit)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _edit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit'),
                ),
              if (item.isDraft)
                FilledButton.icon(
                  onPressed: _busy ? null : _publish,
                  icon: const Icon(Icons.publish_rounded, size: 18),
                  label: const Text('Publish'),
                ),
              if (item.isPublished)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _close,
                  icon: const Icon(Icons.lock_outline_rounded, size: 18),
                  label: const Text('Close'),
                ),
              FilledButton.tonalIcon(
                onPressed: _busy ? null : _viewApplicants,
                icon: const Icon(Icons.people_outline_rounded, size: 18),
                label: const Text('Applicants'),
              ),
            ],
          ),
          if (_busy)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppPalette.ink,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Updating…',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: AppPalette.ink),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Internship editor
// ---------------------------------------------------------------------------

class _InternshipEditorScreen extends ConsumerStatefulWidget {
  const _InternshipEditorScreen({this.existing});

  final RecruiterInternship? existing;

  @override
  ConsumerState<_InternshipEditorScreen> createState() =>
      _InternshipEditorScreenState();
}

class _InternshipEditorScreenState
    extends ConsumerState<_InternshipEditorScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _responsibilitiesController;
  late final TextEditingController _cityController;
  late final TextEditingController _durationController;
  late final TextEditingController _stipendController;
  late final TextEditingController _openingsController;
  late final TextEditingController _deadlineController;
  late final TextEditingController _startDateController;

  String _workMode = 'onsite';
  String _commitment = 'full_time';
  String _stipendPeriod = 'month';
  DateTime? _deadline;
  DateTime? _startDate;

  List<Skill> _skillCatalog = [];
  bool _loadingSkills = true;
  String _skillFilter = '';
  Set<String> _selectedSkills = {};

  List<Map<String, dynamic>> _rules = [];

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _descriptionController = TextEditingController(
      text: existing?.description ?? '',
    );
    _responsibilitiesController = TextEditingController(
      text: existing?.responsibilities ?? '',
    );
    _cityController = TextEditingController(text: existing?.locationCity ?? '');
    _durationController = TextEditingController(
      text: existing?.durationWeeks.toString() ?? '',
    );
    _openingsController = TextEditingController(
      text: existing?.openings.toString() ?? '1',
    );
    _deadlineController = TextEditingController();
    _startDateController = TextEditingController();
    if (existing != null) {
      _workMode = existing.workMode;
      _commitment = existing.commitment;
      _stipendPeriod = existing.stipendPeriod;
      _deadline = existing.applicationDeadline;
      _startDate = existing.startDate;
      _deadlineController.text = formatDateTime(_deadline);
      _startDateController.text = _startDate == null
          ? ''
          : dateToInput(_startDate);
      _stipendController = TextEditingController(
        text: existing.stipendPeriod == 'unpaid'
            ? ''
            : _rupeesToString(existing.stipendAmountPaise),
      );
      _selectedSkills = {...existing.skills};
      final rawRules = asList(existing.rules['all']);
      _rules = rawRules
          .map((entry) => Map<String, dynamic>.from(asMap(entry)))
          .toList();
    } else {
      _stipendController = TextEditingController();
      _deadline = DateTime.now().add(const Duration(days: 14));
      _deadlineController.text = formatDateTime(_deadline);
    }
    _loadSkills();
  }

  String _rupeesToString(int paise) {
    if (paise % 100 == 0) return '${paise ~/ 100}';
    return (paise / 100).toStringAsFixed(2);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _responsibilitiesController.dispose();
    _cityController.dispose();
    _durationController.dispose();
    _stipendController.dispose();
    _openingsController.dispose();
    _deadlineController.dispose();
    _startDateController.dispose();
    super.dispose();
  }

  Future<void> _loadSkills() async {
    try {
      final skills = await ref.read(repositoryProvider).listSkills();
      if (!mounted) return;
      setState(() {
        _skillCatalog = skills;
        _loadingSkills = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingSkills = false;
      });
      showMessage(context, friendlyError(error), error: true);
    }
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final initial = _deadline != null && _deadline!.isAfter(now)
        ? _deadline!
        : now.add(const Duration(days: 14));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 730)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    final combined = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      _deadline = combined;
      _deadlineController.text = formatDateTime(combined);
    });
  }

  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _startDate ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: now.add(const Duration(days: 1095)),
    );
    if (date == null || !mounted) return;
    setState(() {
      _startDate = date;
      _startDateController.text = dateToInput(date);
    });
  }

  Future<void> _editRule({Map<String, dynamic>? leaf, int? index}) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _RuleEditorDialog(initial: leaf),
    );
    if (result == null) return;
    setState(() {
      if (index == null) {
        _rules.add(result);
      } else {
        _rules[index] = result;
      }
    });
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final duration = int.tryParse(_durationController.text.trim());
    if (duration == null || duration < 1 || duration > 52) {
      showMessage(
        context,
        'Duration must be between 1 and 52 weeks.',
        error: true,
      );
      return;
    }
    final openings = int.tryParse(_openingsController.text.trim());
    if (openings == null || openings < 1) {
      showMessage(context, 'Openings must be at least 1.', error: true);
      return;
    }
    var stipendPaise = 0;
    if (_stipendPeriod != 'unpaid') {
      final rupees = double.tryParse(_stipendController.text.trim());
      if (rupees == null || rupees <= 0) {
        showMessage(
          context,
          'Enter a stipend amount greater than 0.',
          error: true,
        );
        return;
      }
      stipendPaise = (rupees * 100).round();
    }
    final deadline = _deadline;
    if (deadline == null) {
      showMessage(context, 'Choose an application deadline.', error: true);
      return;
    }
    final rulesPayload = _rules.isEmpty
        ? null
        : <String, dynamic>{
            'all': _rules
                .map((rule) => Map<String, dynamic>.from(rule))
                .toList(),
          };
    setState(() => _saving = true);
    try {
      await ref
          .read(repositoryProvider)
          .saveInternship(
            internshipId: widget.existing?.id,
            title: _titleController.text.trim(),
            description: _descriptionController.text.trim(),
            responsibilities: _responsibilitiesController.text.trim(),
            workMode: _workMode,
            commitment: _commitment,
            locationCity: _cityController.text.trim(),
            durationWeeks: duration,
            stipendAmountPaise: stipendPaise,
            stipendPeriod: _stipendPeriod,
            openings: openings,
            applicationDeadline: deadline,
            startDate: _startDate,
            rules: rulesPayload,
            skillSlugs: _selectedSkills.toList(),
          );
      if (!mounted) return;
      showMessage(context, 'Internship saved.');
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showMessage(context, friendlyError(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    final scheme = Theme.of(context).colorScheme;
    final query = _skillFilter.trim().toLowerCase();
    final visibleSkills = _skillCatalog.where((skill) {
      if (query.isEmpty) return true;
      return skill.name.toLowerCase().contains(query) ||
          skill.slug.toLowerCase().contains(query);
    }).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Edit internship' : 'New internship'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: _RecruiterList(
            form: true,
            children: [
              Text(
                editing ? 'Posting details' : 'Create a posting',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                editing
                    ? 'Update the role, terms and eligibility below.'
                    : 'Save a draft first. Publish it from Hiring when it is ready.',
              ),
              const SizedBox(height: 24),
              SectionCard(
                title: 'The opportunity',
                child: Column(
                  children: [
                    TextFormField(
                      controller: _titleController,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Title *',
                        hintText: 'e.g. Flutter Mobile Intern',
                      ),
                      validator: (value) {
                        final text = (value ?? '').trim();
                        if (text.length < 2 || text.length > 120) {
                          return 'Title must be 2–120 characters.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _descriptionController,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Description *',
                        alignLabelWithHint: true,
                      ),
                      validator: (value) {
                        final text = (value ?? '').trim();
                        if (text.length < 10) {
                          return 'Describe the role in at least 10 characters.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _responsibilitiesController,
                      maxLines: 3,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Responsibilities (optional)',
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              SectionCard(
                title: 'Work arrangements',
                child: Column(
                  children: [
                    _labeledDropdown<String>(
                      label: 'Work mode',
                      value: _workMode,
                      items: workModeLabels,
                      onChanged: (value) {
                        if (value != null) setState(() => _workMode = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    _labeledDropdown<String>(
                      label: 'Commitment',
                      value: _commitment,
                      items: commitmentLabels,
                      onChanged: (value) {
                        if (value != null) setState(() => _commitment = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _cityController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'City / location',
                        hintText: 'Leave empty for remote roles',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              SectionCard(
                title: 'Terms & timeline',
                child: Column(
                  children: [
                    TextFormField(
                      controller: _durationController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Duration (weeks) *',
                        hintText: '1–52',
                      ),
                      validator: (value) {
                        final weeks = int.tryParse((value ?? '').trim());
                        if (weeks == null || weeks < 1 || weeks > 52) {
                          return '1–52 weeks';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _openingsController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Openings *',
                      ),
                      validator: (value) {
                        final count = int.tryParse((value ?? '').trim());
                        if (count == null || count < 1) return 'At least 1';
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    _labeledDropdown<String>(
                      label: 'Stipend period',
                      value: _stipendPeriod,
                      items: stipendPeriodLabels,
                      onChanged: (value) {
                        if (value != null) {
                          setState(() {
                            _stipendPeriod = value;
                            if (value == 'unpaid') _stipendController.clear();
                          });
                        }
                      },
                    ),
                    if (_stipendPeriod != 'unpaid') ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _stipendController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Stipend amount (₹) *',
                          hintText: 'e.g. 25000',
                          prefixText: '₹ ',
                        ),
                        validator: (value) {
                          if (_stipendPeriod == 'unpaid') return null;
                          final rupees = double.tryParse((value ?? '').trim());
                          if (rupees == null || rupees <= 0) {
                            return 'Enter an amount greater than 0.';
                          }
                          return null;
                        },
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _deadlineController,
                      readOnly: true,
                      onTap: _pickDeadline,
                      decoration: const InputDecoration(
                        labelText: 'Application deadline *',
                        suffixIcon: Icon(Icons.event_outlined),
                      ),
                      validator: (_) =>
                          _deadline == null ? 'Choose a deadline.' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _startDateController,
                      readOnly: true,
                      onTap: _pickStartDate,
                      decoration: InputDecoration(
                        labelText: 'Start date (optional)',
                        suffixIcon: _startDate == null
                            ? const Icon(Icons.event_outlined)
                            : IconButton(
                                tooltip: 'Clear start date',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () {
                                  setState(() {
                                    _startDate = null;
                                    _startDateController.clear();
                                  });
                                },
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              SectionCard(
                title: 'Skills',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${_selectedSkills.length} selected · Choose skills that matter for this role.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      onChanged: (value) {
                        setState(() => _skillFilter = value);
                      },
                      decoration: const InputDecoration(
                        hintText: 'Filter skills',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_loadingSkills)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (visibleSkills.isEmpty)
                      Text(
                        _skillCatalog.isEmpty
                            ? 'No skills available in the catalog.'
                            : 'No skills match your filter.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final skill in visibleSkills)
                            FilterChip(
                              label: Text(skill.name),
                              selected: _selectedSkills.contains(skill.slug),
                              onSelected: (value) {
                                setState(() {
                                  if (value) {
                                    _selectedSkills.add(skill.slug);
                                  } else {
                                    _selectedSkills.remove(skill.slug);
                                  }
                                });
                              },
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              SectionCard(
                title: 'Eligibility',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Students must meet every criterion below to apply. Leave empty to open the internship to all students. Published internships keep previous rule versions for existing applications.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_rules.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'No criteria yet — open to all students.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      )
                    else
                      for (var i = 0; i < _rules.length; i++)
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
                                (asMap(_rules[i])['label'] ?? '').toString(),
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${asMap(_rules[i])['fact']} ${_ruleOpLabel((asMap(_rules[i])['op'] ?? '').toString())} ${_ruleValueLabel(asMap(_rules[i])['value'])}',
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Shown to students: ${asMap(_rules[i])['requirement']}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  TextButton.icon(
                                    onPressed: () =>
                                        _editRule(leaf: _rules[i], index: i),
                                    icon: const Icon(Icons.edit_outlined),
                                    label: const Text('Edit'),
                                  ),
                                  TextButton.icon(
                                    onPressed: () =>
                                        setState(() => _rules.removeAt(i)),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                    ),
                                    label: const Text('Remove'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                    const SizedBox(height: 4),
                    OutlinedButton.icon(
                      onPressed: () => _editRule(),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add criterion'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              LoadingButton(
                label: editing ? 'Save changes' : 'Save internship',
                loading: _saving,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _ruleOpLabel(String op) => ruleOpLabels[op] ?? op;

String _ruleValueLabel(dynamic value) {
  if (value is List) return value.join(', ');
  if (value is bool) return value ? 'true' : 'false';
  return value.toString();
}

class _RuleEditorDialog extends StatefulWidget {
  const _RuleEditorDialog({this.initial});

  final Map<String, dynamic>? initial;

  @override
  State<_RuleEditorDialog> createState() => _RuleEditorDialogState();
}

class _RuleEditorDialogState extends State<_RuleEditorDialog> {
  late RuleFactSpec _spec;
  late String _op;
  late final TextEditingController _valueController;
  late final TextEditingController _labelController;
  late final TextEditingController _requirementController;
  bool _boolValue = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    final fact = (initial?['fact'] ?? '').toString();
    _spec = ruleFactSpecs.firstWhere(
      (spec) => spec.fact == fact,
      orElse: () => ruleFactSpecs.first,
    );
    final initialOp = (initial?['op'] ?? '').toString();
    _op = _spec.ops.contains(initialOp) ? initialOp : _spec.ops.first;
    _boolValue = initial?['value'] is bool ? initial!['value'] as bool : true;
    String valueText = '';
    final value = initial?['value'];
    if (value != null && value is! bool && _spec.valueKind != 'bool') {
      valueText = value is List ? value.join(', ') : value.toString();
    }
    _valueController = TextEditingController(text: valueText);
    _labelController = TextEditingController(
      text: (initial?['label'] ?? '').toString(),
    );
    _requirementController = TextEditingController(
      text: (initial?['requirement'] ?? '').toString(),
    );
  }

  @override
  void dispose() {
    _valueController.dispose();
    _labelController.dispose();
    _requirementController.dispose();
    super.dispose();
  }

  Object? _parseValue() {
    if (_spec.valueKind == 'bool') return _boolValue;
    if (_op == 'exists') return true;
    final raw = _valueController.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = 'Enter a value for this criterion.');
      return null;
    }
    if (_spec.valueKind == 'year') {
      if (_op == 'in' || _op == 'not_in') {
        final parts = raw
            .split(',')
            .map((part) => part.trim())
            .where((part) => part.isNotEmpty)
            .toList();
        if (parts.isEmpty) {
          setState(
            () => _error = 'Enter one or more years, separated by commas.',
          );
          return null;
        }
        final years = <int>[];
        for (final part in parts) {
          final year = int.tryParse(part);
          if (year == null || year < 1980 || year > 2100) {
            setState(
              () =>
                  _error = 'Years must be whole numbers between 1980 and 2100.',
            );
            return null;
          }
          years.add(year);
        }
        return years;
      }
      final year = int.tryParse(raw);
      if (year == null || year < 1980 || year > 2100) {
        setState(
          () => _error = 'Year must be a whole number between 1980 and 2100.',
        );
        return null;
      }
      return year;
    }
    if (_spec.valueKind == 'cgpa') {
      final cgpa = double.tryParse(raw);
      if (cgpa == null || cgpa < 0 || cgpa > 10) {
        setState(() => _error = 'CGPA must be a number between 0 and 10.');
        return null;
      }
      return cgpa;
    }
    final parts = raw
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      setState(() => _error = 'Enter at least one value, separated by commas.');
      return null;
    }
    return parts;
  }

  void _submit() {
    final label = _labelController.text.trim();
    final requirement = _requirementController.text.trim();
    if (label.isEmpty || label.length > 80) {
      setState(() => _error = 'Label must be 1–80 characters.');
      return;
    }
    if (requirement.isEmpty || requirement.length > 80) {
      setState(() => _error = 'Requirement must be 1–80 characters.');
      return;
    }
    final value = _parseValue();
    if (value == null) return;
    setState(() => _error = null);
    Navigator.of(context).pop(<String, dynamic>{
      'fact': _spec.fact,
      'op': _op,
      'value': value,
      'label': label,
      'requirement': requirement,
    });
  }

  bool get _needsValueInput => _spec.valueKind != 'bool' && _op != 'exists';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final editing = widget.initial != null;
    final boolItems = <bool, String>{true: 'Yes / true', false: 'No / false'};
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      title: Text(editing ? 'Edit criterion' : 'Add criterion'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Choose a profile fact and explain the requirement students will see.',
              ),
              const SizedBox(height: 24),
              _labeledDropdown<RuleFactSpec>(
                label: 'Fact',
                value: _spec,
                items: {for (final spec in ruleFactSpecs) spec: spec.label},
                onChanged: (spec) {
                  if (spec == null) return;
                  setState(() {
                    _spec = spec;
                    _op = spec.ops.first;
                    _error = null;
                    if (spec.valueKind == 'bool') {
                      _valueController.clear();
                    }
                  });
                },
              ),
              const SizedBox(height: 4),
              Text(
                _spec.helper,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              _labeledDropdown<String>(
                label: 'Operator',
                value: _op,
                items: {for (final op in _spec.ops) op: ruleOpLabels[op] ?? op},
                onChanged: (op) {
                  if (op == null) return;
                  setState(() {
                    _op = op;
                    _error = null;
                  });
                },
              ),
              const SizedBox(height: 12),
              if (_spec.valueKind == 'bool')
                _labeledDropdown<bool>(
                  label: 'Expected value',
                  value: _boolValue,
                  items: boolItems,
                  onChanged: (value) {
                    if (value != null) setState(() => _boolValue = value);
                  },
                )
              else if (_needsValueInput)
                TextField(
                  controller: _valueController,
                  decoration: InputDecoration(
                    labelText: _valueFieldLabel(),
                    hintText: _valueFieldHint(),
                  ),
                ),
              const SizedBox(height: 12),
              const Divider(height: 32),
              const SectionHeading(
                title: 'Student-facing explanation',
                subtitle:
                    'Use plain language so students can understand the criterion.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _labelController,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Label shown to students *',
                  hintText: 'e.g. Minimum CGPA',
                ),
              ),
              TextField(
                controller: _requirementController,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Requirement shown to students *',
                  hintText: 'e.g. CGPA 7.0 or above',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 4),
                Text(
                  _error!,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: scheme.error),
                ),
              ],
            ],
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
          child: Text(editing ? 'Update' : 'Add'),
        ),
      ],
    );
  }

  String _valueFieldLabel() {
    switch (_spec.valueKind) {
      case 'year':
        return 'Year value *';
      case 'cgpa':
        return 'CGPA value *';
      default:
        return 'Values (comma-separated) *';
    }
  }

  String _valueFieldHint() {
    switch (_spec.valueKind) {
      case 'year':
        return _op == 'in' || _op == 'not_in' ? 'e.g. 2026, 2027' : 'e.g. 2026';
      case 'cgpa':
        return 'e.g. 7.0';
      default:
        return _spec.fact == 'skills'
            ? 'e.g. flutter, dart'
            : 'e.g. b.tech, mca';
    }
  }
}

// ---------------------------------------------------------------------------
// Applicants tab
// ---------------------------------------------------------------------------

const List<String> _applicantStatusFilters = [
  'submitted',
  'under_review',
  'shortlisted',
  'interview_scheduled',
  'selected',
  'offer_sent',
  'rejected',
  'withdrawn',
];

class _ApplicantsTab extends ConsumerStatefulWidget {
  const _ApplicantsTab();

  @override
  ConsumerState<_ApplicantsTab> createState() => _ApplicantsTabState();
}

class _ApplicantsTabState extends ConsumerState<_ApplicantsTab> {
  List<RecruiterInternship> _internships = [];
  bool _loadingInternships = true;
  String? _internshipsError;
  String? _selectedId;
  String _statusFilter = '';
  List<ApplicantSummary> _applicants = [];
  bool _loadingApplicants = false;
  String? _applicantsError;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _loadInternships();
  }

  Future<void> _loadInternships() async {
    setState(() {
      _loadingInternships = true;
      _internshipsError = null;
    });
    try {
      final list = await ref
          .read(repositoryProvider)
          .listRecruiterInternships();
      if (!mounted) return;
      String? selected = _selectedId;
      if (selected == null || !list.any((item) => item.id == selected)) {
        if (list.isEmpty) {
          selected = null;
        } else {
          final withApplicants = list
              .where((item) => item.applicantCount > 0)
              .toList();
          selected = withApplicants.isNotEmpty
              ? withApplicants.first.id
              : list.first.id;
        }
      }
      setState(() {
        _internships = list;
        _selectedId = selected;
        _loadingInternships = false;
      });
      await _loadApplicants();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingInternships = false;
        _internshipsError = friendlyError(error);
      });
    }
  }

  Future<void> _loadApplicants() async {
    final selected = _selectedId;
    final requestId = ++_requestId;
    if (selected == null) {
      setState(() {
        _applicants = [];
        _loadingApplicants = false;
        _applicantsError = null;
      });
      return;
    }
    setState(() {
      _loadingApplicants = true;
      _applicantsError = null;
    });
    try {
      final result = await ref
          .read(repositoryProvider)
          .listInternshipApplicants(
            selected,
            status: _statusFilter.isEmpty ? null : _statusFilter,
          );
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _applicants = result.items;
        _loadingApplicants = false;
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _loadingApplicants = false;
        _applicantsError = friendlyError(error);
      });
    }
  }

  Future<void> _openDetail(ApplicantSummary applicant) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ApplicantDetailScreen(applicationId: applicant.id),
      ),
    );
    if (mounted) _loadApplicants();
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingInternships) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_internshipsError != null) {
      return ErrorView(error: _internshipsError!, onRetry: _loadInternships);
    }
    return _ApplicantWorkspace(
      internships: _internships,
      selectedId: _selectedId,
      statusFilter: _statusFilter,
      applicants: _applicants,
      loading: _loadingApplicants,
      error: _applicantsError,
      onRefresh: _internships.isEmpty ? _loadInternships : _loadApplicants,
      onSelectInternship: (value) {
        if (value == null) return;
        setState(() => _selectedId = value);
        _loadApplicants();
      },
      onSelectStatus: (status) {
        setState(() => _statusFilter = status);
        _loadApplicants();
      },
      onOpen: _openDetail,
    );
  }
}

class ApplicantsScreen extends ConsumerStatefulWidget {
  const ApplicantsScreen({super.key, this.initialInternshipId});

  final String? initialInternshipId;

  @override
  ConsumerState<ApplicantsScreen> createState() => _ApplicantsScreenState();
}

class _ApplicantsScreenState extends ConsumerState<ApplicantsScreen> {
  List<RecruiterInternship> _internships = [];
  bool _loading = true;
  String? _error;
  String? _selectedId;
  String _statusFilter = '';
  List<ApplicantSummary> _applicants = [];
  bool _loadingApplicants = false;
  String? _applicantsError;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialInternshipId;
    _loadInternships();
  }

  Future<void> _loadInternships() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref
          .read(repositoryProvider)
          .listRecruiterInternships();
      if (!mounted) return;
      String? selected = _selectedId;
      if (selected == null || !list.any((item) => item.id == selected)) {
        selected = list.isNotEmpty ? list.first.id : null;
      }
      setState(() {
        _internships = list;
        _selectedId = selected;
        _loading = false;
      });
      await _loadApplicants();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(error);
      });
    }
  }

  Future<void> _loadApplicants() async {
    final selected = _selectedId;
    final requestId = ++_requestId;
    if (selected == null) {
      setState(() {
        _applicants = [];
        _loadingApplicants = false;
      });
      return;
    }
    setState(() {
      _loadingApplicants = true;
      _applicantsError = null;
    });
    try {
      final result = await ref
          .read(repositoryProvider)
          .listInternshipApplicants(
            selected,
            status: _statusFilter.isEmpty ? null : _statusFilter,
          );
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _applicants = result.items;
        _loadingApplicants = false;
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _loadingApplicants = false;
        _applicantsError = friendlyError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Applicants')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? ErrorView(error: _error!, onRetry: _loadInternships)
            : _ApplicantWorkspace(
                internships: _internships,
                selectedId: _selectedId,
                statusFilter: _statusFilter,
                applicants: _applicants,
                loading: _loadingApplicants,
                error: _applicantsError,
                onRefresh: _internships.isEmpty
                    ? _loadInternships
                    : _loadApplicants,
                onSelectInternship: (value) {
                  if (value == null) return;
                  setState(() => _selectedId = value);
                  _loadApplicants();
                },
                onSelectStatus: (status) {
                  setState(() => _statusFilter = status);
                  _loadApplicants();
                },
                onOpen: (applicant) async {
                  await Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          ApplicantDetailScreen(applicationId: applicant.id),
                    ),
                  );
                  if (mounted) _loadApplicants();
                },
              ),
      ),
    );
  }
}

class _ApplicantWorkspace extends StatelessWidget {
  const _ApplicantWorkspace({
    required this.internships,
    required this.selectedId,
    required this.statusFilter,
    required this.applicants,
    required this.loading,
    required this.error,
    required this.onRefresh,
    required this.onSelectInternship,
    required this.onSelectStatus,
    required this.onOpen,
  });

  final List<RecruiterInternship> internships;
  final String? selectedId;
  final String statusFilter;
  final List<ApplicantSummary> applicants;
  final bool loading;
  final String? error;
  final Future<void> Function() onRefresh;
  final ValueChanged<String?> onSelectInternship;
  final ValueChanged<String> onSelectStatus;
  final Future<void> Function(ApplicantSummary) onOpen;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: _RecruiterList(
        children: [
          const SizedBox(height: 4),
          if (internships.isEmpty)
            const SectionCard(
              child: EmptyView(
                icon: Icons.work_outline_rounded,
                title: 'Your pipeline starts with a posting',
                message:
                    'Create and publish an internship to receive applications.',
              ),
            )
          else ...[
            SectionCard(
              title: 'Choose a posting',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _labeledDropdown<String>(
                    label: 'Internship',
                    value: selectedId ?? internships.first.id,
                    items: {
                      for (final item in internships)
                        item.id:
                            '${item.title} · ${internshipStatusLabel(item.status)} · ${item.applicantCount}',
                    },
                    onChanged: onSelectInternship,
                  ),
                  const SizedBox(height: 16),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: const Text('All stages'),
                          selected: statusFilter.isEmpty,
                          onSelected: (_) => onSelectStatus(''),
                        ),
                        const SizedBox(width: 8),
                        for (final status in _applicantStatusFilters) ...[
                          ChoiceChip(
                            label: Text(applicationStatusLabel(status)),
                            selected: statusFilter == status,
                            onSelected: (selected) =>
                                onSelectStatus(selected ? status : ''),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            SectionHeading(
              title: statusFilter.isEmpty
                  ? 'All candidates'
                  : applicationStatusLabel(statusFilter),
              subtitle: loading
                  ? 'Loading applications…'
                  : '${applicants.length} applications in this view',
            ),
            const SizedBox(height: 16),
            if (loading)
              const SectionCard(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
              )
            else if (error != null)
              ErrorView(error: error!, onRetry: onRefresh)
            else if (applicants.isEmpty)
              const SectionCard(
                child: EmptyView(
                  icon: Icons.inbox_outlined,
                  title: 'No candidates in this view',
                  message:
                      'Try another stage or internship. New applications will appear here.',
                ),
              )
            else
              _RecruiterColumns(
                minimumWidth: 360,
                children: [
                  for (final applicant in applicants)
                    _ApplicantPreview(
                      applicant: applicant,
                      onTap: () => onOpen(applicant),
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

class _ApplicantPreview extends StatelessWidget {
  const _ApplicantPreview({required this.applicant, required this.onTap});

  final ApplicantSummary applicant;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final student = applicant.student;
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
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
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: AppPalette.lavender,
                    foregroundColor: AppPalette.ink,
                    child: Text(_initialsFor(student.fullName)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          student.fullName,
                          style: theme.textTheme.titleMedium,
                        ),
                        if (student.headline != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            student.headline!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_outward_rounded, size: 20),
                ],
              ),
              const SizedBox(height: 16),
              ApplicationStatusChip(status: applicant.status),
              const SizedBox(height: 16),
              InfoRow(
                icon: Icons.send_outlined,
                text: 'Applied ${formatDate(applicant.submittedAt)}',
              ),
              if (student.cgpa != null || student.graduationYear != null) ...[
                const SizedBox(height: 8),
                InfoRow(
                  icon: Icons.school_outlined,
                  text: [
                    if (student.cgpa != null) 'CGPA ${student.cgpa}',
                    if (student.graduationYear != null)
                      'Class of ${student.graduationYear}',
                  ].join(' · '),
                ),
              ],
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Applicant detail
// ---------------------------------------------------------------------------

class ApplicantDetailScreen extends ConsumerStatefulWidget {
  const ApplicantDetailScreen({super.key, required this.applicationId});

  final String applicationId;

  @override
  ConsumerState<ApplicantDetailScreen> createState() =>
      _ApplicantDetailScreenState();
}

class _ApplicantDetailScreenState extends ConsumerState<ApplicantDetailScreen> {
  Future<void> _showResumeLink(String path) async {
    try {
      final url = await ref.read(repositoryProvider).resumeSignedUrl(path);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Resume link'),
          content: SelectableText(url),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: url));
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
              child: const Text('Copy link'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      showMessage(context, friendlyError(error), error: true);
    }
  }

  Future<void> _move(
    ApplicantDetail detail,
    String target,
    Future<void> Function() reload,
  ) async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _StatusNoteDialog(target: target),
    );
    if (note == null) return;
    try {
      await ref
          .read(repositoryProvider)
          .updateApplicationStatus(
            applicationId: detail.summary.id,
            toStatus: target,
            note: note,
            expectedVersion: detail.summary.version,
          );
      await reload();
      if (!mounted) return;
      showMessage(
        context,
        'Status updated to ${applicationStatusLabel(target)}.',
      );
    } catch (error) {
      if (!mounted) return;
      showMessage(context, friendlyError(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Applicant')),
      body: SafeArea(
        child: AsyncView<ApplicantDetail>(
          loader: () => repo.getApplicantDetail(widget.applicationId),
          builder: (context, detail, reload) {
            return RefreshIndicator(
              onRefresh: reload,
              child: _RecruiterList(
                children: [
                  _ApplicantHeader(detail: detail),
                  const SizedBox(height: 24),
                  const SectionHeading(title: 'Application & next steps'),
                  const SizedBox(height: 16),
                  _RecruiterColumns(
                    minimumWidth: 400,
                    children: [
                      _ApplicationSummaryCard(detail: detail),
                      _MoveApplicationCard(
                        detail: detail,
                        onMove: (target) => _move(detail, target, reload),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  const SectionHeading(title: 'Candidate profile'),
                  const SizedBox(height: 16),
                  _RecruiterColumns(
                    minimumWidth: 320,
                    children: [
                      _ResumeCard(detail: detail, onGetLink: _showResumeLink),
                      _ApplicantEducationCard(detail: detail),
                      _ApplicantSkillsCard(detail: detail),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _RecruiterColumns(
                    minimumWidth: 400,
                    children: [
                      _ApplicantEligibilityCard(detail: detail),
                      _ApplicantHistoryCard(detail: detail),
                    ],
                  ),
                  const SizedBox(height: 32),
                  const SectionHeading(title: 'Hiring milestones'),
                  const SizedBox(height: 16),
                  _ApplicantCareerSection(
                    applicationId: widget.applicationId,
                    detail: detail,
                    onChanged: reload,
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

class _ApplicantHeader extends StatelessWidget {
  const _ApplicantHeader({required this.detail});

  final ApplicantDetail detail;

  @override
  Widget build(BuildContext context) {
    final student = detail.summary.student;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: AppPalette.lavender,
                foregroundColor: AppPalette.ink,
                child: Text(_initialsFor(student.fullName)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.fullName,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    if (student.headline != null) ...[
                      const SizedBox(height: 4),
                      Text(student.headline!),
                    ],
                    const SizedBox(height: 12),
                    ApplicationStatusChip(status: detail.summary.status),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 32),
          if (student.contactEmail != null) ...[
            InfoRow(
              icon: Icons.mail_outline_rounded,
              text: student.contactEmail!,
            ),
            const SizedBox(height: 4),
          ],
          if (student.contactPhone != null) ...[
            InfoRow(icon: Icons.phone_outlined, text: student.contactPhone!),
            const SizedBox(height: 4),
          ],
          if (student.location != null) ...[
            InfoRow(icon: Icons.place_outlined, text: student.location!),
            const SizedBox(height: 4),
          ],
          if (student.cgpa != null || student.graduationYear != null)
            InfoRow(
              icon: Icons.school_outlined,
              text: [
                if (student.cgpa != null) 'CGPA ${student.cgpa}',
                if (student.graduationYear != null)
                  'Class of ${student.graduationYear}',
              ].join(' · '),
            ),
        ],
      ),
    );
  }
}

class _ApplicationSummaryCard extends StatelessWidget {
  const _ApplicationSummaryCard({required this.detail});

  final ApplicantDetail detail;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final summary = detail.summary;
    return SectionCard(
      title: 'Application',
      trailing: ApplicationStatusChip(status: summary.status),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InfoRow(
            icon: Icons.history_rounded,
            text:
                'Version ${summary.version} · Submitted ${formatDateTime(summary.submittedAt)}',
          ),
          if (summary.updatedAt != null) ...[
            const SizedBox(height: 4),
            InfoRow(
              icon: Icons.update_rounded,
              text: 'Updated ${formatDateTime(summary.updatedAt)}',
            ),
          ],
          if (summary.note != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Note from student',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(summary.note!),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({required this.detail, required this.onGetLink});

  final ApplicantDetail detail;
  final Future<void> Function(String path) onGetLink;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final path = detail.resumePath;
    return SectionCard(
      title: 'Resume',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                path != null
                    ? Icons.picture_as_pdf_rounded
                    : Icons.insert_drive_file_outlined,
                color: path != null ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  detail.summary.resumeFilename ??
                      (path != null ? 'Resume attached' : 'No resume attached'),
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          if (path != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => onGetLink(path),
              icon: const Icon(Icons.link_rounded, size: 18),
              label: const Text('Get resume link'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ApplicantEducationCard extends StatelessWidget {
  const _ApplicantEducationCard({required this.detail});

  final ApplicantDetail detail;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final education = detail.summary.student.education;
    return SectionCard(
      title: 'Education',
      child: education.isEmpty
          ? Text(
              'No education added.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final entry in education) ...[
                  Text(
                    entry.institution,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    entry.summary,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (entry != education.last) ...[
                    const SizedBox(height: 8),
                    const Divider(),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            ),
    );
  }
}

class _ApplicantSkillsCard extends StatelessWidget {
  const _ApplicantSkillsCard({required this.detail});

  final ApplicantDetail detail;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final skills = detail.summary.student.skills;
    return SectionCard(
      title: 'Skills',
      child: skills.isEmpty
          ? Text(
              'No skills listed.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            )
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final skill in skills) Chip(label: Text(skill.name)),
              ],
            ),
    );
  }
}

class _ApplicantEligibilityCard extends StatelessWidget {
  const _ApplicantEligibilityCard({required this.detail});

  final ApplicantDetail detail;

  @override
  Widget build(BuildContext context) {
    final receipt = detail.eligibility;
    if (receipt == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final okColor = const Color(0xFF16A34A);
    final badColor = scheme.error;
    return SectionCard(
      title: 'Eligibility at application time',
      child: receipt.criteria.isEmpty
          ? Text(
              receipt.eligible
                  ? 'Eligible — no criteria were configured.'
                  : 'Not eligible.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            )
          : Column(
              children: [
                for (final criterion in receipt.criteria)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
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
                                'At application: ${criterion.actualLabel}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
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

class _ApplicantHistoryCard extends StatelessWidget {
  const _ApplicantHistoryCard({required this.detail});

  final ApplicantDetail detail;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final history = detail.history;
    return SectionCard(
      title: 'Application timeline',
      child: history.isEmpty
          ? Text(
              'No history recorded.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            )
          : Column(
              children: [
                for (var i = 0; i < history.length; i++)
                  _RecruiterTrackEntry(
                    color: statusColor(history[i].toStatus),
                    last: i == history.length - 1,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ApplicationStatusChip(status: history[i].toStatus),
                        const SizedBox(height: 8),
                        Text(
                          formatDateTime(history[i].createdAt),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                        if (history[i].note != null) ...[
                          const SizedBox(height: 4),
                          Text(history[i].note!),
                        ],
                        if (history[i].actorName != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            'By ${history[i].actorName}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _MoveApplicationCard extends StatelessWidget {
  const _MoveApplicationCard({required this.detail, required this.onMove});

  final ApplicantDetail detail;
  final void Function(String target) onMove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final next = recruiterNextStatuses(detail.summary.status);
    return SectionCard(
      title: 'Next steps',
      child: next.isEmpty
          ? Text(
              'No further actions for this status.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            )
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final status in next) ...[
                  OutlinedButton.icon(
                    onPressed: () => onMove(status),
                    icon: Icon(
                      status == 'rejected'
                          ? Icons.close_rounded
                          : Icons.arrow_forward_rounded,
                      size: 18,
                    ),
                    label: Text('Mark ${applicationStatusLabel(status)}'),
                  ),
                ],
              ],
            ),
    );
  }
}

class _StatusNoteDialog extends StatefulWidget {
  const _StatusNoteDialog({required this.target});

  final String target;

  @override
  State<_StatusNoteDialog> createState() => _StatusNoteDialogState();
}

class _StatusNoteDialogState extends State<_StatusNoteDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final note = _controller.text.trim();
    if (widget.target == 'rejected' && note.isEmpty) {
      setState(
        () => _error = 'Add a short reason for rejecting this application.',
      );
      return;
    }
    Navigator.of(context).pop(note);
  }

  @override
  Widget build(BuildContext context) {
    final required = widget.target == 'rejected';
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      scrollable: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      title: Text('Move to ${applicationStatusLabel(widget.target)}'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              required
                  ? 'A note is required so the student understands the decision.'
                  : 'Add an optional note for the student and your team.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              maxLines: 4,
              maxLength: 1000,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: required ? 'Reason (required)' : 'Note (optional)',
                alignLabelWithHint: true,
              ),
            ),
            if (_error != null)
              Text(
                _error!,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Confirm')),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Company tab
// ---------------------------------------------------------------------------

class _CompanyTab extends ConsumerWidget {
  const _CompanyTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repositoryProvider);
    return AsyncView<Bootstrap>(
      loader: repo.getBootstrap,
      builder: (context, bootstrap, reload) {
        final company = bootstrap.company;
        if (company == null) {
          return const EmptyView(
            icon: Icons.business_outlined,
            title: 'No company profile',
            message: 'Create your company profile from the setup screen.',
          );
        }
        return _CompanyView(company: company, reload: reload);
      },
    );
  }
}

class _CompanyView extends ConsumerStatefulWidget {
  const _CompanyView({required this.company, required this.reload});

  final Company company;
  final Future<void> Function() reload;

  @override
  ConsumerState<_CompanyView> createState() => _CompanyViewState();
}

class _CompanyViewState extends ConsumerState<_CompanyView> {
  late final TextEditingController _nameController;
  late final TextEditingController _websiteController;
  late final TextEditingController _sectorController;
  late final TextEditingController _sizeController;
  late final TextEditingController _locationController;
  late final TextEditingController _aboutController;
  bool _saving = false;
  bool _requestingVerification = false;

  Future<void> _requestVerification() async {
    if (_requestingVerification) return;
    setState(() => _requestingVerification = true);
    try {
      await ref.read(repositoryProvider).requestCompanyVerification();
      await widget.reload();
      if (!mounted) return;
      showMessage(
        context,
        'Verification requested. The InternTrack team will review your company.',
      );
    } catch (error) {
      if (mounted) showMessage(context, friendlyError(error), error: true);
    } finally {
      if (mounted) setState(() => _requestingVerification = false);
    }
  }

  @override
  void initState() {
    super.initState();
    final company = widget.company;
    _nameController = TextEditingController(text: company.name);
    _websiteController = TextEditingController(text: company.website ?? '');
    _sectorController = TextEditingController(text: company.sector ?? '');
    _sizeController = TextEditingController(text: company.size ?? '');
    _locationController = TextEditingController(text: company.location ?? '');
    _aboutController = TextEditingController(text: company.about ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _websiteController.dispose();
    _sectorController.dispose();
    _sizeController.dispose();
    _locationController.dispose();
    _aboutController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _nameController.text.trim();
    if (name.isEmpty || name.length > 120) {
      showMessage(
        context,
        'Company name must be 1–120 characters.',
        error: true,
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await ref
          .read(repositoryProvider)
          .updateCompanyProfile(
            name: name,
            website: _websiteController.text.trim(),
            sector: _sectorController.text.trim(),
            size: _sizeController.text.trim(),
            location: _locationController.text.trim(),
            about: _aboutController.text.trim(),
          );
      await widget.reload();
      if (!mounted) return;
      showMessage(context, 'Company profile updated.');
    } catch (error) {
      if (!mounted) return;
      showMessage(context, friendlyError(error), error: true);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final company = widget.company;
    return RefreshIndicator(
      onRefresh: widget.reload,
      child: _RecruiterList(
        form: true,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: AppPalette.yellow,
                foregroundColor: AppPalette.ink,
                child: Text(_initialsFor(company.name)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  company.name,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SectionCard(
            title: 'Verification',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusChip(
                  label: verificationLabel(company.verificationStatus),
                  color: statusColor(company.verificationStatus),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Verification is handled by the InternTrack team. Verified companies show a badge to students.',
                ),
                if (company.verificationStatus == 'unverified' ||
                    company.verificationStatus == 'rejected') ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _requestingVerification
                          ? null
                          : _requestVerification,
                      icon: _requestingVerification
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.verified_outlined, size: 18),
                      label: Text(
                        company.verificationStatus == 'rejected'
                            ? 'Resubmit verification request'
                            : 'Request verification',
                      ),
                    ),
                  ),
                ],
                const Divider(height: 32),
                _RecruiterColumns(
                  minimumWidth: 200,
                  children: [
                    LabeledValue(label: 'Sector', value: company.sector ?? '—'),
                    LabeledValue(label: 'Size', value: company.size ?? '—'),
                  ],
                ),
                const SizedBox(height: 10),
                LabeledValue(label: 'Website', value: company.website ?? '—'),
                const SizedBox(height: 10),
                LabeledValue(label: 'Location', value: company.location ?? '—'),
                const SizedBox(height: 10),
                LabeledValue(label: 'About', value: company.about ?? '—'),
              ],
            ),
          ),
          const SizedBox(height: 32),
          const SectionHeading(title: 'Edit company profile'),
          const SizedBox(height: 16),
          SectionCard(
            title: 'Company identity',
            child: Column(
              children: [
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Company name *',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _websiteController,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Website',
                    hintText: 'https://example.com',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _sectorController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Sector'),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _sizeController,
                  decoration: const InputDecoration(labelText: 'Company size'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          SectionCard(
            title: 'Location & story',
            child: Column(
              children: [
                TextField(
                  controller: _locationController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Location'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _aboutController,
                  maxLines: 4,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'About the company',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 4),
                LoadingButton(
                  label: 'Save changes',
                  loading: _saving,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Applicant detail: tests, interviews, offer and internship progression
// ---------------------------------------------------------------------------

class _ApplicantCareerSection extends ConsumerStatefulWidget {
  const _ApplicantCareerSection({
    required this.applicationId,
    required this.detail,
    required this.onChanged,
  });

  final String applicationId;
  final ApplicantDetail detail;
  final Future<void> Function() onChanged;

  @override
  ConsumerState<_ApplicantCareerSection> createState() =>
      _ApplicantCareerSectionState();
}

class _ApplicantCareerSectionState
    extends ConsumerState<_ApplicantCareerSection> {
  bool _loading = true;
  Object? _error;
  bool _busy = false;
  List<ApplicantTestScore> _scores = [];
  List<InterviewRecord> _interviews = [];
  OfferRecord? _offer;

  String get _status => widget.detail.summary.status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(repositoryProvider);
      final scores = await repo.getApplicantTestScores(widget.applicationId);
      final interviews = await repo.listMyInterviews();
      final offer = await repo.getApplicationOffer(widget.applicationId);
      if (!mounted) return;
      setState(() {
        _scores = scores;
        _interviews = interviews
            .where((i) => i.applicationId == widget.applicationId)
            .toList();
        _offer = offer;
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

  Future<void> _refreshAll() async {
    await _load();
    await widget.onChanged();
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      showMessage(context, success);
      await _refreshAll();
    } catch (error) {
      if (mounted) showMessage(context, friendlyError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scheduleInterview() async {
    final ok = await showScheduleInterviewDialog(
      context,
      applicationId: widget.applicationId,
      candidateName: widget.detail.summary.student.fullName,
    );
    if (ok && mounted) await _refreshAll();
  }

  Future<void> _completeInterview(InterviewRecord interview) async {
    final ok = await showCompleteInterviewDialog(context, interview: interview);
    if (ok && mounted) await _refreshAll();
  }

  Future<void> _sendOffer() async {
    final ok = await showSendOfferDialog(
      context,
      applicationId: widget.applicationId,
    );
    if (ok && mounted) {
      showMessage(context, 'Offer sent to the candidate.');
      await _refreshAll();
    }
  }

  Future<void> _confirmStart() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Start internship?',
      message:
          'This confirms the candidate started the internship on the accepted offer terms.',
      confirmLabel: 'Start internship',
    );
    if (!ok || !mounted) return;
    await _run(
      () => ref
          .read(repositoryProvider)
          .confirmInternshipStart(widget.applicationId),
      'Internship marked as active.',
    );
  }

  Future<void> _completeInternship() async {
    final ok = await showCompleteInternshipDialog(
      context,
      applicationId: widget.applicationId,
      defaultStart: _offer?.startDate,
    );
    if (ok && mounted) {
      showMessage(context, 'Internship completed and certificate issued.');
      await _refreshAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) {
      return const SectionCard(
        title: 'Hiring milestones',
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(12),
            child: CircularProgressIndicator(),
          ),
        ),
      );
    }
    if (_error != null) {
      return SectionCard(
        title: 'Hiring milestones',
        child: ErrorView(error: _error!, onRetry: _load),
      );
    }
    final canScheduleInterview = const [
      'submitted',
      'under_review',
      'shortlisted',
      'interview_scheduled',
    ].contains(_status);
    final offer = _offer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _RecruiterPill('${_scores.length} assessments'),
            _RecruiterPill('${_interviews.length} interviews'),
            _RecruiterPill('Offer: ${offer?.statusLabel ?? 'Not sent'}'),
          ],
        ),
        const SizedBox(height: 24),
        SectionCard(
          title: 'Assessments',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_scores.isEmpty)
                Text(
                  'No attached assessments have been attempted by this candidate.',
                  style: theme.textTheme.bodySmall,
                )
              else
                for (final score in _scores)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                score.title,
                                style: theme.textTheme.bodyMedium,
                              ),
                              Text(
                                score.bestPercent == null
                                    ? 'No attempt yet · pass mark ${score.passPercent.toStringAsFixed(0)}%'
                                    : 'Best ${score.bestPercent!.toStringAsFixed(1)}% · pass mark ${score.passPercent.toStringAsFixed(0)}% · ${score.attemptsUsed} attempt(s)',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusChip(
                          label: score.bestPercent == null
                              ? 'Pending'
                              : (score.passed ? 'Passed' : 'Failed'),
                          color: score.bestPercent == null
                              ? statusColor('pending')
                              : statusColor(
                                  score.passed ? 'verified' : 'rejected',
                                ),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        SectionCard(
          title: 'Interviews',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_interviews.isEmpty)
                Text(
                  'No interviews scheduled yet.',
                  style: theme.textTheme.bodySmall,
                )
              else
                for (final interview in _interviews)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${interview.isMock ? 'Mock' : 'Recruitment'} · ${interview.interviewerName}',
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            StatusChip(
                              label:
                                  interviewStatusLabels[interview.status] ??
                                  interview.status,
                              color: statusColor(interview.status),
                            ),
                          ],
                        ),
                        if (interview.scheduledAt != null)
                          Text(
                            '${formatDateTime(interview.scheduledAt)} · ${interview.durationMinutes} min',
                            style: theme.textTheme.bodySmall,
                          ),
                        if (interview.meetingRoom.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          SelectableText(
                            'Meeting room: ${interview.meetingRoom}',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                        if (interview.feedback != null &&
                            (interview.feedback!.recommendation ?? '')
                                .isNotEmpty)
                          Text(
                            'Recommendation: ${interview.feedback!.recommendation}'
                            '${interview.feedback!.rating == null ? '' : ' · rating ${interview.feedback!.rating}/5'}',
                            style: theme.textTheme.bodySmall,
                          ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            if (interview.isScheduled)
                              OutlinedButton.icon(
                                onPressed: () => _completeInterview(interview),
                                icon: const Icon(
                                  Icons.check_circle_outline,
                                  size: 16,
                                ),
                                label: const Text('Complete'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
              if (canScheduleInterview) ...[
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _scheduleInterview,
                  icon: const Icon(Icons.event_outlined, size: 18),
                  label: const Text('Schedule interview'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
        SectionCard(
          title: 'Offer & internship',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (offer != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${offer.isOpen ? 'Awaiting candidate response' : offer.statusLabel} · start ${dateLabel(offer.startDate)}',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    StatusChip(
                      label: offer.statusLabel,
                      color: statusColor(
                        offer.isOpen ? 'pending' : offer.status,
                      ),
                    ),
                  ],
                ),
                if (offer.responseDeadline != null)
                  Text(
                    'Response deadline: ${formatDateTime(offer.responseDeadline)}',
                    style: theme.textTheme.bodySmall,
                  ),
                if (offer.details.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      offer.details,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
              ] else if (_status == 'selected')
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _sendOffer,
                    icon: const Icon(Icons.local_offer_outlined, size: 18),
                    label: const Text('Send offer'),
                  ),
                )
              else
                Text(
                  'Offers can be sent once the candidate is moved to Selected.',
                  style: theme.textTheme.bodySmall,
                ),
              if (_status == 'offer_accepted') ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _confirmStart,
                    icon: const Icon(Icons.play_circle_outline, size: 18),
                    label: const Text('Start internship'),
                  ),
                ),
              ],
              if (_status == 'completed') ...[
                const SizedBox(height: 16),
                const _RecruiterPill('Internship completed'),
                const SizedBox(height: 8),
                const Text('Completion and certificate issuance recorded.'),
              ],
              if (_status == 'internship_active') ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _completeInternship,
                    icon: const Icon(
                      Icons.workspace_premium_outlined,
                      size: 18,
                    ),
                    label: const Text(
                      'Complete internship & issue certificate',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
