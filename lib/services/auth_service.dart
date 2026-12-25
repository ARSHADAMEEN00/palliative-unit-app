import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:oruma_app/services/api_config.dart';
import 'package:oruma_app/services/app_cache.dart';
import 'package:oruma_app/services/credential_store.dart';
import 'package:oruma_app/services/feature_permissions.dart';
import 'package:oruma_app/services/pdf_jobs.dart';
import 'package:oruma_app/services/ad_eligibility.dart';

class PasswordChangeResult {
  const PasswordChangeResult._({
    required this.isSuccess,
    required this.message,
  });

  const PasswordChangeResult.success([String message = 'Password updated'])
    : this._(isSuccess: true, message: message);

  const PasswordChangeResult.failure(String message)
    : this._(isSuccess: false, message: message);

  final bool isSuccess;
  final String message;
}

class UsernameUpdateResult {
  const UsernameUpdateResult._({
    required this.isSuccess,
    required this.message,
    this.username,
  });

  const UsernameUpdateResult.success({
    required String message,
    required String username,
  }) : this._(isSuccess: true, message: message, username: username);

  const UsernameUpdateResult.failure(String message)
    : this._(isSuccess: false, message: message);

  final bool isSuccess;
  final String message;
  final String? username;
}

class AccountDeletionResult {
  const AccountDeletionResult._({
    required this.isSuccess,
    required this.message,
  });

  const AccountDeletionResult.success([
    String message = 'Account deleted successfully',
  ]) : this._(isSuccess: true, message: message);

  const AccountDeletionResult.failure(String message)
    : this._(isSuccess: false, message: message);

  final bool isSuccess;
  final String message;
}

class AuthService with ChangeNotifier {
  // Use ApiConfig to get the correct base URL
  String get _baseUrl => '${ApiConfig.baseUrl}/auth';

  String? _token;
  String? get token => _token;

  String? _role;
  String? get role => _role;

  bool _isFirstLogin = false;
  bool get isFirstLogin => _isFirstLogin;

  bool _isAccessBlocked = false;
  bool get isAccessBlocked => _isAccessBlocked;

  String? _accessBlockedMessage;
  String? get accessBlockedMessage => _accessBlockedMessage;

  Map<String, dynamic>? _accessBlockedSupport;
  Map<String, dynamic>? get accessBlockedSupport => _accessBlockedSupport;

  FeaturePermissionSnapshot? _featurePermissions;
  FeaturePermissionSnapshot? get featurePermissions => _featurePermissions;

  bool _featurePermissionsLoaded = false;
  bool get featurePermissionsLoaded => _featurePermissionsLoaded;

  String? _loginErrorMessage;
  String? get loginErrorMessage => _loginErrorMessage;

  bool get isAuthenticated => _token != null;
  bool get isAdmin => _role == 'admin';
  bool get isStaff => _role == 'staff';
  bool get isMember => _role == 'member';
  bool get isVolunteer => _role == 'volunteer';
  bool get isPublicUser => _role == 'public';

  String get approvalStatus =>
      _cleanString(_user?['approvalStatus'])?.toLowerCase() ?? 'approved';
  bool get isVolunteerApproved => !isVolunteer || approvalStatus == 'approved';
  bool get isVolunteerPending => isVolunteer && approvalStatus == 'pending';
  bool get isVolunteerDeclined => isVolunteer && approvalStatus == 'declined';
  bool get isVolunteerRemoved => approvalStatus == 'removed';
  bool get isRemovedFromUnit => approvalStatus == 'removed';
  bool get isEmailVerified =>
      isAdmin || _role == 'superadmin' || _user?['emailVerified'] == true;
  bool get canVolunteerRegisterPatient =>
      canAccessPatients &&
      isVolunteer &&
      isVolunteerApproved &&
      (_user?['emailVerified'] == true);
  bool get canSubmitPatientEnquiry =>
      canAccessPatients &&
      isEmailVerified &&
      ((isVolunteer && isVolunteerApproved) || isPublicUser);
  String? get volunteerId => _cleanString(_user?['volunteerId']);
  String? get userPhone => _cleanString(_user?['phone']);
  String? get userPhone2 => _cleanString(_user?['phone2']);
  String? get userVillage => _cleanString(_user?['village']);
  String? get userWard => _cleanString(_user?['ward']);
  String? get userPlace => _cleanString(_user?['place']);
  String? get userAddress => _cleanString(_user?['address']);
  String? get userId => _cleanString(_user?['id'] ?? _user?['_id']);
  String? get userEmail => _cleanString(_user?['email']);
  String? get userDisplayName => _cleanString(_user?['name']);
  String? get username => _cleanString(_user?['username']);

