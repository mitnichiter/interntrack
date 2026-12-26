import 'models.dart';

String _s(dynamic value, [String fallback = '']) {
  if (value == null) return fallback;
  final text = value.toString();
  return text.isEmpty ? fallback : text;
}

String? _sn(dynamic value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

int _i(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

int? _in(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value);
  return null;
}

double? _dn(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

DateTime? _d(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  return DateTime.tryParse(value.toString());
}

List<String> _strList(dynamic value) {
  if (value is List) {
    return value.map((e) => e.toString()).toList(growable: false);
  }
  return const [];
}

Map<String, String> verificationStatusLabels = const {
  'unverified': 'Unverified',
  'pending': 'Pending review',
  'verified': 'Verified',
  'rejected': 'Rejected',
};

const Map<String, String> reportReasonLabels = {
  'fraud': 'Looks like fraud or a scam',
  'misleading': 'Misleading information',
  'discriminatory': 'Discriminatory requirements',
  'spam': 'Spam or duplicate posting',
  'other': 'Other',
};

const Map<String, String> interviewStatusLabels = {
  'scheduled': 'Scheduled',
  'completed': 'Completed',
  'cancelled': 'Cancelled',
  'no_show': 'No-show',
};

const Map<String, String> offerStatusLabels = {
  'sent': 'Awaiting response',
  'accepted': 'Accepted',
  'declined': 'Declined',
  'expired': 'Expired',
  'revoked': 'Revoked',
};

const Map<String, String> assessmentAvailabilityLabels = {
  'open': 'Open now',
  'upcoming': 'Opens soon',
  'closed': 'Closed',
};

String formatFileSize(int? bytes) {
  if (bytes == null || bytes <= 0) return '0 KB';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

// ---------------------------------------------------------------- notifications

class AppNotification {
  final String id;
  final String kind;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final DateTime? readAt;
  final DateTime? createdAt;

  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    this.data = const {},
    this.readAt,
    this.createdAt,
  });

  bool get isUnread => readAt == null;

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
        id: _s(json['id']),
        kind: _s(json['kind'], 'system'),
        title: _s(json['title']),
        body: _s(json['body']),
        data: asMap(json['data']),
        readAt: _d(json['read_at']),
        createdAt: _d(json['created_at']),
      );
}

class NotificationListResult {
  final List<AppNotification> items;
  final int unread;

  const NotificationListResult({this.items = const [], this.unread = 0});

  factory NotificationListResult.fromJson(Map<String, dynamic> json) => NotificationListResult(
        items: asList(json['items']).map((e) => AppNotification.fromJson(asMap(e))).toList(),
        unread: _i(json['unread']),
      );
}

// ---------------------------------------------------------------- verification & moderation

class PendingEducation {
  final Education education;
  final String studentName;
  final String studentEmail;
  final DateTime? updatedAt;

  const PendingEducation({
    required this.education,
    this.studentName = '',
    this.studentEmail = '',
    this.updatedAt,
  });

  factory PendingEducation.fromJson(Map<String, dynamic> json) => PendingEducation(
        education: Education.fromJson(json),
        studentName: _s(json['student_name']),
        studentEmail: _s(json['student_email']),
        updatedAt: _d(json['updated_at']),
      );
}

class PendingCompany {
  final String id;
  final String name;
  final String? website;
  final String? sector;
  final String? size;
  final String? about;
  final String? location;
  final String ownerName;
  final String ownerEmail;
  final String verificationStatus;
  final DateTime? updatedAt;

  const PendingCompany({
    required this.id,
    required this.name,
    this.website,
    this.sector,
    this.size,
    this.about,
    this.location,
    this.ownerName = '',
    this.ownerEmail = '',
    this.verificationStatus = 'pending',
    this.updatedAt,
  });

