import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oruma_app/features/visit_assessment/data/visit_assessment_pdf_generator.dart';
import 'package:oruma_app/features/visit_assessment/data/visit_assessment_service.dart';
import 'package:oruma_app/features/visit_assessment/domain/visit_assessment.dart';
import 'package:oruma_app/services/patient_details_service.dart';

const _photo = 'data:image/jpeg;base64,QUJD';

Map<String, dynamic> _assessment(Map<String, dynamic> skin) => {
  '_id': 'a1',
  'patientId': {'_id': 'p1', 'name': 'Test Patient', 'age': 80},
  'homeVisitId': 'v1',
  'status': 'submitted',
  'isComplete': true,
  'visitDate': '2026-12-01',
  'nurseName': 'Test Nurse',
  'vitals': {'pulse': 80},
  'physicalExam': {
    'skin': {'status': 'abnormal', 'notes': 'Left heel', ...skin},
  },
};

final _full = _assessment({
  'images': [_photo, _photo],
});
final _light = _assessment({'imageCount': 2});

Future<Uint8List> _pdf(
  WidgetTester tester,
  Map<String, dynamic> json, {
  required bool isMalayalam,
}) async => (await tester.runAsync(
  () => VisitAssessmentPdfGenerator.generate(
    VisitAssessment.fromJson(json),
    isMalayalam: isMalayalam,
  ),
))!;

/// The rendered pages, without the document ID and dates that always differ.
List<String> _pages(Uint8List pdf) => [
  for (final match in RegExp(
    '/Subtype/Image.*?stream\n(.*?)\nendstream',
    dotAll: true,
  ).allMatches(latin1.decode(pdf)))
    match.group(1)!,
];

void main() {
  FlutterSecureStorage.setMockInitialValues({});

  // ApiService keeps the first client it creates, so all tests share this one.
  final requested = <http.Request>[];
  late Object response;
  final client = MockClient((request) async {
    requested.add(request);
    return http.Response(jsonEncode(response), 200);
  });
  setUp(requested.clear);

  test('patient details are requested light and keep photo counts', () async {
    response = {
      'patient': {'_id': 'p1', 'name': 'Test Patient', 'age': 80},
      'visitAssessments': [_light],
    };

    await http.runWithClient(() async {
      final details = await PatientDetailsService.getPatientDetails('p1');
      final skin = details.visitAssessments.single.physicalExam['skin']!;
      expect(skin.images, isEmpty);
      expect(skin.imageCount, 2);
      expect(skin.notes, 'Left heel');
      expect(details.visitAssessments.single.vitals.pulse, 80);
    }, () => client);

    final url = requested.single.url;
    expect(url.path, endsWith('/v2/patients/p1/details'));
    expect(url.queryParameters, {'view': 'light'});
  });

  test('a full response from an older server still counts its photos', () {
    final skin = VisitAssessment.fromJson(_full).physicalExam['skin']!;
    expect(skin.images, hasLength(2));
    expect(skin.imageCount, 2);
    expect(skin.copyWith(images: [_photo]).imageCount, 1);
  });

  testWidgets('the PDF is the same from a light and a full assessment', (
    tester,
  ) async {
    for (final isMalayalam in [false, true]) {
      final full = _pages(await _pdf(tester, _full, isMalayalam: isMalayalam));
      final light = _pages(
        await _pdf(tester, _light, isMalayalam: isMalayalam),
      );
      final none = _pages(
        await _pdf(tester, _assessment({}), isMalayalam: isMalayalam),
      );
      expect(full, hasLength(2));
      expect(light, equals(full));
      expect(none, isNot(equals(full)), reason: 'photo count is printed');
    }
  });

  test('a light assessment cannot overwrite the stored photos', () async {
    response = _full;
    final light = VisitAssessment.fromJson(_light);
    final edited = light.copyWith(
      physicalExam: {
        ...light.physicalExam,
        'skin': light.physicalExam['skin']!.copyWith(notes: 'Healed'),
      },
    );

    await http.runWithClient(() async {
      for (final save in [
        VisitAssessmentService.saveDraft,
        VisitAssessmentService.submit,
      ]) {
        await expectLater(save(edited), throwsStateError);
      }
      expect(requested, isEmpty);
      await VisitAssessmentService.saveDraft(VisitAssessment.fromJson(_full));
      expect(requested, hasLength(1));
    }, () => client);
  });
}
