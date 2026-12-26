import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core.dart';
import 'legal.dart';
import 'offers_certificates.dart';
import 'repository.dart';
import 'ui.dart';
import 'widgets.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _createAccount = false;
  bool _obscurePassword = true;
  bool _loading = false;
  String? _errorText;
  String? _infoText;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _setMode(bool createAccount) {
    setState(() {
      _createAccount = createAccount;
      _errorText = null;
      _infoText = null;
    });
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _errorText = null;
      _infoText = null;
    });
    final repo = ref.read(repositoryProvider);
    try {
      final email = _emailController.text.trim();
      final password = _passwordController.text;
      if (_createAccount) {
        await repo.signUp(
          email: email,
          password: password,
          fullName: _nameController.text.trim(),
        );
        if (!mounted) return;
        if (Supabase.instance.client.auth.currentSession == null) {
          setState(() {
            _createAccount = false;
            _infoText =
                'Account created. Check your email to confirm it, then sign in.';
            _passwordController.clear();
          });
        }
      } else {
        await repo.signIn(email: email, password: password);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorText = friendlyError(error);
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Widget _welcomePanel(BuildContext context, {required bool compact}) {
    final theme = Theme.of(context);
    final headline = theme.textTheme.displaySmall?.copyWith(
      color: Colors.white,
      fontSize: compact ? 40 : 56,
      fontWeight: FontWeight.w500,
      height: 1.08,
      letterSpacing: -1.5,
    );
    return ClipRect(
      child: CustomPaint(
        painter: const _CareerOrbitsPainter(),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 32,
            vertical: compact ? 24 : 32,
          ),
          child: Column(
            children: [
              Text(
                'InternTrack',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 32),
              Text(
                'Your career,',
                textAlign: TextAlign.center,
                style: headline,
              ),
              const SizedBox(height: 8),
              const ExcludeSemantics(
                child: SizedBox(
                  width: 224,
                  height: 112,
                  child: CustomPaint(painter: _CareerFolderPainter()),
                ),
              ),
              const SizedBox(height: 8),
              Text('in motion.', textAlign: TextAlign.center, style: headline),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF655CDD),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Follow your internship journey.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _feedback(
    BuildContext context, {
    required String text,
    required bool error,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = error
        ? scheme.onErrorContainer
        : scheme.onPrimaryContainer;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: error ? scheme.errorContainer : scheme.primaryContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              error
                  ? Icons.error_outline_rounded
                  : Icons.mark_email_read_outlined,
              size: 20,
              color: foreground,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _accountForm(BuildContext context, {required bool compact}) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: EdgeInsets.all(compact ? 16 : 32),
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _createAccount ? 'Create your account' : 'Welcome back',
                  style: theme.textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  _createAccount
                      ? 'Enter your details to get started.'
                      : 'Sign in to your workspace.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  expandedInsets: EdgeInsets.zero,
                  style: ButtonStyle(
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                    ),
                    backgroundColor: WidgetStateProperty.resolveWith((states) {
                      return states.contains(WidgetState.selected)
                          ? Colors.white
                          : theme.colorScheme.surfaceContainerHighest;
                    }),
                    foregroundColor: WidgetStateProperty.resolveWith((states) {
                      return states.contains(WidgetState.selected)
                          ? AppPalette.ink
                          : theme.colorScheme.onSurface;
                    }),
                  ),
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: Text('Sign in', textAlign: TextAlign.center),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text(
                        'Create account',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                  selected: {_createAccount},
                  onSelectionChanged: _loading
                      ? null
                      : (values) => _setMode(values.first),
                ),
                const SizedBox(height: 24),
                if (_infoText != null) ...[
                  _feedback(context, text: _infoText!, error: false),
                  const SizedBox(height: 16),
                ],
                if (_errorText != null) ...[
                  _feedback(context, text: _errorText!, error: true),
                  const SizedBox(height: 16),
                ],
                if (_createAccount) ...[
                  TextFormField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.name],
                    decoration: const InputDecoration(
                      labelText: 'Full name',
                      floatingLabelBehavior: FloatingLabelBehavior.always,
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                    validator: (value) {
                      final text = (value ?? '').trim();
                      if (text.length < 2 || text.length > 80) {
                        return 'Enter your full name (2–80 characters).';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    hintText: 'you@example.com',
                    prefixIcon: Icon(Icons.mail_outline_rounded),
                  ),
                  validator: (value) {
                    final text = (value ?? '').trim();
                    if (text.isEmpty ||
                        !text.contains('@') ||
                        text.endsWith('@')) {
                      return 'Enter a valid email address.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  autofillHints: [
                    _createAccount
                        ? AutofillHints.newPassword
                        : AutofillHints.password,
                  ],
                  onFieldSubmitted: (_) => _loading ? null : _submit(),
                  decoration: InputDecoration(
                    labelText: 'Password',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    helperText: _createAccount
                        ? 'Use at least 8 characters.'
                        : null,
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                      tooltip: _obscurePassword
                          ? 'Show password'
                          : 'Hide password',
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                    ),
                  ),
                  validator: (value) {
                    final text = value ?? '';
                    if (text.isEmpty) return 'Enter your password.';
                    if (_createAccount && text.length < 8) {
                      return 'Use at least 8 characters.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                LoadingButton(
                  label: _createAccount ? 'Create account' : 'Sign in',
                  icon: Icons.arrow_forward_rounded,
                  loading: _loading,
                  onPressed: _submit,
                ),
                const SizedBox(height: 16),
                Text(
                  'New accounts start as students. Add a company profile later to access recruiter tools.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                _publicLinks(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _publicLinks(BuildContext context) {
    return Column(
      children: [
        OutlinedButton.icon(
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const PublicVerifyScreen())),
          icon: const Icon(Icons.verified_outlined, size: 20),
          label: const Text('Verify a certificate'),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
              ),
              child: const Text('Privacy'),
            ),
            TextButton(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const TermsScreen())),
              child: const Text('Terms'),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final formTheme = buildAppTheme(Brightness.dark);
    return Scaffold(
      backgroundColor: AppPalette.violet,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 600;
            return Align(
              alignment: Alignment.topCenter,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  compact ? 16 : 32,
                  8,
                  compact ? 16 : 32,
                  32,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _welcomePanel(context, compact: compact),
                      const SizedBox(height: 16),
                      Theme(
                        data: formTheme.copyWith(
                          filledButtonTheme: FilledButtonThemeData(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: AppPalette.ink,
                              minimumSize: const Size(0, 56),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 16,
                              ),
                              shape: const StadiumBorder(),
                            ),
                          ),
                        ),
                        child: Builder(
                          builder: (context) =>
                              _accountForm(context, compact: compact),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _CareerOrbitsPainter extends CustomPainter {
  const _CareerOrbitsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * .54);
    final radius = size.width * .38;
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: .12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final scale in [1.0, 1.22, 1.44]) {
      canvas.drawCircle(center, radius * scale, paint);
    }
  }

  @override
  bool shouldRepaint(_CareerOrbitsPainter oldDelegate) => false;
}

class _CareerFolderPainter extends CustomPainter {
  const _CareerFolderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 224, size.height / 112);
    final paint = Paint();
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(4, 24, 216, 80),
        const Radius.circular(40),
      ),
      paint..color = AppPalette.yellow,
    );
    canvas.translate(112, 58);
    canvas.rotate(-.12);
    canvas.translate(-112, -58);
    final folder = Path()
      ..moveTo(57, 30)
      ..lineTo(90, 30)
      ..quadraticBezierTo(96, 30, 100, 37)
      ..lineTo(105, 44)
      ..lineTo(169, 44)
      ..quadraticBezierTo(177, 44, 177, 52)
      ..lineTo(177, 92)
      ..quadraticBezierTo(177, 100, 169, 100)
      ..lineTo(57, 100)
      ..quadraticBezierTo(49, 100, 49, 92)
      ..lineTo(49, 38)
      ..quadraticBezierTo(49, 30, 57, 30);
    canvas.drawPath(folder, paint..color = AppPalette.coral);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(79, 14, 77, 74),
        const Radius.circular(8),
      ),
      paint..color = Colors.white,
    );
    paint
      ..color = AppPalette.lavender
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(92, 29), const Offset(139, 29), paint);
    canvas.drawLine(const Offset(92, 39), const Offset(128, 39), paint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(49, 49, 128, 54),
        const Radius.circular(12),
      ),
      paint..color = AppPalette.ink,
    );
    paint
      ..color = AppPalette.lavender
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(97, 38, 31, 20),
        const Radius.circular(6),
      ),
      paint,
    );
    paint.style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(105, 70, 16, 11),
        const Radius.circular(3),
      ),
      paint..color = AppPalette.yellow,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CareerFolderPainter oldDelegate) => false;
}
