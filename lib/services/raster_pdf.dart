import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
// The only way to declare the size of an image that is already compressed.
// ignore: implementation_imports
import 'package:pdf/src/pdf/format/num.dart';

/// Makes a PDF of pages painted with Flutter's own text, because the pdf
/// package cannot shape Malayalam.
///
/// The thread that draws the app only records the pages. Their pixels are drawn
/// a strip at a time and compressed in the background, so the app stays usable.
class RasterPdf {
  const RasterPdf._();

  /// The A4 page, at 150 DPI, that pages are painted on.
  static const pageSize = ui.Size(1240, 1754);

  static const _stripHeight = 512;

  /// Takes over [pages] and disposes them. [scale] 2 prints at 300 DPI.
  static Future<Uint8List> build(
    List<ui.Picture> pages, {
    required double scale,
    String? title,
    ValueChanged<double>? onProgress,
  }) async {
    final width = (pageSize.width * scale).round();
    final height = (pageSize.height * scale).round();
    final stripCount = (height / _stripHeight).ceil();
    final compressed = <Uint8List>[];
    try {
      for (final page in pages) {
        final strips = <Uint8List>[];
        for (var top = 0; top < height; top += _stripHeight) {
          strips.add(
            await _drawStrip(
              page,
              scale: scale,
              width: width,
              top: top,
              height: math.min(_stripHeight, height - top),
            ),
          );
          onProgress?.call(
            (compressed.length + strips.length / (stripCount + 1)) /
                pages.length,
          );
        }
        compressed.add(await compute(_compress, strips));
        onProgress?.call(compressed.length / pages.length);
      }
    } finally {
      for (final page in pages) {
        page.dispose();
      }
    }
    return compute(_assemble, (
      pages: compressed,
      width: width,
      height: height,
      title: title,
    ));
  }

  static Future<Uint8List> _drawStrip(
    ui.Picture page, {
    required double scale,
    required int width,
    required int top,
    required int height,
  }) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src)
      ..translate(0, -top.toDouble())
      ..scale(scale)
      ..drawPicture(page);
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final data = await image.toByteData();
    image.dispose();
    picture.dispose();
    return Uint8List.sublistView(data!);
  }

  /// Drops the alpha channel and compresses without loss, which is many times
  /// faster in Dart than JPEG and keeps small text sharp.
  static Uint8List _compress(List<Uint8List> strips) {
    final pixels = strips.fold(0, (sum, strip) => sum + strip.length) ~/ 4;
    final rgb = Uint8List(pixels * 3);
    var out = 0;
    for (final strip in strips) {
      for (var i = 0; i < strip.length; i += 4) {
        rgb[out++] = strip[i];
        rgb[out++] = strip[i + 1];
        rgb[out++] = strip[i + 2];
      }
    }
    return Uint8List.fromList(PdfDocument().settings.deflate!(rgb));
  }

  static Future<Uint8List> _assemble(
    ({List<Uint8List> pages, int width, int height, String? title}) file,
  ) {
    final document = PdfDocument(version: PdfVersion.pdf_1_4);
    if (file.title != null) {
      PdfInfo(document, title: file.title, creator: 'Palliative App');
    }
    const a4 = PdfPageFormat.a4;
    for (final page in file.pages) {
      final image =
          PdfImage(
              document,
              image: Uint8List(0),
              width: 0,
              height: 0,
              alpha: false,
            )
            ..params['/Width'] = PdfNum(file.width)
            ..params['/Height'] = PdfNum(file.height)
            ..params['/Filter'] = const PdfName('/FlateDecode')
            ..buf.putBytes(page);
      PdfPage(
        document,
        pageFormat: a4,
      ).getGraphics().drawImage(image, 0, 0, a4.width, a4.height);
    }
    return document.save();
  }
}

/// Lets the app draw a frame whenever work on its thread has run for a while.
class FramePacer {
  final _clock = Stopwatch()..start();

  Future<void> breathe() async {
    if (_clock.elapsedMilliseconds < 6) return;
    await Future<void>.delayed(Duration.zero);
    _clock.reset();
  }
}
