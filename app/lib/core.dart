import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AppConfig {
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}

const Map<String, String> _errorMessages = {
  'unauthenticated': 'Your session has ended. Sign in again.',
  'role_not_allowed': 'This action is not available for your account type.',
  'profile_not_found': 'Your account profile is missing. Contact support.',
  'invalid_input': 'Please check the form and try again.',
  'company_required': 'Create your company profile first.',
  'company_exists': 'A company with this name already exists.',
  'company_not_found': 'Company profile not found.',
  'invalid_rules': 'The eligibility rules are not valid.',
  'internship_not_found': 'This internship does not exist or is not available.',
  'internship_not_open': 'This internship is not accepting applications.',
  'internship_locked': 'This internship can no longer be edited.',
  'deadline_passed': 'The application deadline has passed.',
  'deadline_in_past': 'A published internship needs a future deadline.',
  'already_applied':
      'You already have an active application for this internship.',
  'eligibility_failed':
      'You do not meet the eligibility criteria for this internship.',
  'note_required': 'Add a note explaining this decision.',
  'stale_version':
      'This application changed since you loaded it. Refresh and try again.',
  'application_state_conflict':
      'This application changed since you loaded it. Refresh and try again.',
  'application_not_found':
      'This application does not exist or is not available.',
  'resume_required': 'Upload a resume in Profile before applying.',
  'resume_upload_missing': 'Upload a resume in Profile first.',
  'resume_not_found': 'Resume file not found.',
  'education_not_found': 'Education entry not found.',
  'unknown_skill': 'One of the selected skills is not recognised.',
  'forbidden': 'You are not allowed to do that.',
  'invalid_resume': 'Upload a PDF resume up to 5 MB.',
  'resume_too_large': 'Resume must be 5 MB or smaller.',
  'invalid_file_type': 'Only PDF resumes are accepted.',
  'not_found': 'We could not find that item.',
  'rate_limited': 'Too many attempts. Wait a moment and try again.',
  'assessment_not_found': 'This test is not available.',
  'assessment_not_open': 'This test has not opened yet.',
  'assessment_closed': 'This test window has closed.',
  'assessment_locked':
      'Students have already attempted this test, so it can no longer change.',
  'attempts_exhausted': 'You have used all attempts for this test.',
  'attempt_submitted': 'This attempt has already been submitted.',
  'attempt_expired': 'Time is up for this test.',
  'attempt_in_progress': 'This attempt is still in progress.',
  'verification_state_conflict': 'This item is no longer waiting for review.',
  'already_verified': 'This company is already verified.',
  'moderation_state_conflict':
      'This posting was moderated and cannot be changed that way.',
  'internship_state_conflict':
      'This posting is not in a state that allows that action.',
  'slot_unavailable': 'This slot is no longer available.',
  'slot_conflict': 'You already have an interview at this time.',
  'slot_state_conflict': 'This slot cannot be changed right now.',
  'cancel_window_passed':
      'Mock interviews can only be cancelled at least 6 hours in advance.',
  'interview_exists': 'An interview is already scheduled for this application.',
  'interview_state_conflict':
      'This interview is not in a state that allows that action.',
  'offer_expired': 'The response deadline for this offer has passed.',
  'offer_state_conflict': 'You have already responded to this offer.',
  'certificate_state_conflict': 'This certificate is already revoked.',
};

String friendlyError(Object error) {
  if (error is PostgrestException) {
    final key = error.message.trim();
    final detail = (error.details ?? '').toString().trim();
    final mapped = _errorMessages[key];
    if (mapped != null &&
        (key == 'stale_version' ||
            key == 'application_state_conflict' ||
            key == 'already_applied' ||
            key == 'eligibility_failed')) {
      return mapped;
    }
    if (detail.isNotEmpty && !detail.startsWith('{')) return detail;
    if (mapped != null) return mapped;
    if (key.isNotEmpty) return key.replaceAll('_', ' ');
    return 'Something went wrong. Try again.';
  }
  if (error is AuthException) return error.message;
  if (error is StorageException) return error.message;
  final text = error.toString();
  if (text.startsWith('Exception: ')) return text.substring(11);
  return text;
}

bool isNetworkError(Object error) {
  final text = error.toString().toLowerCase();
  return text.contains('socketexception') ||
      text.contains('failed host lookup') ||
      text.contains('connection') ||
      text.contains('timeout') ||
      text.contains('network is unreachable');
}