  factory PendingCompany.fromJson(Map<String, dynamic> json) => PendingCompany(
        id: _s(json['id']),
        name: _s(json['name']),
        website: _sn(json['website']),
        sector: _sn(json['sector']),
        size: _sn(json['size']),
        about: _sn(json['about']),
        location: _sn(json['location']),
        ownerName: _s(json['owner_name']),
        ownerEmail: _s(json['owner_email']),
        verificationStatus: _s(json['verification_status'], 'pending'),
        updatedAt: _d(json['updated_at']),
      );
}

class PendingReport {
  final String id;
  final String internshipId;
  final String internshipTitle;
  final String companyName;
  final String internshipStatus;
  final String reporterName;
  final String reporterEmail;
  final String reason;
  final String? details;
  final DateTime? createdAt;

  const PendingReport({
    required this.id,
    required this.internshipId,
    this.internshipTitle = '',
    this.companyName = '',
    this.internshipStatus = '',
    this.reporterName = '',
    this.reporterEmail = '',
    this.reason = 'other',
    this.details,
    this.createdAt,
  });

  String get reasonLabel => reportReasonLabels[reason] ?? reason;

  factory PendingReport.fromJson(Map<String, dynamic> json) => PendingReport(
        id: _s(json['id']),
        internshipId: _s(json['internship_id']),
        internshipTitle: _s(json['internship_title']),
        companyName: _s(json['company_name']),
        internshipStatus: _s(json['internship_status']),
        reporterName: _s(json['reporter_name']),
        reporterEmail: _s(json['reporter_email']),
        reason: _s(json['reason'], 'other'),
        details: _sn(json['details']),
        createdAt: _d(json['created_at']),
      );
}

class PendingVerifications {
  final List<PendingEducation> educations;
  final List<PendingCompany> companies;
  final List<PendingReport> reports;

  const PendingVerifications({
    this.educations = const [],
    this.companies = const [],
    this.reports = const [],
  });

  int get totalCount => educations.length + companies.length + reports.length;
  bool get isEmpty => totalCount == 0;

  factory PendingVerifications.fromJson(Map<String, dynamic> json) => PendingVerifications(
        educations: asList(json['educations'])
            .map((e) => PendingEducation.fromJson(asMap(e)))
            .toList(),
        companies: asList(json['companies'])
            .map((e) => PendingCompany.fromJson(asMap(e)))
            .toList(),
        reports: asList(json['reports'])
            .map((e) => PendingReport.fromJson(asMap(e)))
            .toList(),
      );
}

class AuditLogEntry {
  final int id;
  final String actorName;
  final String actorEmail;
  final String action;
  final String entityType;
  final String? entityId;
  final Map<String, dynamic> details;
  final DateTime? createdAt;

  const AuditLogEntry({
    required this.id,
    this.actorName = '',
    this.actorEmail = '',
    required this.action,
    required this.entityType,
    this.entityId,
    this.details = const {},
    this.createdAt,
  });

  String get actionLabel {
    final words = action.replaceAll('_', ' ');
    return words.isEmpty ? action : words[0].toUpperCase() + words.substring(1);
  }

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) => AuditLogEntry(
        id: _i(json['id']),
        actorName: _s(json['actor_name']),
        actorEmail: _s(json['actor_email']),
        action: _s(json['action']),
        entityType: _s(json['entity_type']),
        entityId: _sn(json['entity_id']),
        details: asMap(json['details']),
        createdAt: _d(json['created_at']),
      );
}

class AuditLogPage {
  final List<AuditLogEntry> items;
  final int total;

  const AuditLogPage({this.items = const [], this.total = 0});

  factory AuditLogPage.fromJson(Map<String, dynamic> json) => AuditLogPage(
        items: asList(json['items']).map((e) => AuditLogEntry.fromJson(asMap(e))).toList(),
        total: _i(json['total']),
      );
}

// ---------------------------------------------------------------- assessments

class QuestionOption {
  final String key;
  final String text;

  const QuestionOption({required this.key, required this.text});