  Set<String>? get permittedModuleIds {
    final value = _user?['permittedModuleIds'];
    if (value is! List) return null;
    return value.map((item) => item.toString()).toSet();
  }

  bool get canCreate =>
      _role == 'admin' || _role == 'staff' || _role == 'member';
  bool get canEdit => _role == 'admin' || _role == 'staff' || _role == 'member';
  bool get canDelete => _role == 'admin';
  bool get canInitiatePatientTransfer =>
      _role == 'admin' || _role == 'staff' || _role == 'superadmin';
  bool get canCall => !isVolunteer && !isPublicUser;
  bool get canViewContactNumbers => !isVolunteer && !isPublicUser;
  bool get canViewPatientDetails =>
      !isPublicUser && (!isVolunteer || isVolunteerApproved);
  bool get canViewHomeVisitDetails =>
      !isPublicUser && (!isVolunteer || isVolunteerApproved);
  bool get canAccessPatients => hasFeature(AppFeature.patients);
  bool get canAccessHomeVisits => hasFeature(AppFeature.homeVisits);
  bool get canAccessVolunteers => hasFeature(AppFeature.volunteers);
  bool get canManageVolunteerRequests =>
      (isAdmin || isStaff || isMember) && canAccessVolunteers;
  bool get canManagePatientEnquiries =>
      (isAdmin || isStaff) && canAccessPatients;
  bool get canAccessSocialSupport => hasFeature(AppFeature.socialSupport);
  bool get canAccessEquipment => hasFeature(AppFeature.equipment);
  bool get canAccessEquipmentDistribution =>
      hasFeature(AppFeature.equipmentDistribution);
  bool get canAccessMedicineMaster => hasFeature(AppFeature.medicineMaster);
  bool get canAccessMedicineStock => hasFeature(AppFeature.medicineStock);
  bool get canAccessMedicineSupply => hasFeature(AppFeature.medicineSupply);
  bool get canAccessMedicine =>
      canAccessMedicineMaster ||
      canAccessMedicineStock ||
      canAccessMedicineSupply;
  bool get canAccessNHC => hasFeature(AppFeature.nhcAssessment);
  bool get canAccessNHCReport => hasFeature(AppFeature.nhcPdf);
  bool get canAccessPatientPdf => hasFeature(AppFeature.patientPdf);
  bool get canAccessReports {
    final explicitModules = permittedModuleIds;
    if (explicitModules == null) {
      return (isAdmin || isMember || isVolunteer) &&
          hasFeature(AppFeature.advancedReports);
    }
    return hasFeature(AppFeature.advancedReports);
  }

  Set<String> get enabledFeatureIds =>
      _featurePermissions?.enabledFeatureIds ??
      _stringSet(_user?['enabledFeatureIds'] ?? unit?['enabledFeatureIds']);

  bool hasFeature(String featureId) {
    if (_role == 'superadmin') return true;
    if (isPublicUser) return featureId == AppFeature.patients;
    if (!isVolunteerApproved) return false;
    final explicitModules = permittedModuleIds;
    final permissionModule = _permissionModuleForFeature(featureId);
    if (explicitModules != null &&
        !explicitModules.contains(permissionModule) &&
        !FeatureAccessPolicy.isRequiredForRole(_role, featureId)) {
      return false;
    }
    if (explicitModules == null &&
        !FeatureAccessPolicy.roleAllows(_role, featureId)) {
      return false;
    }
    if (_featurePermissionsLoaded) {
      return _featurePermissions?.has(featureId) ?? false;
    }
    return _legacyFeatureAccess(featureId);
  }