String formatIndianNumber(num value) {
  final rounded = value.round();
  final sign = rounded < 0 ? '-' : '';
  final digits = rounded.abs().toString();
  if (digits.length <= 3) return '$sign$digits';
  final last3 = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '$sign${parts.join(',')},$last3';
}

String formatRupees(int paise) => '₹${formatIndianNumber(paise / 100)}';

String formatStipend(int paise, String period) {
  if (period == 'unpaid') return 'Unpaid';
  final amount = formatRupees(paise);
  switch (period) {
    case 'month':
      return '$amount/month';
    case 'total':
      return '$amount total';
    default:
      return amount;
  }
}

String formatStipendShort(int paise, String period) {
  if (period == 'unpaid') return 'Unpaid';
  final amount = formatRupees(paise);
  if (period == 'month') return '$amount/mo';
  if (period == 'total') return '$amount total';
  return amount;
}

final DateFormat _dateFmt = DateFormat('d MMM yyyy');
final DateFormat _dateTimeFmt = DateFormat('d MMM yyyy, h:mm a');
final DateFormat _shortDateFmt = DateFormat('d MMM');

String formatDate(DateTime? date) => date == null ? '—' : _dateFmt.format(date);
String formatDateTime(DateTime? date) =>
    date == null ? '—' : _dateTimeFmt.format(date);
String formatShortDate(DateTime? date) =>
    date == null ? '—' : _shortDateFmt.format(date);

String formatDeadline(DateTime? deadline) {
  if (deadline == null) return 'No deadline';
  final now = DateTime.now();
  final diff = deadline.difference(now);
  if (diff.isNegative) return 'Closed ${formatDate(deadline)}';
  if (diff.inHours < 24) {
    if (diff.inHours < 1) {
      final mins = diff.inMinutes.clamp(1, 59);
      return 'Closes in $mins min';
    }
    return 'Closes in ${diff.inHours} h';
  }
  final days = diff.inDays;
  if (days == 1) return 'Closes tomorrow';
  return 'Closes in $days days';
}

const Map<String, String> workModeLabels = {
  'onsite': 'On-site',
  'remote': 'Remote',
  'hybrid': 'Hybrid',
};

const Map<String, String> commitmentLabels = {
  'full_time': 'Full-time',
  'part_time': 'Part-time',
};

const Map<String, String> stipendPeriodLabels = {
  'month': 'Per month',
  'total': 'Total stipend',
  'unpaid': 'Unpaid',
};

const Map<String, String> internshipStatusLabels = {
  'draft': 'Draft',
  'published': 'Published',
  'closed': 'Closed',
};

const Map<String, String> applicationStatusLabels = {
  'submitted': 'Submitted',
  'under_review': 'Under review',
  'shortlisted': 'Shortlisted',
  'interview_scheduled': 'Interview scheduled',
  'selected': 'Selected',
  'offer_sent': 'Offer sent',
  'offer_accepted': 'Offer accepted',
  'offer_declined': 'Offer declined',
  'offer_expired': 'Offer expired',
  'internship_active': 'Internship active',
  'completed': 'Completed',
  'rejected': 'Not selected',
  'withdrawn': 'Withdrawn',
};

const Map<String, String> verificationLabels = {
  'unverified': 'Unverified',
  'pending': 'Pending review',
  'verified': 'Verified',
  'rejected': 'Rejected',
};

String workModeLabel(String value) => workModeLabels[value] ?? value;
String commitmentLabel(String value) => commitmentLabels[value] ?? value;
String stipendPeriodLabel(String value) => stipendPeriodLabels[value] ?? value;
String internshipStatusLabel(String value) =>
    internshipStatusLabels[value] ?? value;
String applicationStatusLabel(String value) =>
    applicationStatusLabels[value] ?? value;
String verificationLabel(String value) => verificationLabels[value] ?? value;

Color statusColor(String status) {
  switch (status) {
    case 'submitted':
    case 'pending':
      return const Color(0xFF2563EB);
    case 'under_review':
      return const Color(0xFF7C3AED);
    case 'shortlisted':
    case 'interview_scheduled':
      return const Color(0xFFD97706);
    case 'selected':
    case 'offer_sent':
    case 'verified':
    case 'published':
      return const Color(0xFF16A34A);
    case 'offer_accepted':
    case 'internship_active':
    case 'completed':
    case 'accepted':
      return const Color(0xFF0F766E);
    case 'rejected':
    case 'offer_declined':
    case 'removed':
    case 'revoked':
    case 'expired':
      return const Color(0xFFDC2626);
    case 'withdrawn':
    case 'closed':
    case 'unverified':
    case 'offer_expired':
    case 'paused':
    case 'draft':
      return const Color(0xFF64748B);
    default:
      return const Color(0xFF64748B);
  }
}

