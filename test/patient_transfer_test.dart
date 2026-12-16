import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oruma_app/models/patient.dart';
import 'package:oruma_app/shared/widgets/app_widgets.dart';
import 'package:oruma_app/patient_transfer_form_page.dart';

void main() {
  testWidgets(
    'ward choices follow local body and transfer saves the edited address',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final patient = Patient.fromJson({
        '_id': 'patient',
        'name': 'Example',
        'address': 'Old address',
        'village': 'North',
        'ward': '1',
        'currentWardId': 'old',
      });
      Map<String, dynamic>? saved;
      final client = MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'wards': [
                {'id': 'old', 'name': 'Ward 1', 'localBody': 'North'},
                {'id': 'north', 'name': 'Ward 2', 'localBody': 'North'},
                {'id': 'south', 'name': 'Ward 3', 'localBody': 'South'},
              ],
            }),
            200,
          );
        }
        expect(request.url.path, endsWith('/wards/patients/patient/transfer'));
        saved = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({'_id': 'patient', 'address': saved!['address']}),
          200,
        );
      });

      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(home: PatientTransferFormPage(patient: patient)),
        );
        await tester.pumpAndSettle();
        expect(find.text('CURRENT LOCATION'), findsOneWidget);
        expect(find.text('North'), findsOneWidget);
        expect(find.text('1'), findsOneWidget);
        expect(find.text('Old address'), findsOneWidget);

        await tester.ensureVisible(find.text('Destination local body'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Select local body'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('South'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Destination ward'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Select ward'));
        await tester.pumpAndSettle();
        expect(find.text('Ward 2'), findsNothing);
        await tester.tap(find.text('Ward 3'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'New address');
        await tester.tap(
          find.widgetWithText(AppPrimaryButton, 'Transfer patient'),
        );
        await tester.pumpAndSettle();
        expect(saved, {
          'toWardId': 'south',
          'localBody': 'South',
          'address': 'New address',
        });
      }, () => client);
    },
  );
}
