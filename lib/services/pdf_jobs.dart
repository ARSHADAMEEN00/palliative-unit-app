import 'package:flutter/foundation.dart';

typedef PdfWork = Future<Uint8List> Function(ValueChanged<double> onProgress);

/// One PDF being made. It belongs to the app and not to a screen, so it carries
/// on when the user goes back.
class PdfJob extends ChangeNotifier {
  PdfJob._({
    required this.id,
    required this.title,
    required this.fileName,
    required int content,
    required PdfWork work,
  }) : _content = content,
       _work = work;

  final String id;
  final String title;
  final String fileName;
  final int _content;
  final PdfWork _work;

  double? _progress;
  Uint8List? _bytes;
  Object? _error;
  DateTime? _finishedAt;

  /// Called when the PDF finishes while no screen is showing it.
  VoidCallback? onFinishedAway;

  /// From 0 to 1, or null while it is not known.
  double? get progress => _progress;
  Uint8List? get bytes => _bytes;
  Object? get error => _error;
  DateTime? get finishedAt => _finishedAt;
  bool get isRunning => _bytes == null && _error == null;

  Future<void> run() async {
    _progress = null;
    _error = null;
    notifyListeners();
    try {
      _bytes = await _work((value) {
        _progress = value;
        notifyListeners();
      });
    } catch (error) {
      _error = error;
    }
    _finishedAt = DateTime.now();
    notifyListeners();
    final finishedAway = onFinishedAway;
    onFinishedAway = null;
    finishedAway?.call();
  }
}

/// The PDFs that are being made, or are ready and not looked at yet.
class PdfJobs {
  const PdfJobs._();

  static final _jobs = <String, PdfJob>{};

  /// Returns the PDF of [id] that is already being made or waiting, or starts a
  /// new one. [content] is what goes into it: when that has changed, the earlier
  /// PDF is out of date and is not returned.
  static PdfJob start({
    required String id,
    required String content,
    required String title,
    required String fileName,
    required PdfWork work,
  }) {
    final hash = Object.hash(content.length, content);
    final existing = _jobs[id];
    if (existing != null &&
        existing._content == hash &&
        existing.error == null) {
      return existing;
    }
    if (existing != null) forget(existing);
    final job = PdfJob._(
      id: id,
      title: title,
      fileName: fileName,
      content: hash,
      work: work,
    );
    _jobs[id] = job;
    job.run();
    return job;
  }

  static void forget(PdfJob job) {
    job.onFinishedAway = null;
    if (identical(_jobs[job.id], job)) _jobs.remove(job.id);
  }

  /// Patient PDFs must not outlive the session of the user who made them.
  static void clear() => _jobs.values.toList().forEach(forget);
}