ThemeData buildAppTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF756EF8),
        brightness: brightness,
      ).copyWith(
        primary: isDark ? const Color(0xFFA89BFA) : const Color(0xFF655CDD),
        onPrimary: isDark ? const Color(0xFF1B1B1B) : Colors.white,
        primaryContainer: const Color(0xFFA89BFA),
        onPrimaryContainer: const Color(0xFF1B1B1B),
        secondary: isDark ? const Color(0xFFFFD36F) : const Color(0xFF765500),
        onSecondary: const Color(0xFF1B1B1B),
        secondaryContainer: const Color(0xFFFFD36F),
        onSecondaryContainer: const Color(0xFF1B1B1B),
        tertiary: isDark ? const Color(0xFFFF9E94) : const Color(0xFFAB3327),
        tertiaryContainer: const Color(0xFFFF7566),
        onTertiaryContainer: const Color(0xFF1B1B1B),
        surface: isDark ? const Color(0xFF292929) : const Color(0xFFF1F1EF),
        onSurface: isDark ? const Color(0xFFFAFAF8) : const Color(0xFF1B1B1B),
        onSurfaceVariant: isDark
            ? const Color(0xFFBDBDBA)
            : const Color(0xFF60605E),
        outline: isDark ? const Color(0xFF858583) : const Color(0xFF797977),
        outlineVariant: isDark
            ? const Color(0xFF424240)
            : const Color(0xFFDADAD7),
        surfaceContainerLowest: isDark ? const Color(0xFF161616) : Colors.white,
        surfaceContainerLow: isDark
            ? const Color(0xFF222222)
            : const Color(0xFFF8F8F6),
        surfaceContainer: isDark
            ? const Color(0xFF292929)
            : const Color(0xFFF1F1EF),
        surfaceContainerHigh: isDark
            ? const Color(0xFF333333)
            : const Color(0xFFEAEAE8),
        surfaceContainerHighest: isDark
            ? const Color(0xFF3B3B3B)
            : const Color(0xFFE2E2DF),
      );
  final canvas = isDark ? const Color(0xFF1B1B1B) : const Color(0xFFFAFAF8);
  final ctaBackground = isDark ? Colors.white : const Color(0xFF1B1B1B);
  final ctaForeground = isDark ? const Color(0xFF1B1B1B) : Colors.white;
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Outfit',
    fontFamilyFallback: const ['Roboto', 'Arial', 'sans-serif'],
  );
  final textTheme = base.textTheme.copyWith(
    displaySmall: base.textTheme.displaySmall?.copyWith(
      fontSize: 36,
      fontWeight: FontWeight.w600,
      height: 1.15,
      letterSpacing: -.7,
    ),
    headlineLarge: base.textTheme.headlineLarge?.copyWith(
      fontSize: 32,
      fontWeight: FontWeight.w600,
      height: 1.2,
      letterSpacing: -.6,
    ),
    headlineMedium: base.textTheme.headlineMedium?.copyWith(
      fontSize: 28,
      fontWeight: FontWeight.w600,
      height: 1.2,
      letterSpacing: -.4,
    ),
    headlineSmall: base.textTheme.headlineSmall?.copyWith(
      fontSize: 24,
      fontWeight: FontWeight.w600,
      height: 1.25,
      letterSpacing: -.3,
    ),
    titleLarge: base.textTheme.titleLarge?.copyWith(
      fontSize: 20,
      fontWeight: FontWeight.w600,
      height: 1.3,
    ),
    titleMedium: base.textTheme.titleMedium?.copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w500,
      height: 1.35,
    ),
    titleSmall: base.textTheme.titleSmall?.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w500,
      height: 1.4,
    ),
    bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 16, height: 1.5),
    bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 15, height: 1.45),
    bodySmall: base.textTheme.bodySmall?.copyWith(fontSize: 14, height: 1.4),
    labelLarge: base.textTheme.labelLarge?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w500,
      height: 1.35,
    ),
    labelMedium: base.textTheme.labelMedium?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      height: 1.35,
    ),
    labelSmall: base.textTheme.labelSmall?.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      height: 1.35,
    ),
  );
  const buttonShape = StadiumBorder();
  final inputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(28),
    borderSide: BorderSide(color: scheme.outlineVariant),
  );
  return base.copyWith(
    scaffoldBackgroundColor: canvas,
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: 72,
      titleTextStyle: textTheme.titleLarge,
      iconTheme: IconThemeData(color: scheme.onSurface),
      actionsIconTheme: IconThemeData(color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      margin: EdgeInsets.zero,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surface,
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: inputBorder.copyWith(
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      errorBorder: inputBorder.copyWith(
        borderSide: BorderSide(color: scheme.error),
      ),
      focusedErrorBorder: inputBorder.copyWith(
        borderSide: BorderSide(color: scheme.error, width: 2),
      ),
      disabledBorder: inputBorder.copyWith(
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      labelStyle: textTheme.bodyMedium?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
      hintStyle: textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      floatingLabelBehavior: FloatingLabelBehavior.always,
      floatingLabelStyle: textTheme.labelMedium?.copyWith(
        color: scheme.onSurface,
      ),
      errorStyle: textTheme.bodySmall?.copyWith(color: scheme.error),
      errorMaxLines: 3,
      helperMaxLines: 3,
      prefixIconColor: scheme.onSurfaceVariant,
      suffixIconColor: scheme.onSurfaceVariant,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: ctaBackground,
        foregroundColor: ctaForeground,
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        shape: buttonShape,
        textStyle: textTheme.labelLarge,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        elevation: 0,
        backgroundColor: ctaBackground,
        foregroundColor: ctaForeground,
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        shape: buttonShape,
        textStyle: textTheme.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: scheme.outline),
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        shape: buttonShape,
        textStyle: textTheme.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: scheme.primary,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: buttonShape,
        textStyle: textTheme.labelLarge,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: scheme.outlineVariant),
        shape: const CircleBorder(),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      elevation: 0,
      backgroundColor: ctaBackground,
      foregroundColor: ctaForeground,
      shape: buttonShape,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.transparent,
      selectedColor: scheme.primaryContainer,
      checkmarkColor: scheme.onPrimaryContainer,
      labelStyle: textTheme.labelMedium?.copyWith(color: scheme.onSurface),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      shape: const StadiumBorder(),
      side: BorderSide(color: scheme.outlineVariant),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: ctaBackground,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 80,
      labelTextStyle: WidgetStatePropertyAll(
        textTheme.labelSmall?.copyWith(color: scheme.onSurface),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? ctaForeground
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: canvas,
      indicatorColor: ctaBackground,
      selectedIconTheme: IconThemeData(color: ctaForeground),
      unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      selectedLabelTextStyle: textTheme.labelMedium?.copyWith(
        color: scheme.onSurface,
      ),
      unselectedLabelTextStyle: textTheme.labelMedium?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: scheme.onSurface,
      unselectedLabelColor: scheme.onSurfaceVariant,
      labelStyle: textTheme.labelLarge,
      unselectedLabelStyle: textTheme.labelLarge,
      indicatorColor: scheme.onSurface,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: scheme.outlineVariant,
      labelPadding: const EdgeInsets.symmetric(horizontal: 16),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: textTheme.titleLarge,
      contentTextStyle: textTheme.bodyMedium?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      textStyle: textTheme.bodyMedium,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
      ),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      iconColor: scheme.onSurfaceVariant,
      titleTextStyle: textTheme.titleSmall,
      subtitleTextStyle: textTheme.bodySmall?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ctaBackground,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: ctaForeground),
      actionTextColor: isDark
          ? const Color(0xFF655CDD)
          : const Color(0xFFFFD36F),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.all(16),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.surfaceContainerHighest,
      circularTrackColor: scheme.surfaceContainerHighest,
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
  );
}

class ReadCache {
  static const String _prefix = 'interntrack.cache.';

  static Future<dynamic> read(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_prefix$key');
      if (raw == null) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded['data'];
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(String key, Object? value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_prefix$key',
        jsonEncode({
          'data': value,
          'cached_at': DateTime.now().toUtc().toIso8601String(),
        }),
      );
    } catch (_) {
      // Cache is best effort.
    }
  }

  static Future<void> remove(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_prefix$key');
    } catch (_) {
      // Cache is best effort.
    }
  }
}
