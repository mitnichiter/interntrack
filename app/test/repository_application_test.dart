import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:interntrack/repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test(
    'lists completed, withdrawn and submitted applications with history',
    () async {
      final repository = _repositoryReturning(_applications);

      final applications = await repository.listMyApplications();

      expect(
        applications.map((application) => (application.id, application.status)),
        [
          ('application-completed', 'completed'),
          ('application-withdrawn', 'withdrawn'),
          ('application-submitted', 'submitted'),
        ],
      );
      final completed = applications[0];
      expect(completed.internshipId, 'internship-completed');
      expect(completed.internshipTitle, 'Flutter Engineering Intern');
      expect(completed.companyName, 'Northstar Labs');
      expect(completed.workMode, 'hybrid');
      expect(completed.locationCity, 'Bengaluru');
      expect(completed.internshipStatus, 'closed');
      expect(completed.applicationDeadline?.toUtc(), DateTime.utc(2026, 10, 1));
      expect(completed.version, 6);
      expect(completed.note, 'Available for the autumn placement.');
      expect(completed.submittedAt?.toUtc(), DateTime.utc(2026, 9, 20, 10));
      expect(completed.updatedAt?.toUtc(), DateTime.utc(2026, 12, 20, 10));
      expect(completed.withdrawnAt, isNull);
      expect(completed.canWithdraw, isFalse);
      expect(
        completed.history.map(
          (entry) => (
            entry.id,
            entry.fromStatus,
            entry.toStatus,
            entry.note,
            entry.createdAt?.toUtc(),
          ),
        ),
        [
          (
            'history-completed-submitted',
            null,
            'submitted',
            null,
            DateTime.utc(2026, 9, 20, 10),
          ),
          (
            'history-completed-finished',
            'internship_active',
            'completed',
            'Placement completed successfully.',
            DateTime.utc(2026, 12, 20, 10),
          ),
        ],
      );

      final withdrawn = applications[1];
      expect(withdrawn.internshipTitle, 'Product Design Intern');
      expect(withdrawn.companyName, 'Studio West');
      expect(withdrawn.version, 2);
      expect(withdrawn.withdrawnAt?.toUtc(), DateTime.utc(2026, 9, 19, 12));
      expect(withdrawn.canWithdraw, isFalse);
      expect(
        withdrawn.history.map((entry) => (entry.fromStatus, entry.toStatus)),
        [(null, 'submitted'), ('submitted', 'withdrawn')],
      );
      expect(withdrawn.history.last.note, 'Changed availability.');
      expect(withdrawn.history.last.createdAt, withdrawn.withdrawnAt);

      final submitted = applications[2];
      expect(submitted.internshipTitle, 'Data Analysis Intern');
      expect(submitted.companyName, 'Clearview Analytics');
      expect(submitted.version, 1);
      expect(submitted.withdrawnAt, isNull);
      expect(submitted.canWithdraw, isTrue);
      expect(submitted.history.single.fromStatus, isNull);
      expect(submitted.history.single.toStatus, 'submitted');
      expect(submitted.history.single.createdAt, submitted.submittedAt);
    },
  );

  test('lists no applications for an empty RPC array', () async {
    final repository = _repositoryReturning([]);

    expect(await repository.listMyApplications(), isEmpty);
  });

  test(
    'lists published and draft recruiter internships with applicant counts',
    () async {
      final repository = _repositoryReturning(_recruiterInternships);

      final internships = await repository.listRecruiterInternships();

      expect(
        internships.map((internship) => (internship.id, internship.status)),
        [('internship-published', 'published'), ('internship-draft', 'draft')],
      );
      final published = internships[0];
      expect(published.title, 'Flutter Engineering Intern');
      expect(published.description, 'Build accessible mobile experiences.');
      expect(
        published.responsibilities,
        'Implement and review Flutter features.',
      );
      expect(published.isPublished, isTrue);
      expect(published.isDraft, isFalse);
      expect(published.isEditable, isTrue);
      expect(published.workMode, 'hybrid');
      expect(published.locationCity, 'Bengaluru');
      expect(published.durationWeeks, 12);
      expect(published.stipendAmountPaise, 2500000);
      expect(published.stipendPeriod, 'monthly');
      expect(published.openings, 3);
      expect(published.applicationDeadline?.toUtc(), DateTime.utc(2026, 10, 1));
      expect(published.startDate?.toUtc(), DateTime.utc(2026, 10, 15));
      expect(published.publishedAt?.toUtc(), DateTime.utc(2026, 9, 1, 10));
      expect(published.activeRuleVersion, 2);
      expect(published.skills, ['dart', 'flutter']);
      expect(published.rules, {'all': []});
      expect(published.applicantCount, 4);
      expect(published.statusCounts, {
        'submitted': 2,
        'under_review': 1,
        'shortlisted': 1,
        'rejected': 0,
        'withdrawn': 1,
      });

      final draft = internships[1];
      expect(draft.title, 'Product Design Intern');
      expect(draft.isDraft, isTrue);
      expect(draft.isPublished, isFalse);
      expect(draft.isEditable, isTrue);
      expect(draft.publishedAt, isNull);
      expect(draft.applicantCount, 0);
      expect(draft.statusCounts.values, everyElement(0));
    },
  );

  test('lists no recruiter internships for an empty RPC array', () async {
    final repository = _repositoryReturning([]);

    expect(await repository.listRecruiterInternships(), isEmpty);
  });
}