  factory QuestionOption.fromJson(Map<String, dynamic> json) =>
      QuestionOption(key: _s(json['key']), text: _s(json['text']));

  Map<String, dynamic> toJson() => {'key': key, 'text': text};
}

List<QuestionOption> _options(dynamic value) => asList(value)
    .map((e) => QuestionOption.fromJson(asMap(e)))
    .where((o) => o.key.isNotEmpty)
    .toList();

class AdminAssessment {
  final String id;
  final String title;
  final String description;
  final String? instructions;
  final int durationMinutes;
  final double passPercent;
  final int maxAttempts;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final String status;
  final int questionCount;
  final double totalMarks;
  final int attemptCount;
  final DateTime? updatedAt;

  const AdminAssessment({
    required this.id,
    required this.title,
    this.description = '',
    this.instructions,
    this.durationMinutes = 30,
    this.passPercent = 40,
    this.maxAttempts = 1,
    this.startsAt,
    this.endsAt,
    this.status = 'draft',
    this.questionCount = 0,
    this.totalMarks = 0,
    this.attemptCount = 0,
    this.updatedAt,
  });

  factory AdminAssessment.fromJson(Map<String, dynamic> json) => AdminAssessment(
        id: _s(json['id']),
        title: _s(json['title']),
        description: _s(json['description']),
        instructions: _sn(json['instructions']),
        durationMinutes: _i(json['duration_minutes'], 30),
        passPercent: _dn(json['pass_percent']) ?? 40,
        maxAttempts: _i(json['max_attempts'], 1),
        startsAt: _d(json['starts_at']),
        endsAt: _d(json['ends_at']),
        status: _s(json['status'], 'draft'),
        questionCount: _i(json['question_count']),
        totalMarks: _dn(json['total_marks']) ?? 0,
        attemptCount: _i(json['attempt_count']),
        updatedAt: _d(json['updated_at']),
      );
}

class AssessmentQuestion {
  final String id;
  final String assessmentId;
  final int position;
  final String prompt;
  final String kind;
  final double marks;
  final List<QuestionOption> options;
  final List<String> correctKeys;
  final String? explanation;

  const AssessmentQuestion({
    required this.id,
    this.assessmentId = '',
    this.position = 1,
    required this.prompt,
    this.kind = 'single',
    this.marks = 1,
    this.options = const [],
    this.correctKeys = const [],
    this.explanation,
  });

  bool get isMulti => kind == 'multi';

  bool isCorrectFor(List<String> selected) {
    if (selected.isEmpty || correctKeys.isEmpty) return false;
    final a = selected.toSet();
    final b = correctKeys.toSet();
    return a.length == b.length && a.containsAll(b);
  }

  factory AssessmentQuestion.fromJson(Map<String, dynamic> json) => AssessmentQuestion(
        id: _s(json['id']),
        assessmentId: _s(json['assessment_id']),
        position: _i(json['position'], 1),
        prompt: _s(json['prompt']),
        kind: _s(json['kind'], 'single'),
        marks: _dn(json['marks']) ?? 1,
        options: _options(json['options']),
        correctKeys: _strList(json['correct_keys']),
        explanation: _sn(json['explanation']),
      );
}

class AdminAssessmentDetail {
  final AdminAssessment assessment;
  final List<AssessmentQuestion> questions;
  final bool hasAttempts;

  const AdminAssessmentDetail({
    required this.assessment,
    this.questions = const [],
    this.hasAttempts = false,
  });

  factory AdminAssessmentDetail.fromJson(Map<String, dynamic> json) => AdminAssessmentDetail(
        assessment: AdminAssessment.fromJson(asMap(json['assessment'])),
        questions: asList(json['questions'])
            .map((e) => AssessmentQuestion.fromJson(asMap(e)))
            .toList(),
        hasAttempts: json['has_attempts'] == true,
      );
}

