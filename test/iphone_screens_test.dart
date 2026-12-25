import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oruma_app/config_page.dart';
import 'package:oruma_app/core/theme/app_theme.dart';
import 'package:oruma_app/main.dart';
import 'package:oruma_app/medicine_supply_page.dart';
import 'package:oruma_app/models/patient.dart';
import 'package:oruma_app/patient_details_page.dart';
import 'package:oruma_app/services/app_cache.dart';
import 'package:oruma_app/services/auth_service.dart';
import 'package:oruma_app/widgets/keyboard_dismisser.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _statusBar = 59.0;
const _keyboard = 336.0;

class _AdminAuth extends AuthService {
  @override
  bool get isAdmin => true;
  @override
  bool get canEdit => true;
  @override
  bool get canDelete => true;
}

/// iPhone 15/16: a tall status bar, and a home indicator below the content.
void _useIPhone(WidgetTester tester) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(393 * 3, 852 * 3);
  tester.view.padding = const FakeViewPadding(top: _statusBar * 3, bottom: 102);
  tester.view.viewPadding = tester.view.padding;
  addTearDown(tester.view.reset);
}

void _setKeyboard(WidgetTester tester, {required bool open}) {
  tester.view.viewInsets = FakeViewPadding(bottom: open ? _keyboard * 3 : 0);
}

Widget _app(Widget home) => ChangeNotifierProvider<AuthService>(
  create: (_) => _AdminAuth(),
  child: MaterialApp(
    theme: AppTheme.light(),
    builder: (_, child) => KeyboardDismisser(child: child!),
    home: home,
  ),
);

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

final _api = MockClient((request) async {
  final path = request.url.path;
  if (path.endsWith('/config')) {
    return _json({
      'diseases': ['CA', 'CAD', 'CKD', 'CLD', 'COPD', 'CVA', 'HTN DM'],
      'plans': ['1/1', '1/2', '1/4', '1/8'],
    });
  }
  if (path.endsWith('/wards')) return _json({'wards': <Object>[]});
  if (path.endsWith('/v2/medicines')) {
    return _json({
      'items': [
        {
          'id': 'm1',
          'name': 'Paracetamol',
          'code': 'P1',
          'qty': 5,
          'qtyUnit': 'tab',
          'batches': [
            {
              'id': 'b1',
              'batchNumber': '20/26',
              'quantity': 5,
              'qtyUnit': 'tab',
              'expiryDate': '2027-12-31',
            },
          ],
        },
      ],
      'hasMore': false,
    });
  }
  return http.Response('{"error":"not mocked"}', 404);
});

