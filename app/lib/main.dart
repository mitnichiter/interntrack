import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin.dart';
import 'auth.dart';
import 'core.dart';
import 'models.dart';
import 'recruiter.dart';
import 'repository.dart';
import 'student.dart';
import 'ui.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.isConfigured) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      anonKey: AppConfig.supabaseAnonKey,
    );
  }
  runApp(const ProviderScope(child: InternTrackApp()));
}

class InternTrackApp extends ConsumerWidget {
  const InternTrackApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'InternTrack',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: ThemeMode.system,
      home: const _RootGate(),
    );
  }
}

class _RootGate extends ConsumerStatefulWidget {
  const _RootGate();

  @override
  ConsumerState<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends ConsumerState<_RootGate> {
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    if (AppConfig.isConfigured) {
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((
        event,
      ) {
        if (event.event == AuthChangeEvent.signedIn ||
            event.event == AuthChangeEvent.signedOut ||
            event.event == AuthChangeEvent.userUpdated ||
            event.event == AuthChangeEvent.tokenRefreshed) {
          if (mounted) setState(() {});
        }
      });
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!AppConfig.isConfigured) {
      return _ConfigMissingScreen();
    }
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) {
      return const SignInScreen();
    }
    final revision = ref.watch(bootstrapRevisionProvider);
    final repo = ref.watch(repositoryProvider);
    final userKey = session.user.id;
    return Scaffold(
      body: SafeArea(
        child: AsyncView<Bootstrap>(
          key: ValueKey('bootstrap-$userKey-$revision'),
          loader: repo.getBootstrap,
          loading: const _WorkspaceLoadingScreen(),
          builder: (context, bootstrap, reload) {
            final role = bootstrap.profile.role;
            if (role == 'admin') {
              return AdminShell(bootstrap: bootstrap);
            }
            if (role == 'recruiter') {
              return RecruiterShell(bootstrap: bootstrap);
            }
            return StudentShell(bootstrap: bootstrap);
          },
        ),
      ),
    );
  }
}

class _WorkspaceLoadingScreen extends StatelessWidget {
  const _WorkspaceLoadingScreen();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SectionCard(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BrandMark(size: 56),
                const SizedBox(height: 24),
                Text(
                  'Opening your workspace',
                  style: theme.textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Getting your profile and next steps ready.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                const SizedBox(
                  width: 160,
                  child: LinearProgressIndicator(
                    color: AppPalette.violet,
                    minHeight: 4,
                    borderRadius: BorderRadius.all(Radius.circular(4)),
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

class _ConfigMissingScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Align(child: BrandMark(size: 56)),
                  const SizedBox(height: 16),
                  Text(
                    'InternTrack',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 32),
                  SectionCard(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Connect your workspace',
                          style: theme.textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Supabase is not configured. Start the app with its environment configuration file.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: SelectableText(
                            'flutter run --dart-define-from-file=config/dev.json',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'The configuration file must provide SUPABASE_URL and SUPABASE_ANON_KEY.',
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
          ),
        ),
      ),
    );
  }
}
