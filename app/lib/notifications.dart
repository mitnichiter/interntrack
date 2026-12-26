import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core.dart';
import 'models_extra.dart';
import 'repository.dart';
import 'widgets.dart';
import 'ui.dart';

final notificationRefreshProvider = StateProvider<int>((ref) => 0);

IconData _kindIcon(String kind) {
  switch (kind) {
    case 'application':
      return Icons.assignment_outlined;
    case 'verification':
      return Icons.verified_outlined;
    case 'moderation':
      return Icons.gavel_outlined;
    case 'assessment':
      return Icons.quiz_outlined;
    case 'interview':
      return Icons.video_call_outlined;
    case 'offer':
      return Icons.work_outline;
    case 'certificate':
      return Icons.workspace_premium_outlined;
    default:
      return Icons.notifications_outlined;
  }
}

class NotificationBell extends ConsumerStatefulWidget {
  const NotificationBell({super.key});

  @override
  ConsumerState<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends ConsumerState<NotificationBell> {
  int _unread = 0;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    try {
      final count = await ref
          .read(repositoryProvider)
          .getUnreadNotificationCount();
      if (mounted) setState(() => _unread = count);
    } catch (_) {
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(notificationRefreshProvider, (_, __) => _load());
    return IconButton.outlined(
      tooltip: 'Notifications',
      onPressed: () async {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()),
        );
        _load();
      },
      icon: Badge(
        backgroundColor: AppPalette.coral,
        textColor: AppPalette.ink,
        isLabelVisible: _unread > 0,
        label: Text(_unread > 99 ? '99+' : '$_unread'),
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  List<AppNotification> _items = const [];
  int _unread = 0;
  bool _loading = true;
  bool _loadingMore = false;
  Object? _error;
  bool _hasMore = true;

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
        _items = const [];
        _hasMore = true;
      });
    } else if (_loadingMore || !_hasMore) {
      return;
    }
    if (!reset) setState(() => _loadingMore = true);
    try {
      final page = await ref
          .read(repositoryProvider)
          .listMyNotifications(limit: 30, offset: reset ? 0 : _items.length);
      if (!mounted) return;
      setState(() {
        _items = reset ? page.items : [..._items, ...page.items];
        _unread = page.unread;
        _hasMore = page.items.length == 30;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      if (reset) {
        setState(() => _error = error);
      } else {
        showMessage(context, friendlyError(error), error: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _markAll() async {
    try {
      final remaining = await ref
          .read(repositoryProvider)
          .markNotificationsRead();
      if (!mounted) return;
      final now = DateTime.now();
      setState(() {
        _unread = remaining;
        _items = _items
            .map(
              (n) => AppNotification(
                id: n.id,
                kind: n.kind,
                title: n.title,
                body: n.body,
                data: n.data,
                readAt: n.readAt ?? now,
                createdAt: n.createdAt,
              ),
            )
            .toList();
      });
    } catch (error) {
      if (mounted) showMessage(context, friendlyError(error), error: true);
    }
  }

  Future<void> _markOne(AppNotification item) async {
    if (!item.isUnread) return;
    try {
      final remaining = await ref
          .read(repositoryProvider)
          .markNotificationsRead(ids: [item.id]);
      if (!mounted) return;
      setState(() {
        _unread = remaining;
        _items = _items
            .map(
              (n) => n.id == item.id
                  ? AppNotification(
                      id: n.id,
                      kind: n.kind,
                      title: n.title,
                      body: n.body,
                      data: n.data,
                      readAt: DateTime.now(),
                      createdAt: n.createdAt,
                    )
                  : n,
            )
            .toList();
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton.outlined(
            tooltip: 'Refresh notifications',
            onPressed: () => _load(reset: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? ErrorView(error: _error!, onRetry: () => _load(reset: true))
            : _items.isEmpty
            ? const EmptyView(
                icon: Icons.notifications_none,
                title: 'No notifications yet',
                message:
                    'Updates about applications, interviews, offers and certificates appear here.',
              )
            : RefreshIndicator(
                onRefresh: () => _load(reset: true),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
                  itemCount: _items.length + 1 + (_hasMore ? 1 : 0),
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    Widget child;
                    if (index == 0) {
                      child = Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _unread == 0
                                  ? 'You’re all caught up'
                                  : '$_unread unread update${_unread == 1 ? '' : 's'}',
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _unread == 0
                                  ? 'Your latest updates are collected below.'
                                  : 'Tap an update to mark it as read.',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            if (_unread > 0) ...[
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: _markAll,
                                icon: const Icon(Icons.done_all_rounded),
                                label: const Text('Mark all read'),
                              ),
                            ],
                          ],
                        ),
                      );
                    } else if (index > _items.length) {
                      child = Center(
                        child: _loadingMore
                            ? const Padding(
                                padding: EdgeInsets.all(16),
                                child: CircularProgressIndicator(),
                              )
                            : TextButton.icon(
                                onPressed: _load,
                                icon: const Icon(Icons.history_rounded),
                                label: const Text('Load older notifications'),
                              ),
                      );
                    } else {
                      final item = _items[index - 1];
                      child = _NotificationCard(
                        item: item,
                        onTap: () => _markOne(item),
                      );
                    }
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: SizedBox(width: double.infinity, child: child),
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.item, required this.onTap});

  final AppNotification item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = switch (item.kind) {
      'interview' => AppPalette.yellow,
      'offer' || 'certificate' => AppPalette.coral,
      _ => AppPalette.lavender,
    };
    return Semantics(
      button: item.isUnread,
      label: item.isUnread
          ? 'Unread notification. Tap to mark as read.'
          : 'Read notification',
      child: SectionCard(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: item.isUnread ? accent : scheme.surface,
                      foregroundColor: item.isUnread
                          ? AppPalette.ink
                          : scheme.onSurfaceVariant,
                      child: Icon(_kindIcon(item.kind), size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: item.isUnread
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              item.kind.replaceAll('_', ' '),
                              if (item.createdAt != null)
                                formatDateTime(item.createdAt!),
                            ].join(' · '),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  item.body,
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: item.isUnread
                            ? AppPalette.coral
                            : scheme.outline,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.isUnread ? 'Unread · Tap to mark as read' : 'Read',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