class AssessmentAttemptRecord {
  final String id;
  final String assessmentId;
  final String studentId;
  final String studentName;
  final String studentEmail;
  final int attemptNumber;
  final String status;
  final DateTime? startedAt;
  final DateTime? expiresAt;
  final DateTime? submittedAt;
  final double? score;
  final double? maxScore;
  final double? percent;
  final bool? passed;

  const AssessmentAttemptRecord({
    required this.id,
    this.assessmentId = '',
    this.studentId = '',
    this.studentName = '',
    this.studentEmail = '',
    this.attemptNumber = 1,
    this.status = 'in_progress',
    this.startedAt,
    this.expiresAt,
    this.submittedAt,
    this.score,
    this.maxScore,
    this.percent,
    this.passed,
  });

  factory AssessmentAttemptRecord.fromJson(Map<String, dynamic> json) => AssessmentAttemptRecord(
        id: _s(json['id']),
        assessmentId: _s(json['assessment_id']),
        studentId: _s(json['student_id']),
        studentName: _s(json['student_name']),
        studentEmail: _s(json['student_email']),
        attemptNumber: _i(json['attempt_number'], 1),
        status: _s(json['status'], 'in_progress'),
        startedAt: _d(json['started_at']),
        expiresAt: _d(json['expires_at']),
        submittedAt: _d(json['submitted_at']),
        score: _dn(json['score']),
        maxScore: _dn(json['max_score']),
        percent: _dn(json['percent']),
        passed: json['passed'] is bool ? json['passed'] as bool : null,
      );
}

class StudentAssessment {
  final String id;
  final String title;
  final String description;
  final String? instructions;
  final int durationMinutes;
  final double passPercent;
  final int maxAttempts;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final int questionCount;
  final double totalMarks;
  final int attemptsUsed;
  final double? bestPercent;
  final bool bestPassed;
  final String? inProgressAttemptId;
  final String availability;

  const StudentAssessment({
    required this.id,
    required this.title,
    this.description = '',
    this.instructions,
    this.durationMinutes = 30,
    this.passPercent = 40,
    this.maxAttempts = 1,
    this.startsAt,
    this.endsAt,
    this.questionCount = 0,
    this.totalMarks = 0,
    this.attemptsUsed = 0,
    this.bestPercent,
    this.bestPassed = false,
    this.inProgressAttemptId,
    this.availability = 'open',
  });

  bool get isOpen => availability == 'open';
  bool get isUpcoming => availability == 'upcoming';
  bool get hasActiveAttempt => inProgressAttemptId != null && inProgressAttemptId!.isNotEmpty;
  bool get canAttempt => isOpen && (hasActiveAttempt || attemptsUsed < maxAttempts);
  int get attemptsLeft => (maxAttempts - attemptsUsed).clamp(0, maxAttempts);

  factory StudentAssessment.fromJson(Map<String, dynamic> json) => StudentAssessment(
        id: _s(json['id']),
        title: _s(json['title']),
        description: _s(json['description']),
        instructions: _sn(json['instructions']),
        durationMinutes: _i(json['duration_minutes'], 30),
        passPercent: _dn(json['pass_percent']) ?? 40,
        maxAttempts: _i(json['max_attempts'], 1),
        startsAt: _d(json['starts_at']),
        endsAt: _d(json['ends_at']),
        questionCount: _i(json['question_count']),
        totalMarks: _dn(json['total_marks']) ?? 0,
        attemptsUsed: _i(json['attempts_used']),
        bestPercent: _dn(json['best_percent']),
        bestPassed: json['best_passed'] == true,
        inProgressAttemptId: _sn(json['in_progress_attempt_id']),
        availability: _s(json['availability'], 'open'),
      );
}

class AttemptQuestion {
  final String id;
  final int position;
  final String prompt;
  final String kind;
  final double marks;
  final List<QuestionOption> options;

  const AttemptQuestion({
    required this.id,
    this.position = 1,
    required this.prompt,
    this.kind = 'single',
    this.marks = 1,
    this.options = const [],
  });

  bool get isMulti => kind == 'multi';

