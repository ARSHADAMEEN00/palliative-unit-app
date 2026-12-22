import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:oruma_app/core/theme/app_design_system.dart';
import 'package:oruma_app/models/patient.dart';
import 'package:oruma_app/services/patient_service.dart';
import 'package:oruma_app/services/config_service.dart';
import 'package:oruma_app/models/config.dart';
import 'package:oruma_app/models/volunteer.dart';
import 'package:oruma_app/models/ward.dart';
import 'package:oruma_app/services/auth_service.dart';
import 'package:oruma_app/services/volunteer_service.dart';
import 'package:oruma_app/services/ward_service.dart';
import 'package:oruma_app/shared/widgets/app_widgets.dart';
import 'package:oruma_app/widgets/adaptive_app_scaffold.dart';
import 'package:oruma_app/widgets/searchable_dropdown_field.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

const _patientCardBackground = AppColors.primarySoft;
const _patientIconBackground = AppColors.primaryLight;
const _patientPrimary = AppColors.primary;

// ignore: camel_case_types
class patientrigister extends StatefulWidget {
  final Patient? patient;
  const patientrigister({super.key, this.patient});

  @override
  State<patientrigister> createState() => _patientrigisterState();
}

// ignore: camel_case_types
class _patientrigisterState extends State<patientrigister> {
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;
  bool _isLoadingConfig = true;
  String? _configError;

  // Dropdown values
  String? _selectedVillage;
  List<String> _selectedDiseases = [];
  String? _selectedPlan;
  String? _gender;
  DateTime? _registrationDate;

  // Controllers
  final TextEditingController nameController = TextEditingController();
  final TextEditingController caregiverNameController = TextEditingController();
  final TextEditingController relationController = TextEditingController();
  final TextEditingController addressController = TextEditingController();
  final TextEditingController ageController = TextEditingController();
  final TextEditingController placeController = TextEditingController();
  final TextEditingController phoneController = TextEditingController();
  final TextEditingController phone2Controller = TextEditingController();
  final TextEditingController locationLinkController = TextEditingController();
  final TextEditingController volunteerNameController = TextEditingController();
  final TextEditingController volunteerContactController =
      TextEditingController();
  final TextEditingController wardController = TextEditingController();
  final TextEditingController caseSheetNumberController = TextEditingController();
  final TextEditingController symptomsController = TextEditingController();
  final TextEditingController notesController = TextEditingController();
  final TextEditingController homeCareVisitController = TextEditingController();
  String? _selectedRationCard;
  bool? _isHomeCareProvided;

  // Dropdown options (loaded from API)
  List<String> villages = [];
  List<String> diseases = [];
  List<String> plans = [];
  List<Volunteer> volunteers = [];
  List<Ward> careWards = [];
  Volunteer? _selectedVolunteer;
  String? _selectedWardTitle;
  String? _selectedCurrentWardId;
  bool _wardPrefixEnabled = true;
  bool _lsgWardStructureReadOnly = false;
  int _volunteerFieldVersion = 0;

  @override
  void initState() {
    super.initState();
    // Set default registration date to today at noon
    final now = DateTime.now();
    _registrationDate = DateTime(now.year, now.month, now.day, 12, 0, 0);

    // Load configuration data
    _loadConfig();

    if (widget.patient != null) {
      nameController.text = CapitalizeWordsInputFormatter.capitalizeWords(
        widget.patient!.name,
      );
      relationController.text = widget.patient!.relation;
      caregiverNameController.text = widget.patient!.caregiverName ?? '';
      addressController.text = widget.patient!.address;
      ageController.text = widget.patient!.age.toString();
      placeController.text = widget.patient!.place;
      phoneController.text = widget.patient!.phone;
      phone2Controller.text = widget.patient!.phone2 ?? '';
      locationLinkController.text = widget.patient!.locationLink ?? '';
      volunteerNameController.text = widget.patient!.volunteerName ?? '';
      volunteerContactController.text = widget.patient!.volunteerContact ?? '';
      _gender = widget.patient!.gender;
      _selectedVillage = widget.patient!.village;
      _selectedWardTitle = widget.patient!.ward;
      _selectedCurrentWardId = widget.patient!.currentWardId;
      _selectedDiseases = List.from(widget.patient!.disease);
      _selectedPlan = widget.patient!.plan;
      caseSheetNumberController.text = widget.patient!.caseSheetNumber ?? '';
      final existingRation = widget.patient!.rationCard?.trim();
      _selectedRationCard =
          (existingRation == null || existingRation.isEmpty) ? null : existingRation;
      symptomsController.text = widget.patient!.symptoms.join(', ');
      notesController.text = widget.patient!.notes ?? '';
      homeCareVisitController.text = widget.patient!.homeCareVisit ?? '';
      _isHomeCareProvided = widget.patient!.isHomeCareProvided;

      // Normalize existing registration date to noon if it exists
      if (widget.patient!.registrationDate != null) {
        final regDate = widget.patient!.registrationDate!;
        _registrationDate = DateTime(
          regDate.year,
          regDate.month,
          regDate.day,
          12,
          0,
          0,
        );
      }
    }
  }

