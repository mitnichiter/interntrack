import 'package:flutter/material.dart';

class AppPalette {
  AppPalette._();

  static const ink = Color(0xFF1B1B1B);
  static const violet = Color(0xFF756EF8);
  static const deepViolet = Color(0xFF655CDD);
  static const lavender = Color(0xFFA89BFA);
  static const yellow = Color(0xFFFFD36F);
  static const coral = Color(0xFFFF7566);
  static const canvas = Color(0xFFFAFAF8);
  static const panel = Color(0xFF292929);
  static const amber = yellow;
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'InternTrack',
      image: true,
      child: ExcludeSemantics(
        child: CustomPaint(
          size: Size.square(size),
          painter: const _CareerFolderPainter(),
        ),
      ),
    );
  }
}

class _CareerFolderPainter extends CustomPainter {
  const _CareerFolderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final folder = Path()
      ..moveTo(8, 28)
      ..quadraticBezierTo(8, 20, 16, 20)
      ..lineTo(38, 20)
      ..lineTo(48, 30)
      ..lineTo(84, 30)
      ..quadraticBezierTo(92, 30, 92, 38)
      ..lineTo(92, 78)
      ..quadraticBezierTo(92, 86, 84, 86)
      ..lineTo(16, 86)
      ..quadraticBezierTo(8, 86, 8, 78)
      ..close();
    canvas.drawPath(folder, Paint()..color = AppPalette.violet);
    final handle = Path()
      ..moveTo(40, 30)
      ..lineTo(40, 24)
      ..quadraticBezierTo(40, 20, 44, 20)
      ..lineTo(56, 20)
      ..quadraticBezierTo(60, 20, 60, 24)
      ..lineTo(60, 30);
    canvas.drawPath(
      handle,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(14, 38, 72, 40),
        const Radius.circular(8),
      ),
      Paint()..color = Colors.white,
    );
    canvas.drawLine(
      const Offset(14, 54),
      const Offset(86, 54),
      Paint()
        ..color = AppPalette.violet
        ..strokeWidth = 3,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(44, 49, 12, 12),
        const Radius.circular(3),
      ),
      Paint()..color = AppPalette.yellow,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CareerFolderPainter oldDelegate) => false;
}

class PageIntro extends StatelessWidget {
  const PageIntro({
    super.key,
    required this.title,
    this.subtitle,
    this.eyebrow,
    this.icon,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final String? eyebrow;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: _ResponsiveHeading(
        breakpoint: 360,
        heading: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (eyebrow != null) ...[
              Text(
                eyebrow!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 28),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Text(title, style: theme.textTheme.headlineMedium),
                ),
              ],
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              Text(
                subtitle!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
        trailing: trailing,
      ),
    );
  }
}

class AccentCard extends StatelessWidget {
  const AccentCard({
    super.key,
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(20),
    this.stacked = false,
  });

  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry padding;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = color ?? AppPalette.lavender;
    final accentTheme = theme.copyWith(
      colorScheme: theme.colorScheme.copyWith(
        primary: AppPalette.ink,
        onPrimary: Colors.white,
        primaryContainer: Colors.white,
        onPrimaryContainer: AppPalette.ink,
        surface: surface,
        onSurface: AppPalette.ink,
        onSurfaceVariant: const Color(0xFF393544),
        outline: AppPalette.ink.withValues(alpha: .5),
        outlineVariant: AppPalette.ink.withValues(alpha: .2),
      ),
      textTheme: theme.textTheme.apply(
        bodyColor: AppPalette.ink,
        displayColor: AppPalette.ink,
      ),
      iconTheme: const IconThemeData(color: AppPalette.ink),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AppPalette.ink,
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: const StadiumBorder(),
          textStyle: theme.textTheme.labelLarge,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: Colors.white,
          foregroundColor: AppPalette.ink,
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: const StadiumBorder(),
          textStyle: theme.textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppPalette.ink),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppPalette.ink,
          side: BorderSide(color: AppPalette.ink.withValues(alpha: .45)),
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: const StadiumBorder(),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: AppPalette.ink),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: stacked ? 24 : 0),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (stacked) ...[
            Positioned(
              left: 28,
              right: 28,
              top: 24,
              bottom: -24,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppPalette.coral,
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              top: 12,
              bottom: -12,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppPalette.yellow,
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
            ),
          ],
          Container(
            width: double.infinity,
            padding: padding,
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Theme(
              data: accentTheme,
              child: DefaultTextStyle(
                style: accentTheme.textTheme.bodyMedium!,
                child: child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class FeatureBanner extends StatelessWidget {
  const FeatureBanner({
    super.key,
    required this.title,
    required this.subtitle,
    this.icon = Icons.auto_awesome_rounded,
    this.action,
    this.color,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget? action;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return AccentCard(
      color: color,
      child: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          return _ResponsiveHeading(
            breakpoint: 640,
            heading: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 28),
                const SizedBox(height: 16),
                Text(title, style: theme.textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text(subtitle, style: theme.textTheme.bodyMedium),
              ],
            ),
            trailing: action,
          );
        },
      ),
    );
  }
}