  factory AttemptQuestion.fromJson(Map<String, dynamic> json) => AttemptQuestion(
        id: _s(json['id']),
        position: _i(json['position'], 1),
        prompt: _s(json['prompt']),
        kind: _s(json['kind'], 'single'),
        marks: _dn(json['marks']) ?? 1,
        options: _options(json['options']),
      );
}

class AttemptSession {
  final AssessmentAttemptRecord attempt;
  final String assessmentTitle;
  final String? instructions;
  final int durationMinutes;
  final double passPercent;
  final DateTime expiresAt;
  final List<AttemptQuestion> questions;
  final Map<String, List<String>> savedAnswers;

  const AttemptSession({
    required this.attempt,
    required this.assessmentTitle,
    this.instructions,
    this.durationMinutes = 30,
    this.passPercent = 40,
    required this.expiresAt,
    this.questions = const [],
    this.savedAnswers = const {},
  });

  factory AttemptSession.fromJson(Map<String, dynamic> json) {
    final assessment = asMap(json['assessment']);
    final attempt = AssessmentAttemptRecord.fromJson(asMap(json['attempt']));
    final rawAnswers = asMap(json['answers']);
    final answers = <String, List<String>>{};
    rawAnswers.forEach((key, value) {
      answers[key] = _strList(value);
    });
    return AttemptSession(
      attempt: attempt,
      assessmentTitle: _s(assessment['title']),
      instructions: _sn(assessment['instructions']),
      durationMinutes: _i(assessment['duration_minutes'], 30),
      passPercent: _dn(assessment['pass_percent']) ?? 40,
      expiresAt: attempt.expiresAt ?? DateTime.now().add(const Duration(minutes: 30)),
      questions: asList(json['questions'])
          .map((e) => AttemptQuestion.fromJson(asMap(e)))
          .toList(),
      savedAnswers: answers,
    );
  }
}

class ResultQuestion {
  final String id;
  final int position;
  final String prompt;
  final String kind;
  final double marks;
  final List<QuestionOption> options;
  final List<String> correctKeys;
  final List<String> selectedKeys;
  final bool isCorrect;
  final double earned;
  final String? explanation;

  const ResultQuestion({
    required this.id,
    this.position = 1,
    required this.prompt,
    this.kind = 'single',
    this.marks = 1,
    this.options = const [],
    this.correctKeys = const [],
    this.selectedKeys = const [],
    this.isCorrect = false,
    this.earned = 0,
    this.explanation,
  });

  String optionText(String key) {
    for (final option in options) {
      if (option.key == key) return option.text;
    }
    return key;
  }

  factory ResultQuestion.fromJson(Map<String, dynamic> json) => ResultQuestion(
        id: _s(json['id']),
        position: _i(json['position'], 1),
        prompt: _s(json['prompt']),
        kind: _s(json['kind'], 'single'),
        marks: _dn(json['marks']) ?? 1,
        options: _options(json['options']),
        correctKeys: _strList(json['correct_keys']),
        selectedKeys: _strList(json['selected_keys']),
        isCorrect: json['is_correct'] == true,
        earned: _dn(json['earned']) ?? 0,
        explanation: _sn(json['explanation']),
      );
}

class AttemptResult {
  final AssessmentAttemptRecord attempt;
  final String assessmentTitle;
  final double passPercent;
  final List<ResultQuestion> questions;

  const AttemptResult({
    required this.attempt,
    required this.assessmentTitle,
    this.passPercent = 40,
    this.questions = const [],
  });

  double get percent => attempt.percent ?? 0;
  bool get passed => attempt.passed ?? false;

  factory AttemptResult.fromJson(Map<String, dynamic> json) {
    final assessment = asMap(json['assessment']);
    return AttemptResult(
      attempt: AssessmentAttemptRecord.fromJson(asMap(json['attempt'])),
      assessmentTitle: _s(assessment['title']),
      passPercent: _dn(assessment['pass_percent']) ?? 40,
      questions: asList(json['questions'])
          .map((e) => ResultQuestion.fromJson(asMap(e)))
          .toList(),
    );
  }
}

