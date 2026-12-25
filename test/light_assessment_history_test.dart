import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oruma_app/features/visit_assessment/data/visit_assessment_repository.dart';
import 'package:oruma_app/features/visit_assessment/domain/visit_assessment.dart';
import 'package:oruma_app/features/visit_assessment/presentation/providers/visit_assessment_controller.dart';
import 'package:oruma_app/features/visit_assessment/presentation/screens/visit_assessment_flow_screen.dart';
import 'package:oruma_app/features/visit_assessment/presentation/screens/visit_assessment_list_screen.dart';
import 'package:oruma_app/services/auth_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _photo = 'data:image/jpeg;base64,QUJD';

Map<String, dynamic> _assessment({
  required Map<String, dynamic> skin,
  String id = 'a1',
  String visitId = 'v1',
  bool submitted = true,
  Map<String, dynamic> extra = const {},
}) => {
  '_id': id,
  'patientId': {'_id': 'p1', 'name': 'Test Patient', 'age': 80},
  'homeVisitId': visitId,
  'regNo': '12',
  'status': submitted ? 'submitted' : 'draft',
  'isComplete': submitted,
  'visitDate': '2026-06-23',
  'physicalExam': {'skin': skin},
  ...extra,
};

void main() {
  FlutterSecureStorage.setMockInitialValues({});

  // ApiService keeps the first client it creates, so all tests share this one.
  final requested = <http.Request>[];
  late http.Response Function(Uri url) respond;
  final client = MockClient((request) async {
    requested.add(request);
    return respond(request.url);
  });
  http.Response json(Object body) => http.Response(jsonEncode(body), 200);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    requested.clear();
  });

  test('history is loaded light and stays marked in the phone cache', () async {
    respond = (_) => json([
      _assessment(
        skin: {'status': 'abnormal', 'imageCount': 2},
        extra: {'hasSignature': true},
      ),
      // A draft whose only skin entry is a photo.
      _assessment(
        id: 'a2',
        visitId: 'v2',
        submitted: false,
        skin: {'status': 'not_assessed', 'imageCount': 1},
      ),
      _assessment(
        id: 'a3',
        visitId: 'v3',
        skin: {'imageCount': 0},
        extra: {'hasSignature': true},
      ),
      _assessment(id: 'a4', visitId: 'v4', skin: {'imageCount': 0}),
    ]);
    final repository = VisitAssessmentRepository();

    await http.runWithClient(() async {
      final history = await repository.getHistory('p1');
      expect(requested.single.url.queryParameters, {
        'patientId': 'p1',
        'view': 'light',
      });

      final cached = await repository.loadCachedHistory('p1');
      for (final items in [history, cached]) {
        expect(
          [for (final item in items) item.physicalExam['skin']!.imageCount],
          [2, 1, 0, 0],
        );
        expect(
          [for (final item in items) item.copyWith().hasOmittedMedia],
          [true, true, true, false],
        );
      }
    }, () => client);
  });

  test('a copy without its photos is never stored as a draft', () async {
    final repository = VisitAssessmentRepository();
    VisitAssessment draft(Map<String, dynamic> skin) =>
        VisitAssessment.fromJson(_assessment(submitted: false, skin: skin));

    await repository.saveLocalDraft(draft({'imageCount': 1}));
    expect(await repository.loadLocalDraft('v1'), isNull);

    await repository.saveLocalDraft(
      draft({
        'images': [_photo],
      }),
    );
    final stored = await repository.loadLocalDraft('v1');
    expect(stored!.physicalExam['skin']!.images, [_photo]);
  });

  /// Opens the only history row, checks the photo count, then taps edit.
  Future<void> openAndEdit(WidgetTester tester) async {
    final controller = VisitAssessmentController(
      initialAssessment: VisitAssessment(
        homeVisitId: '',
        patientId: 'p1',
        patientName: 'Test Patient',
        regNo: '12',
        visitDate: DateTime(2026, 12, 25),
      ),
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthService(),
        child: MaterialApp(
          home: VisitAssessmentListScreen(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('23 Jun 2026'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('2 image(s)'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.textContaining('2 image(s)'), findsOneWidget);

    requested.clear();
    await tester.tap(find.byTooltip('Edit assessment'));
    await tester.pumpAndSettle();
  }

  for (final submitted in [true, false]) {
    final kind = submitted ? 'submitted assessment' : 'draft';
    final light = _assessment(
      submitted: submitted,
      skin: {'status': 'abnormal', 'imageCount': 2},
    );
    final full = _assessment(
      submitted: submitted,
      skin: {
        'status': 'abnormal',
        'images': [_photo, _photo],
      },
    );

    testWidgets('editing a $kind loads its photos first', (tester) async {
      await http.runWithClient(() async {
        respond = (url) =>
            json([url.queryParameters['view'] == 'latest' ? full : light]);
        await openAndEdit(tester);

        final flow = tester.widget<VisitAssessmentFlowScreen>(
          find.byType(VisitAssessmentFlowScreen),
        );
        final assessment = flow.controller.assessment;
        expect(assessment.physicalExam['skin']!.images, [_photo, _photo]);
        expect(assessment.hasOmittedMedia, isFalse);
        expect(requested.first.url.queryParameters, {
          'view': 'latest',
          'homeVisitId': 'v1',
        });

        // Leave the form, which also stops its auto-save timer.
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      }, () => client);
    });

    testWidgets('a $kind without its photos cannot be edited offline', (
      tester,
    ) async {
      await http.runWithClient(() async {
        respond = (url) => url.queryParameters['view'] == 'latest'
            ? http.Response('{"error":"offline"}', 503)
            : json([light]);
        await openAndEdit(tester);

        expect(find.byType(VisitAssessmentFlowScreen), findsNothing);
        expect(
          find.textContaining('Could not load the photos'),
          findsOneWidget,
        );
        expect(requested.where((request) => request.method != 'GET'), isEmpty);
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getKeys().where((key) => key.contains('_draft_')),
          isEmpty,
        );
        await tester.pumpWidget(const SizedBox());
      }, () => client);
    });
  }
}
