import 'package:flutter/material.dart';
import 'package:oruma_app/core/theme/app_design_system.dart';
import 'package:oruma_app/models/config.dart';
import 'package:oruma_app/models/patient.dart';
import 'package:oruma_app/models/ward.dart';
import 'package:oruma_app/services/ward_service.dart';
import 'package:oruma_app/shared/widgets/app_widgets.dart';
import 'package:oruma_app/widgets/adaptive_app_scaffold.dart';
import 'package:oruma_app/widgets/searchable_dropdown_field.dart';

class PatientTransferFormPage extends StatefulWidget {
  const PatientTransferFormPage({super.key, required this.patient});

  final Patient patient;

  @override
  State<PatientTransferFormPage> createState() =>
      _PatientTransferFormPageState();
}

class _PatientTransferFormPageState extends State<PatientTransferFormPage> {
  late final _address = TextEditingController(text: widget.patient.address);
  late Future<List<Ward>> _targets = WardService.getTransferTargets();
  String? _localBody;
  Ward? _ward;
  bool _saving = false;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _ward == null || _address.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      final patient = await WardService.transferPatient(
        patientId: widget.patient.id!,
        toWardId: _ward!.id,
        localBody: _localBody!,
        address: _address.text.trim(),
      );
      if (mounted) Navigator.pop(context, patient);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  InputDecoration _fieldDecoration({
    required String labelText,
    required IconData icon,
    String? hintText,
    String? helperText,
  }) {
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      helperText: helperText,
      filled: true,
      fillColor: AppColors.surface,
      prefixIcon: Padding(
        padding: const EdgeInsets.only(left: 12, right: 8),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: AppRadius.sm,
          ),
          child: Icon(icon, size: 17, color: AppColors.primary),
        ),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 52, minHeight: 36),
      border: OutlineInputBorder(
        borderRadius: AppRadius.md,
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.md,
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.md,
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 14,
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final list = parts.toList();
    if (list.isEmpty) return 'P';
    if (list.length == 1) return list.first[0].toUpperCase();
    return '${list.first[0]}${list.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final patient = widget.patient;
    final currentBody = (patient.currentWard?.localBody ?? patient.village)
        .trim();
    final currentWard = (patient.currentWard?.label ?? patient.ward ?? '')
        .trim();
    final canSubmit =
        !_saving &&
        patient.id != null &&
        _ward != null &&
        _address.text.trim().isNotEmpty;

    final subtitleParts = <String>[
      if ((patient.registerId ?? '').trim().isNotEmpty)
        'ID ${patient.registerId!.trim()}',
      if (patient.gender.trim().isNotEmpty) patient.gender.trim(),
      if (patient.age > 0) '${patient.age} yrs',
    ];

    return AdaptiveAppScaffold(
      backgroundColor: AppColors.background,
      contentMaxWidth: 720,
      appBar: AppBar(
        title: const Text('Transfer patient'),
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.text,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.lg,
              ),
              children: [
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: AppRadius.md,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              _initials(patient.name),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  patient.name,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                if (subtitleParts.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    subtitleParts.join(' • '),
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: AppColors.textSecondary,
                                        ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: AppRadius.md,
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'CURRENT LOCATION',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.6,
                                  ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            _LocationRow(
                              icon: Icons.location_city_outlined,
                              label: 'Local body',
                              value: currentBody.isEmpty
                                  ? 'Unassigned'
                                  : currentBody,
                            ),
                            const SizedBox(height: 6),
                            _LocationRow(
                              icon: Icons.apartment_outlined,
                              label: 'Ward',
                              value: currentWard.isEmpty
                                  ? 'Unassigned'
                                  : currentWard,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionHeader(
                        icon: Icons.swap_horiz_rounded,
                        title: 'Destination',
                        subtitle: 'Select the new local body and ward',
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FutureBuilder<List<Ward>>(
                        future: _targets,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState !=
                              ConnectionState.done) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: AppSpacing.md,
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  SizedBox(width: AppSpacing.sm),
                                  Text(
                                    'Loading available wards...',
                                    style: TextStyle(
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }
                          if (snapshot.hasError) {
                            return Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              decoration: BoxDecoration(
                                color: AppColors.danger.withValues(alpha: 0.08),
                                borderRadius: AppRadius.md,
                                border: Border.all(
                                  color: AppColors.danger.withValues(
                                    alpha: 0.25,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.error_outline,
                                    color: AppColors.danger,
                                    size: 20,
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  const Expanded(
                                    child: Text(
                                      'Could not load destination wards.',
                                      style: TextStyle(fontSize: 13),
                                    ),
                                  ),
                                  TextButton.icon(
                                    icon: const Icon(Icons.refresh, size: 18),
                                    label: const Text('Retry'),
                                    onPressed: () => setState(
                                      () => _targets =
                                          WardService.getTransferTargets(),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }
                          final targets = snapshot.requireData.where((ward) {
                            final body = ward.localBody?.trim();
                            if (!ward.isActive || body == null || body.isEmpty) {
                              return false;
                            }
                            if (patient.currentWardId != null) {
                              return ward.id != patient.currentWardId;
                            }
                            return body.toLowerCase() !=
                                    patient.village.trim().toLowerCase() ||
                                wardKey(ward.lsgWardValue ?? ward.name) !=
                                    wardKey(patient.ward ?? '');
                          });
                          if (targets.isEmpty) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: AppSpacing.xs,
                              ),
                              child: Text(
                                'No other active wards are available for transfer.',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            );
                          }
                          final bodies =
                              targets
                                  .map((w) => w.localBody!.trim())
                                  .toSet()
                                  .toList()
                                ..sort(compareNaturally);
                          final wards =
                              targets
                                  .where(
                                    (w) => w.localBody!.trim() == _localBody,
                                  )
                                  .toList()
                                ..sort(
                                  (a, b) => compareNaturally(a.name, b.name),
                                );
                          return Column(
                            children: [
                              SearchableDropdownField<String>(
                                value: _localBody,
                                items: bodies,
                                itemLabel: (value) => value,
                                dialogTitle: 'Select destination local body',
                                searchHintText: 'Search local body...',
                                hintText: 'Select local body',
                                decoration: _fieldDecoration(
                                  labelText: 'Destination local body',
                                  icon: Icons.location_city_outlined,
                                ),
                                enabled: !_saving,
                                onChanged: (value) => setState(() {
                                  _localBody = value;
                                  _ward = null;
                                }),
                              ),
                              const SizedBox(height: AppSpacing.md),
                              SearchableDropdownField<Ward>(
                                key: ValueKey('${_localBody ?? ''}:${_ward?.id ?? ''}'),
                                value: _ward,
                                items: wards,
                                itemLabel: (value) => value.label,
                                itemSearchText: (value) => [
                                  value.label,
                                  value.lsgWardValue,
                                  value.code,
                                ].whereType<String>().join(' '),
                                dialogTitle: 'Select destination ward',
                                searchHintText: 'Search ward name or number',
                                hintText: _localBody == null
                                    ? 'Select a local body first'
                                    : 'Select ward',
                                decoration: _fieldDecoration(
                                  labelText: 'Destination ward',
                                  icon: Icons.apartment_outlined,
                                ),
                                enabled: !_saving && _localBody != null,
                                onChanged: (value) =>
                                    setState(() => _ward = value),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionHeader(
                        icon: Icons.home_outlined,
                        title: 'Address',
                        subtitle:
                            'Confirm or update the patient address for the new ward',
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextField(
                        controller: _address,
                        minLines: 2,
                        maxLines: 4,
                        enabled: !_saving,
                        decoration: _fieldDecoration(
                          labelText: 'Current address',
                          icon: Icons.place_outlined,
                          hintText: 'Enter house name / street / landmark',
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.md,
              ),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: SizedBox(
                width: double.infinity,
                child: AppPrimaryButton(
                  label: 'Transfer patient',
                  icon: Icons.swap_horiz_rounded,
                  loading: _saving,
                  onPressed: canSubmit ? _save : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: AppRadius.sm,
          ),
          child: Icon(icon, size: 18, color: AppColors.primary),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              Text(
                subtitle,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LocationRow extends StatelessWidget {
  const _LocationRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.xs),
        Text(
          '$label: ',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
        ),
        Expanded(
          child: Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