class LeaderboardEntry {
  final int rank;
  final String studentId;
  final String studentName;
  final double percent;
  final DateTime? submittedAt;

  const LeaderboardEntry({
    required this.rank,
    this.studentId = '',
    this.studentName = '',
    this.percent = 0,
    this.submittedAt,
  });

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) => LeaderboardEntry(
        rank: _i(json['rank']),
        studentId: _s(json['student_id']),
        studentName: _s(json['student_name'], 'Student'),
        percent: _dn(json['percent']) ?? 0,
        submittedAt: _d(json['submitted_at']),
      );
}

class LeaderboardResult {
  final bool available;
  final DateTime? opensAt;
  final List<LeaderboardEntry> items;
  final int? myRank;
  final double? myPercent;

  const LeaderboardResult({
    this.available = false,
    this.opensAt,
    this.items = const [],
    this.myRank,
    this.myPercent,
  });

  factory LeaderboardResult.fromJson(Map<String, dynamic> json) {
    final me = json['me'] is Map ? asMap(json['me']) : const <String, dynamic>{};
    return LeaderboardResult(
      available: json['available'] == true,
      opensAt: _d(json['opens_at']),
      items: asList(json['items'])
          .map((e) => LeaderboardEntry.fromJson(asMap(e)))
          .toList(),
      myRank: _in(me['rank']),
      myPercent: _dn(me['percent']),
    );
  }
}

class ApplicantTestScore {
  final String assessmentId;
  final String title;
  final double passPercent;
  final double? bestPercent;
  final bool passed;
  final int attemptsUsed;
  final DateTime? latestSubmittedAt;
  final bool attachedToInternship;

  const ApplicantTestScore({
    required this.assessmentId,
    required this.title,
    this.passPercent = 40,
    this.bestPercent,
    this.passed = false,
    this.attemptsUsed = 0,
    this.latestSubmittedAt,
    this.attachedToInternship = false,
  });

  factory ApplicantTestScore.fromJson(Map<String, dynamic> json) => ApplicantTestScore(
        assessmentId: _s(json['assessment_id']),
        title: _s(json['title'], 'Test'),
        passPercent: _dn(json['pass_percent']) ?? 40,
        bestPercent: _dn(json['best_percent']),
        passed: json['passed'] == true,
        attemptsUsed: _i(json['attempts_used']),
        latestSubmittedAt: _d(json['latest_submitted_at']),
        attachedToInternship: json['attached_to_internship'] == true,
      );
}

// ---------------------------------------------------------------- interviews

class InterviewSlot {
  final String id;
  final String interviewerName;
  final String? interviewerTitle;
  final DateTime? startsAt;
  final int durationMinutes;
  final String? notes;
  final String status;
  final String? studentName;
  final String? interviewId;

  const InterviewSlot({
    required this.id,
    required this.interviewerName,
    this.interviewerTitle,
    this.startsAt,
    this.durationMinutes = 30,
    this.notes,
    this.status = 'open',
    this.studentName,
    this.interviewId,
  });

  bool get isBookable => status == 'open' && startsAt != null && startsAt!.isAfter(DateTime.now());

  factory InterviewSlot.fromJson(Map<String, dynamic> json) => InterviewSlot(
        id: _s(json['id']),
        interviewerName: _s(json['interviewer_name'], 'Interviewer'),
        interviewerTitle: _sn(json['interviewer_title']),
        startsAt: _d(json['starts_at']),
        durationMinutes: _i(json['duration_minutes'], 30),
        notes: _sn(json['notes']),
        status: _s(json['status'], 'open'),
        studentName: _sn(json['student_name']),
        interviewId: _sn(json['interview_id']),
      );
}

class InterviewFeedback {
  final int rating;
  final String? strengths;
  final String? improvements;
  final double? finalScore;
  final String? recommendation;

