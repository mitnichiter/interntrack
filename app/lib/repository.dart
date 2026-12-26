import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'models.dart';
import 'models_extra.dart';

const _uuid = Uuid();

final supabaseProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

final repositoryProvider = Provider<AppRepository>(
  (ref) => AppRepository(ref.watch(supabaseProvider)),
);

final bootstrapRevisionProvider = StateProvider<int>((ref) => 0);

class AppRepository {
  AppRepository(this.client);

  final SupabaseClient client;

  String? get userId => client.auth.currentUser?.id;

  Future<Map<String, dynamic>> _rpc(
    String fn, [
    Map<String, dynamic>? params,
  ]) async {
    final result = await client.rpc(fn, params: params);
    return asMap(result);
  }

  // Auth

  Future<void> signIn({required String email, required String password}) async {
    await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    await client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'full_name': fullName.trim()},
    );
  }

  Future<void> signOut() async {
    await client.auth.signOut();
  }

  // Bootstrap

  Future<Bootstrap> getBootstrap() async {
    final json = await _rpc('get_bootstrap');
    return Bootstrap.fromJson(json);
  }

  // Student profile

  Future<StudentProfileBundle> getStudentProfile() async {
    final json = await _rpc('get_my_student_profile');
    return StudentProfileBundle.fromJson(json);
  }

  Future<StudentProfile> saveStudentProfile({
    String? headline,
    String? location,
    String? phone,
  }) async {
    final json = await _rpc('save_student_profile', {
      'p_headline': headline,
      'p_location': location,
      'p_phone': phone,
    });
    return StudentProfile.fromJson(json);
  }

  Future<Education> saveEducation({
    String? educationId,
    required String institution,
    required String degree,
    required String fieldOfStudy,
    required int startYear,
    required int endYear,
    double? cgpa,
  }) async {
    final json = await _rpc('save_education', {
      'p_education_id': educationId,
      'p_institution': institution,
      'p_degree': degree,
      'p_field_of_study': fieldOfStudy,
      'p_start_year': startYear,
      'p_end_year': endYear,
      'p_cgpa': cgpa,
    });
    return Education.fromJson(json);
  }

  Future<void> deleteEducation(String educationId) async {
    await _rpc('delete_education', {'p_education_id': educationId});
  }

  Future<void> setStudentSkills(List<int> skillIds) async {
    await _rpc('set_student_skills', {'p_skill_ids': skillIds});
  }

  Future<StudentProfile> uploadResume({
    required Uint8List bytes,
    required String filename,
    String? previousPath,
  }) async {
    final uid = userId;
    if (uid == null) throw Exception('Sign in to upload a resume.');
    final safeName = filename.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path =
        '$uid/resume-${DateTime.now().millisecondsSinceEpoch}-$safeName';
    await client.storage
        .from('resumes')
        .uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'application/pdf',
            upsert: true,
          ),
        );
    final json = await _rpc('set_student_resume', {
      'p_path': path,
      'p_filename': filename,
      'p_size_bytes': bytes.length,
    });
    if (previousPath != null &&
        previousPath.isNotEmpty &&
        previousPath != path) {
      try {
        await client.storage.from('resumes').remove([previousPath]);
      } catch (_) {
        // Old file cleanup is best effort.
      }
    }
    return StudentProfile.fromJson(json);
  }

  Future<String> resumeSignedUrl(String path) =>
      client.storage.from('resumes').createSignedUrl(path, 3600);

  // Student discovery and applications

  Future<SearchResult> searchInternships({
    String? query,
    String? city,
    String? workMode,
    String? commitment,
    int? minStipendPaise,
    String? skill,
    bool savedOnly = false,
    int limit = 20,
    int offset = 0,
  }) async {
    final json = await _rpc('search_internships', {
      'p_q': query,
      'p_city': city,
      'p_work_mode': workMode,
      'p_commitment': commitment,
      'p_min_stipend_paise': minStipendPaise,
      'p_skill': skill,
      'p_saved_only': savedOnly,
      'p_limit': limit,
      'p_offset': offset,
    });
    return SearchResult.fromJson(json);
  }

  Future<InternshipDetail> getInternship(String internshipId) async {
    final json = await _rpc('get_internship', {
      'p_internship_id': internshipId,
    });
    return InternshipDetail.fromJson(json);
  }

  Future<EligibilityReceipt> checkEligibility(String internshipId) async {
    final json = await _rpc('check_eligibility', {
      'p_internship_id': internshipId,
    });
    return EligibilityReceipt.fromJson(json);
  }

  Future<ApplyResult> applyToInternship({
    required String internshipId,
    String? note,
    String? resumePath,
    String? idempotencyKey,
  }) async {
    final key = idempotencyKey ?? _uuid.v4();
    final json = await _rpc('apply_to_internship', {
      'p_internship_id': internshipId,
      'p_idempotency_key': key,
      'p_note': (note == null || note.trim().isEmpty) ? null : note.trim(),
      'p_resume_path': resumePath,
    });
    return ApplyResult.fromJson(json);
  }

  Future<ApplicationRecord> withdrawApplication({
    required String applicationId,
    int? expectedVersion,
  }) async {
    final json = await _rpc('withdraw_application', {
      'p_application_id': applicationId,
      'p_expected_version': expectedVersion,
    });
    final record = json['application'] != null
        ? asMap(json['application'])
        : json;
    return ApplicationRecord.fromJson(record);
  }

  Future<List<MyApplication>> listMyApplications() async {
    final result = await client.rpc('list_my_applications');
    return asList(result).map((e) => MyApplication.fromJson(asMap(e))).toList();
  }

  Future<Set<String>> listSavedInternshipIds() async {
    final uid = userId;
    if (uid == null) return <String>{};
    final rows = await client
        .from('saved_internships')
        .select('internship_id')
        .eq('student_id', uid);
    return asList(
      rows,
    ).map((e) => asMap(e)['internship_id'].toString()).toSet();
  }

  Future<void> setSaved({
    required String internshipId,
    required bool saved,
  }) async {
    final uid = userId;
    if (uid == null) throw Exception('Sign in to save internships.');
    if (saved) {
      await client
          .from('saved_internships')
          .upsert(
            {'student_id': uid, 'internship_id': internshipId},
            onConflict: 'student_id,internship_id',
            ignoreDuplicates: true,
          );
    } else {
      await client
          .from('saved_internships')
          .delete()
          .eq('student_id', uid)
          .eq('internship_id', internshipId);
    }
  }

  // Recruiter

  Future<List<Skill>> listSkills() async {
    final rows = await client
        .from('skills')
        .select('id, slug, name')
        .order('name');
    return asList(rows).map((e) => Skill.fromJson(asMap(e))).toList();
  }

  Future<Company> createCompany({
    required String name,
    String? website,
    String? sector,
    String? size,
    String? about,
    String? location,
  }) async {
    final json = await _rpc('create_company', {
      'p_name': name,
      'p_website': _blankToNull(website),
      'p_sector': _blankToNull(sector),
      'p_size': _blankToNull(size),
      'p_about': _blankToNull(about),
      'p_location': _blankToNull(location),
    });
    return Company.fromJson(json);
  }

  Future<Company> updateCompanyProfile({
    required String name,
    String? website,
    String? sector,
    String? size,
    String? about,
    String? location,
  }) async {
    final json = await _rpc('update_company_profile', {
      'p_name': name,
      'p_website': _blankToNull(website),
      'p_sector': _blankToNull(sector),
      'p_size': _blankToNull(size),
      'p_about': _blankToNull(about),
      'p_location': _blankToNull(location),
    });
    return Company.fromJson(json);
  }

  Future<RecruiterInternship> saveInternship({
    String? internshipId,
    required String title,
    required String description,
    String? responsibilities,
    required String workMode,
    required String commitment,
    String? locationCity,
    required int durationWeeks,
    required int stipendAmountPaise,
    required String stipendPeriod,
    required int openings,
    required DateTime applicationDeadline,
    DateTime? startDate,
    Map<String, dynamic>? rules,
    List<String> skillSlugs = const [],
  }) async {
    final json = await _rpc('save_internship', {
      'p_internship_id': internshipId,
      'p_title': title,
      'p_description': description,
      'p_responsibilities': _blankToNull(responsibilities),
      'p_work_mode': workMode,
      'p_commitment': commitment,
      'p_location_city': _blankToNull(locationCity),
      'p_duration_weeks': durationWeeks,
      'p_stipend_amount_paise': stipendAmountPaise,
      'p_stipend_period': stipendPeriod,
      'p_openings': openings,
      'p_application_deadline': applicationDeadline.toUtc().toIso8601String(),
      'p_start_date': startDate == null
          ? null
          : '${startDate.year.toString().padLeft(4, '0')}-${startDate.month.toString().padLeft(2, '0')}-${startDate.day.toString().padLeft(2, '0')}',
      'p_rules': rules,
      'p_skill_slugs': skillSlugs,
    });
    return RecruiterInternship.fromJson(json);
  }

  Future<RecruiterInternship> publishInternship(String internshipId) async {
    final json = await _rpc('publish_internship', {
      'p_internship_id': internshipId,
    });
    return RecruiterInternship.fromJson(json);
  }

  Future<RecruiterInternship> closeInternship(String internshipId) async {
    final json = await _rpc('close_internship', {
      'p_internship_id': internshipId,
    });
    return RecruiterInternship.fromJson(json);
  }

  Future<List<RecruiterInternship>> listRecruiterInternships() async {
    final result = await client.rpc('list_recruiter_internships');
    return asList(
      result,
    ).map((e) => RecruiterInternship.fromJson(asMap(e))).toList();
  }

  Future<ApplicantListResult> listInternshipApplicants(
    String internshipId, {
    String? status,
    int limit = 50,
    int offset = 0,
  }) async {
    final json = await _rpc('list_internship_applicants', {
      'p_internship_id': internshipId,
      'p_status': status,
      'p_limit': limit,
      'p_offset': offset,
    });
    return ApplicantListResult.fromJson(json);
  }

  Future<ApplicantDetail> getApplicantDetail(String applicationId) async {
    final json = await _rpc('get_applicant_detail', {
      'p_application_id': applicationId,
    });
    return ApplicantDetail.fromJson(json);
  }

  Future<ApplicationRecord> updateApplicationStatus({
    required String applicationId,
    required String toStatus,
    String? note,
    int? expectedVersion,
  }) async {
    final json = await _rpc('update_application_status', {
      'p_application_id': applicationId,
      'p_to_status': toStatus,
      'p_note': _blankToNull(note),
      'p_expected_version': expectedVersion,
    });
    final record = json['application'] != null
        ? asMap(json['application'])
        : json;
    return ApplicationRecord.fromJson(record);
  }

  // Admin

  Future<AdminDashboard> getAdminDashboard() async {
    final json = await _rpc('get_admin_dashboard');
    return AdminDashboard.fromJson(json);
  }

  // Notifications

  Future<NotificationListResult> listMyNotifications({
    int limit = 30,
    int offset = 0,
  }) async {
    final json = await _rpc('list_my_notifications', {
      'p_limit': limit,
      'p_offset': offset,
    });
    return NotificationListResult.fromJson(json);
  }

  Future<int> getUnreadNotificationCount() async {
    final json = await _rpc('get_unread_notification_count');
    return asMap(json)['count'] is num
        ? (asMap(json)['count'] as num).toInt()
        : 0;
  }

  Future<int> markNotificationsRead({List<String>? ids}) async {
    final json = await _rpc('mark_notifications_read', {'p_ids': ids});
    return json['unread'] is num ? (json['unread'] as num).toInt() : 0;
  }

  // Education proofs and company verification

  Future<Education> submitEducationProof({
    required String educationId,
    required Uint8List bytes,
    required String filename,
    String? previousPath,
  }) async {
    final uid = userId;
    if (uid == null) throw Exception('Sign in to upload a proof.');
    final safeName = filename.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final lower = safeName.toLowerCase();
    final contentType = lower.endsWith('.pdf')
        ? 'application/pdf'
        : lower.endsWith('.png')
        ? 'image/png'
        : lower.endsWith('.jpg') || lower.endsWith('.jpeg')
        ? 'image/jpeg'
        : 'application/octet-stream';
    final path =
        '$uid/proof-${DateTime.now().millisecondsSinceEpoch}-$safeName';
    await client.storage
        .from('proofs')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );
    try {
      final json = await _rpc('submit_education_proof', {
        'p_education_id': educationId,
        'p_path': path,
        'p_filename': filename,
        'p_size_bytes': bytes.length,
      });
      if (previousPath != null &&
          previousPath.isNotEmpty &&
          previousPath != path) {
        try {
          await client.storage.from('proofs').remove([previousPath]);
        } catch (_) {}
      }
      return Education.fromJson(json);
    } catch (error) {
      try {
        await client.storage.from('proofs').remove([path]);
      } catch (_) {}
      rethrow;
    }
  }

  Future<String> proofSignedUrl(String path) =>
      client.storage.from('proofs').createSignedUrl(path, 3600);

  Future<Company> requestCompanyVerification() async {
    final json = await _rpc('request_company_verification');
    return Company.fromJson(json);
  }

  Future<void> reportInternship({
    required String internshipId,
    required String reason,
    String? details,
  }) async {
    await _rpc('report_internship', {
      'p_internship_id': internshipId,
      'p_reason': reason,
      'p_details': _blankToNull(details),
    });
  }

  Future<void> deleteMyAccount() async {
    final uid = userId;
    if (uid != null) {
      for (final bucket in ['resumes', 'proofs']) {
        try {
          final files = await client.storage.from(bucket).list(path: uid);
          final paths = files.map((f) => '$uid/${f.name}').toList();
          if (paths.isNotEmpty) {
            await client.storage.from(bucket).remove(paths);
          }
        } catch (_) {}
      }
    }
    await _rpc('delete_my_account');
    try {
      await client.auth.signOut();
    } catch (_) {}
  }

  Future<void> trackEvent(String name, [Map<String, dynamic>? props]) async {
    try {
      await _rpc('track_event', {
        'p_name': name,
        'p_props': props ?? const <String, dynamic>{},
      });
    } catch (_) {}
  }

  // Admin: verification, moderation, reports, audit

  Future<PendingVerifications> listPendingVerifications() async {
    final json = await _rpc('list_pending_verifications');
    return PendingVerifications.fromJson(json);
  }

  Future<Education> reviewEducationProof({
    required String educationId,
    required bool approve,
    String? note,
  }) async {
    final json = await _rpc('review_education_proof', {
      'p_education_id': educationId,
      'p_approve': approve,
      'p_note': _blankToNull(note),
    });
    return Education.fromJson(json);
  }

  Future<void> reviewCompanyVerification({
    required String companyId,
    required bool approve,
    String? note,
  }) async {
    await _rpc('review_company_verification', {
      'p_company_id': companyId,
      'p_approve': approve,
      'p_note': _blankToNull(note),
    });
  }

  Future<void> moderateInternship({
    required String internshipId,
    required String action,
    String? reason,
  }) async {
    await _rpc('moderate_internship', {
      'p_internship_id': internshipId,
      'p_action': action,
      'p_reason': _blankToNull(reason),
    });
  }

  Future<void> resolveReport({
    required String reportId,
    required String status,
    String? note,
  }) async {
    await _rpc('resolve_report', {
      'p_report_id': reportId,
      'p_status': status,
      'p_note': _blankToNull(note),
    });
  }

  Future<AuditLogPage> listAuditLogs({int limit = 50, int offset = 0}) async {
    final json = await _rpc('list_audit_logs', {
      'p_limit': limit,
      'p_offset': offset,
    });
    return AuditLogPage.fromJson(json);
  }

  // Assessments

  Future<List<AdminAssessment>> adminListAssessments() async {
    final json = await _rpc('admin_list_assessments');
    return asList(
      json['items'],
    ).map((e) => AdminAssessment.fromJson(asMap(e))).toList();
  }

  Future<AdminAssessment> adminSaveAssessment({
    String? assessmentId,
    required String title,
    String description = '',
    String? instructions,
    required int durationMinutes,
    required double passPercent,
    required int maxAttempts,
    DateTime? startsAt,
    DateTime? endsAt,
    String status = 'draft',
  }) async {
    final json = await _rpc('admin_save_assessment', {
      'p_assessment_id': assessmentId,
      'p_title': title.trim(),
      'p_description': description.trim(),
      'p_instructions': _blankToNull(instructions),
      'p_duration_minutes': durationMinutes,
      'p_pass_percent': passPercent,
      'p_max_attempts': maxAttempts,
      'p_starts_at': startsAt?.toUtc().toIso8601String(),
      'p_ends_at': endsAt?.toUtc().toIso8601String(),
      'p_status': status,
    });
    return AdminAssessment.fromJson(json);
  }

  Future<AdminAssessmentDetail> adminGetAssessment(String assessmentId) async {
    final json = await _rpc('admin_get_assessment', {
      'p_assessment_id': assessmentId,
    });
    return AdminAssessmentDetail.fromJson(json);
  }

  Future<AssessmentQuestion> adminSaveQuestion({
    String? questionId,
    String? assessmentId,
    required int position,
    required String prompt,
    required String kind,
    required double marks,
    required List<QuestionOption> options,
    required List<String> correctKeys,
    String? explanation,
  }) async {
    final json = await _rpc('admin_save_question', {
      'p_question_id': questionId,
      'p_assessment_id': assessmentId,
      'p_position': position,
      'p_prompt': prompt.trim(),
      'p_kind': kind,
      'p_marks': marks,
      'p_options': options.map((o) => o.toJson()).toList(),
      'p_correct_keys': correctKeys,
      'p_explanation': _blankToNull(explanation),
    });
    return AssessmentQuestion.fromJson(json);
  }

  Future<void> adminDeleteQuestion(String questionId) async {
    await _rpc('admin_delete_question', {'p_question_id': questionId});
  }

  Future<({List<AssessmentAttemptRecord> items, int total})>
  adminListAssessmentAttempts(
    String assessmentId, {
    int limit = 50,
    int offset = 0,
  }) async {
    final json = await _rpc('admin_list_assessment_attempts', {
      'p_assessment_id': assessmentId,
      'p_limit': limit,
      'p_offset': offset,
    });
    final items = asList(
      json['items'],
    ).map((e) => AssessmentAttemptRecord.fromJson(asMap(e))).toList();
    final total = json['total'] is num
        ? (json['total'] as num).toInt()
        : items.length;
    return (items: items, total: total);
  }

  Future<List<Map<String, String>>> listAssessmentCatalog() async {
    final json = await _rpc('list_assessment_catalog');
    return asList(json['items']).map((e) {
      final map = asMap(e);
      return {
        'id': (map['id'] ?? '').toString(),
        'title': (map['title'] ?? '').toString(),
      };
    }).toList();
  }

  Future<List<StudentAssessment>> listAssessments() async {
    final json = await _rpc('list_assessments');
    return asList(
      json['items'],
    ).map((e) => StudentAssessment.fromJson(asMap(e))).toList();
  }

  Future<AttemptSession> startAssessmentAttempt(String assessmentId) async {
    final json = await _rpc('start_assessment_attempt', {
      'p_assessment_id': assessmentId,
    });
    return AttemptSession.fromJson(json);
  }

  Future<List<String>> saveAttemptAnswer({
    required String attemptId,
    required String questionId,
    required List<String> selectedKeys,
  }) async {
    final json = await _rpc('save_attempt_answer', {
      'p_attempt_id': attemptId,
      'p_question_id': questionId,
      'p_selected_keys': selectedKeys,
    });
    final value = json['selected_keys'];
    if (value is List) return value.map((e) => e.toString()).toList();
    return selectedKeys;
  }

  Future<AttemptResult> submitAssessmentAttempt(String attemptId) async {
    final json = await _rpc('submit_assessment_attempt', {
      'p_attempt_id': attemptId,
    });
    return AttemptResult.fromJson(json);
  }

  Future<AttemptResult> getAttemptResult(String attemptId) async {
    final json = await _rpc('get_attempt_result', {'p_attempt_id': attemptId});
    return AttemptResult.fromJson(json);
  }

  Future<LeaderboardResult> getAssessmentLeaderboard(
    String assessmentId,
  ) async {
    final json = await _rpc('get_assessment_leaderboard', {
      'p_assessment_id': assessmentId,
    });
    return LeaderboardResult.fromJson(json);
  }

  Future<RecruiterInternship> setInternshipAssessment(
    String internshipId,
    String? assessmentId,
  ) async {
    final json = await _rpc('set_internship_assessment', {
      'p_internship_id': internshipId,
      'p_assessment_id': assessmentId,
    });
    return RecruiterInternship.fromJson(json);
  }

  Future<List<ApplicantTestScore>> getApplicantTestScores(
    String applicationId,
  ) async {
    final json = await _rpc('get_applicant_test_scores', {
      'p_application_id': applicationId,
    });
    return asList(
      json['items'],
    ).map((e) => ApplicantTestScore.fromJson(asMap(e))).toList();
  }

  // Interviews

  Future<InterviewSlot> adminCreateInterviewSlot({
    required String interviewerName,
    String? interviewerTitle,
    required DateTime startsAt,
    int durationMinutes = 30,
    String? notes,
  }) async {
    final json = await _rpc('admin_create_interview_slot', {
      'p_interviewer_name': interviewerName.trim(),
      'p_interviewer_title': _blankToNull(interviewerTitle),
      'p_starts_at': startsAt.toUtc().toIso8601String(),
      'p_duration_minutes': durationMinutes,
      'p_notes': _blankToNull(notes),
    });
    return InterviewSlot.fromJson(json);
  }

  Future<void> adminCancelInterviewSlot(String slotId) async {
    await _rpc('admin_cancel_interview_slot', {'p_slot_id': slotId});
  }

  Future<List<InterviewSlot>> adminListInterviewSlots() async {
    final json = await _rpc('admin_list_interview_slots');
    return asList(
      json['items'],
    ).map((e) => InterviewSlot.fromJson(asMap(e))).toList();
  }

  Future<List<InterviewSlot>> listOpenInterviewSlots() async {
    final json = await _rpc('list_open_interview_slots');
    return asList(
      json['items'],
    ).map((e) => InterviewSlot.fromJson(asMap(e))).toList();
  }

  Future<InterviewRecord> bookInterviewSlot(String slotId) async {
    final json = await _rpc('book_interview_slot', {'p_slot_id': slotId});
    return InterviewRecord.fromJson(json);
  }

  Future<InterviewRecord> cancelInterview(String interviewId) async {
    final json = await _rpc('cancel_interview', {
      'p_interview_id': interviewId,
    });
    return InterviewRecord.fromJson(json);
  }

  Future<InterviewRecord> scheduleRecruitmentInterview({
    required String applicationId,
    required DateTime scheduledAt,
    int durationMinutes = 30,
    String? interviewerName,
  }) async {
    final json = await _rpc('schedule_recruitment_interview', {
      'p_application_id': applicationId,
      'p_scheduled_at': scheduledAt.toUtc().toIso8601String(),
      'p_duration_minutes': durationMinutes,
      'p_interviewer_name': _blankToNull(interviewerName),
    });
    return InterviewRecord.fromJson(asMap(json['interview']));
  }

  Future<InterviewRecord> completeInterview({
    required String interviewId,
    String status = 'completed',
    int? rating,
    String? strengths,
    String? improvements,
    double? finalScore,
    String? recommendation,
  }) async {
    final json = await _rpc('complete_interview', {
      'p_interview_id': interviewId,
      'p_status': status,
      'p_rating': rating,
      'p_strengths': _blankToNull(strengths),
      'p_improvements': _blankToNull(improvements),
      'p_final_score': finalScore,
      'p_recommendation': recommendation,
    });
    return InterviewRecord.fromJson(json);
  }

  Future<InterviewRecord> getInterview(String interviewId) async {
    final json = await _rpc('get_interview', {'p_interview_id': interviewId});
    return InterviewRecord.fromJson(json);
  }

  Future<List<InterviewRecord>> listMyInterviews() async {
    final json = await _rpc('list_my_interviews');
    return asList(
      json['items'],
    ).map((e) => InterviewRecord.fromJson(asMap(e))).toList();
  }

  // Offers, internships and certificates

  Future<OfferRecord> sendOffer({
    required String applicationId,
    required String details,
    required DateTime startDate,
    DateTime? endDate,
    DateTime? responseDeadline,
  }) async {
    final json = await _rpc('send_offer', {
      'p_application_id': applicationId,
      'p_details': details.trim(),
      'p_start_date': _dateOnly(startDate),
      'p_end_date': endDate == null ? null : _dateOnly(endDate),
      'p_response_deadline': responseDeadline?.toUtc().toIso8601String(),
    });
    return OfferRecord.fromJson(asMap(json['offer']));
  }

  Future<ApplicationRecord> confirmInternshipStart(String applicationId) async {
    final json = await _rpc('confirm_internship_start', {
      'p_application_id': applicationId,
    });
    return ApplicationRecord.fromJson(json);
  }

  Future<({ApplicationRecord application, CertificateRecord certificate})>
  completeInternship({
    required String applicationId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final json = await _rpc('complete_internship', {
      'p_application_id': applicationId,
      'p_start_date': startDate == null ? null : _dateOnly(startDate),
      'p_end_date': endDate == null ? null : _dateOnly(endDate),
    });
    return (
      application: ApplicationRecord.fromJson(asMap(json['application'])),
      certificate: CertificateRecord.fromJson(asMap(json['certificate'])),
    );
  }

  Future<List<OfferRecord>> listMyOffers() async {
    final json = await _rpc('list_my_offers');
    return asList(
      json['items'],
    ).map((e) => OfferRecord.fromJson(asMap(e))).toList();
  }

  Future<OfferRecord> respondToOffer({
    required String offerId,
    required bool accept,
  }) async {
    final json = await _rpc('respond_to_offer', {
      'p_offer_id': offerId,
      'p_accept': accept,
    });
    return OfferRecord.fromJson(asMap(json['offer']));
  }

  Future<OfferRecord?> getApplicationOffer(String applicationId) async {
    final json = await _rpc('get_application_offer', {
      'p_application_id': applicationId,
    });
    if (json['offer'] == null) return null;
    return OfferRecord.fromJson(asMap(json['offer']));
  }

  Future<List<CertificateRecord>> listMyCertificates() async {
    final json = await _rpc('list_my_certificates');
    return asList(
      json['items'],
    ).map((e) => CertificateRecord.fromJson(asMap(e))).toList();
  }

  Future<PublicCertificate> getPublicCertificate(String token) async {
    final result = await client.rpc(
      'get_public_certificate',
      params: {'p_token': token.trim()},
    );
    return PublicCertificate.fromJson(asMap(result));
  }

  Future<({List<CertificateRecord> items, int total})> adminListCertificates({
    int limit = 50,
    int offset = 0,
  }) async {
    final json = await _rpc('admin_list_certificates', {
      'p_limit': limit,
      'p_offset': offset,
    });
    final items = asList(
      json['items'],
    ).map((e) => CertificateRecord.fromJson(asMap(e))).toList();
    final total = json['total'] is num
        ? (json['total'] as num).toInt()
        : items.length;
    return (items: items, total: total);
  }

  Future<CertificateRecord> revokeCertificate({
    required String certificateId,
    required String reason,
  }) async {
    final json = await _rpc('revoke_certificate', {
      'p_certificate_id': certificateId,
      'p_reason': reason.trim(),
    });
    return CertificateRecord.fromJson(json);
  }

  Future<RecruiterInternship> reopenInternship(String internshipId) async {
    final json = await _rpc('reopen_internship', {
      'p_internship_id': internshipId,
    });
    return RecruiterInternship.fromJson(json);
  }

  String _dateOnly(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  String? _blankToNull(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
