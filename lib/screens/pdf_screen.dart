import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:oruma_app/core/theme/app_design_system.dart';
import 'package:oruma_app/services/pdf_jobs.dart';
import 'package:oruma_app/shared/widgets/app_widgets.dart';
import 'package:oruma_app/widgets/adaptive_app_scaffold.dart';
import 'package:printing/printing.dart';

typedef PdfOpener = Future<void> Function(PdfJob job);

/// Shows [job] on its own screen. The user may go back while it is being made
/// and is told when it is ready. A PDF that has been looked at is let go, so
/// that the next tap makes one from the latest data.
///
/// [open] replaces the share sheet, and [openLabel] says what it does.
Future<void> showPdf(
  BuildContext context,
  PdfJob job, {
  PdfOpener open = _share,
  String openLabel = 'Share or save',
}) => _show(
  Navigator.of(context),
  ScaffoldMessenger.of(context),
  job,
  open,
  openLabel,
);

Future<void> _share(PdfJob job) =>
    Printing.sharePdf(bytes: job.bytes!, filename: job.fileName);

Future<void> _show(
  NavigatorState navigator,
  ScaffoldMessengerState messenger,
  PdfJob job,
  PdfOpener open,
  String openLabel,
) async {
  job.onFinishedAway = null;
  await navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => PdfScreen(job: job, open: open, openLabel: openLabel),
    ),
  );
  if (!job.isRunning) return PdfJobs.forget(job);

  job.onFinishedAway = () {
    if (!messenger.mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          job.error == null
              ? 'PDF is ready: ${job.title}'
              : 'PDF could not be created: ${job.title}',
        ),
        duration: const Duration(seconds: 6),
        persist: false,
        action: SnackBarAction(
          label: 'Open',
          onPressed: () {
            if (!navigator.mounted) return;
            _show(navigator, messenger, job, open, openLabel);
          },
        ),
      ),
    );
  };
}

class PdfScreen extends StatefulWidget {
  const PdfScreen({
    super.key,
    required this.job,
    required this.open,
    required this.openLabel,
  });

  final PdfJob job;
  final PdfOpener open;
  final String openLabel;

  @override
  State<PdfScreen> createState() => _PdfScreenState();
}

class _PdfScreenState extends State<PdfScreen> {
  /// The user is on this screen while the PDF is being made.
  late bool _waiting;

  @override
  void initState() {
    super.initState();
    _waiting = widget.job.isRunning;
    widget.job.addListener(_jobChanged);
  }

  @override
  void dispose() {
    widget.job.removeListener(_jobChanged);
    super.dispose();
  }

  void _jobChanged() {
    setState(() {});
    if (!_waiting || widget.job.isRunning) return;
    _waiting = false;
    // Whoever waited here wants the file, so there is no need for another tap.
    if (widget.job.bytes != null && ModalRoute.of(context)!.isCurrent) _open();
  }

  Future<void> _open() async {
    try {
      await widget.open(widget.job);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the PDF. Try again.')),
      );
    }
  }

  void _retry() {
    _waiting = true;
    widget.job.run();
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    return AdaptiveAppScaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('PDF'),
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.text,
        elevation: 0,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: AppInsets.screen(context),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: switch (job) {
                PdfJob(isRunning: true) => _running(job),
                PdfJob(bytes: _?) => _ready(job),
                _ => _failed(job),
              },
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _running(PdfJob job) {
    final progress = job.progress;
    return [
      _icon(Icons.picture_as_pdf_outlined, AppColors.primary),
      _heading(
        progress == null
            ? 'Generating PDF…'
            : 'Generating PDF… ${(progress * 100).floor()}%',
      ),
      _text(job.title),
      const SizedBox(height: AppSpacing.lg),
      ClipRRect(
        borderRadius: AppRadius.xs,
        child: LinearProgressIndicator(value: progress, minHeight: 8),
      ),
      const SizedBox(height: AppSpacing.lg),
      _text(
        'You can go back and keep working. We will tell you when it is ready.',
      ),
    ];
  }

  List<Widget> _ready(PdfJob job) => [
    _icon(Icons.check_circle_outline, AppColors.success),
    _heading('PDF is ready'),
    _text(job.title),
    _text('Created at ${DateFormat('h:mm a').format(job.finishedAt!)}'),
    const SizedBox(height: AppSpacing.lg),
    AppPrimaryButton(label: widget.openLabel, onPressed: _open),
  ];

  List<Widget> _failed(PdfJob job) => [
    _icon(Icons.error_outline, AppColors.danger),
    _heading('Could not create the PDF'),
    _text(job.error.toString().replaceFirst('Exception: ', '')),
    const SizedBox(height: AppSpacing.lg),
    AppPrimaryButton(label: 'Try again', onPressed: _retry),
  ];

  Widget _icon(IconData icon, Color color) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Icon(icon, size: 56, color: color),
  );

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.titleMedium,
    ),
  );

  Widget _text(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
  );
}
