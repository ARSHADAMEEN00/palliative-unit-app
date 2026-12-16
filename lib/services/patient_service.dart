import '../models/patient.dart';
import 'api_config.dart';
import 'api_service.dart';
import 'app_cache.dart';

/// Patient service for CRUD operations via the backend API.
class PatientService {
  PatientService._();

  static const _prefix = 'patients:';
  static const _ttl = Duration(minutes: 5);

  static Future<({int alive, int newAlive})> homeCounts() {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month).toUtc();
    return AppCache.get(
      'patients:summary:$start',
      ttl: _ttl,
      loader: () async {
        final uri = Uri.parse(ApiConfig.patientsEndpoint).replace(
          queryParameters: {
            'view': 'summary',
            'monthStart': start.toIso8601String(),
            'filter': 'alive',
          },
        );
        final result = await ApiService.get<Map<String, dynamic>>(
          uri.toString(),
        );
        final data = result.data;
        if (data == null) throw Exception(result.error);
        if (data['patients'] is List) {
          final legacy = PatientListResponse.fromJson(data);
          return (
            alive: legacy.counts.aliveCount,
            newAlive: legacy.patients
                .where((p) => p.createdAt?.isBefore(start) == false)
                .length,
          );
        }
        return (
          alive: data['aliveCount'] as int,
          newAlive: data['newAliveCount'] as int,
        );
      },
    );
  }

  static Future<({List<Patient> patients, PatientCounts? counts, bool hasMore})>
  page({
    required String filter,
    required String view,
    required String term,
    int offset = 0,
    bool includeCounts = true,
    bool exactName = false,
    String? village,
    String? ward,
    List<String>? currentWardIds,
  }) async {
    final uri = Uri.parse(ApiConfig.patientsEndpoint).replace(
      queryParameters: {
        'view': view,
        if (!includeCounts) 'counts': 'skip',
        if (exactName) 'exactName': 'true',
        'filter': filter,
        'term': term,
        'offset': '$offset',
        'limit': '25',
        if (village != null) 'village': village,
        if (ward != null) 'ward': ward,
        if (currentWardIds?.isNotEmpty == true)
          'currentWardIds': currentWardIds!.join(','),
      },
    );
    final result = await ApiService.get<Map<String, dynamic>>(uri.toString());
    final data = result.data;
    if (data == null) {
      throw Exception(result.error ?? 'Failed to fetch patients');
    }
    final response = PatientListResponse.fromJson(data);
    final patients = response.patients;
    // Older servers ignore view/term and return the complete list.
    if (!data.containsKey('hasMore') && term.isNotEmpty) {
      patients.removeWhere(
        (p) => ![
          p.name,
          p.registerId,
          if (view != 'list') p.place,
          if (view != 'picker') p.phone,
          if (view == 'visit' || view == 'assessment') p.phone2,
          if (view == 'assessment') p.address,
          if (view == 'list' || view == 'assessment') p.village,
        ].any((v) => v?.toLowerCase().contains(term.toLowerCase()) == true),
      );
    }
    if (view == 'assessment' && !data.containsKey('hasMore')) {
      patients.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
    }
    return (
      patients: patients,
      counts: data['counts'] == null ? null : response.counts,
      hasMore: data['hasMore'] == true,
    );
  }

  /// Get all patients from the API. Adapter for legacy calls.
  static Future<List<Patient>> getAllPatients({bool? isDead}) async {
    String filter = 'all';
    if (isDead == true) {
      filter = 'dead';
    } else if (isDead == false) {
      filter = 'alive';
    }

    final response = await getPatientsList(filter: filter);
    return response.patients;
  }

  /// Get patients with filter and counts.
  /// Results are cached per unique [filter] string when no village/ward
  /// filter is applied. Filtered sub-views are always fetched live.
  static Future<PatientListResponse> getPatientsList({
    String filter = 'all',
    String? village,
    String? ward,
    List<String>? currentWardIds,
  }) async {
    final hasSubFilter =
        (village != null && village.isNotEmpty) ||
        (ward != null && ward.isNotEmpty);
    final hasOperationalWardFilter = currentWardIds?.isNotEmpty == true;

    // Only cache unfiltered list views — village/ward sub-views are live
    if (!hasSubFilter && !hasOperationalWardFilter) {
      return AppCache.get<PatientListResponse>(
        'patients:$filter',
        ttl: _ttl,
        loader: () => _fetchPatientsList(
          filter: filter,
          village: village,
          ward: ward,
          currentWardIds: currentWardIds,
        ),
      );
    }

    return _fetchPatientsList(
      filter: filter,
      village: village,
      ward: ward,
      currentWardIds: currentWardIds,
    );
  }

  static Future<PatientListResponse> _fetchPatientsList({
    String filter = 'all',
    String? village,
    String? ward,
    List<String>? currentWardIds,
  }) async {
    String query =
        '${ApiConfig.patientsEndpoint}?filter=$filter&populate=createdBy';
    if (village != null && village.isNotEmpty) {
      query += '&village=${Uri.encodeComponent(village)}';
    }
    if (ward != null && ward.isNotEmpty) {
      query += '&ward=${Uri.encodeComponent(ward)}';
    }
    if (currentWardIds != null && currentWardIds.isNotEmpty) {
      query +=
          '&currentWardIds=${Uri.encodeComponent(currentWardIds.join(','))}';
    }
    final result = await ApiService.get<dynamic>(query);

    if (result.isSuccess && result.data != null) {
      if (result.data is Map<String, dynamic>) {
        return PatientListResponse.fromJson(
          result.data as Map<String, dynamic>,
        );
      } else if (result.data is List) {
        final list = (result.data as List)
            .map((json) => Patient.fromJson(json as Map<String, dynamic>))
            .toList();

        final allCount = list.length;
        final deadCount = list.where((p) => p.isDead).length;
        final aliveCount = list.where((p) => !p.isDead).length;

        return PatientListResponse(
          patients: list,
          counts: PatientCounts(
            allCount: allCount,
            deadCount: deadCount,
            aliveCount: aliveCount,
          ),
        );
      }
    }

    throw Exception(result.error ?? 'Failed to fetch patients');
  }

  /// Get a single patient by ID. Cached for [_ttl].
  static Future<Patient> getPatientById(String id) async {
    return AppCache.get<Patient>(
      '$_prefix$id',
      ttl: _ttl,
      loader: () async {
        final result = await ApiService.get<Map<String, dynamic>>(
          '${ApiConfig.patientsEndpoint}/$id?populate=createdBy',
        );

        if (result.isSuccess && result.data != null) {
          return Patient.fromJson(result.data!);
        }

        throw Exception(result.error ?? 'Failed to fetch patient');
      },
    );
  }

  /// Create a new patient and invalidate the patients cache.
  static Future<Patient> createPatient(Patient patient) async {
    final result = await ApiService.post<Map<String, dynamic>>(
      ApiConfig.patientsEndpoint,
      body: patient.toJson(),
    );

    if (result.isSuccess && result.data != null) {
      AppCache.invalidatePrefix(_prefix);
      AppCache.invalidatePrefix('home_visits:');
      return Patient.fromJson(result.data!);
    }

    throw Exception(result.error ?? 'Failed to create patient');
  }

  /// Update an existing patient and invalidate the patients cache.
  static Future<Patient> updatePatient(String id, Patient patient) async {
    final result = await ApiService.put<Map<String, dynamic>>(
      '${ApiConfig.patientsEndpoint}/$id',
      body: patient.toJson(),
    );

    if (result.isSuccess && result.data != null) {
      AppCache.invalidatePrefix(_prefix);
      AppCache.invalidatePrefix('home_visits:');
      return Patient.fromJson(result.data!);
    }

    throw Exception(result.error ?? 'Failed to update patient');
  }

  /// Delete a patient and invalidate the patients cache.
  static Future<bool> deletePatient(String id) async {
    final result = await ApiService.delete('${ApiConfig.patientsEndpoint}/$id');

    if (result.isSuccess) {
      AppCache.invalidatePrefix(_prefix);
      AppCache.invalidatePrefix('home_visits:');
      return true;
    }

    throw Exception(result.error ?? 'Failed to delete patient');
  }

  /// Search patients by name or register number — always live, bypasses cache.
  static Future<List<Patient>> searchPatients(
    String query, {
    bool? isDead,
  }) async {
    String searchQuery =
        '${ApiConfig.patientsEndpoint}?search=${Uri.encodeComponent(query)}&populate=createdBy';
    if (isDead != null) {
      searchQuery += '&isDead=$isDead';
    }

    final result = await ApiService.get<dynamic>(searchQuery);

    if (result.isSuccess && result.data != null) {
      if (result.data is Map<String, dynamic>) {
        final rawList = (result.data as Map<String, dynamic>)['patients'];
        if (rawList is List) {
          return rawList
              .map((json) => Patient.fromJson(json as Map<String, dynamic>))
              .toList();
        }
      } else if (result.data is List) {
        return (result.data as List)
            .map((json) => Patient.fromJson(json as Map<String, dynamic>))
            .toList();
      }
      return [];
    }

    throw Exception(result.error ?? 'Failed to search patients');
  }
}