AppRepository _repositoryReturning(List<Map<String, Object?>> responseBody) {
  final httpClient = MockClient(
    (request) async => http.Response(
      jsonEncode(responseBody),
      200,
      headers: {'content-type': 'application/json'},
      request: request,
    ),
  );
  final client = SupabaseClient(
    'https://interntrack.example.test',
    'test-anon-key',
    httpClient: httpClient,
  );
  addTearDown(() async {
    await client.dispose();
    httpClient.close();
  });
  return AppRepository(client);
}

const _applications = <Map<String, Object?>>[
  {
    'id': 'application-completed',
    'internship_id': 'internship-completed',
    'status': 'completed',
    'version': 6,
    'note': 'Available for the autumn placement.',
    'submitted_at': '2026-09-20T10:00:00Z',
    'updated_at': '2026-12-20T10:00:00Z',
    'withdrawn_at': null,
    'internship': {
      'id': 'internship-completed',
      'title': 'Flutter Engineering Intern',
      'status': 'closed',
      'work_mode': 'hybrid',
      'location_city': 'Bengaluru',
      'application_deadline': '2026-10-01T00:00:00Z',
      'company': {'id': 'company-northstar', 'name': 'Northstar Labs'},
    },
    'history': [
      {
        'id': 'history-completed-submitted',
        'from_status': null,
        'to_status': 'submitted',
        'note': null,
        'created_at': '2026-09-20T10:00:00Z',
      },
      {
        'id': 'history-completed-finished',
        'from_status': 'internship_active',
        'to_status': 'completed',
        'note': 'Placement completed successfully.',
        'created_at': '2026-12-20T10:00:00Z',
      },
    ],
  },
  {
    'id': 'application-withdrawn',
    'internship_id': 'internship-withdrawn',
    'status': 'withdrawn',
    'version': 2,
    'note': null,
    'submitted_at': '2026-09-18T09:00:00Z',
    'updated_at': '2026-09-19T12:00:00Z',
    'withdrawn_at': '2026-09-19T12:00:00Z',
    'internship': {
      'id': 'internship-withdrawn',
      'title': 'Product Design Intern',
      'status': 'published',
      'work_mode': 'remote',
      'location_city': null,
      'application_deadline': '2026-10-01T00:00:00Z',
      'company': {'id': 'company-west', 'name': 'Studio West'},
    },
    'history': [
      {
        'id': 'history-withdrawn-submitted',
        'from_status': null,
        'to_status': 'submitted',
        'note': null,
        'created_at': '2026-09-18T09:00:00Z',
      },
      {
        'id': 'history-withdrawn-cancelled',
        'from_status': 'submitted',
        'to_status': 'withdrawn',
        'note': 'Changed availability.',
        'created_at': '2026-09-19T12:00:00Z',
      },
    ],
  },
  {
    'id': 'application-submitted',
    'internship_id': 'internship-submitted',
    'status': 'submitted',
    'version': 1,
    'note': null,
    'submitted_at': '2026-09-17T08:00:00Z',
    'updated_at': '2026-09-17T08:00:00Z',
    'withdrawn_at': null,
    'internship': {
      'id': 'internship-submitted',
      'title': 'Data Analysis Intern',
      'status': 'published',
      'work_mode': 'onsite',
      'location_city': 'Pune',
      'application_deadline': '2026-10-01T00:00:00Z',
      'company': {'id': 'company-clearview', 'name': 'Clearview Analytics'},
    },
    'history': [
      {
        'id': 'history-submitted',
        'from_status': null,
        'to_status': 'submitted',
        'note': null,
        'created_at': '2026-09-17T08:00:00Z',
      },
    ],
  },
];

const _recruiterInternships = <Map<String, Object?>>[
  {
    'id': 'internship-published',
    'company_id': 'company-northstar',
    'title': 'Flutter Engineering Intern',
    'description': 'Build accessible mobile experiences.',
    'responsibilities': 'Implement and review Flutter features.',
    'work_mode': 'hybrid',
    'commitment': 'full_time',
    'location_city': 'Bengaluru',
    'duration_weeks': 12,
    'stipend_amount_paise': 2500000,
    'stipend_period': 'monthly',
    'openings': 3,
    'application_deadline': '2026-10-01T00:00:00Z',
    'start_date': '2026-10-15T00:00:00Z',
    'status': 'published',
    'active_rule_version': 2,
    'published_at': '2026-09-01T10:00:00Z',
    'closed_at': null,
    'created_at': '2026-08-30T10:00:00Z',
    'updated_at': '2026-09-20T10:00:00Z',
    'skills': ['dart', 'flutter'],
    'rules': {'all': []},
    'applicant_count': 4,
    'status_counts': {
      'submitted': 2,
      'under_review': 1,
      'shortlisted': 1,
      'rejected': 0,
      'withdrawn': 1,
    },
  },
  {
    'id': 'internship-draft',
    'company_id': 'company-northstar',
    'title': 'Product Design Intern',
    'description': 'Design clear and usable product journeys.',
    'responsibilities': null,
    'work_mode': 'remote',
    'commitment': 'part_time',
    'location_city': null,
    'duration_weeks': 8,
    'stipend_amount_paise': 0,
    'stipend_period': 'unpaid',
    'openings': 1,
    'application_deadline': '2026-10-01T00:00:00Z',
    'start_date': null,
    'status': 'draft',
    'active_rule_version': null,
    'published_at': null,
    'closed_at': null,
    'created_at': '2026-08-29T10:00:00Z',
    'updated_at': '2026-09-19T10:00:00Z',
    'skills': [],
    'rules': {'all': []},
    'applicant_count': 0,
    'status_counts': {
      'submitted': 0,
      'under_review': 0,
      'shortlisted': 0,
      'rejected': 0,
      'withdrawn': 0,
    },
  },
];