  const InterviewFeedback({
    required this.rating,
    this.strengths,
    this.improvements,
    this.finalScore,
    this.recommendation,
  });

  String get recommendationLabel {
    switch (recommendation) {
      case 'select':
        return 'Recommended to select';
      case 'reject':
        return 'Recommended to reject';
      case 'hold':
        return 'On hold';
      default:
        return '—';
    }
  }

  factory InterviewFeedback.fromJson(Map<String, dynamic> json) => InterviewFeedback(
        rating: _i(json['rating'], 3),
        strengths: _sn(json['strengths']),
        improvements: _sn(json['improvements']),
        finalScore: _dn(json['final_score']),
        recommendation: _sn(json['recommendation']),
      );
}

class InterviewRecord {
  final String id;
  final String kind;
  final String? slotId;
  final String? applicationId;
  final String studentId;
  final String? recruiterId;
  final String interviewerName;
  final DateTime? scheduledAt;
  final int durationMinutes;
  final String meetingRoom;
  final String status;
  final InterviewFeedback? feedback;
  final String? internshipTitle;
  final String? companyName;
  final String? applicationStatus;

  const InterviewRecord({
    required this.id,
    this.kind = 'mock',
    this.slotId,
    this.applicationId,
    this.studentId = '',
    this.recruiterId,
    this.interviewerName = 'Interviewer',
    this.scheduledAt,
    this.durationMinutes = 30,
    this.meetingRoom = '',
    this.status = 'scheduled',
    this.feedback,
    this.internshipTitle,
    this.companyName,
    this.applicationStatus,
  });

  bool get isMock => kind == 'mock';
  bool get isRecruitment => kind == 'recruitment';
  bool get isScheduled => status == 'scheduled';
  bool get isCompleted => status == 'completed';
  bool get hasFeedback => feedback != null;

  bool get isWithinJoinWindow {
    final start = scheduledAt;
    if (start == null || !isScheduled) return false;
    final now = DateTime.now();
    final openAt = start.subtract(const Duration(minutes: 15));
    final closeAt = start.add(Duration(minutes: durationMinutes + 30));
    return now.isAfter(openAt) && now.isBefore(closeAt);
  }

  factory InterviewRecord.fromJson(Map<String, dynamic> json) => InterviewRecord(
        id: _s(json['id']),
        kind: _s(json['kind'], 'mock'),
        slotId: _sn(json['slot_id']),
        applicationId: _sn(json['application_id']),
        studentId: _s(json['student_id']),
        recruiterId: _sn(json['recruiter_id']),
        interviewerName: _s(json['interviewer_name'], 'Interviewer'),
        scheduledAt: _d(json['scheduled_at']),
        durationMinutes: _i(json['duration_minutes'], 30),
        meetingRoom: _s(json['meeting_room']),
        status: _s(json['status'], 'scheduled'),
        feedback: json['feedback'] is Map
            ? InterviewFeedback.fromJson(asMap(json['feedback']))
            : null,
        internshipTitle: _sn(json['internship_title']),
        companyName: _sn(json['company_name']),
        applicationStatus: _sn(json['application_status']),
      );
}

// ---------------------------------------------------------------- offers & certificates

class OfferRecord {
  final String id;
  final String applicationId;
  final String internshipId;
  final String internshipTitle;
  final String companyName;
  final String? companyLocation;
  final String details;
  final DateTime? startDate;
  final DateTime? endDate;
  final DateTime? responseDeadline;
  final String status;
  final DateTime? respondedAt;
  final DateTime? createdAt;

  const OfferRecord({
    required this.id,
    required this.applicationId,
    this.internshipId = '',
    this.internshipTitle = 'Internship',
    this.companyName = 'Company',
    this.companyLocation,
    this.details = '',
    this.startDate,
    this.endDate,
    this.responseDeadline,
    this.status = 'sent',
    this.respondedAt,
    this.createdAt,
  });