  String _permissionModuleForFeature(String featureId) {
    return switch (featureId) {
      AppFeature.patientPdf => AppFeature.patients,
      AppFeature.nhcPdf => AppFeature.nhcAssessment,
      AppFeature.analytics ||
      AppFeature.backupExport => AppFeature.advancedReports,
      _ => featureId,
    };
  }

  static const _cachedUserKey = 'cached_user_profile';

  Future<void> init() async {
    final credentials = await CredentialStore.read();
    _token = credentials.token;
    _role = credentials.role == 'user' ? 'volunteer' : credentials.role;
    AppCache.currentUnitId = credentials.unitId;

    final prefs = await SharedPreferences.getInstance();
    final cachedUserJson = prefs.getString(_cachedUserKey);
    if (cachedUserJson != null) {
      try {
        final decoded = jsonDecode(cachedUserJson);
        if (decoded is Map<String, dynamic>) {
          _user = decoded;
          _applyFeaturePermissions(decoded);
          final userUnit = _cleanString(
            decoded['unitId'] ?? decoded['unit']?['id'],
          );
          if (userUnit != null && userUnit.isNotEmpty) {
            AppCache.currentUnitId = userUnit;
          }
        }
      } catch (_) {}
    }

    if (kDebugMode) {
      debugPrint('Auth service initialized. Role: $_role');
    }
    if (_token != null) {
      await _loadProfile(startup: true);
    }
    notifyListeners();
  }

