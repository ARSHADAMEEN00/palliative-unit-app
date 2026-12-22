import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oruma_app/shared/widgets/app_feedback.dart';
import 'package:oruma_app/shared/widgets/buttons/app_buttons.dart';
import 'package:oruma_app/shared/widgets/loaders/app_skeleton.dart';
import 'package:oruma_app/widgets/reveal_action_fab.dart';
import 'package:oruma_app/widgets/module_switch_tabs.dart';

void main() {
  Widget host(Widget child, {bool reduced = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: Scaffold(body: Center(child: child)),
    ),
  );

  testWidgets('loading blocks taps immediately and restores one callback', (
    tester,
  ) async {
    var calls = 0;
    Widget button(bool busy) => host(
      AppPrimaryButton(label: 'Save', loading: busy, onPressed: () => calls++),
    );
    await tester.pumpWidget(button(false));
    await tester.pumpWidget(button(true));
    await tester.tap(find.byType(FilledButton));
    expect(calls, 0);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpWidget(button(false));
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('search can receive input during reveal and closes immediately', (
    tester,
  ) async {
    final queries = <String>[];
    await tester.pumpWidget(
      host(
        SearchReveal(child: TextField(autofocus: true, onChanged: queries.add)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 60));
    await tester.enterText(find.byType(TextField), 'abc');
    await tester.pumpWidget(host(const Text('Patients')));
    expect(find.byType(TextField), findsNothing);
    expect(queries, ['abc']);
  });

  testWidgets(
    'reduced motion leaves no repeating skeleton or search animation',
    (tester) async {
      await tester.pumpWidget(
        host(
          const Column(
            children: [
              AppSkeletonBox(width: 100, height: 20),
              SearchReveal(child: Text('Search')),
            ],
          ),
          reduced: true,
        ),
      );
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets('add still requires a reveal tap before acting', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      host(
        RevealActionFab(
          label: 'Add Patient',
          icon: Icons.person_add,
          onPressed: () => calls++,
        ),
      ),
    );
    await tester.tap(find.byType(RevealActionFab));
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.tap(find.byType(RevealActionFab));
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets('only the inactive module triggers navigation', (tester) async {
    final selected = <int>[];
    await tester.pumpWidget(
      host(
        ModuleSwitchTabs(
          labels: const ['Supplies', 'Equipment'],
          icons: const [Icons.list, Icons.folder],
          selectedIndex: 0,
          color: Colors.green,
          onSelected: selected.add,
        ),
      ),
    );
    await tester.tap(find.text('Supplies'));
    await tester.tap(find.text('Equipment'));
    expect(selected, [1]);
  });

  testWidgets('toggle responds once per tap even mid-animation', (
    tester,
  ) async {
    final values = <bool>[];
    Widget toggle(bool value) => host(
      ToggleFeedback(
        value: value,
        child: Switch(value: value, onChanged: values.add),
      ),
    );
    await tester.pumpWidget(toggle(false));
    await tester.tap(find.byType(Switch));
    await tester.pumpWidget(toggle(true));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byType(Switch));
    expect(values, [true, false]);
  });

  testWidgets('selection collapses without retaining the removed action', (
    tester,
  ) async {
    Widget selection(bool visible) => host(
      SelectionSize(
        child: SizedBox(
          height: visible ? 100 : 20,
          width: 120,
          child: visible
              ? TextButton(onPressed: () {}, child: const Text('Remove'))
              : null,
        ),
      ),
    );
    await tester.pumpWidget(selection(true));
    await tester.pumpWidget(selection(false));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('Remove'), findsNothing);
    expect(tester.getSize(find.byType(SelectionSize)).height, greaterThan(20));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(SelectionSize)).height, 20);
  });

  testWidgets('success notices keep native queue order', (tester) async {
    await tester.pumpWidget(host(const SizedBox()));
    final messenger = tester.state<ScaffoldMessengerState>(
      find.byType(ScaffoldMessenger),
    );
    messenger.showSnackBar(const SnackBar(content: SuccessNotice('First')));
    messenger.showSnackBar(const SnackBar(content: SuccessNotice('Second')));
    await tester.pumpAndSettle();
    expect(find.text('First'), findsOneWidget);
    expect(find.text('Second'), findsNothing);
    messenger.hideCurrentSnackBar();
    await tester.pumpAndSettle();
    expect(find.text('Second'), findsOneWidget);
    expect(find.text('First'), findsNothing);
  });

  testWidgets('reduced motion skips menu, picker and success animation', (
    tester,
  ) async {
    await tester.pumpWidget(host(const SuccessNotice('Saved'), reduced: true));
    final context = tester.element(find.byType(SuccessNotice));
    expect(menuMotion(context), AnimationStyle.noAnimation);
    expect(pickerMotion(context), AnimationStyle.noAnimation);
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
  });
}
