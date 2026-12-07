import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oruma_app/widgets/searchable_dropdown_field.dart';

void main() {
  testWidgets(
    'SearchableDropdownField shows create action when empty and returns created item',
    (tester) async {
      String? selectedValue;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SearchableDropdownField<String>(
              value: selectedValue,
              items: const [],
              itemLabel: (item) => item,
              dialogTitle: 'Select ward',
              searchHintText: 'Search ward name or number',
              emptyText: 'No wards configured',
              hintText: 'No wards configured — tap to create',
              decoration: const InputDecoration(labelText: 'Ward'),
              createOptionLabel: (query) =>
                  query.isEmpty ? 'Create ward' : 'Create "$query"',
              onCreateOption: (query) async => 'ward-1',
              onChanged: (value) => selectedValue = value,
            ),
          ),
        ),
      );

      await tester.tap(find.text('No wards configured — tap to create'));
      await tester.pumpAndSettle();

      expect(find.text('Select ward'), findsOneWidget);
      expect(find.text('Create ward'), findsOneWidget);

      await tester.tap(find.text('Create ward'));
      await tester.pumpAndSettle();

      expect(selectedValue, 'ward-1');
    },
  );

  testWidgets(
    'SearchableDropdownField hides create action when onCreateOption is null',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SearchableDropdownField<String>(
              value: null,
              items: const ['Ward 1'],
              itemLabel: (item) => item,
              dialogTitle: 'Select ward',
              searchHintText: 'Search ward name or number',
              emptyText: 'No matching wards',
              decoration: const InputDecoration(labelText: 'Ward'),
              onChanged: (_) {},
            ),
          ),
        ),
      );

      await tester.tap(find.text('Ward'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Ward 99');
      await tester.pumpAndSettle();

      expect(find.text('No matching wards'), findsOneWidget);
      expect(find.byIcon(Icons.add), findsNothing);
    },
  );
}
