import 'dart:async';
import 'dart:ui' show SemanticsAction, SemanticsFlag;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interntrack/auth.dart';
import 'package:interntrack/core.dart';
import 'package:interntrack/legal.dart';
import 'package:interntrack/offers_certificates.dart';
import 'package:interntrack/ui.dart';
import 'package:interntrack/widgets.dart';

const _mobile = Size(320, 800);
const _desktop = Size(1280, 900);
final _nonWhitespaceRuns = RegExp(r'\S+');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final outfit = FontLoader('Outfit')
      ..addFont(rootBundle.load('assets/fonts/Outfit.ttf'));
    await outfit.load();
  });

  for (final size in [_mobile, _desktop]) {
    for (final brightness in Brightness.values) {
      for (final textScale in [1.0, 2.0]) {
        testWidgets('authentication stays usable at ${size.width}px, '
            '${brightness.name}, ${textScale}x text', (tester) async {
          await _pumpScreen(
            tester,
            const SignInScreen(),
            size: size,
            brightness: brightness,
            textScale: textScale,
          );
          final semantics = tester.ensureSemantics();
          try {
            expect(_field('Email'), findsOneWidget);
            expect(_field('Password'), findsOneWidget);
            expect(_field('Full name'), findsNothing);
            _expectUnclippedText(tester, find.byType(SignInScreen), size);
            await expectLater(tester, meetsGuideline(textContrastGuideline));

            await _tapVisible(
              tester,
              find.descendant(
                of: find.byType(SegmentedButton<bool>),
                matching: find.text('Create account'),
              ),
            );
            expect(_field('Full name'), findsOneWidget);
            await tester.ensureVisible(_field('Full name'));
            await tester.pumpAndSettle();
            _expectUnclippedText(tester, find.byType(SignInScreen), size);

            await _tapVisible(tester, find.byType(LoadingButton));
            expect(
              find.text('Enter your full name (2–80 characters).'),
              findsOneWidget,
            );
            expect(find.text('Enter a valid email address.'), findsOneWidget);
            expect(find.text('Enter your password.'), findsOneWidget);
            _expectUnclippedText(tester, find.byType(SignInScreen), size);

            await _tapVisible(
              tester,
              find.descendant(
                of: find.byType(SegmentedButton<bool>),
                matching: find.text('Sign in'),
              ),
            );
            expect(_field('Full name'), findsNothing);
            expect(_field('Email'), findsOneWidget);
            expect(_field('Password'), findsOneWidget);
            for (final input in [
              ('Email', 'student.with.a.long.address@example.test'),
              ('Password', 'local-test-password'),
            ]) {
              await _tapVisible(tester, _field(input.$1));
              await tester.enterText(_field(input.$1), input.$2);
              final editable = find.descendant(
                of: _field(input.$1),
                matching: find.byType(EditableText),
              );
              expect(
                tester.widget<EditableText>(editable).controller.text,
                input.$2,
              );
              _expectUnclippedText(tester, find.byType(SignInScreen), size);
            }
            expect(tester.takeException(), isNull);
          } finally {
            semantics.dispose();
          }
        });
      }
    }
  }

  testWidgets('sign-in rejects empty and malformed email before submission', (
    tester,
  ) async {
    await _pumpScreen(tester, const SignInScreen());
    await _tapVisible(tester, find.byType(LoadingButton));
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);

    await tester.enterText(_field('Email'), 'not-an-email');
    await tester.enterText(_field('Password'), 'local-test-password');
    await _tapVisible(tester, find.byType(LoadingButton));
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsNothing);

    await tester.enterText(_field('Email'), 'student@');
    await _tapVisible(tester, find.byType(LoadingButton));
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account creation validates name and minimum password length', (
    tester,
  ) async {
    await _pumpScreen(tester, const SignInScreen());
    await _tapVisible(
      tester,
      find.descendant(
        of: find.byType(SegmentedButton<bool>),
        matching: find.text('Create account'),
      ),
    );
    await tester.enterText(_field('Full name'), 'A');
    await tester.enterText(_field('Email'), 'student@example.test');
    await tester.enterText(_field('Password'), 'short');
    await _tapVisible(tester, find.byType(LoadingButton));
    expect(
      find.text('Enter your full name (2–80 characters).'),
      findsOneWidget,
    );
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    expect(find.text('Enter a valid email address.'), findsNothing);

    await tester.enterText(_field('Full name'), List.filled(81, 'A').join());
    await _tapVisible(tester, find.byType(LoadingButton));
    expect(
      find.text('Enter your full name (2–80 characters).'),
      findsOneWidget,
    );

    await tester.enterText(_field('Full name'), 'Ada Student');
    await _tapVisible(tester, find.byType(LoadingButton));
    expect(find.text('Enter your full name (2–80 characters).'), findsNothing);
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('password visibility toggles without losing entered text', (
    tester,
  ) async {
    await _pumpScreen(tester, const SignInScreen());
    const password = 'local-test-password';
    await tester.enterText(_field('Password'), password);
    final editable = find.descendant(
      of: _field('Password'),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(editable).obscureText, isTrue);

    await _tapVisible(tester, find.byTooltip('Show password'));
    expect(tester.widget<EditableText>(editable).obscureText, isFalse);
    expect(tester.widget<EditableText>(editable).controller.text, password);

    await _tapVisible(tester, find.byTooltip('Hide password'));
    expect(tester.widget<EditableText>(editable).obscureText, isTrue);
    expect(tester.widget<EditableText>(editable).controller.text, password);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'legal and public verification pages open and return to sign-in',
    (tester) async {
      await _pumpScreen(tester, const SignInScreen());
      for (final destination in [
        ('Privacy', PrivacyPolicyScreen),
        ('Terms', TermsScreen),
        ('Verify a certificate', PublicVerifyScreen),
      ]) {
        await _tapVisible(tester, _button(destination.$1));
        expect(find.byType(destination.$2), findsOneWidget);
        expect(find.byType(SignInScreen), findsNothing);
        expect(find.byTooltip('Back'), findsOneWidget);
        if (destination.$2 == PublicVerifyScreen) {
          expect(
            find.widgetWithText(TextField, 'Verification token'),
            findsOneWidget,
          );
          await _tapVisible(tester, find.byType(LoadingButton));
          expect(find.text('Enter a verification token.'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await _tapVisible(tester, find.byTooltip('Back'));
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(_field('Email'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'async content loads, preserves data on reload, and retries errors',
    (tester) async {
      final first = Completer<List<String>>();
      final refresh = Completer<List<String>>();
      final retry = Completer<List<String>>();
      final requests = [first, refresh, retry].iterator;
      await _pumpScreen(
        tester,
        Scaffold(
          body: AsyncView<List<String>>(
            loader: () {
              requests.moveNext();
              return requests.current.future;
            },
            loading: const Center(child: Text('Loading saved applications…')),
            builder: (context, applications, reload) => ListView(
              children: [
                for (final application in applications)
                  ListTile(
                    title: Text(application),
                    subtitle: const Text('Application submitted'),
                  ),
                TextButton(
                  onPressed: reload,
                  child: const Text('Refresh applications'),
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Loading saved applications…'), findsOneWidget);
      expect(find.byType(ListTile), findsNothing);

      first.complete(['Product design internship']);
      await tester.pumpAndSettle();
      expect(find.text('Loading saved applications…'), findsNothing);
      expect(
        find.widgetWithText(ListTile, 'Product design internship'),
        findsOneWidget,
      );

      await _tapVisible(
        tester,
        find.widgetWithText(TextButton, 'Refresh applications'),
      );
      expect(find.text('Product design internship'), findsOneWidget);
      expect(find.text('Loading saved applications…'), findsNothing);

      refresh.completeError('Could not load applications.');
      await tester.pumpAndSettle();
      expect(find.byType(ErrorView), findsOneWidget);
      expect(find.text('Product design internship'), findsNothing);
      await _tapVisible(tester, _button('Try again'));
      expect(find.text('Loading saved applications…'), findsOneWidget);
      expect(find.byType(ErrorView), findsNothing);

      retry.complete(['Research engineering internship']);
      await tester.pumpAndSettle();
      expect(find.byType(ErrorView), findsNothing);
      expect(find.text('Loading saved applications…'), findsNothing);
      expect(
        find.widgetWithText(ListTile, 'Research engineering internship'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final brightness in Brightness.values) {
    for (final textScale in [1.0, 2.0]) {
      testWidgets('shared sections preserve long labels and actions on mobile, '
          '${brightness.name}, ${textScale}x text', (tester) async {
        await _pumpScreen(
          tester,
          const _SharedSections(),
          brightness: brightness,
          textScale: textScale,
        );
        final semantics = tester.ensureSemantics();
        try {
          _expectUnclippedText(tester, find.byType(_SharedSections), _mobile);

          for (final type in [
            PageIntro,
            FeatureBanner,
            MetricTile,
            SectionCard,
          ]) {
            await tester.ensureVisible(find.byType(type));
            await tester.pumpAndSettle();
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            _expectUnclippedText(tester, find.byType(_SharedSections), _mobile);
          }

          for (final label in [
            'Review application checklist',
            'Explore eligible opportunities',
            'Manage supporting documents',
          ]) {
            final button = find.widgetWithText(FilledButton, label);
            await _tapVisible(tester, button);
            expect(find.byType(AlertDialog), findsOneWidget);
            expect(
              find.text('Resume and supporting documents'),
              findsOneWidget,
            );
            await _tapVisible(tester, find.widgetWithText(TextButton, 'Close'));
            expect(find.byType(AlertDialog), findsNothing);
            _expectUnclippedText(tester, find.byType(_SharedSections), _mobile);
          }
          expect(tester.takeException(), isNull);
        } finally {
          semantics.dispose();
        }
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      for (final textScale in [1.0, 2.0]) {
        final size = Size(width, 800);
        testWidgets(
          'floating dock navigates every accessible destination at ${width}px, '
          '${brightness.name}, ${textScale}x text',
          (tester) async {
            const destinations = [
              DockDestination(icon: Icons.search_rounded, label: 'Explore'),
              DockDestination(
                icon: Icons.assignment_outlined,
                label: 'Applications',
              ),
              DockDestination(icon: Icons.school_outlined, label: 'Career'),
              DockDestination(icon: Icons.person_outline, label: 'Profile'),
            ];
            const headings = [
              'Explore opportunities',
              'Application history',
              'Career preparation',
              'Education and experience',
            ];
            var selectedIndex = 0;
            await _pumpScreen(
              tester,
              StatefulBuilder(
                builder: (context, setState) => Scaffold(
                  body: SafeArea(
                    child: Center(child: Text(headings[selectedIndex])),
                  ),
                  bottomNavigationBar: FloatingDock(
                    selectedIndex: selectedIndex,
                    onSelected: (index) {
                      setState(() => selectedIndex = index);
                    },
                    destinations: destinations,
                  ),
                ),
              ),
              size: size,
              brightness: brightness,
              textScale: textScale,
            );
            final semantics = tester.ensureSemantics();
            try {
              final dock = find.byType(FloatingDock);
              for (final nextIndex in [1, 2, 3, 0]) {
                for (var index = 0; index < destinations.length; index++) {
                  final target = _dockTarget(destinations[index].label);
                  expect(target, findsOneWidget);
                  final node = tester.getSemantics(target);
                  final data = node.getSemanticsData();
                  expect(data.hasAction(SemanticsAction.tap), isTrue);
                  expect(data.hasFlag(SemanticsFlag.isButton), isTrue);
                  expect(
                    data.hasFlag(SemanticsFlag.isSelected),
                    index == selectedIndex,
                  );
                  expect(node.rect.width, greaterThanOrEqualTo(48));
                  expect(node.rect.height, greaterThanOrEqualTo(48));
                  expect(target.hitTestable(), findsOneWidget);
                }
                _expectUnclippedText(tester, dock, size);
                _expectContainedContent(tester, dock, dock);
                _expectInside(
                  tester.getRect(dock),
                  Offset.zero & size,
                  'The complete dock must stay inside the viewport.',
                );
                _expectInside(
                  tester.getRect(find.text(headings[selectedIndex])),
                  Rect.fromLTRB(0, 0, size.width, tester.getTopLeft(dock).dy),
                  'Active content must not be covered by the dock.',
                );

                await tester.tap(_dockTarget(destinations[nextIndex].label));
                await tester.pumpAndSettle();
                expect(find.text(headings[nextIndex]), findsOneWidget);
                for (var index = 0; index < headings.length; index++) {
                  if (index != nextIndex) {
                    expect(find.text(headings[index]), findsNothing);
                  }
                }
                expect(tester.takeException(), isNull);
              }
              expect(
                tester
                    .getSemantics(_dockTarget('Explore'))
                    .getSemanticsData()
                    .hasFlag(SemanticsFlag.isSelected),
                isTrue,
              );
              _expectUnclippedText(tester, dock, size);
              _expectContainedContent(tester, dock, dock);
            } finally {
              semantics.dispose();
            }
          },
        );

        testWidgets(
          'stacked accent card keeps long application labels and its action '
          'usable at ${width}px, ${brightness.name}, ${textScale}x text',
          (tester) async {
            var checklistVisible = false;
            await _pumpScreen(
              tester,
              StatefulBuilder(
                builder: (context, setState) => Scaffold(
                  body: SafeArea(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: AccentCard(
                        stacked: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Application documents and education verification requirements',
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Review the complete checklist and upload the documents required by your selected internship.',
                            ),
                            const SizedBox(height: 20),
                            FilledButton(
                              onPressed: () {
                                setState(
                                  () => checklistVisible = !checklistVisible,
                                );
                              },
                              child: Text(
                                checklistVisible
                                    ? 'Close application checklist'
                                    : 'Review application checklist',
                              ),
                            ),
                            if (checklistVisible) ...[
                              const SizedBox(height: 16),
                              const Text('Resume and supporting documents'),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              size: size,
              brightness: brightness,
              textScale: textScale,
            );
            final semantics = tester.ensureSemantics();
            try {
              final card = find.byType(AccentCard);
              final action = find.widgetWithText(
                FilledButton,
                'Review application checklist',
              );
              _expectUnclippedText(tester, card, size);
              _expectContainedContent(tester, card, card);
              await _tapVisible(tester, action);
              final checklist = find.text('Resume and supporting documents');
              expect(checklist, findsOneWidget);
              await tester.ensureVisible(checklist);
              await tester.pumpAndSettle();
              expect(checklist.hitTestable(), findsOneWidget);
              _expectUnclippedText(tester, card, size);
              _expectContainedContent(tester, card, card);
              await _tapVisible(
                tester,
                find.widgetWithText(
                  FilledButton,
                  'Close application checklist',
                ),
              );
              expect(checklist, findsNothing);
              expect(action, findsOneWidget);
              _expectUnclippedText(tester, card, size);
              _expectContainedContent(tester, card, card);
              expect(tester.takeException(), isNull);
            } finally {
              semantics.dispose();
            }
          },
        );
      }
    }
  }
}

Finder _dockTarget(String label) =>
    find.bySemanticsLabel(RegExp('^${RegExp.escape(label)}\$'));

void _expectInside(Rect child, Rect parent, String reason) {
  const tolerance = 0.5;
  expect(
    child.left,
    greaterThanOrEqualTo(parent.left - tolerance),
    reason: reason,
  );
  expect(
    child.top,
    greaterThanOrEqualTo(parent.top - tolerance),
    reason: reason,
  );
  expect(
    child.right,
    lessThanOrEqualTo(parent.right + tolerance),
    reason: reason,
  );
  expect(
    child.bottom,
    lessThanOrEqualTo(parent.bottom + tolerance),
    reason: reason,
  );
}

void _expectContainedContent(WidgetTester tester, Finder root, Finder surface) {
  final bounds = tester.getRect(surface);
  final pixelTolerance = 1 / tester.view.devicePixelRatio;
  for (final element
      in find
          .descendant(of: root, matching: find.byType(RichText))
          .evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    final text = paragraph.text.toPlainText();
    if (text.trim().isEmpty) continue;
    _expectInside(
      paragraph.localToGlobal(Offset.zero) & paragraph.size,
      bounds,
      'Text must remain inside its visible surface: $text',
    );
    for (final run in _nonWhitespaceRuns.allMatches(text)) {
      for (final box in paragraph.getBoxesForSelection(
        TextSelection(baseOffset: run.start, extentOffset: run.end),
      )) {
        expect(box.top, greaterThanOrEqualTo(-pixelTolerance), reason: text);
        expect(
          box.bottom,
          lessThanOrEqualTo(paragraph.size.height + pixelTolerance),
          reason: 'Visible text must fit its height: $text',
        );
      }
    }
  }
  for (final button
      in find
          .descendant(
            of: root,
            matching: find.byWidgetPredicate(
              (widget) => widget is ButtonStyleButton,
            ),
          )
          .evaluate()) {
    final box = button.renderObject! as RenderBox;
    _expectInside(
      box.localToGlobal(Offset.zero) & box.size,
      bounds,
      'The complete child action must stay inside its card.',
    );
  }
}

Finder _button(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
);

Finder _field(String label) => find.ancestor(
  of: find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
    description: '$label input',
  ),
  matching: find.byType(TextFormField),
);

Future<void> _pumpScreen(
  WidgetTester tester,
  Widget screen, {
  Size size = _mobile,
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: buildAppTheme(brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder target) async {
  expect(target, findsOneWidget);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void _expectUnclippedText(WidgetTester tester, Finder root, Size viewport) {
  expect(
    tester.takeException(),
    isNull,
    reason: 'No layout or paint exceptions.',
  );
  final pixelTolerance = 1 / tester.view.devicePixelRatio;
  for (final element
      in find
          .descendant(of: root, matching: find.byType(RichText))
          .evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    final text = paragraph.text.toPlainText();
    if (text.trim().isEmpty || _isEditableOrHintText(element, text)) continue;
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: 'Text must remain readable instead of being truncated: $text',
    );
    final origin = paragraph.localToGlobal(Offset.zero);
    expect(origin.dx, greaterThanOrEqualTo(-0.5), reason: text);
    expect(
      paragraph.localToGlobal(Offset(paragraph.size.width, 0)).dx,
      lessThanOrEqualTo(viewport.width + 0.5),
      reason: 'Text must fit the horizontal viewport: $text',
    );
    // Selection boxes include trailing spaces beyond a wrapped line's width.
    // Check non-whitespace runs, allowing one physical pixel for text rounding.
    for (final run in _nonWhitespaceRuns.allMatches(text)) {
      for (final box in paragraph.getBoxesForSelection(
        TextSelection(baseOffset: run.start, extentOffset: run.end),
      )) {
        expect(box.left, greaterThanOrEqualTo(-pixelTolerance), reason: text);
        expect(
          box.right,
          lessThanOrEqualTo(paragraph.size.width + pixelTolerance),
          reason: 'Visible text must fit its text box: $text',
        );
      }
    }
  }
}

bool _isEditableOrHintText(Element element, String text) {
  var editableOrHint = false;
  element.visitAncestorElements((ancestor) {
    // Editable values scroll; optional hints can stay laid out while hidden.
    // Field labels, helper text, and validation errors are still checked.
    final widget = ancestor.widget;
    if (widget is EditableText ||
        (widget is InputDecorator && widget.decoration.hintText == text)) {
      editableOrHint = true;
      return false;
    }
    return true;
  });
  return editableOrHint;
}

class _SharedSections extends StatelessWidget {
  const _SharedSections();

  Widget _action(BuildContext context, String label) => FilledButton(
    onPressed: () => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Resume and supporting documents'),
        content: const Text(
          'Review your resume, education details and supporting documents before applying.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    ),
    child: Text(label),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageIntro(
                eyebrow: 'Your internship workspace',
                title:
                    'Everything you need for your next internship application',
                subtitle:
                    'Keep your profile, eligibility requirements and application documents together.',
                icon: Icons.work_outline_rounded,
                trailing: _action(context, 'Review application checklist'),
              ),
              const SizedBox(height: 24),
              FeatureBanner(
                title:
                    'Discover opportunities that match your education and experience',
                subtitle:
                    'Check the full eligibility requirements before preparing an application.',
                action: _action(context, 'Explore eligible opportunities'),
              ),
              const SizedBox(height: 24),
              const MetricTile(
                label: 'Applications awaiting an interview scheduling decision',
                value: '12',
                caption:
                    'Submitted applications remain available in your application history.',
                icon: Icons.event_available_rounded,
              ),
              const SizedBox(height: 24),
              SectionCard(
                title:
                    'Application documents and education verification requirements',
                trailing: _action(context, 'Manage supporting documents'),
                child: const Text(
                  'Review the complete checklist and upload the documents required by your selected internship.',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