  Future<bool> login(String identifier, String password) async {
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          // Sending both fields keeps sign-in compatible during a staggered
          // mobile/backend rollout.
          'email': identifier,
          'identifier': identifier,
          'password': password,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        _isAccessBlocked = false;
        _accessBlockedMessage = null;
        _accessBlockedSupport = null;
        _loginErrorMessage = null;
        _token = data['token'];
        _role = data['role']; // Get role from response
        final loginUnitId = _cleanString(data['unitId'] ?? data['unit']?['id']);
        AppCache.currentUnitId = loginUnitId;
        AppCache.clear();
        _user = data;
        _applyFeaturePermissions(data);

        final prefs = await SharedPreferences.getInstance();

        // This non-sensitive marker controls onboarding only. Credentials are
        // stored separately in encrypted platform storage.
        final wasLoggedInBefore =
            prefs.getBool('has_logged_in_before') ?? false;
        _isFirstLogin = !wasLoggedInBefore;

        await CredentialStore.write(
          token: _token!,
          role: _role,
          unitId: loginUnitId,
        );
        await prefs.setBool('has_logged_in_before', true);

        if (kDebugMode) {
          debugPrint('Login successful. Role: $_role');
        }

        // Fetch user profile after successful login
        await _loadProfile(startup: true);

        notifyListeners();
        return true;
      }
      await _handleAuthFailure(response);
      return false;
    } catch (e) {
      if (kDebugMode) debugPrint('Login error: $e');
      _loginErrorMessage = 'Unable to connect. Please try again.';
      return false;
    }
  }

  Future<UsernameUpdateResult> updateUsername(String username) async {
    if (_token == null) {
      return const UsernameUpdateResult.failure(
        'Your session has expired. Please sign in again.',
      );
    }

    try {
      final response = await http.patch(
        Uri.parse('$_baseUrl/username'),
        headers: headers,
        body: jsonEncode({'username': username}),
      );
      Map<String, dynamic> data = {};
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) data = Map<String, dynamic>.from(decoded);
      } catch (_) {}

      if (response.statusCode == 200) {
        final savedUsername = _cleanString(data['username']) ?? username;
        _user?['username'] = savedUsername;
        try {
          final prefs = await SharedPreferences.getInstance();
          if (_user != null) {
            await prefs.setString(_cachedUserKey, jsonEncode(_user));
          }
        } catch (_) {}
        notifyListeners();
        return UsernameUpdateResult.success(
          message:
              data['message']?.toString() ?? 'Username updated successfully',
          username: savedUsername,
        );
      }

      return UsernameUpdateResult.failure(
        data['error']?.toString() ?? 'Unable to update username',
      );
    } catch (error) {
      if (kDebugMode) debugPrint('Username update error: $error');
      return const UsernameUpdateResult.failure(
        'Unable to connect. Please try again.',
      );
    }
  }

  Future<PasswordChangeResult> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (_token == null) {
      return const PasswordChangeResult.failure(
        'Your session has expired. Please sign in again.',
      );
    }

    try {
      final response = await http.patch(
        Uri.parse('$_baseUrl/password'),
        headers: headers,
        body: jsonEncode({
          'currentPassword': currentPassword,
          'newPassword': newPassword,
        }),
      );
      Map<String, dynamic> data = {};
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) data = Map<String, dynamic>.from(decoded);
      } catch (_) {}

      if (response.statusCode == 200) {
        return PasswordChangeResult.success(
          data['message']?.toString() ?? 'Password updated successfully',
        );
      }

      return PasswordChangeResult.failure(
        data['error']?.toString() ?? 'Unable to update password',
      );
    } catch (error) {
      if (kDebugMode) debugPrint('Password change error: $error');
      return const PasswordChangeResult.failure(
        'Unable to connect. Please try again.',
      );
    }
  }

  Map<String, dynamic>? _user;
  Map<String, dynamic>? get user => _user;

  Map<String, dynamic>? get unit {
    final value = _user?['unit'];
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  String? get unitId => _cleanString(_user?['unitId'] ?? unit?['id']);

  bool get wardRestrictionEnabled {
    final value =
        unit?['wardRestrictionEnabled'] ?? unit?['ward_restriction_enabled'];
    if (value is bool) return value;
    return value?.toString().toLowerCase() == 'true';
  }

  bool get lsgWardStructureReadOnly {
    final value =
        unit?['lsgWardStructureReadOnly'] ??
        unit?['lsg_ward_structure_read_only'];
    if (value is bool) return value;
    return value?.toString().toLowerCase() == 'true';
  }

  int get unitStaffLimit {
    final value = unit?['staffLimit'] ?? unit?['staff_limit'];
    final parsed = int.tryParse(value?.toString() ?? '');
    return parsed != null && parsed >= 0 ? parsed : 1;
  }

  String get unitName => _firstText([
    unit?['name'],
    _user?['unitName'],
  ], fallback: 'Palliative App');

  bool get hasAboutUs {
    final flag = unit?['has_about_us'] ?? unit?['hasAboutUs'];
    if (flag is bool) return flag;
    if (flag is String) return flag.toLowerCase() == 'true';
    return false;
  }

  void updateAboutUsStatus(bool hasStory) {
    if (_user != null && _user!['unit'] is Map) {
      if (hasAboutUs == hasStory) return;
      (_user!['unit'] as Map)['has_about_us'] = hasStory;
      (_user!['unit'] as Map)['hasAboutUs'] = hasStory;
      notifyListeners();
    }
  }

  String get unitLocation {
    final locationParts = [
      _cleanString(unit?['village']),
      _cleanString(unit?['district']),
    ].whereType<String>().toList();
    if (locationParts.isNotEmpty) return locationParts.join(', ');
    return _firstText([unit?['address']], fallback: 'Healthcare Management');
  }

  String? get unitLogo => _cleanString(unit?['logo']);
  String? get unitAppIcon => _cleanString(unit?['appIcon']);
  String? get unitSupportQr => _cleanString(unit?['supportQr']);
  List<String> get unitContactPhones {
    final phones = unit?['contactPhones'];
    if (phones is List) {
      return phones
          .map((e) => _cleanString(e) ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
    } else if (phones is String && phones.trim().isNotEmpty) {
      return phones
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return [];
  }

  String? get unitCode => _cleanString(unit?['code'] ?? unit?['unitCode']);
  String? get unitVillage => _cleanString(unit?['village']);
  String? get unitDistrict => _cleanString(unit?['district']);
  String? get unitAddress => _cleanString(unit?['address']);
  String roleLabel(String? role) {
    final normalized = role?.trim().toLowerCase() ?? '';
    final labels = unit?['roleLabels'];
    if (labels is Map) {
      final custom = _cleanString(labels[normalized]);
      if (custom != null) return custom;
    }

    return switch (normalized) {
      'admin' => 'Administrator',
      'staff' => 'Staff',
      'member' => 'Member',
      'volunteer' => 'Volunteer',
      'public' => 'Public user',
      'superadmin' => 'Super administrator',
      _ => 'User',
    };
  }

  String? get unitContactEmail =>
      _cleanString(unit?['contactEmail'] ?? _supportValue('email'));
  String? get unitNotes => _cleanString(unit?['notes']);
  String? get unitWorkingTime => _cleanString(
    unit?['workingTime'] ?? unit?['working_time'] ?? _user?['workingTime'],
  );

  Future<void> updateUnitWorkingTime(String? workingTime) async {
    final cleaned = _cleanString(workingTime);
    _user ??= <String, dynamic>{'unit': <String, dynamic>{}};
    if (_user!['unit'] is! Map) {
      _user!['unit'] = <String, dynamic>{};
    }
    (_user!['unit'] as Map)['workingTime'] = cleaned;
    (_user!['unit'] as Map)['working_time'] = cleaned;
    _user!['workingTime'] = cleaned;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cachedUserKey, jsonEncode(_user));
    } catch (_) {}
    notifyListeners();
  }

  String? get unitStatus =>
      _cleanString(unit?['status'] ?? _user?['status'])?.toLowerCase();
  String? get unitSubscriptionStatus => _cleanString(
    unit?['subscriptionStatus'] ?? _user?['subscriptionStatus'],
  )?.toLowerCase();
  bool get isTrialUnit =>
      unitStatus == 'trial' || unitSubscriptionStatus == 'trial';
  bool get shouldShowAds => AdEligibility.shouldShowAds(
    isAuthenticated: isAuthenticated,
    isAccessBlocked: isAccessBlocked,
    role: role,
    subscriptionStatus: unitSubscriptionStatus ?? unitStatus,
  );

  String? get unitSupportName =>
      _cleanString(_supportValue('name')) ?? unitName;

  String? get unitSupportEmail =>
      _cleanString(_supportValue('email')) ??
      _cleanString(unit?['contactEmail']);

  String? get unitSupportPhone =>
      _cleanString(_supportValue('phone')) ??
      (unitContactPhones.isNotEmpty ? unitContactPhones.first : null);

  String? get unitSupportPhoneDial {
    final phone = unitSupportPhone;
    if (phone == null) return null;
    final normalized = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    return normalized.isEmpty ? null : normalized;
  }

  DateTime? _startupProfileAt;

  Future<void> bootstrapProfile() async {
    final loaded = _startupProfileAt;
    _startupProfileAt = null;
    if (loaded != null &&
        DateTime.now().difference(loaded) < const Duration(seconds: 10)) {
      return;
    }
    await fetchUserProfile();
  }

  Future<void> fetchUserProfile() => _loadProfile();

  Future<void> _loadProfile({bool startup = false}) async {
    _startupProfileAt = null;
    final session = _token;
    if (session == null) return;

    try {
      final response = await http.get(
        Uri.parse(ApiConfig.meEndpoint),
        headers: headers,
      );
      if (_token != session) return;

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (jsonEncode(_user) != jsonEncode(data)) AppCache.clear();
        _user = data;
        _role = _cleanString(data['role']) ?? _role;
        _applyFeaturePermissions(data);

        final userUnitId = _cleanString(data['unitId'] ?? data['unit']?['id']);
        if (userUnitId != null && userUnitId.isNotEmpty) {
          if (AppCache.currentUnitId != userUnitId) {
            AppCache.currentUnitId = userUnitId;
            AppCache.clear();
          }
          if (_token != null) {
            await CredentialStore.write(
              token: _token!,
              role: _role,
              unitId: userUnitId,
            );
          }
        } else {
          if (AppCache.currentUnitId != null) {
            AppCache.currentUnitId = null;
            AppCache.clear();
          }
          if (_token != null) {
            await CredentialStore.write(
              token: _token!,
              role: _role,
              unitId: null,
            );
          }
        }

        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_cachedUserKey, jsonEncode(data));
        } catch (_) {}

        if (_token != session) return;
        if (data['featurePermissions'] is! Map) {
          await refreshFeaturePermissions(notify: false);
        }
        if (_token != session) return;
        if (startup) _startupProfileAt = DateTime.now();
        _isAccessBlocked = false;
        _accessBlockedMessage = null;
        _accessBlockedSupport = null;
        notifyListeners();
      } else {
        await _handleAuthFailure(response);
        if (kDebugMode) {
          debugPrint('Failed to fetch profile: ${response.statusCode}');
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error fetching profile: $e');
    }
  }

  Future<void> refreshFeaturePermissions({bool notify = true}) async {
    if (_token == null) return;

    final result = await const FeaturePermissionService()
        .fetchFeaturePermissions();
    if (result.isSuccess && result.data != null) {
      _featurePermissions = result.data;
      _featurePermissionsLoaded = true;
      if (notify) notifyListeners();
    }
  }

  Future<void> logout({bool revokeServerSession = true}) async {
    if (revokeServerSession && _token != null) {
      try {
        await http
            .post(Uri.parse(ApiConfig.logoutEndpoint), headers: headers)
            .timeout(const Duration(seconds: 5));
      } catch (error) {
        if (kDebugMode) debugPrint('Server logout error: $error');
      }
    }

    _startupProfileAt = null;
    _token = null;
    _role = null;
    _user = null;
    _featurePermissions = null;
    _featurePermissionsLoaded = false;
    _isAccessBlocked = false;
    _accessBlockedMessage = null;
    _accessBlockedSupport = null;
    _loginErrorMessage = null;
    AppCache.currentUnitId = null;
    // Clear all cached data so stale data cannot leak to another user session
    AppCache.clear();
    PdfJobs.clear();
    await CredentialStore.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cachedUserKey);
    } catch (_) {}
    notifyListeners();
  }

  Future<AccountDeletionResult> deleteAccount() async {
    if (_token == null) {
      return const AccountDeletionResult.failure('Please sign in again.');
    }

    try {
      final response = await http
          .delete(Uri.parse(ApiConfig.deleteAccountEndpoint), headers: headers)
          .timeout(ApiConfig.timeout);
      Map<String, dynamic> data = {};
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) data = Map<String, dynamic>.from(decoded);
      } catch (_) {}

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final message =
            data['message']?.toString() ?? 'Account deleted successfully';
        await logout(revokeServerSession: false);
        return AccountDeletionResult.success(message);
      }

      return AccountDeletionResult.failure(
        data['error']?.toString() ?? 'Unable to delete account',
      );
    } catch (error) {
      if (kDebugMode) debugPrint('Account deletion error: $error');
      return const AccountDeletionResult.failure(
        'Unable to connect. Please try again.',
      );
    }
  }

  // Helper to get headers for other services
  Map<String, String> get headers {
    final map = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $_token',
    };
    final currentUnit = unitId ?? AppCache.currentUnitId;
    if (currentUnit != null && currentUnit.isNotEmpty) {
      map['X-Unit-Id'] = currentUnit;
    }
    return map;
  }

  Future<void> _handleAuthFailure(http.Response response) async {
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      data = {};
    }

    if (response.statusCode == 403 &&
        (data['code'] == 'TRIAL_ENDED' ||
            data['code'] == 'SUBSCRIPTION_ENDED')) {
      // Plan access and authentication are separate. Preserve the saved
      // session so renewed access does not force another login.
      _isAccessBlocked = true;
      _accessBlockedMessage =
          data['error']?.toString() ??
          'Your plan access has ended. Contact support team to renew.';
      final support = data['support'];
      _accessBlockedSupport = support is Map
          ? Map<String, dynamic>.from(support)
          : null;
      _loginErrorMessage = null;
      AppCache.clear();
    } else {
      _loginErrorMessage =
          data['error']?.toString() ?? 'Invalid email, username, or password';
    }

    notifyListeners();
  }

  void _applyFeaturePermissions(Map<String, dynamic> data) {
    final direct = data['featurePermissions'];
    final unitData = data['unit'];
    final nested = unitData is Map ? unitData['featurePermissions'] : null;
    final payload = direct is Map
        ? direct
        : nested is Map
        ? nested
        : null;

    if (payload == null) return;
    _featurePermissions = FeaturePermissionSnapshot.fromJson(
      Map<String, dynamic>.from(payload),
    );
    _featurePermissionsLoaded = true;
  }

  bool _legacyFeatureAccess(String featureId) {
    return switch (featureId) {
      AppFeature.patients ||
      AppFeature.homeVisits ||
      AppFeature.volunteers ||
      AppFeature.socialSupport ||
      AppFeature.equipment ||
      AppFeature.equipmentDistribution => true,
      AppFeature.patientPdf => _legacyPlanAllowsPatientPdf(),
      AppFeature.nhcAssessment ||
      AppFeature.nhcPdf ||
      AppFeature.medicineMaster ||
      AppFeature.medicineStock ||
      AppFeature.medicineSupply => !isMember,
      _ => false,
    };
  }

  bool _legacyPlanAllowsPatientPdf() {
    final planId = _cleanString(
      _user?['planId'] ?? unit?['planId'],
    )?.toLowerCase();
    return planId != null && planId != 'starter';
  }

  Object? _supportValue(String key) {
    final support = unit?['helpSupport'];
    if (support is Map<String, dynamic>) return support[key];
    if (support is Map) return support[key];
    return null;
  }

  static String _firstText(List<Object?> values, {required String fallback}) {
    for (final value in values) {
      final cleaned = _cleanString(value);
      if (cleaned != null) return cleaned;
    }
    return fallback;
  }

  static String? _cleanString(Object? value) {
    final text = value?.toString().trim();
    return text == null || text.isEmpty ? null : text;
  }

  static Set<String> _stringSet(Object? value) {
    if (value is! List) return {};
    return value
        .map((item) => item.toString().trim())
        .where((item) => item.isNotEmpty)
        .toSet();
  }

  Future<Map<String, dynamic>> submitUnitRegistrationEnquiry({
    required String unitName,
    required String contactPerson,
    required String email,
    required String phone,
    String? district,
    String? village,
    String? address,
    String? notes,
  }) async {
    try {
      final response = await http.post(
        Uri.parse(ApiConfig.unitRegistrationEnquiryEndpoint),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'unitName': unitName.trim(),
          'contactPerson': contactPerson.trim(),
          'email': email.trim(),
          'phone': phone.trim(),
          if (district != null && district.trim().isNotEmpty)
            'district': district.trim(),
          if (village != null && village.trim().isNotEmpty)
            'village': village.trim(),
          if (address != null && address.trim().isNotEmpty)
            'address': address.trim(),
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        }),
      );

      final dynamic data = jsonDecode(response.body);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return {
          'success': true,
          'message': (data is Map && data['message'] != null)
              ? data['message']
              : 'Enquiry submitted successfully.',
          'data': data is Map ? data['enquiry'] : null,
        };
      } else {
        return {
          'success': false,
          'error':
              (data is Map &&
                  (data['error'] != null || data['message'] != null))
              ? (data['error'] ?? data['message'])
              : 'Failed to submit enquiry.',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error. Please check your connection and try again.',
      };
    }
  }
}