Patient _patient({List<String> disease = const ['OLD AGE']}) =>
    Patient.fromJson({
      '_id': 'p1',
      'name': 'Example',
      'registerId': '02/26',
      'gender': 'Male',
      'age': 85,
      'currentWardId': {'_id': 'w1', 'name': 'Ward 1', 'localBody': 'North'},
      'disease': disease,
    });

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    AppCache.clear();
  });

  group('patient details', () {
    // Cards of different heights must all leave the same small gap.
    for (final disease in [
      <String>[],
      ['OLD AGE'],
      ['DIABETIC FOOT', 'CHRONIC KIDNEY DISEASE', 'HYPERTENSION', 'COPD'],
    ]) {
      testWidgets('tabs sit just below the card (${disease.length} diseases)', (
        tester,
      ) async {
        _useIPhone(tester);
        await http.runWithClient(() async {
          await tester.pumpWidget(
            _app(PatientDetailsPage(patient: _patient(disease: disease))),
          );
          await tester.pumpAndSettle();
        }, () => _api);

        final card = tester.getRect(
          find
              .ancestor(
                of: find.text('ID 02/26  •  Male  •  85 years'),
                matching: find.byType(Container),
              )
              .first,
        );
        final tabs = tester.getRect(
          find
              .ancestor(
                of: find.byType(TabBar),
                matching: find.byType(Container),
              )
              .first,
        );
        expect(card.top, greaterThanOrEqualTo(_statusBar + kToolbarHeight));
        expect(tabs.top - card.bottom, inInclusiveRange(0, 16));
      });
    }

    testWidgets('header collapses to the compact summary on scroll', (
      tester,
    ) async {
      _useIPhone(tester);
      await http.runWithClient(() async {
        await tester.pumpWidget(_app(PatientDetailsPage(patient: _patient())));
        await tester.pumpAndSettle();
      }, () => _api);

      double opacityOf(Finder text) => tester
          .widget<Opacity>(
            find.ancestor(of: text, matching: find.byType(Opacity)).first,
          )
          .opacity;

      expect(opacityOf(find.text('Patient Details')), 1);
      expect(opacityOf(find.text('ID 02/26')), 0);

      await tester.drag(find.byType(NestedScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();

      expect(opacityOf(find.text('Patient Details')), 0);
      expect(opacityOf(find.text('ID 02/26')), 1);
      // The pinned bar is one toolbar tall, so the tabs stop right below it.
      expect(
        tester.getRect(find.byType(TabBar)).top,
        closeTo(_statusBar + kToolbarHeight, 12),
      );
    });
  });

  for (final (row, hint) in [
    ('Diseases catalog', 'Add disease'),
    ('Care plans', 'Add care plan'),
  ]) {
    testWidgets('$row: Add button lines up with its field', (tester) async {
      _useIPhone(tester);
      await http.runWithClient(() async {
        await tester.pumpWidget(
          _app(const ConfigPage(mode: ConfigPageMode.settings)),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text(row),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text(row));
        await tester.pumpAndSettle();
        await tester.tap(find.text(row));
        await tester.pumpAndSettle();
      }, () => _api);

      // The drawn outline, which can be smaller than the widget around it.
      final field = tester.getRect(
        find.descendant(
          of: find.widgetWithText(TextField, hint),
          matching: find.byWidgetPredicate(
            (widget) => widget.runtimeType.toString() == '_BorderContainer',
          ),
        ),
      );
      final button = tester.getRect(find.widgetWithText(FilledButton, 'Add'));
      expect(button.height, field.height);
      expect(button.height, lessThanOrEqualTo(36));
      expect(button.center.dy, field.center.dy);
      expect(button.left - field.right, 8);
    });
  }

  testWidgets('New Supply: Done closes the number pad and reveals Save', (
    tester,
  ) async {
    _useIPhone(tester);
    await http.runWithClient(() async {
      await tester.pumpWidget(_app(const MedicineSupplyPage()));
      await tester.pumpAndSettle();

      final medicine = find.widgetWithText(TextFormField, 'Medicine');
      await tester.ensureVisible(medicine);
      await tester.enterText(medicine, 'Para');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Paracetamol'));
      await tester.pumpAndSettle();
    }, () => _api);

    final quantity = find.widgetWithText(TextFormField, 'Qty');
    await tester.ensureVisible(quantity);
    await tester.showKeyboard(quantity);
    _setKeyboard(tester, open: true);
    await tester.pumpAndSettle();
    await tester.enterText(quantity, '3');
    await tester.pumpAndSettle();

    final save = find.text('Save Supply Record');
    const keyboardTop = 852 - _keyboard;
    expect(tester.getRect(save).top, greaterThan(keyboardTop));

    final done = find.widgetWithText(TextButton, 'Done');
    expect(tester.getRect(done).bottom, keyboardTop);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(done);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);

    _setKeyboard(tester, open: false);
    await tester.pumpAndSettle();
    expect(done, findsNothing);
    expect(find.text('Total quantity: 3'), findsOneWidget);
    expect(save.hitTestable(), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('the real app shows Done on the login screen too', (
    tester,
  ) async {
    _useIPhone(tester);
    // The square test font is far wider than the real one.
    tester.view.physicalSize = const Size(600 * 3, 852 * 3);
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthService>(
        create: (_) => AuthService(),
        child: const MyApp(),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Done'), findsNothing);
    _setKeyboard(tester, open: true);
    await tester.pump();
    expect(find.text('Done'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  group('keyboard dismisser', () {
    Widget form({VoidCallback? onPressed}) => _app(
      Scaffold(
        body: Column(
          children: [
            const SizedBox(height: 80),
            const TextField(),
            ElevatedButton(onPressed: onPressed, child: const Text('Press')),
            const Expanded(child: SizedBox.expand(key: Key('empty'))),
          ],
        ),
      ),
    );

    Future<void> openKeyboard(WidgetTester tester) async {
      _useIPhone(tester);
      await tester.showKeyboard(find.byType(TextField));
      _setKeyboard(tester, open: true);
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
    }

    testWidgets('an empty tap closes the keyboard, a button tap does not', (
      tester,
    ) async {
      var presses = 0;
      await tester.pumpWidget(form(onPressed: () => presses++));
      await openKeyboard(tester);

      await tester.tap(find.text('Press'));
      await tester.pumpAndSettle();
      expect(presses, 1);
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.tap(find.byKey(const Key('empty')), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
    }, variant: TargetPlatformVariant.mobile());

    testWidgets('screens lay out above the Done bar only on iOS', (
      tester,
    ) async {
      await tester.pumpWidget(form());
      await openKeyboard(tester);

      final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
      expect(find.text('Done'), isIOS ? findsOneWidget : findsNothing);
      expect(
        tester.getRect(find.byKey(const Key('empty'))).bottom,
        852 - _keyboard - (isIOS ? KeyboardDismisser.barHeight : 0),
      );
    }, variant: TargetPlatformVariant.mobile());
  });
}
