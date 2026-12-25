import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oruma_app/services/patient_details_service.dart';

/// A patient whose assessments each carry one embedded photo.
Map<String, dynamic> _details({required int assessments}) => {
  'patient': {'_id': 'p1', 'name': 'മമ്മു', 'age': 85},
  'homeVisits': [
    {'id': 'v1', 'visitDate': '2026-12-01', 'patientName': 'മമ്മു'},
  ],
  'visitAssessments': [
    for (var i = 0; i < assessments; i++)
      {
        '_id': 'a$i',
        'status': 'submitted',
        'visitDate': '2026-12-01',
        'physicalExam': {
          'skin': {
            'images': ['data:image/jpeg;base64,${'QUJD' * 75000}'],
          },
        },
      },
  ],
};

void main() {
  FlutterSecureStorage.setMockInitialValues({});
  late List<int> body;
  final client = MockClient(
    (_) async => http.Response.bytes(
      body,
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    ),
  );

  test('small and photo-heavy patient details load the same way', () async {
    await http.runWithClient(() async {
      for (final count in [0, 3]) {
        body = utf8.encode(jsonEncode(_details(assessments: count)));
        final details = await PatientDetailsService.getPatientDetails('p1');
        expect(details.patient.name, 'മമ്മു');
        expect(details.homeVisits, hasLength(1));
        expect(details.visitAssessments, hasLength(count));
        for (final assessment in details.visitAssessments) {
          expect(
            assessment.physicalExam['skin']!.images.single.length,
            greaterThan(300000),
          );
        }
      }
    }, () => client);
  });

  test('a malformed large response is reported as an error', () async {
    body = utf8.encode('{"patient": "${'x' * 200000}');
    await http.runWithClient(
      () => expectLater(
        PatientDetailsService.getPatientDetails('p1'),
        throwsA(isA<Exception>()),
      ),
      () => client,
    );
  });
}
