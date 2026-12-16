import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oruma_app/services/auth_service.dart';
import 'package:oruma_app/services/home_visit_service.dart';
import 'package:oruma_app/services/patient_service.dart';
import 'package:oruma_app/services/medicine_service.dart';
import 'package:oruma_app/services/equipment_supply_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('restored session, summary, paged reads and legacy responses', () async {
    FlutterSecureStorage.setMockInitialValues({
      'auth_token': 'test',
      'auth_unit_id': 'unit',
    });
    SharedPreferences.setMockInitialValues({});
    final requests = <Uri>[];
    final client = MockClient((request) async {
      final uri = request.url;
      requests.add(uri);
      final query = uri.queryParameters;
      final Object data = switch (uri.path) {
        '/api/auth/me' => {
          'role': 'admin',
          'unitId': 'unit',
          'featurePermissions': {
            'enabledFeatureIds': ['patients'],
          },
        },
        '/api/patients' when query['view'] == 'summary' => {
          'aliveCount': 33,
          'newAliveCount': 5,
        },
        '/api/patients' when query['term'] == 'legacy' => {
          'patients': [
            {'id': 'a', 'name': 'Legacy'},
            {'id': 'b', 'name': 'Other'},
          ],
        },
        '/api/patients' => {
          'patients': [
            {'id': '1', 'name': 'Test'},
          ],
          'hasMore': true,
        },
        '/api/home-visits' when query['view'] == 'dateCounts' => {
          'dates': [
            {'_id': '2026-01-02', 'count': 7},
          ],
        },
        '/api/home-visits' => {
          'items': [
            {
              'patient': {'id': 'patient'},
              'visitDate': '2026-01-02',
            },
          ],
          'total': 1,
        },
        '/api/v2/medicines' => {
          'items': [
            {'id': 'one', 'name': 'Example'},
          ],
          'hasMore': true,
        },
        '/api/equipment-supplies/active' => {
          'items': [
            {'id': 'two', 'equipmentName': 'Bed'},
          ],
          'total': 42,
          'hasMore': true,
        },
        _ => throw StateError('Unexpected request'),
      };
      return http.Response(jsonEncode(data), 200);
    });
    await http.runWithClient(() async {
      final auth = AuthService();
      await auth.init();
      await auth.bootstrapProfile();
      expect(requests.map((uri) => uri.path), ['/api/auth/me']);
      await auth.fetchUserProfile();
      expect(requests.length, 2);
      final counts = await PatientService.homeCounts();
      expect(counts, (alive: 33, newAlive: 5));
      expect(await HomeVisitService.dateCounts(), {'2026-01-02': 7});
      final calendar = await HomeVisitService.calendar(
        DateTime(2025, 12, 25),
        DateTime(2026, 1, 7),
      );
      expect(calendar.single.patientId, 'patient');
      expect(requests.last.queryParameters['end'], '2026-01-08');
      final page = await PatientService.page(
        filter: 'alive',
        view: 'list',
        offset: 25,
        term: 'A + B',
        currentWardIds: ['w1', 'w2'],
      );
      expect(page.hasMore, isTrue);
      expect(page.counts, isNull);
      expect(requests.last.queryParameters, containsPair('term', 'A + B'));
      expect(requests.last.queryParameters, containsPair('offset', '25'));
      expect(
        requests.last.queryParameters,
        containsPair('currentWardIds', 'w1,w2'),
      );
      final legacy = await PatientService.page(
        filter: 'alive',
        view: 'picker',
        term: 'legacy',
      );
      expect(legacy.hasMore, isFalse);
      expect(legacy.patients.single.id, 'a');
      final medicines = await MedicineService.page(search: 'example');
      expect(medicines.items.single.name, 'Example');
      final active = await EquipmentSupplyService.page(
        active: true,
        offset: 0,
        search: '',
      );
      expect(active.total, 42);
      expect(active.items.single.equipmentName, 'Bed');
    }, () => client);
  });
}