  bool get isOpen => status == 'sent' && (responseDeadline == null || responseDeadline!.isAfter(DateTime.now()));
  String get statusLabel => offerStatusLabels[status] ?? status;

  factory OfferRecord.fromJson(Map<String, dynamic> json) => OfferRecord(
        id: _s(json['id']),
        applicationId: _s(json['application_id']),
        internshipId: _s(json['internship_id']),
        internshipTitle: _s(json['internship_title'], 'Internship'),
        companyName: _s(json['company_name'], 'Company'),
        companyLocation: _sn(json['company_location']),
        details: _s(json['details']),
        startDate: _d(json['start_date']),
        endDate: _d(json['end_date']),
        responseDeadline: _d(json['response_deadline']),
        status: _s(json['status'], 'sent'),
        respondedAt: _d(json['responded_at']),
        createdAt: _d(json['created_at']),
      );
}

class CertificateRecord {
  final String id;
  final String applicationId;
  final String studentName;
  final String studentEmail;
  final String internshipTitle;
  final String companyName;
  final DateTime? startDate;
  final DateTime? endDate;
  final DateTime? issuedAt;
  final DateTime? validUntil;
  final String verificationToken;
  final DateTime? revokedAt;
  final String? revocationReason;

  const CertificateRecord({
    required this.id,
    this.applicationId = '',
    this.studentName = '',
    this.studentEmail = '',
    this.internshipTitle = 'Internship',
    this.companyName = 'Company',
    this.startDate,
    this.endDate,
    this.issuedAt,
    this.validUntil,
    this.verificationToken = '',
    this.revokedAt,
    this.revocationReason,
  });

  bool get isRevoked => revokedAt != null;
  bool get isValid => !isRevoked && (validUntil == null || validUntil!.isAfter(DateTime.now()));

  String get statusLabel => isRevoked ? 'Revoked' : (isValid ? 'Valid' : 'Expired');

  factory CertificateRecord.fromJson(Map<String, dynamic> json) => CertificateRecord(
        id: _s(json['id']),
        applicationId: _s(json['application_id']),
        studentName: _s(json['student_name'], 'Student'),
        studentEmail: _s(json['student_email']),
        internshipTitle: _s(json['internship_title'], 'Internship'),
        companyName: _s(json['company_name'], 'Company'),
        startDate: _d(json['start_date']),
        endDate: _d(json['end_date']),
        issuedAt: _d(json['issued_at']),
        validUntil: _d(json['valid_until']),
        verificationToken: _s(json['verification_token']),
        revokedAt: _d(json['revoked_at']),
        revocationReason: _sn(json['revocation_reason']),
      );
}

class PublicCertificate {
  final bool found;
  final bool valid;
  final bool revoked;
  final String? revocationReason;
  final String studentName;
  final String internshipTitle;
  final String companyName;
  final DateTime? startDate;
  final DateTime? endDate;
  final DateTime? issuedAt;
  final DateTime? validUntil;
  final String token;

  const PublicCertificate({
    this.found = false,
    this.valid = false,
    this.revoked = false,
    this.revocationReason,
    this.studentName = '',
    this.internshipTitle = '',
    this.companyName = '',
    this.startDate,
    this.endDate,
    this.issuedAt,
    this.validUntil,
    this.token = '',
  });

  factory PublicCertificate.fromJson(Map<String, dynamic> json) => PublicCertificate(
        found: json['found'] == true,
        valid: json['valid'] == true,
        revoked: json['revoked'] == true,
        revocationReason: _sn(json['revocation_reason']),
        studentName: _s(json['student_name']),
        internshipTitle: _s(json['internship_title']),
        companyName: _s(json['company_name']),
        startDate: _d(json['start_date']),
        endDate: _d(json['end_date']),
        issuedAt: _d(json['issued_at']),
        validUntil: _d(json['valid_until']),
        token: _s(json['token']),
      );
}