  Future<void> _loadConfig() async {
    try {
      final auth = context.read<AuthService>();
      final results = await Future.wait([
        ConfigService.getConfig(),
        _loadVolunteersSafely(),
        WardService.getWards(forceRefresh: true),
      ]);
      final config = results[0] as Config;
      final loadedVolunteers = results[1] as List<Volunteer>;
      final loadedCareWards = results[2] as List<Ward>;
      final permittedLocalBodies =
          loadedCareWards
              .map((ward) => ward.localBody?.trim() ?? '')
              .where((value) => value.isNotEmpty)
              .toSet()
              .toList()
            ..sort(compareNaturally);
      final initialVolunteer = _findInitialVolunteer(loadedVolunteers);
      final isStaffOrMemberRestricted =
          (auth.isStaff || auth.isMember) && auth.wardRestrictionEnabled;
      setState(() {
        villages = isStaffOrMemberRestricted
            ? permittedLocalBodies
            : config.villages;
        diseases = config.diseases;
        plans = config.plans;
        volunteers = loadedVolunteers;
        careWards = loadedCareWards;
        _wardPrefixEnabled = config.wardPrefixEnabled;
        _lsgWardStructureReadOnly = config.lsgWardStructureReadOnly;
        _selectedVolunteer = initialVolunteer;
        if (initialVolunteer != null) {
          volunteerNameController.text = initialVolunteer.name;
          volunteerContactController.text = initialVolunteer.phone;
        }
        _syncLsgWardSelection();
        _isLoadingConfig = false;
      });
    } catch (e) {
      setState(() {
        _configError = e.toString();
        _isLoadingConfig = false;
      });
    }
  }

  Future<List<Volunteer>> _loadVolunteersSafely() async {
    try {
      return await VolunteerService.getVolunteers();
    } catch (_) {
      return const <Volunteer>[];
    }
  }

  Volunteer? _findInitialVolunteer(List<Volunteer> list) {
    final patient = widget.patient;
    if (patient == null) return null;

    final volunteerId = patient.volunteerId;
    if (volunteerId?.trim().isNotEmpty == true) {
      for (final volunteer in list) {
        if (volunteer.id == volunteerId) return volunteer;
      }
    }

    final name = patient.volunteerName?.trim().toLowerCase();
    final phone = patient.volunteerContact?.trim();
    if ((name == null || name.isEmpty) && (phone == null || phone.isEmpty)) {
      return null;
    }

    for (final volunteer in list) {
      final sameName =
          name == null ||
          name.isEmpty ||
          volunteer.name.trim().toLowerCase() == name;
      final samePhone =
          phone == null ||
          phone.isEmpty ||
          volunteer.phone.trim() == phone ||
          volunteer.phone2.trim() == phone;
      if (sameName && samePhone) return volunteer;
    }
    return null;
  }

  List<Ward> get _wardsForSelectedLocalBody {
    final selected = _selectedVillage?.trim().toLowerCase();
    if (selected == null || selected.isEmpty) return const [];
    return careWards
        .where(
          (ward) =>
              ward.isActive &&
              ward.localBody != null &&
              ward.localBody!.trim().toLowerCase() == selected,
        )
        .toList()
      ..sort((a, b) => compareNaturally(a.name, b.name));
  }

  Ward? _wardById(String? id) {
    if (id == null) return null;
    for (final ward in careWards) {
      if (ward.id == id) return ward;
    }
    return null;
  }

  void _syncLsgWardSelection() {
    Ward? selectedWard;
    for (final ward in careWards) {
      if (ward.id == _selectedCurrentWardId) {
        selectedWard = ward;
        break;
      }
    }
    if (selectedWard != null) {
      _selectedVillage = selectedWard.localBody ?? _selectedVillage;
      _selectedWardTitle =
          selectedWard.lsgWardValue ?? _selectedWardTitle ?? selectedWard.name;
      return;
    }

    final legacyWard = normalizeWardNumberValue(_selectedWardTitle);
    if (_selectedVillage != null && legacyWard.isNotEmpty) {
      final selectedV = _selectedVillage!.trim().toLowerCase();
      for (final ward in careWards) {
        if (ward.localBody != null &&
            ward.localBody!.trim().toLowerCase() == selectedV) {
          final wardVal = normalizeWardNumberValue(
            ward.lsgWardValue ?? ward.name,
          ).toLowerCase();
          if (wardVal == legacyWard.toLowerCase() ||
              wardKey(wardVal) == wardKey(legacyWard)) {
            _selectedCurrentWardId = ward.id;
            _selectedWardTitle = ward.lsgWardValue ?? legacyWard;
            return;
          }
        }
      }
    }
    _selectedCurrentWardId = null;
  }

  @override
  void dispose() {
    nameController.dispose();
    caregiverNameController.dispose();
    relationController.dispose();
    addressController.dispose();
    ageController.dispose();
    placeController.dispose();
    phoneController.dispose();
    phone2Controller.dispose();
    locationLinkController.dispose();
    volunteerNameController.dispose();
    volunteerContactController.dispose();
    wardController.dispose();
    caseSheetNumberController.dispose();
    symptomsController.dispose();
    notesController.dispose();
    homeCareVisitController.dispose();
    super.dispose();
  }

