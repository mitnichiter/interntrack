Map<String, dynamic> asMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((key, val) => MapEntry(key.toString(), val));
  }
  return <String, dynamic>{};
}

List<dynamic> asList(dynamic value) => value is List ? value : const [];

String _str(dynamic value, [String fallback = '']) {
  if (value == null) return fallback;
  return value.toString();
}

String? _strOrNull(dynamic value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

int _int(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

int? _intOrNull(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

double? _doubleOrNull(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

bool _bool(dynamic value, [bool fallback = false]) {
  if (value is bool) return value;
  if (value is String) {
    if (value == 'true') return true;
    if (value == 'false') return false;
  }
  return fallback;
}

DateTime? _date(dynamic value) {
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value)?.toLocal();
  }
  return null;
}

DateTime _dateReq(dynamic value) =>
    _date(value) ?? DateTime.fromMillisecondsSinceEpoch(0);

class Profile {
  final String id;
  final String email;
  final String fullName;
  final String role;
  final DateTime? createdAt;

  const Profile({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    this.createdAt,
  });

  bool get isStudent => role == 'student';
  bool get isRecruiter => role == 'recruiter';
  bool get isAdmin => role == 'admin';

  String get displayName => fullName.trim().isEmpty ? email : fullName.trim();

  String get roleLabel {
    switch (role) {
      case 'student':
        return 'Student';
      case 'recruiter':
        return 'Recruiter';
      case 'admin':
        return 'Administrator';
      default:
        return role;
    }
  }

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
        id: _str(json['id']),
        email: _str(json['email']),
        fullName: _str(json['full_name']),
        role: _str(json['role'], 'student'),
        createdAt: _date(json['created_at']),
      );
}

class Company {
  final String id;
  final String name;
  final String? website;
  final String? sector;
  final String? size;
  final String? about;
  final String? location;
  final String verificationStatus;
  final DateTime? createdAt;

  const Company({
    required this.id,
    required this.name,
    this.website,
    this.sector,
    this.size,
    this.about,
    this.location,
    this.verificationStatus = 'unverified',
    this.createdAt,
  });

  bool get isVerified => verificationStatus == 'verified';

  factory Company.fromJson(Map<String, dynamic> json) => Company(
        id: _str(json['id']),
        name: _str(json['name']),
        website: _strOrNull(json['website']),
        sector: _strOrNull(json['sector']),
        size: _strOrNull(json['size']),
        about: _strOrNull(json['about']),
        location: _strOrNull(json['location']),
        verificationStatus: _str(json['verification_status'], 'unverified'),
        createdAt: _date(json['created_at']),
      );
}

class CompanyBrief {
  final String id;
  final String name;
  final String verificationStatus;

  const CompanyBrief({
    required this.id,
    required this.name,
    this.verificationStatus = 'unverified',
  });

  bool get isVerified => verificationStatus == 'verified';

  factory CompanyBrief.fromJson(Map<String, dynamic> json) => CompanyBrief(
        id: _str(json['id']),
        name: _str(json['name']),
        verificationStatus: _str(json['verification_status'], 'unverified'),
      );
}

class StudentProfile {
  final String? headline;
  final String? location;
  final String? phone;
  final String? resumePath;
  final String? resumeFilename;
  final int? resumeSizeBytes;

  const StudentProfile({
    this.headline,
    this.location,
    this.phone,
    this.resumePath,
    this.resumeFilename,
    this.resumeSizeBytes,
  });

  bool get hasResume => resumePath != null && resumePath!.isNotEmpty;

  factory StudentProfile.fromJson(Map<String, dynamic> json) => StudentProfile(
        headline: _strOrNull(json['headline']),
        location: _strOrNull(json['location']),
        phone: _strOrNull(json['phone']),
        resumePath: _strOrNull(json['resume_path']),
        resumeFilename: _strOrNull(json['resume_filename']),
        resumeSizeBytes: _intOrNull(json['resume_size_bytes']),
      );
}

class Education {
  final String id;
  final String institution;
  final String degree;
  final String fieldOfStudy;
  final int? startYear;
  final int? endYear;
  final double? cgpa;
  final String verificationStatus;
  final String? verificationNote;
  final String? proofFilename;
  final String? proofPath;

  const Education({
    required this.id,
    required this.institution,
    required this.degree,
    required this.fieldOfStudy,
    this.startYear,
    this.endYear,
    this.cgpa,
    this.verificationStatus = 'unverified',
    this.verificationNote,
    this.proofFilename,
    this.proofPath,
  });

  bool get hasProof => proofPath != null && proofPath!.isNotEmpty;
  bool get isVerified => verificationStatus == 'verified';
  bool get isPending => verificationStatus == 'pending';

  String get summary {
    final parts = <String>[
      degree,
      if (fieldOfStudy.isNotEmpty) fieldOfStudy,
      if (startYear != null && endYear != null)
        '$startYear – $endYear'
      else if (endYear != null)
        'Class of $endYear',
      if (cgpa != null) 'CGPA $cgpa',
    ];
    return parts.join(' · ');
  }

  factory Education.fromJson(Map<String, dynamic> json) => Education(
        id: _str(json['id']),
        institution: _str(json['institution']),
        degree: _str(json['degree']),
        fieldOfStudy: _str(json['field_of_study']),
        startYear: _intOrNull(json['start_year']),
        endYear: _intOrNull(json['end_year']),
        cgpa: _doubleOrNull(json['cgpa']),
        verificationStatus: _str(json['verification_status'], 'unverified'),
        verificationNote: _strOrNull(json['verification_note']),
        proofFilename: _strOrNull(json['proof_filename']),
        proofPath: _strOrNull(json['proof_path']),
      );
}

class Skill {
  final int id;
  final String slug;
  final String name;

  const Skill({this.id = 0, required this.slug, required this.name});

  factory Skill.fromJson(Map<String, dynamic> json) => Skill(
        id: _int(json['id']),
        slug: _str(json['slug']),
        name: _str(json['name'], _str(json['slug'])),
      );
}

class StudentProfileBundle {
  final StudentProfile? profile;
  final List<Education> educations;
  final List<Skill> skills;
  final List<Skill> skillCatalog;

  const StudentProfileBundle({
    this.profile,
    this.educations = const [],
    this.skills = const [],
    this.skillCatalog = const [],
  });

  factory StudentProfileBundle.fromJson(Map<String, dynamic> json) =>
      StudentProfileBundle(
        profile: json['profile'] == null
            ? null
            : StudentProfile.fromJson(asMap(json['profile'])),
        educations: asList(json['educations'])
            .map((e) => Education.fromJson(asMap(e)))
            .toList(),
        skills: asList(json['skills'])
            .map((e) => Skill.fromJson(asMap(e)))
            .toList(),
        skillCatalog: asList(json['skill_catalog'])
            .map((e) => Skill.fromJson(asMap(e)))
            .toList(),
      );
}

class Bootstrap {
  final Profile profile;
  final Company? company;
  final StudentProfile? studentProfile;

  const Bootstrap({
    required this.profile,
    this.company,
    this.studentProfile,
  });

  factory Bootstrap.fromJson(Map<String, dynamic> json) => Bootstrap(
        profile: Profile.fromJson(asMap(json['profile'])),
        company:
            json['company'] == null ? null : Company.fromJson(asMap(json['company'])),
        studentProfile: json['student_profile'] == null
            ? null
            : StudentProfile.fromJson(asMap(json['student_profile'])),
      );
}

class InternshipSummary {
  final String id;
  final String title;
  final String description;
  final String workMode;
  final String commitment;
  final String? locationCity;
  final int durationWeeks;
  final int stipendAmountPaise;
  final String stipendPeriod;
  final int openings;
  final DateTime? applicationDeadline;
  final DateTime? startDate;
  final DateTime? publishedAt;
  final CompanyBrief company;
  final List<String> skills;

  const InternshipSummary({
    required this.id,
    required this.title,
    required this.description,
    required this.workMode,
    required this.commitment,
    this.locationCity,
    required this.durationWeeks,
    required this.stipendAmountPaise,
    required this.stipendPeriod,
    required this.openings,
    this.applicationDeadline,
    this.startDate,
    this.publishedAt,
    required this.company,
    this.skills = const [],
  });

  String get locationLabel =>
      (locationCity != null && locationCity!.isNotEmpty)
          ? locationCity!
          : workMode == 'remote'
              ? 'Remote'
              : 'Location not set';

  factory InternshipSummary.fromJson(Map<String, dynamic> json) =>
      InternshipSummary(
        id: _str(json['id']),
        title: _str(json['title']),
        description: _str(json['description']),
        workMode: _str(json['work_mode'], 'onsite'),
        commitment: _str(json['commitment'], 'full_time'),
        locationCity: _strOrNull(json['location_city']),
        durationWeeks: _int(json['duration_weeks'], 1),
        stipendAmountPaise: _int(json['stipend_amount_paise']),
        stipendPeriod: _str(json['stipend_period'], 'unpaid'),
        openings: _int(json['openings'], 1),
        applicationDeadline: _date(json['application_deadline']),
        startDate: _date(json['start_date']),
        publishedAt: _date(json['published_at']),
        company: CompanyBrief.fromJson(asMap(json['company'])),
        skills: asList(json['skills']).map((e) => _str(e)).toList(),
      );
}

class SearchResult {
  final List<InternshipSummary> items;
  final int total;
  final int limit;
  final int offset;

  const SearchResult({
    required this.items,
    required this.total,
    required this.limit,
    required this.offset,
  });

  bool get hasMore => offset + items.length < total;

  factory SearchResult.fromJson(Map<String, dynamic> json) => SearchResult(
        items: asList(json['items'])
            .map((e) => InternshipSummary.fromJson(asMap(e)))
            .toList(),
        total: _int(json['total']),
        limit: _int(json['limit'], 20),
        offset: _int(json['offset']),
      );
}

class RecruiterInternship {
  final String id;
  final String title;
  final String description;
  final String? responsibilities;
  final String workMode;
  final String commitment;
  final String? locationCity;
  final int durationWeeks;
  final int stipendAmountPaise;
  final String stipendPeriod;
  final int openings;
  final DateTime? applicationDeadline;
  final DateTime? startDate;
  final String status;
  final int? activeRuleVersion;
  final DateTime? publishedAt;
  final DateTime? closedAt;
  final DateTime? createdAt;
  final List<String> skills;
  final Map<String, dynamic> rules;
  final int applicantCount;
  final Map<String, int> statusCounts;

  const RecruiterInternship({
    required this.id,
    required this.title,
    required this.description,
    this.responsibilities,
    required this.workMode,
    required this.commitment,
    this.locationCity,
    required this.durationWeeks,
    required this.stipendAmountPaise,
    required this.stipendPeriod,
    required this.openings,
    this.applicationDeadline,
    this.startDate,
    required this.status,
    this.activeRuleVersion,
    this.publishedAt,
    this.closedAt,
    this.createdAt,
    this.skills = const [],
    this.rules = const {},
    this.applicantCount = 0,
    this.statusCounts = const {},
  });

  bool get isDraft => status == 'draft';
  bool get isPublished => status == 'published';
  bool get isClosed => status == 'closed';
  bool get isEditable => status == 'draft' || status == 'published';

  factory RecruiterInternship.fromJson(Map<String, dynamic> json) {
    final counts = <String, int>{};
    final rawCounts = asMap(json['status_counts']);
    rawCounts.forEach((key, value) {
      counts[key] = _int(value);
    });
    return RecruiterInternship(
      id: _str(json['id']),
      title: _str(json['title']),
      description: _str(json['description']),
      responsibilities: _strOrNull(json['responsibilities']),
      workMode: _str(json['work_mode'], 'onsite'),
      commitment: _str(json['commitment'], 'full_time'),
      locationCity: _strOrNull(json['location_city']),
      durationWeeks: _int(json['duration_weeks'], 1),
      stipendAmountPaise: _int(json['stipend_amount_paise']),
      stipendPeriod: _str(json['stipend_period'], 'unpaid'),
      openings: _int(json['openings'], 1),
      applicationDeadline: _date(json['application_deadline']),
      startDate: _date(json['start_date']),
      status: _str(json['status'], 'draft'),
      activeRuleVersion: _intOrNull(json['active_rule_version']),
      publishedAt: _date(json['published_at']),
      closedAt: _date(json['closed_at']),
      createdAt: _date(json['created_at']),
      skills: asList(json['skills']).map((e) => _str(e)).toList(),
      rules: asMap(json['rules']),
      applicantCount: _int(json['applicant_count']),
      statusCounts: counts,
    );
  }
}

class InternshipDetail {
  final String id;
  final String title;
  final String description;
  final String? responsibilities;
  final String workMode;
  final String commitment;
  final String? locationCity;
  final int durationWeeks;
  final int stipendAmountPaise;
  final String stipendPeriod;
  final int openings;
  final DateTime? applicationDeadline;
  final DateTime? startDate;
  final DateTime? publishedAt;
  final String status;
  final Company company;
  final List<Skill> skills;
  final Map<String, dynamic> rules;
  final bool isOpen;

  const InternshipDetail({
    required this.id,
    required this.title,
    required this.description,
    this.responsibilities,
    required this.workMode,
    required this.commitment,
    this.locationCity,
    required this.durationWeeks,
    required this.stipendAmountPaise,
    required this.stipendPeriod,
    required this.openings,
    this.applicationDeadline,
    this.startDate,
    this.publishedAt,
    required this.status,
    required this.company,
    this.skills = const [],
    this.rules = const {},
    this.isOpen = false,
  });

  String get locationLabel =>
      (locationCity != null && locationCity!.isNotEmpty)
          ? locationCity!
          : workMode == 'remote'
              ? 'Remote'
              : 'Location not set';

  bool get deadlinePassed =>
      applicationDeadline != null &&
      applicationDeadline!.isBefore(DateTime.now());

  bool get canAcceptApplications => isOpen && !deadlinePassed;

  factory InternshipDetail.fromJson(Map<String, dynamic> json) =>
      InternshipDetail(
        id: _str(json['id']),
        title: _str(json['title']),
        description: _str(json['description']),
        responsibilities: _strOrNull(json['responsibilities']),
        workMode: _str(json['work_mode'], 'onsite'),
        commitment: _str(json['commitment'], 'full_time'),
        locationCity: _strOrNull(json['location_city']),
        durationWeeks: _int(json['duration_weeks'], 1),
        stipendAmountPaise: _int(json['stipend_amount_paise']),
        stipendPeriod: _str(json['stipend_period'], 'unpaid'),
        openings: _int(json['openings'], 1),
        applicationDeadline: _date(json['application_deadline']),
        startDate: _date(json['start_date']),
        publishedAt: _date(json['published_at']),
        status: _str(json['status'], 'published'),
        company: Company.fromJson(asMap(json['company'])),
        skills: asList(json['skills'])
            .map((e) => Skill.fromJson(asMap(e)))
            .toList(),
        rules: asMap(json['rules']),
        isOpen: _bool(json['is_open']),
      );
}

class Criterion {
  final String key;
  final String fact;
  final String op;
  final String label;
  final String requirement;
  final dynamic actual;
  final bool passed;
  final String? reason;

  const Criterion({
    required this.key,
    required this.fact,
    required this.op,
    required this.label,
    required this.requirement,
    this.actual,
    required this.passed,
    this.reason,
  });

  String get actualLabel {
    final value = actual;
    if (value == null) return 'Not in profile';
    if (value is bool) return value ? 'Yes' : 'No';
    if (value is List) {
      if (value.isEmpty) return 'Not in profile';
      return value.map((e) => e.toString()).join(', ');
    }
    return value.toString();
  }

  factory Criterion.fromJson(Map<String, dynamic> json) => Criterion(
        key: _str(json['key']),
        fact: _str(json['fact']),
        op: _str(json['op']),
        label: _str(json['label']),
        requirement: _str(json['requirement']),
        actual: json['actual'],
        passed: _bool(json['passed']),
        reason: _strOrNull(json['reason']),
      );
}

class EligibilityReceipt {
  final bool eligible;
  final String mode;
  final List<Criterion> criteria;

  const EligibilityReceipt({
    required this.eligible,
    required this.mode,
    this.criteria = const [],
  });

  factory EligibilityReceipt.fromJson(Map<String, dynamic> json) =>
      EligibilityReceipt(
        eligible: _bool(json['eligible']),
        mode: _str(json['mode'], 'all'),
        criteria: asList(json['criteria'])
            .map((e) => Criterion.fromJson(asMap(e)))
            .toList(),
      );
}

class ApplicationRecord {
  final String id;
  final String internshipId;
  final String status;
  final int version;
  final String? note;
  final String? resumePath;
  final Map<String, dynamic> eligibilityResult;
  final DateTime? submittedAt;
  final DateTime? updatedAt;
  final DateTime? withdrawnAt;

  const ApplicationRecord({
    required this.id,
    required this.internshipId,
    required this.status,
    required this.version,
    this.note,
    this.resumePath,
    this.eligibilityResult = const {},
    this.submittedAt,
    this.updatedAt,
    this.withdrawnAt,
  });

  factory ApplicationRecord.fromJson(Map<String, dynamic> json) =>
      ApplicationRecord(
        id: _str(json['id']),
        internshipId: _str(json['internship_id']),
        status: _str(json['status'], 'submitted'),
        version: _int(json['version'], 1),
        note: _strOrNull(json['note']),
        resumePath: _strOrNull(json['resume_path']),
        eligibilityResult: asMap(json['eligibility_result']),
        submittedAt: _date(json['submitted_at']),
        updatedAt: _date(json['updated_at']),
        withdrawnAt: _date(json['withdrawn_at']),
      );
}

class ApplyResult {
  final ApplicationRecord application;
  final bool idempotent;

  const ApplyResult({required this.application, this.idempotent = false});

  factory ApplyResult.fromJson(Map<String, dynamic> json) => ApplyResult(
        application:
            ApplicationRecord.fromJson(asMap(json['application'] ?? json)),
        idempotent: _bool(json['idempotent']),
      );
}

class HistoryEntry {
  final String id;
  final String? fromStatus;
  final String toStatus;
  final String? note;
  final DateTime? createdAt;
  final String? actorName;

  const HistoryEntry({
    required this.id,
    this.fromStatus,
    required this.toStatus,
    this.note,
    this.createdAt,
    this.actorName,
  });

  factory HistoryEntry.fromJson(Map<String, dynamic> json) => HistoryEntry(
        id: _str(json['id']),
        fromStatus: _strOrNull(json['from_status']),
        toStatus: _str(json['to_status'], 'submitted'),
        note: _strOrNull(json['note']),
        createdAt: _date(json['created_at']),
        actorName: _strOrNull(json['actor_name']),
      );
}

class MyApplication {
  final String id;
  final String internshipId;
  final String status;
  final int version;
  final String? note;
  final DateTime? submittedAt;
  final DateTime? updatedAt;
  final DateTime? withdrawnAt;
  final String internshipTitle;
  final String companyName;
  final String workMode;
  final String? locationCity;
  final DateTime? applicationDeadline;
  final String internshipStatus;
  final List<HistoryEntry> history;

  const MyApplication({
    required this.id,
    required this.internshipId,
    required this.status,
    required this.version,
    this.note,
    this.submittedAt,
    this.updatedAt,
    this.withdrawnAt,
    required this.internshipTitle,
    required this.companyName,
    required this.workMode,
    this.locationCity,
    this.applicationDeadline,
    required this.internshipStatus,
    this.history = const [],
  });

  bool get canWithdraw => const {
        'submitted',
        'under_review',
        'shortlisted',
        'interview_scheduled',
      }.contains(status);

  factory MyApplication.fromJson(Map<String, dynamic> json) {
    final internship = asMap(json['internship']);
    final company = asMap(internship['company']);
    return MyApplication(
      id: _str(json['id']),
      internshipId: _str(json['internship_id']),
      status: _str(json['status'], 'submitted'),
      version: _int(json['version'], 1),
      note: _strOrNull(json['note']),
      submittedAt: _date(json['submitted_at']),
      updatedAt: _date(json['updated_at']),
      withdrawnAt: _date(json['withdrawn_at']),
      internshipTitle: _str(internship['title'], 'Internship'),
      companyName: _str(company['name'], 'Company'),
      workMode: _str(internship['work_mode'], 'onsite'),
      locationCity: _strOrNull(internship['location_city']),
      applicationDeadline: _date(internship['application_deadline']),
      internshipStatus: _str(internship['status'], 'published'),
      history: asList(json['history'])
          .map((e) => HistoryEntry.fromJson(asMap(e)))
          .toList(),
    );
  }
}

class ApplicantEducation {
  final String institution;
  final String degree;
  final String fieldOfStudy;
  final int? startYear;
  final int? endYear;
  final double? cgpa;

  const ApplicantEducation({
    required this.institution,
    required this.degree,
    required this.fieldOfStudy,
    this.startYear,
    this.endYear,
    this.cgpa,
  });

  String get summary {
    final parts = <String>[
      degree,
      if (fieldOfStudy.isNotEmpty) fieldOfStudy,
      if (startYear != null && endYear != null)
        '$startYear – $endYear'
      else if (endYear != null)
        'Class of $endYear',
      if (cgpa != null) 'CGPA $cgpa',
    ];
    return parts.join(' · ');
  }

  factory ApplicantEducation.fromJson(Map<String, dynamic> json) =>
      ApplicantEducation(
        institution: _str(json['institution']),
        degree: _str(json['degree']),
        fieldOfStudy: _str(json['field_of_study']),
        startYear: _intOrNull(json['start_year']),
        endYear: _intOrNull(json['end_year']),
        cgpa: _doubleOrNull(json['cgpa']),
      );
}

class StudentApplicant {
  final String id;
  final String fullName;
  final String? headline;
  final String? location;
  final String? contactEmail;
  final String? contactPhone;
  final double? cgpa;
  final int? graduationYear;
  final List<ApplicantEducation> education;
  final List<Skill> skills;

  const StudentApplicant({
    required this.id,
    required this.fullName,
    this.headline,
    this.location,
    this.contactEmail,
    this.contactPhone,
    this.cgpa,
    this.graduationYear,
    this.education = const [],
    this.skills = const [],
  });

  factory StudentApplicant.fromJson(Map<String, dynamic> json) =>
      StudentApplicant(
        id: _str(json['id']),
        fullName: _str(json['full_name'], 'Student'),
        headline: _strOrNull(json['headline']),
        location: _strOrNull(json['location']),
        contactEmail: _strOrNull(json['contact_email']),
        contactPhone: _strOrNull(json['contact_phone']),
        cgpa: _doubleOrNull(json['cgpa']),
        graduationYear: _intOrNull(json['graduation_year']),
        education: asList(json['education'])
            .map((e) => ApplicantEducation.fromJson(asMap(e)))
            .toList(),
        skills: asList(json['skills'])
            .map((e) => Skill.fromJson(asMap(e)))
            .toList(),
      );
}

class ApplicantSummary {
  final String id;
  final String internshipId;
  final String status;
  final int version;
  final String? note;
  final String? resumeFilename;
  final DateTime? submittedAt;
  final DateTime? updatedAt;
  final StudentApplicant student;

  const ApplicantSummary({
    required this.id,
    required this.internshipId,
    required this.status,
    required this.version,
    this.note,
    this.resumeFilename,
    this.submittedAt,
    this.updatedAt,
    required this.student,
  });

  factory ApplicantSummary.fromJson(Map<String, dynamic> json) =>
      ApplicantSummary(
        id: _str(json['id']),
        internshipId: _str(json['internship_id']),
        status: _str(json['status'], 'submitted'),
        version: _int(json['version'], 1),
        note: _strOrNull(json['note']),
        resumeFilename: _strOrNull(json['resume_filename']),
        submittedAt: _date(json['submitted_at']),
        updatedAt: _date(json['updated_at']),
        student: StudentApplicant.fromJson(asMap(json['student'])),
      );
}

class ApplicantDetail {
  final ApplicantSummary summary;
  final EligibilityReceipt? eligibility;
  final List<HistoryEntry> history;
  final String? resumePath;

  const ApplicantDetail({
    required this.summary,
    this.eligibility,
    this.history = const [],
    this.resumePath,
  });

  factory ApplicantDetail.fromJson(Map<String, dynamic> json) =>
      ApplicantDetail(
        summary: ApplicantSummary.fromJson(json),
        eligibility: json['eligibility_result'] == null
            ? null
            : EligibilityReceipt.fromJson(asMap(json['eligibility_result'])),
        history: asList(json['history'])
            .map((e) => HistoryEntry.fromJson(asMap(e)))
            .toList(),
        resumePath: _strOrNull(json['resume_path']),
      );
}

class ApplicantListResult {
  final List<ApplicantSummary> items;
  final int total;
  final int limit;
  final int offset;

  const ApplicantListResult({
    required this.items,
    required this.total,
    required this.limit,
    required this.offset,
  });

  factory ApplicantListResult.fromJson(Map<String, dynamic> json) =>
      ApplicantListResult(
        items: asList(json['items'])
            .map((e) => ApplicantSummary.fromJson(asMap(e)))
            .toList(),
        total: _int(json['total']),
        limit: _int(json['limit'], 50),
        offset: _int(json['offset']),
      );
}

class AdminCounts {
  final int students;
  final int recruiters;
  final int admins;
  final int companies;
  final int publishedInternships;
  final int draftInternships;
  final int applications;
  final Map<String, int> applicationsByStatus;

  const AdminCounts({
    this.students = 0,
    this.recruiters = 0,
    this.admins = 0,
    this.companies = 0,
    this.publishedInternships = 0,
    this.draftInternships = 0,
    this.applications = 0,
    this.applicationsByStatus = const {},
  });

  factory AdminCounts.fromJson(Map<String, dynamic> json) {
    final byStatus = <String, int>{};
    asMap(json['applications_by_status']).forEach((key, value) {
      byStatus[key] = _int(value);
    });
    return AdminCounts(
      students: _int(json['students']),
      recruiters: _int(json['recruiters']),
      admins: _int(json['admins']),
      companies: _int(json['companies']),
      publishedInternships: _int(json['published_internships']),
      draftInternships: _int(json['draft_internships']),
      applications: _int(json['applications']),
      applicationsByStatus: byStatus,
    );
  }
}

class AdminCompany {
  final String id;
  final String name;
  final String? sector;
  final String? location;
  final String verificationStatus;
  final DateTime? createdAt;

  const AdminCompany({
    required this.id,
    required this.name,
    this.sector,
    this.location,
    this.verificationStatus = 'unverified',
    this.createdAt,
  });

  factory AdminCompany.fromJson(Map<String, dynamic> json) => AdminCompany(
        id: _str(json['id']),
        name: _str(json['name']),
        sector: _strOrNull(json['sector']),
        location: _strOrNull(json['location']),
        verificationStatus: _str(json['verification_status'], 'unverified'),
        createdAt: _date(json['created_at']),
      );
}

class AdminInternship {
  final String id;
  final String title;
  final String status;
  final String companyName;
  final DateTime? applicationDeadline;
  final DateTime? createdAt;

  const AdminInternship({
    required this.id,
    required this.title,
    required this.status,
    required this.companyName,
    this.applicationDeadline,
    this.createdAt,
  });

  factory AdminInternship.fromJson(Map<String, dynamic> json) =>
      AdminInternship(
        id: _str(json['id']),
        title: _str(json['title']),
        status: _str(json['status'], 'draft'),
        companyName: _str(json['company_name'], 'Company'),
        applicationDeadline: _date(json['application_deadline']),
        createdAt: _date(json['created_at']),
      );
}

class AdminDashboard {
  final AdminCounts counts;
  final List<AdminCompany> recentCompanies;
  final List<AdminInternship> recentInternships;

  const AdminDashboard({
    required this.counts,
    this.recentCompanies = const [],
    this.recentInternships = const [],
  });

  factory AdminDashboard.fromJson(Map<String, dynamic> json) => AdminDashboard(
        counts: AdminCounts.fromJson(asMap(json['counts'])),
        recentCompanies: asList(json['recent_companies'])
            .map((e) => AdminCompany.fromJson(asMap(e)))
            .toList(),
        recentInternships: asList(json['recent_internships'])
            .map((e) => AdminInternship.fromJson(asMap(e)))
            .toList(),
      );
}

class RuleFactSpec {
  final String fact;
  final String label;
  final String valueKind;
  final List<String> ops;
  final String helper;

  const RuleFactSpec({
    required this.fact,
    required this.label,
    required this.valueKind,
    required this.ops,
    required this.helper,
  });
}

const List<RuleFactSpec> ruleFactSpecs = [
  RuleFactSpec(
    fact: 'education.graduation_year',
    label: 'Graduation year',
    valueKind: 'year',
    ops: ['gte', 'lte', 'eq', 'neq', 'in', 'not_in', 'exists'],
    helper: 'Whole year between 1980 and 2100',
  ),
  RuleFactSpec(
    fact: 'education.cgpa_max',
    label: 'CGPA',
    valueKind: 'cgpa',
    ops: ['gte', 'lte', 'eq', 'neq', 'exists'],
    helper: 'Number between 0 and 10',
  ),
  RuleFactSpec(
    fact: 'education.degrees',
    label: 'Degree',
    valueKind: 'textList',
    ops: ['contains_any', 'contains_all', 'not_in', 'exists'],
    helper: 'Comma-separated degrees, e.g. b.tech, mca',
  ),
  RuleFactSpec(
    fact: 'education.fields',
    label: 'Field of study',
    valueKind: 'textList',
    ops: ['contains_any', 'contains_all', 'not_in', 'exists'],
    helper: 'Comma-separated fields, e.g. computer science',
  ),
  RuleFactSpec(
    fact: 'skills',
    label: 'Skills',
    valueKind: 'textList',
    ops: ['contains_any', 'contains_all', 'not_in', 'exists'],
    helper: 'Comma-separated skill slugs, e.g. flutter, dart',
  ),
  RuleFactSpec(
    fact: 'education.verified',
    label: 'Verified education',
    valueKind: 'bool',
    ops: ['exists', 'eq', 'neq'],
    helper: 'true or false',
  ),
  RuleFactSpec(
    fact: 'profile.has_resume',
    label: 'Resume uploaded',
    valueKind: 'bool',
    ops: ['exists', 'eq', 'neq'],
    helper: 'true or false',
  ),
];

const Map<String, String> ruleOpLabels = {
  'contains_any': 'Includes any of',
  'contains_all': 'Includes all of',
  'not_in': 'Excludes any of',
  'gte': 'At least',
  'lte': 'At most',
  'eq': 'Equals',
  'neq': 'Does not equal',
  'in': 'Is one of',
  'exists': 'Exists (true/false)',
};

const Map<String, List<String>> recruiterTransitions = {
  'submitted': ['under_review', 'shortlisted', 'rejected'],
  'under_review': ['shortlisted', 'rejected'],
  'shortlisted': ['rejected'],
};

List<String> recruiterNextStatuses(String status) =>
    recruiterTransitions[status] ?? const [];

bool canRecruiterMove(String from, String to) =>
    recruiterNextStatuses(from).contains(to);
