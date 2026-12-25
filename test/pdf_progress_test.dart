import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oruma_app/core/theme/app_theme.dart';
import 'package:oruma_app/models/patient_details.dart';
import 'package:oruma_app/screens/pdf_screen.dart';
import 'package:oruma_app/services/patient_pdf_generator.dart';
import 'package:oruma_app/services/pdf_jobs.dart';
import 'package:oruma_app/services/raster_pdf.dart';

/// A page with a PDF button, whose work is finished by the test.
class _Harness {
  _Harness(this.tester);

  final WidgetTester tester;
  final works = <Completer<Uint8List>>[];
  final opened = <Uint8List>[];
  late ValueChanged<double> onProgress;
  String content = 'v1';

  Future<void> pump() => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showPdf(
              context,
              PdfJobs.start(
                id: 'patient:p1',
                content: content,
                title: 'Patient report',
                fileName: 'report.pdf',
                work: (progress) {
                  onProgress = progress;
                  works.add(Completer());
                  return works.last.future;
                },
              ),
              open: (job) async => opened.add(job.bytes!),
              openLabel: 'Share',
            ),
            child: const Text('Make PDF'),
          ),
        ),
      ),
    ),
  );

  /// A progress bar without a value never settles, so frames are counted.
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapPdf() async {
    await tester.tap(find.text('Make PDF'));
    await settle();
  }

  Future<void> goBack() async {
    await tester.pageBack();
    await settle();
  }
}

void main() {
  setUp(PdfJobs.clear);

  testWidgets('shows progress and opens the file for whoever waits', (
    tester,
  ) async {
    final app = _Harness(tester);
    await app.pump();
    await app.tapPdf();
    expect(find.text('Generating PDF…'), findsOneWidget);

    app.onProgress(.456);
    await tester.pump();
    expect(find.text('Generating PDF… 45%'), findsOneWidget);
    expect(app.opened, isEmpty);

    app.works.single.complete(Uint8List(3));
    await app.settle();
    expect(find.text('PDF is ready'), findsOneWidget);
    expect(app.opened, hasLength(1));

    await tester.tap(find.text('Share'));
    expect(app.opened, hasLength(2));
  });

  testWidgets('going back keeps it running, and the same tap shows it', (
    tester,
  ) async {
    final app = _Harness(tester);
    await app.pump();
    await app.tapPdf();
    app.onProgress(.2);
    await app.goBack();
    expect(find.text('Make PDF'), findsOneWidget);

    app.onProgress(.6);
    await app.tapPdf();
    expect(find.text('Generating PDF… 60%'), findsOneWidget);
    await app.goBack();

    app.works.single.complete(Uint8List(3));
    await app.settle();
    expect(find.text('PDF is ready: Patient report'), findsOneWidget);
    expect(app.opened, isEmpty, reason: 'nothing pops up over other work');

    await app.tapPdf();
    expect(find.text('PDF is ready'), findsOneWidget);
    expect(app.works, hasLength(1), reason: 'it is not made twice');

    // Once it has been looked at, the next one is made from the latest data.
    await app.goBack();
    await app.tapPdf();
    expect(app.works, hasLength(2));
    expect(find.text('Generating PDF…'), findsOneWidget);
  });

  testWidgets('the message opens the finished PDF', (tester) async {
    final app = _Harness(tester);
    await app.pump();
    await app.tapPdf();
    await app.goBack();
    app.works.single.complete(Uint8List(3));
    await app.settle();

    await tester.tap(find.text('Open'));
    await app.settle();
    expect(find.text('PDF is ready'), findsOneWidget);
  });

  testWidgets('changed data never shows the earlier PDF', (tester) async {
    final app = _Harness(tester);
    await app.pump();
    await app.tapPdf();
    await app.goBack();

    app.content = 'v2';
    await app.pump();
    await app.tapPdf();
    expect(app.works, hasLength(2));

    app.works.first.complete(Uint8List(1));
    await app.settle();
    expect(find.text('Generating PDF…'), findsOneWidget);
    expect(app.opened, isEmpty);

    app.works.last.complete(Uint8List(2));
    await app.settle();
    expect(app.opened.single, hasLength(2));
  });

  testWidgets('a failure is explained and can be retried', (tester) async {
    final app = _Harness(tester);
    await app.pump();
    await app.tapPdf();
    app.works.single.completeError(Exception('No connection'));
    await app.settle();
    expect(find.text('Could not create the PDF'), findsOneWidget);
    expect(find.text('No connection'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    app.works.last.complete(Uint8List(3));
    await app.settle();
    expect(find.text('PDF is ready'), findsOneWidget);
    expect(app.opened, hasLength(1));
  });

  testWidgets('nothing is kept or announced after signing out', (tester) async {
    final app = _Harness(tester);
    await app.pump();
    await app.tapPdf();
    await app.goBack();
    PdfJobs.clear();
    app.works.single.complete(Uint8List(3));
    await app.settle();
    expect(find.byType(SnackBar), findsNothing);

    await app.tapPdf();
    expect(app.works, hasLength(2));
  });

  testWidgets('pages are exactly what was painted, across strips', (
    tester,
  ) async {
    const blue = 0x185FA5;
    final recorder = ui.PictureRecorder();
    // The left half of the page, from 100 to 1600.
    Canvas(recorder).drawRect(
      const Rect.fromLTRB(0, 100, 620, 1600),
      Paint()..color = const Color(0xFF000000 | blue),
    );
    final pdf = (await tester.runAsync(
      () => RasterPdf.build([recorder.endRecording()], scale: 1),
    ))!;

    final text = latin1.decode(pdf);
    expect(text, contains('/Width 1240'));
    expect(text, contains('/Height 1754'));
    final page = RegExp(
      '/Subtype/Image.*?stream\n(.*?)\nendstream',
      dotAll: true,
    ).firstMatch(text)!.group(1)!;
    final rgb = zlib.decode(latin1.encode(page));
    expect(rgb, hasLength(1240 * 1754 * 3));
    int pixel(int x, int y) {
      final i = (y * 1240 + x) * 3;
      return rgb[i] << 16 | rgb[i + 1] << 8 | rgb[i + 2];
    }

    for (final y in [100, 511, 512, 1023, 1024, 1535, 1536, 1599]) {
      expect(pixel(10, y), blue, reason: 'left at $y');
      expect(pixel(1000, y), 0xFFFFFF, reason: 'right at $y');
    }
    expect(pixel(10, 99), 0xFFFFFF);
    expect(pixel(10, 1600), 0xFFFFFF);
  });

  testWidgets('a long patient report does not hold up the app', (tester) async {
    final details = PatientDetails.fromJson({
      'patient': {'_id': 'p1', 'name': 'Example', 'age': 80},
      'homeVisits': [
        for (var i = 0; i < 60; i++)
          {'_id': 'v$i', 'visitDate': '2026-10-01', 'notes': 'Regular visit'},
      ],
    });
    final progress = <double>[];
    await tester.runAsync(() async {
      final clock = Stopwatch()..start();
      var last = 0;
      var longest = 0;
      void beat([Timer? _]) {
        final now = clock.elapsedMilliseconds;
        if (now - last > longest) longest = now - last;
        last = now;
      }

      final timer = Timer.periodic(const Duration(milliseconds: 1), beat);
      await PatientPdfGenerator.generate(details, onProgress: progress.add);
      beat();
      timer.cancel();
      // It was seconds when pages were compressed on this thread.
      expect(longest, lessThan(250));
    });
    expect(progress, orderedEquals([...progress]..sort()));
    expect(progress.last, 1);
  });
}