  Widget _responsivePair(
    Widget left,
    Widget right, {
    double breakpoint = 480,
    int leftFlex = 1,
    int rightFlex = 1,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= breakpoint) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: leftFlex, child: left),
              const SizedBox(width: AppSpacing.md),
              Expanded(flex: rightFlex, child: right),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [left, const SizedBox(height: AppSpacing.md), right],
        );
      },
    );
  }

  InputDecoration _buildInputDecoration(String label, IconData icon) {
    return InputDecoration(
      isDense: true,
      labelText: label,
      labelStyle: const TextStyle(color: AppColors.textSecondary),
      prefixIcon: Container(
        width: 36,
        height: 36,
        margin: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: _patientIconBackground,
          borderRadius: AppRadius.sm,
        ),
        child: Icon(icon, size: AppIcons.normal, color: _patientPrimary),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 50, minHeight: 50),
      floatingLabelBehavior: FloatingLabelBehavior.auto,
      filled: true,
      fillColor: AppColors.surface1,
      border: OutlineInputBorder(
        borderRadius: AppRadius.input,
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.input,
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.input,
        borderSide: const BorderSide(color: _patientPrimary, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: AppRadius.input,
        borderSide: const BorderSide(color: AppColors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: AppRadius.input,
        borderSide: const BorderSide(color: AppColors.danger, width: 1.4),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
    );
  }

  Future<void> _pickRegistrationDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _registrationDate ?? now,
      firstDate: DateTime(2020), // Allow backdating to 2020
      lastDate: now, // Can't select future dates
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _patientPrimary,
              onPrimary: Colors.white,
              onSurface: AppColors.text,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      // Normalize to noon to avoid timezone conversion issues
      // This ensures the date doesn't shift when converting to UTC
      final normalizedDate = DateTime(
        picked.year,
        picked.month,
        picked.day,
        12, // Set to noon
        0,
        0,
      );
      setState(() => _registrationDate = normalizedDate);
    }
  }

  Future<void> _showAddDiseaseDialog() async {
    final TextEditingController newDiseaseController = TextEditingController();
    bool isSaving = false;

    try {
      await showDialog(
        context: context,
        builder: (context) {
          return StatefulBuilder(
            builder: (context, setStateBuilder) {
              return AlertDialog(
                backgroundColor: AppColors.surface,
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadius.dialog,
                ),
                title: _DialogTitle(
                  icon: Icons.medical_information_outlined,
                  title: 'Add disease',
                  subtitle: 'Add it once and reuse it across patient records.',
                ),
                content: TextField(
                  controller: newDiseaseController,
                  decoration: _buildInputDecoration(
                    'Disease Name',
                    Icons.medical_services_outlined,
                  ).copyWith(hintText: 'e.g. ASTHMA'),
                  textCapitalization: TextCapitalization.characters,
                  autofocus: true,
                ),
                actionsPadding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.lg,
                ),
                actions: [
                  AppSecondaryButton(
                    label: 'Cancel',
                    onPressed: () => Navigator.pop(context),
                  ),
                  AppPrimaryButton(
                    label: 'Add',
                    icon: Icons.add,
                    loading: isSaving,
                    onPressed: isSaving
                        ? null
                        : () async {
                            final newDisease = newDiseaseController.text
                                .trim()
                                .toUpperCase();
                            if (newDisease.isEmpty) return;

                            setStateBuilder(() => isSaving = true);

                            try {
                              // Fetch current config to update it
                              final config = await ConfigService.getConfig();
                              if (!config.diseases.contains(newDisease)) {
                                config.diseases.add(newDisease);
                                await ConfigService.updateConfig(config);
                              }

                              // Update the local state
                              setState(() {
                                if (!diseases.contains(newDisease)) {
                                  diseases.add(newDisease);
                                }
                                if (!_selectedDiseases.contains(newDisease)) {
                                  _selectedDiseases.add(newDisease);
                                }
                              });

                              if (context.mounted) Navigator.pop(context);
                            } catch (e) {
                              setStateBuilder(() => isSaving = false);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Failed to add disease: $e'),
                                    backgroundColor: AppColors.danger,
                                  ),
                                );
                              }
                            }
                          },
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        newDiseaseController.dispose();
      });
    }
  }

  Future<String?> _showCreateWardDialog([String initialQuery = '']) async {
    final selectedVillage = _selectedVillage?.trim() ?? '';
    if (selectedVillage.isEmpty) return null;

    final controller = TextEditingController(text: initialQuery.trim());
    bool isSaving = false;
    String? errorText;

    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (dialogContext, setStateBuilder) {
              Future<void> submit() async {
                if (isSaving) return;
                final parsed = parseWardInput(
                  controller.text,
                  prefix: _wardPrefixEnabled,
                );
                if (parsed.isEmpty) {
                  setStateBuilder(
                    () => errorText = 'Enter a ward name or number',
                  );
                  return;
                }

                setStateBuilder(() {
                  isSaving = true;
                  errorText = null;
                });

                try {
                  final config = await ConfigService.getConfig();
                  if (config.lsgWardStructureReadOnly) {
                    throw Exception(
                      'Wards are read-only for this unit and cannot be created.',
                    );
                  }

                  final wardValues = parseWardInput(
                    controller.text,
                    prefix: config.wardPrefixEnabled,
                  );
                  if (wardValues.isEmpty) {
                    setStateBuilder(() {
                      isSaving = false;
                      errorText = 'Enter a ward name or number';
                    });
                    return;
                  }

                  final primaryWard = wardValues.first;
                  for (final wardValue in wardValues) {
                    final key = wardKey(wardValue);
                    final exists = config.wards.any(
                      (w) =>
                          w.village.trim().toLowerCase() ==
                              selectedVillage.toLowerCase() &&
                          wardKey(w.number) == key,
                    );
                    if (!exists) {
                      config.wards.add(
                        WardConfig(number: wardValue, village: selectedVillage),
                      );
                    }
                  }
                  config.wards.sort(compareWardConfigs);
                  await ConfigService.updateConfig(config);

                  final refreshedWards = await WardService.getWards(
                    forceRefresh: true,
                  );
                  final targetKey = wardKey(primaryWard);
                  Ward? createdWard;
                  for (final ward in refreshedWards) {
                    if (ward.isActive &&
                        (ward.localBody?.trim().toLowerCase() ==
                            selectedVillage.toLowerCase()) &&
                        wardKey(ward.lsgWardValue ?? ward.name) == targetKey) {
                      createdWard = ward;
                      break;
                    }
                  }

                  if (!mounted) return;
                  setState(() {
                    careWards = refreshedWards;
                    _wardPrefixEnabled = config.wardPrefixEnabled;
                    _lsgWardStructureReadOnly = config.lsgWardStructureReadOnly;
                    if (createdWard != null) {
                      _selectedCurrentWardId = createdWard.id;
                      _selectedWardTitle =
                          createdWard.lsgWardValue ?? createdWard.name;
                    }
                  });

                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, createdWard?.id);
                  }
                } catch (e) {
                  setStateBuilder(() => isSaving = false);
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      SnackBar(
                        content: Text('Failed to create ward: $e'),
                        backgroundColor: AppColors.danger,
                      ),
                    );
                  }
                }
              }

              return AlertDialog(
                backgroundColor: AppColors.surface,
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadius.dialog,
                ),
                title: _DialogTitle(
                  icon: Icons.apartment,
                  title: 'Create ward',
                  subtitle: 'Add a ward under $selectedVillage.',
                ),
                content: TextField(
                  controller: controller,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => submit(),
                  decoration: _buildInputDecoration('Ward', Icons.apartment)
                      .copyWith(
                        hintText: _wardPrefixEnabled
                            ? 'e.g. 1 or 1: Ward Name'
                            : 'e.g. Ward Name',
                        errorText: errorText,
                      ),
                ),
                actionsPadding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.lg,
                ),
                actions: [
                  AppSecondaryButton(
                    label: 'Cancel',
                    onPressed: isSaving
                        ? null
                        : () => Navigator.pop(dialogContext),
                  ),
                  AppPrimaryButton(
                    label: 'Create',
                    icon: Icons.add,
                    loading: isSaving,
                    onPressed: isSaving ? null : submit,
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        controller.dispose();
      });
    }
  }

  PreferredSizeWidget _buildRegistrationAppBar(bool isEditing) {
    return AppBar(
      toolbarHeight: 72,
      titleSpacing: AppSpacing.md,
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      title: Text(
        isEditing ? "Edit Patient" : "New Patient",
        style: Theme.of(context).textTheme.titleLarge,
      ),
      centerTitle: false,
    );
  }

  Widget _registrationDateCard() {
    return AppCard(
      padding: AppInsets.card,
      surfaceLevel: AppSurfaceLevel.elevated,
      onTap: _pickRegistrationDate,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: _patientIconBackground,
              borderRadius: AppRadius.md,
            ),
            child: const Icon(
              Icons.calendar_today_outlined,
              color: _patientPrimary,
              size: AppIcons.large,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Registration Date',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  _registrationDate == null
                      ? 'Select date'
                      : DateFormat(
                          'EEEE, d MMMM yyyy',
                        ).format(_registrationDate!),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.patient != null;
    final auth = context.watch<AuthService>();
    final canManageConfig = auth.isAdmin;
    final canCreateWard =
        canManageConfig &&
        !auth.lsgWardStructureReadOnly &&
        !_lsgWardStructureReadOnly &&
        _selectedVillage != null;
    final wardRequired = auth.wardRestrictionEnabled;

    // Show loading indicator while config is loading
    if (_isLoadingConfig) {
      return AdaptiveAppScaffold(
        backgroundColor: AppColors.background,
        appBar: _buildRegistrationAppBar(isEditing),
        body: const AppListSkeleton(itemCount: 4),
        contentMaxWidth: 900,
      );
    }

    // Show error if config failed to load
    if (_configError != null) {
      return AdaptiveAppScaffold(
        backgroundColor: AppColors.background,
        appBar: _buildRegistrationAppBar(isEditing),
        body: AppEmptyState(
          icon: Icons.error_outline,
          title: 'Failed to load configuration',
          message: _configError!,
          action: AppPrimaryButton(
            label: 'Retry',
            icon: Icons.refresh,
            onPressed: () {
              setState(() {
                _isLoadingConfig = true;
                _configError = null;
              });
              _loadConfig();
            },
          ),
        ),
        contentMaxWidth: 900,
      );
    }

    return AdaptiveAppScaffold(
      backgroundColor: AppColors.background,
      appBar: _buildRegistrationAppBar(isEditing),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppInsets.screenHorizontal(context),
          AppSpacing.md,
          AppInsets.screenHorizontal(context),
          112,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _registrationDateCard(),
              const SizedBox(height: AppSpacing.lg),
              _buildSectionCard(
                title: "Basic Information",
                icon: Icons.person_outline,
                children: [
                  TextFormField(
                    controller: nameController,
                    textCapitalization: TextCapitalization.words,
                    inputFormatters: const [CapitalizeWordsInputFormatter()],
                    decoration: _buildInputDecoration(
                      "Patient Name *",
                      Icons.person,
                    ),
                    validator: (val) =>
                        val == null || val.isEmpty ? "Required" : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: TextFormField(
                      controller: ageController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(3),
                      ],
                      decoration: _buildInputDecoration(
                        "Age *",
                        Icons.calendar_today,
                      ),
                      validator: (val) {
                        if (val == null || val.isEmpty) return "Required";
                        final age = int.tryParse(val);
                        if (age == null || age < 0 || age > 130) {
                          return "Invalid age";
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    "Gender *",
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: ["Male", "Female", "Other"].map((g) {
                      final isSelected = _gender == g;
                      return ChoiceChip(
                        label: Text(g),
                        selected: isSelected,
                        showCheckmark: false,
                        selectedColor: _patientPrimary,
                        backgroundColor: AppColors.surface1,
                        side: BorderSide(
                          color: isSelected
                              ? _patientPrimary
                              : AppColors.border,
                        ),
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppRadius.button,
                        ),
                        labelStyle: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: isSelected
                                  ? AppColors.textInverse
                                  : AppColors.text,
                              fontWeight: FontWeight.w600,
                            ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs,
                        ),
                        onSelected: (selected) {
                          setState(() {
                            _gender = selected ? g : null;
                          });
                        },
                      );
                    }).toList(),
                  ),
                  if (_gender == null)
                    const Padding(
                      padding: EdgeInsets.only(top: 8.0),
                      child: Text(
                        "Please select a gender",
                        style: TextStyle(color: AppColors.danger, fontSize: 12),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    "Diseases",
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      ...diseases.map((disease) {
                        final isSelected = _selectedDiseases.contains(disease);
                        return FilterChip(
                          label: Text(disease),
                          selected: isSelected,
                          showCheckmark: false,
                          selectedColor: _patientPrimary,
                          backgroundColor: AppColors.surface1,
                          side: BorderSide(
                            color: isSelected
                                ? _patientPrimary
                                : AppColors.border,
                          ),
                          shape: const RoundedRectangleBorder(
                            borderRadius: AppRadius.button,
                          ),
                          labelStyle: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: isSelected
                                    ? AppColors.textInverse
                                    : AppColors.text,
                                fontWeight: FontWeight.w600,
                              ),
                          onSelected: (selected) {
                            setState(() {
                              if (selected) {
                                _selectedDiseases.add(disease);
                              } else {
                                _selectedDiseases.remove(disease);
                              }
                            });
                          },
                        );
                      }),
                      if (canManageConfig)
                        ActionChip(
                          label: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.add,
                                size: AppIcons.small,
                                color: _patientPrimary,
                              ),
                              const SizedBox(width: AppSpacing.xxs),
                              Text(
                                'Other',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: _patientPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ],
                          ),
                          backgroundColor: _patientCardBackground,
                          shape: const RoundedRectangleBorder(
                            borderRadius: AppRadius.button,
                            side: BorderSide(color: _patientIconBackground),
                          ),
                          onPressed: _showAddDiseaseDialog,
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              _buildSectionCard(
                title: "Contact Details",
                icon: Icons.contact_phone_outlined,
                children: [
                  TextFormField(
                    controller: addressController,
                    minLines: 1,
                    maxLines: 3,
                    decoration: _buildInputDecoration(
                      "Full Address",
                      Icons.home_outlined,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _responsivePair(
                    TextFormField(
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                      decoration: _buildInputDecoration(
                        "Phone Number *",
                        Icons.phone,
                      ),
                      validator: (val) {
                        if (val == null || val.isEmpty) return "Required";
                        if (val.length != 10) return "Enter 10 digits";
                        return null;
                      },
                    ),
                    TextFormField(
                      controller: phone2Controller,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                      decoration: _buildInputDecoration(
                        "Caregiver Phone",
                        Icons.phone_android,
                      ),
                      validator: (val) {
                        if (val != null && val.isNotEmpty && val.length != 10) {
                          return "Enter 10 digits";
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _responsivePair(
                    TextFormField(
                      controller: caregiverNameController,
                      textCapitalization: TextCapitalization.words,
                      inputFormatters: [CapitalizeWordsInputFormatter()],
                      decoration: _buildInputDecoration(
                        "Caregiver Name",
                        Icons.badge_outlined,
                      ),
                    ),
                    TextFormField(
                      controller: relationController,
                      decoration: _buildInputDecoration(
                        "Caregiver Relation",
                        Icons.people_outline,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    decoration: _buildInputDecoration(
                      "Ration Card",
                      Icons.credit_card_outlined,
                    ),
                    initialValue: _selectedRationCard,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.normal,
                      color: AppColors.text,
                    ),
                    items: [
                      'APL',
                      'BPL',
                      'Other',
                      if (_selectedRationCard != null &&
                          _selectedRationCard!.isNotEmpty &&
                          !const ['APL', 'BPL', 'Other']
                              .contains(_selectedRationCard))
                        _selectedRationCard!,
                    ]
                        .map(
                          (option) => DropdownMenuItem(
                            value: option,
                            child: Text(
                              option,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.normal,
                                color: AppColors.text,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _selectedRationCard = v),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              _buildSectionCard(
                title: "Location & Care Plan",
                icon: Icons.map_outlined,
                children: [
                  _responsivePair(
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      decoration: _buildInputDecoration(
                        "Local body / Zone *",
                        Icons.location_city,
                      ),
                      key: ValueKey(_selectedVillage),
                      initialValue: _selectedVillage,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.normal,
                        color: AppColors.text,
                      ),
                      items: villages
                          .map(
                            (v) => DropdownMenuItem(
                              value: v,
                              child: Text(
                                v,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.normal,
                                  color: AppColors.text,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        setState(() {
                          _selectedVillage = v;
                          _selectedCurrentWardId = null;
                          _selectedWardTitle = null;
                        });
                      },
                      validator: (val) => val == null ? "Required" : null,
                    ),
                    SearchableDropdownField<String>(
                      decoration: _buildInputDecoration(
                        wardRequired ? "Ward *" : "Ward",
                        Icons.apartment,
                      ),
                      key: ValueKey(
                        '${_selectedVillage ?? ''}:${_selectedCurrentWardId ?? ''}:${_wardsForSelectedLocalBody.length}',
                      ),
                      value:
                          _wardsForSelectedLocalBody.any(
                            (ward) => ward.id == _selectedCurrentWardId,
                          )
                          ? _selectedCurrentWardId
                          : null,
                      items: _wardsForSelectedLocalBody
                          .map((ward) => ward.id)
                          .toList(),
                      itemLabel: (id) => _wardById(id)?.label ?? id,
                      itemSearchText: (id) {
                        final ward = _wardById(id);
                        return [
                          ward?.label,
                          ward?.localBody,
                          ward?.lsgWardValue,
                          ward?.code,
                        ].whereType<String>().join(' ');
                      },
                      dialogTitle: 'Select ward',
                      searchHintText: 'Search ward name or number',
                      emptyText: _wardsForSelectedLocalBody.isEmpty
                          ? 'No wards configured for this local body / zone'
                          : 'No matching wards',
                      hintText: _selectedVillage == null
                          ? 'Select a local body / zone first'
                          : _wardsForSelectedLocalBody.isEmpty
                          ? (canCreateWard
                                ? 'No wards configured — tap to create'
                                : 'No wards configured for this local body / zone')
                          : 'Select ward',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.normal,
                        color: AppColors.text,
                      ),
                      onCreateOption: canCreateWard
                          ? _showCreateWardDialog
                          : null,
                      createOptionLabel: (query) =>
                          query.isEmpty ? 'Create ward' : 'Create "$query"',
                      onChanged:
                          (_wardsForSelectedLocalBody.isEmpty && !canCreateWard)
                          ? null
                          : (value) {
                              setState(() {
                                _selectedCurrentWardId = value;
                                final selectedWard = _wardById(value);
                                _selectedWardTitle =
                                    selectedWard?.lsgWardValue ??
                                    selectedWard?.name;
                              });
                            },
                      validator: (value) =>
                          wardRequired && (value == null || value.isEmpty)
                          ? 'Ward is required'
                          : null,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _responsivePair(
                    TextFormField(
                      controller: placeController,
                      decoration: _buildInputDecoration(
                        "Place",
                        Icons.place,
                      ),
                    ),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      decoration: _buildInputDecoration(
                        "Care Plan",
                        Icons.assignment_outlined,
                      ),
                      initialValue: _selectedPlan,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.normal,
                        color: AppColors.text,
                      ),
                      items: plans
                          .map(
                            (p) => DropdownMenuItem(
                              value: p,
                              child: Text(
                                p,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.normal,
                                  color: AppColors.text,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _selectedPlan = v),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: locationLinkController,
                    decoration: _buildInputDecoration(
                      "Location Link (Google Maps)",
                      Icons.map,
                    ),
                  ),
                  if (volunteers.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.md),
                    _volunteerSelector(),
                  ],
                ],
              ),
              if (isEditing &&
                  (widget.patient!.isExcelImported ||
                      (widget.patient!.caseSheetNumber?.trim().isNotEmpty ==
                          true) ||
                      widget.patient!.symptoms.isNotEmpty ||
                      (widget.patient!.notes?.trim().isNotEmpty == true) ||
                      widget.patient!.isHomeCareProvided != null ||
                      (widget.patient!.homeCareVisit?.trim().isNotEmpty ==
                          true))) ...[
                const SizedBox(height: AppSpacing.lg),
                _buildSectionCard(
                  title: "Excel Import Details",
                  icon: Icons.table_chart_outlined,
                  children: [
                    TextFormField(
                      controller: caseSheetNumberController,
                      decoration: _buildInputDecoration(
                        "Case Sheet Registration Number",
                        Icons.description_outlined,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: symptomsController,
                      decoration: _buildInputDecoration(
                        "Patient's Symptoms",
                        Icons.sick_outlined,
                      ),
                      maxLines: 2,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DropdownButtonFormField<bool>(
                      decoration: _buildInputDecoration(
                        "Is home care currently being provided?",
                        Icons.home_outlined,
                      ),
                      initialValue: _isHomeCareProvided,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.normal,
                        color: AppColors.text,
                      ),
                      items: const [
                        DropdownMenuItem(value: true, child: Text("Yes")),
                        DropdownMenuItem(value: false, child: Text("No")),
                      ],
                      onChanged: (v) => setState(() => _isHomeCareProvided = v),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: homeCareVisitController,
                      decoration: _buildInputDecoration(
                        "Home Care Visit",
                        Icons.event_repeat_outlined,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: notesController,
                      decoration: _buildInputDecoration(
                        "Notes",
                        Icons.notes_outlined,
                      ),
                      maxLines: 3,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      bottomSheet: Container(
        padding: EdgeInsets.fromLTRB(
          AppInsets.screenHorizontal(context),
          AppSpacing.sm,
          AppInsets.screenHorizontal(context),
          AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: AppColors.surfaceFloating,
          border: const Border(top: BorderSide(color: AppColors.border)),
          boxShadow: AppShadow.medium,
        ),
        child: SafeArea(
          top: false,
          child: AppPrimaryButton(
            label: isEditing ? "Update Patient" : "Register Patient",
            icon: isEditing ? Icons.save_outlined : Icons.person_add_alt_1,
            fullWidth: true,
            loading: _isLoading,
            onPressed: _isLoading ? null : _handleSubmit,
          ),
        ),
      ),
      contentMaxWidth: 900,
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return AppCard(
      padding: AppInsets.card,
      surfaceLevel: AppSurfaceLevel.elevated,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _patientIconBackground,
                  borderRadius: AppRadius.sm,
                ),
                child: Icon(
                  icon,
                  color: _patientPrimary,
                  size: AppIcons.normal,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(title, style: Theme.of(context).textTheme.titleSmall),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          ...children,
        ],
      ),
    );
  }

  Widget _volunteerSelector() {
    if (volunteers.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Autocomplete<Volunteer>(
          key: ValueKey(
            'patient-volunteer-autocomplete-$_volunteerFieldVersion',
          ),
          displayStringForOption: _volunteerLabel,
          optionsBuilder: (textEditingValue) {
            final query = textEditingValue.text.trim().toLowerCase();
            if (query.isEmpty) return volunteers;
            return volunteers.where((volunteer) => volunteer.matches(query));
          },
          onSelected: (volunteer) {
            setState(() {
              _selectedVolunteer = volunteer;
              volunteerNameController.text = volunteer.name;
              volunteerContactController.text = volunteer.phone;
            });
          },
          fieldViewBuilder:
              (context, controller, focusNode, onEditingComplete) {
                if (_selectedVolunteer != null) {
                  final selectedLabel = _volunteerLabel(_selectedVolunteer!);
                  if (controller.text != selectedLabel) {
                    controller.value = TextEditingValue(
                      text: selectedLabel,
                      selection: TextSelection.collapsed(
                        offset: selectedLabel.length,
                      ),
                    );
                  }
                }
                return TextFormField(
                  controller: controller,
                  focusNode: focusNode,
                  onEditingComplete: onEditingComplete,
                  onChanged: (value) {
                    final selected = _selectedVolunteer;
                    setState(() {
                      if (selected != null &&
                          value.trim() != _volunteerLabel(selected)) {
                        _selectedVolunteer = null;
                        volunteerNameController.clear();
                        volunteerContactController.clear();
                      }
                    });
                  },
                  decoration: _buildInputDecoration(
                    "Volunteer",
                    Icons.volunteer_activism_outlined,
                  ).copyWith(hintText: "Search volunteer"),
                  validator: (value) {
                    if ((value ?? '').trim().isEmpty) return null;
                    return _selectedVolunteer == null
                        ? 'Select an existing volunteer'
                        : null;
                  },
                );
              },
        ),
        if (_selectedVolunteer != null) ...[
          const SizedBox(height: AppSpacing.sm),
          _selectedVolunteerCard(),
        ],
      ],
    );
  }

  Widget _selectedVolunteerCard() {
    final volunteer = _selectedVolunteer!;
    return Container(
      padding: AppInsets.md,
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: AppRadius.md,
        border: Border.all(color: _patientIconBackground),
      ),
      child: Row(
        children: [
          const Icon(Icons.badge_outlined, color: _patientPrimary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  volunteer.name,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: _patientPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  [
                    volunteer.phone,
                    if (volunteer.phone2.trim().isNotEmpty) volunteer.phone2,
                    volunteer.locationLabel,
                  ].join(' - '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Clear volunteer',
            onPressed: () {
              setState(() {
                _selectedVolunteer = null;
                _volunteerFieldVersion++;
                volunteerNameController.clear();
                volunteerContactController.clear();
              });
            },
            icon: const Icon(Icons.close, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  String _volunteerLabel(Volunteer volunteer) {
    final details = [
      if (volunteer.phone.isNotEmpty) volunteer.phone,
      if (volunteer.phone2.isNotEmpty) volunteer.phone2,
      if (volunteer.place.isNotEmpty) volunteer.place,
      if (volunteer.ward.isNotEmpty) 'Ward\u00A0${volunteer.ward}',
    ].join(' - ');
    return details.isEmpty ? volunteer.name : '${volunteer.name} - $details';
  }

  Future<void> _handleSubmit() async {
    final isValid = _formKey.currentState!.validate();
    final genderSelected = _gender != null;

    // Trigger rebuild to show gender error if needed
    if (!genderSelected) setState(() {});

    if (isValid && genderSelected) {
      setState(() => _isLoading = true);

      try {
        final patientData = Patient(
          id: widget.patient?.id,
          name: CapitalizeWordsInputFormatter.capitalizeWords(
            nameController.text.trim(),
          ),
          relation: relationController.text.trim(),
          gender: _gender!,
          address: addressController.text.trim(),
          phone: phoneController.text.trim(),
          phone2: phone2Controller.text.trim().isEmpty
              ? null
              : phone2Controller.text.trim(),
          caregiverName: caregiverNameController.text.trim().isEmpty
              ? null
              : caregiverNameController.text.trim(),
          age: int.parse(ageController.text),
          place: placeController.text.trim(),
          village: _selectedVillage!,
          ward: _selectedWardTitle == null
              ? null
              : normalizeWardNumberValue(_selectedWardTitle),
          currentWardId: _selectedCurrentWardId,
          locationLink: locationLinkController.text.trim().isEmpty
              ? null
              : locationLinkController.text.trim(),
          volunteerName: _selectedVolunteer?.name,
          volunteerContact: _selectedVolunteer?.phone,
          volunteerId: _selectedVolunteer?.id,
          disease: _selectedDiseases,
          plan: _selectedPlan ?? '',
          rationCard: _selectedRationCard,
          caseSheetNumber: widget.patient == null
              ? null
              : (caseSheetNumberController.text.trim().isEmpty
                  ? null
                  : caseSheetNumberController.text.trim()),
          symptoms: widget.patient == null
              ? const []
              : symptomsController.text
                  .split(RegExp(r'[,;\n]+'))
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toList(),
          notes: widget.patient == null
              ? null
              : (notesController.text.trim().isEmpty
                  ? null
                  : notesController.text.trim()),
          isHomeCareProvided:
              widget.patient == null ? null : _isHomeCareProvided,
          homeCareVisit: widget.patient == null
              ? null
              : (homeCareVisitController.text.trim().isEmpty
                  ? null
                  : homeCareVisitController.text.trim()),
          registerId: widget.patient?.registerId,
          registrationDate: _registrationDate,
        );

        if (widget.patient != null) {
          var updated = await PatientService.updatePatient(
            widget.patient!.id!,
            patientData,
          );

          // Optimistic update: If API response lacks locationLink but we sent it, preserve it
          if (updated.locationLink == null &&
              patientData.locationLink != null) {
            updated = updated.copyWith(locationLink: patientData.locationLink);
          }

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text("Patient updated successfully"),
                backgroundColor: AppColors.success,
                behavior: SnackBarBehavior.floating,
              ),
            );
            Navigator.pop(context, updated);
          }
        } else {
          await PatientService.createPatient(patientData);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text("Patient registered successfully"),
                backgroundColor: AppColors.success,
                behavior: SnackBarBehavior.floating,
              ),
            );
            Navigator.pop(context, true);
          }
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("Failed: ${e.toString()}"),
              backgroundColor: AppColors.danger,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } finally {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    }
  }
}

class _DialogTitle extends StatelessWidget {
  const _DialogTitle({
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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: const BoxDecoration(
            color: AppColors.primaryLight,
            borderRadius: AppRadius.md,
          ),
          child: Icon(icon, color: AppColors.primary, size: AppIcons.large),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class CapitalizeWordsInputFormatter extends TextInputFormatter {
  const CapitalizeWordsInputFormatter();

  static String capitalizeWords(String text) {
    if (text.isEmpty) return text;
    return text.replaceAllMapped(
      RegExp(r'\b[a-z]'),
      (match) => match.group(0)!.toUpperCase(),
    );
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      return newValue;
    }

    final formattedText = capitalizeWords(newValue.text);
    if (formattedText == newValue.text) {
      return newValue;
    }

    return newValue.copyWith(
      text: formattedText,
      selection: newValue.selection,
    );
  }
}
