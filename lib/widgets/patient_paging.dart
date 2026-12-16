import 'dart:async';
import 'package:flutter/material.dart';
import '../models/patient.dart';
import '../services/patient_service.dart';

mixin PatientPaging<T extends StatefulWidget> on State<T> {
  Timer? _debounce;
  int _generation = 0;
  int _offset = 0;
  bool _more = false;
  bool _appending = false;
  bool get hasMorePatients => _more;

  void schedulePatients(Future<void> Function() refresh) {
    _generation++;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), refresh);
  }

  Future<void> loadPatientPage({
    required bool append,
    bool includeCounts = true,
    required String term,
    required String filter,
    required String view,
    String? village,
    String? ward,
    List<String>? currentWardIds,
    required void Function() onStart,
    required void Function(List<Patient>, PatientCounts?) onSuccess,
    required void Function(Object) onError,
  }) async {
    if (append && (_appending || !_more || _debounce?.isActive == true)) return;
    _debounce?.cancel();
    final generation = ++_generation;
    setState(() {
      _appending = append;
      if (!append) {
        _offset = 0;
        _more = false;
        onStart();
      }
    });
    try {
      final page = await PatientService.page(
        filter: filter,
        includeCounts: includeCounts,
        view: view,
        term: term,
        offset: _offset,
        village: village,
        ward: ward,
        currentWardIds: currentWardIds,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _more = page.hasMore;
        _offset += page.patients.length;
        _appending = false;
        onSuccess(page.patients, page.counts);
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _appending = false;
        if (!append) onError(error);
      });
      if (append) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not load more patients. Please try again.'),
          ),
        );
      }
    }
  }

  Widget morePatients(VoidCallback load) => TextButton(
    onPressed: _appending ? null : load,
    child: Text(_appending ? 'Loading…' : 'Load more patients'),
  );

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}
