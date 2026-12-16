import 'package:flutter/material.dart';
import '../models/patient.dart';
import '../services/patient_service.dart';

/// Each autocomplete owns its request sequence. A newer edit supersedes a pending search.
class PatientLookup {
  PatientLookup({required this.filter, this.view = 'picker'});
  final String filter;
  final String view;
  int _generation = 0;

  void cancel() {
    _generation++;
  }

  Future<Iterable<Patient>> search(
    BuildContext context,
    TextEditingValue value,
  ) async {
    final generation = ++_generation;
    final term = value.text.trim();
    if (term.isEmpty && view == 'picker') return const [];
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!context.mounted || generation != _generation) return const [];
    try {
      final page = await PatientService.page(
        view: view,
        filter: filter,
        term: term,
      );
      if (!context.mounted || generation != _generation) return const [];
      return PatientOptions(page.patients, page.hasMore, term, filter, view);
    } catch (_) {
      if (context.mounted && generation == _generation) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Patient search failed. Please try again.'),
          ),
        );
      }
      return const [];
    }
  }
}

class PatientOptions extends Iterable<Patient> {
  PatientOptions(this.rows, this.hasMore, this.term, this.filter, this.view);
  final List<Patient> rows;
  bool hasMore;
  final String term;
  final String filter;
  final String view;
  @override
  Iterator<Patient> get iterator => rows.iterator;
  @override
  int get length => rows.length;
  @override
  Patient elementAt(int index) => rows[index];
}

class PatientOptionsList extends StatefulWidget {
  const PatientOptionsList({
    super.key,
    required this.options,
    required this.itemBuilder,
    this.padding = EdgeInsets.zero,
    this.separatorBuilder,
  });
  final Iterable<Patient> options;
  final IndexedWidgetBuilder itemBuilder;
  final IndexedWidgetBuilder? separatorBuilder;
  final EdgeInsetsGeometry padding;

  @override
  State<PatientOptionsList> createState() => _PatientOptionsListState();
}

class _PatientOptionsListState extends State<PatientOptionsList> {
  PatientOptions? _loading;
  Future<void> _more(PatientOptions options) async {
    setState(() => _loading = options);
    try {
      final page = await PatientService.page(
        filter: options.filter,
        view: options.view,
        term: options.term,
        offset: options.length,
      );
      if (!mounted || widget.options != options) return;
      options.rows.addAll(page.patients);
      options.hasMore = page.hasMore;
    } catch (_) {
      if (mounted && widget.options == options) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not load more patients. Please retry.'),
          ),
        );
      }
    } finally {
      if (mounted && _loading == options) setState(() => _loading = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = widget.options;
    return ListView.separated(
      key: ObjectKey(options),
      shrinkWrap: true,
      padding: widget.padding,
      itemCount:
          options.length +
          (options is PatientOptions && options.hasMore ? 1 : 0),
      separatorBuilder:
          widget.separatorBuilder ?? (_, _) => const SizedBox.shrink(),
      itemBuilder: (context, index) {
        if (index < options.length) return widget.itemBuilder(context, index);
        return TextButton(
          onPressed: _loading == options
              ? null
              : () => _more(options as PatientOptions),
          child: Text(_loading == options ? 'Loading…' : 'Load more patients'),
        );
      },
    );
  }
}

AutocompleteOptionsViewBuilder<Patient> patientOptionsView(
  String Function(Patient) label,
) =>
    (context, select, options) => Align(
      alignment: Alignment.topLeft,
      child: Material(
        elevation: 4,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 200),
          child: PatientOptionsList(
            options: options,
            itemBuilder: (context, index) {
              final patient = options.elementAt(index);
              return ListTile(
                title: Text(label(patient)),
                onTap: () => select(patient),
              );
            },
          ),
        ),
      ),
    );
