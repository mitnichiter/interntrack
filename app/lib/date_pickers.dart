import 'package:flutter/material.dart';

import 'core.dart';
import 'ui.dart';

/// Shows a date picker followed by a time picker. Returns null if cancelled.
Future<DateTime?> pickDateTime(
  BuildContext context, {
  DateTime? initial,
  DateTime? firstDate,
  DateTime? lastDate,
}) async {
  final now = DateTime.now();
  final base = (initial ?? now).toLocal();
  final first = firstDate ?? DateTime(now.year - 1);
  final last = lastDate ?? DateTime(now.year + 3);
  final clamped = base.isBefore(first)
      ? first
      : (base.isAfter(last) ? last : base);
  final date = await showDatePicker(
    context: context,
    initialDate: clamped,
    firstDate: first,
    lastDate: last,
    helpText: 'Step 1 of 2 · Choose a date',
    confirmText: 'Next: time',
    builder: _pickerPresentation,
  );
  if (date == null) return null;
  if (!context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(base),
    helpText: 'Step 2 of 2 · Choose a time',
    confirmText: 'Use date & time',
    builder: _pickerPresentation,
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

/// Shows a date-only picker. Returns a local midnight DateTime or null.
Future<DateTime?> pickDate(
  BuildContext context, {
  DateTime? initial,
  DateTime? firstDate,
  DateTime? lastDate,
}) async {
  final now = DateTime.now();
  final base = (initial ?? now).toLocal();
  final first = firstDate ?? DateTime(now.year - 1);
  final last = lastDate ?? DateTime(now.year + 3);
  final clamped = base.isBefore(first)
      ? first
      : (base.isAfter(last) ? last : base);
  final date = await showDatePicker(
    context: context,
    initialDate: clamped,
    firstDate: first,
    lastDate: last,
    helpText: 'Choose a date',
    confirmText: 'Use this date',
    builder: _pickerPresentation,
  );
  if (date == null) return null;
  return DateTime(date.year, date.month, date.day);
}

Widget _pickerPresentation(BuildContext context, Widget? child) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  return Theme(
    data: theme.copyWith(
      colorScheme: scheme.copyWith(
        primary: AppPalette.lavender,
        onPrimary: AppPalette.ink,
        primaryContainer: AppPalette.yellow,
        onPrimaryContainer: AppPalette.ink,
      ),
      datePickerTheme: theme.datePickerTheme.copyWith(
        elevation: 0,
        backgroundColor: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        headerBackgroundColor: AppPalette.lavender,
        headerForegroundColor: AppPalette.ink,
        dividerColor: Colors.transparent,
        todayBorder: const BorderSide(color: AppPalette.violet),
        dayShape: const WidgetStatePropertyAll(CircleBorder()),
      ),
      timePickerTheme: theme.timePickerTheme.copyWith(
        elevation: 0,
        backgroundColor: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        hourMinuteShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        dayPeriodShape: const StadiumBorder(),
        dialBackgroundColor: AppPalette.lavender,
        dialHandColor: AppPalette.ink,
        dialTextColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : AppPalette.ink,
        ),
        helpTextStyle: theme.textTheme.labelLarge?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
    ),
    child: child!,
  );
}

String dateTimeLabel(DateTime? value) =>
    value == null ? 'Not set' : formatDateTime(value.toLocal());

String dateLabel(DateTime? value) =>
    value == null ? 'Not set' : formatDate(value.toLocal());