class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.caption,
  });

  final String label;
  final String value;
  final IconData? icon;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (icon != null) ...[
                const SizedBox(width: 8),
                Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(value, style: theme.textTheme.headlineMedium),
          if (caption != null) ...[
            const SizedBox(height: 4),
            Text(
              caption!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class DockDestination {
  const DockDestination({required this.icon, required this.label});

  final IconData icon;
  final String label;
}

class FloatingDock extends StatelessWidget {
  const FloatingDock({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.destinations,
  }) : assert(destinations.length > 0),
       assert(selectedIndex >= 0 && selectedIndex < destinations.length);

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<DockDestination> destinations;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final selectedColor = dark ? Colors.white : AppPalette.ink;
    final selectedForeground = dark ? AppPalette.ink : Colors.white;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Material(
            color: dark ? const Color(0xFF101010) : const Color(0xFFEDEDEC),
            borderRadius: BorderRadius.circular(36),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final selectedWidth =
                      constraints.maxWidth - (destinations.length - 1) * 48;
                  final wrap = selectedWidth < 64;
                  Widget destination(int index) {
                    final item = destinations[index];
                    final selected = selectedIndex == index;
                    final foreground = selected
                        ? selectedForeground
                        : theme.colorScheme.onSurface;
                    final vertical =
                        textScale > 1.3 || selectedWidth < 96 || wrap;
                    final icon = Icon(item.icon, size: 22, color: foreground);
                    final label = Text(
                      item.label,
                      textAlign: TextAlign.center,
                      softWrap: true,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: foreground,
                        height: 1.2,
                      ),
                    );
                    return Semantics(
                      label: item.label,
                      button: true,
                      selected: selected,
                      onTap: () => onSelected(index),
                      child: ExcludeSemantics(
                        child: Tooltip(
                          message: item.label,
                          excludeFromSemantics: true,
                          child: AnimatedContainer(
                            duration: duration,
                            curve: Curves.easeOutCubic,
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? selectedColor
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(28),
                            ),
                            child: InkWell(
                              onTap: () => onSelected(index),
                              customBorder: const StadiumBorder(),
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: selected ? 8 : 0,
                                  vertical: selected ? 12 : 13,
                                ),
                                child: selected
                                    ? vertical
                                          ? Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                icon,
                                                const SizedBox(height: 4),
                                                label,
                                              ],
                                            )
                                          : Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                icon,
                                                const SizedBox(width: 8),
                                                Flexible(child: label),
                                              ],
                                            )
                                    : icon,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }

                  if (wrap) {
                    return Wrap(
                      alignment: WrapAlignment.center,
                      runSpacing: 4,
                      children: [
                        for (
                          var index = 0;
                          index < destinations.length;
                          index++
                        )
                          SizedBox(
                            width: index == selectedIndex
                                ? constraints.maxWidth
                                : 48,
                            child: destination(index),
                          ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      for (var index = 0; index < destinations.length; index++)
                        if (index == selectedIndex)
                          Expanded(child: destination(index))
                        else
                          SizedBox(width: 48, child: destination(index)),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SectionHeading extends StatelessWidget {
  const SectionHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _ResponsiveHeading(
      breakpoint: 440,
      heading: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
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
        ],
      ),
      trailing: trailing,
    );
  }
}

class _ResponsiveHeading extends StatelessWidget {
  const _ResponsiveHeading({
    required this.heading,
    this.trailing,
    this.breakpoint = 560,
  });

  final Widget heading;
  final Widget? trailing;
  final double breakpoint;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (trailing == null) return heading;
        if (constraints.maxWidth < breakpoint) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              heading,
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerLeft, child: trailing),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: heading),
            const SizedBox(width: 24),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * .4),
              child: trailing,
            ),
          ],
        );
      },
    );
  }
}
