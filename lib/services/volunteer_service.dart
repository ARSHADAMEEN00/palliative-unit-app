import 'package:oruma_app/models/volunteer.dart';
import 'package:oruma_app/services/api_config.dart';
import 'package:oruma_app/services/api_service.dart';
import 'package:oruma_app/services/app_cache.dart';

class VolunteerService {
  VolunteerService._();

  static const _prefix = 'volunteers:';
  static const _keyAll = 'volunteers:all';
  static const _ttl = Duration(minutes: 10);

  static Future<
    ({
      List<Volunteer> items,
      int approved,
      int pending,
      int matchedApproved,
      int matchedPending,
    })
  >
  directory(int offset, String term, String village, String ward) async {
    final url = Uri.parse(ApiConfig.v2VolunteersEndpoint).replace(
      queryParameters: {
        'view': 'directory',
        'offset': '$offset',
        'term': term,
        if (village != 'All') 'area': village,
        if (ward != 'All') 'wardNumber': ward,
      },
    );
    final result = await ApiService.get<dynamic>(url.toString());
    final data = result.data;
    if (data == null) throw Exception(result.error);
    if (data is List) {
      final rows = data.map((row) => Volunteer.fromJson(row)).toList();
      final matches = rows.where(
        (row) =>
            row.matches(term) &&
            (village == 'All' || row.village == village) &&
            (ward == 'All' || row.ward == ward),
      );
      return (
        items: rows,
        approved: rows.where((v) => v.applicationStatus == 'approved').length,
        pending: rows.where((v) => v.applicationStatus == 'pending').length,
        matchedApproved: matches
            .where((v) => v.applicationStatus == 'approved')
            .length,
        matchedPending: matches
            .where((v) => v.applicationStatus == 'pending')
            .length,
      );
    }
    return (
      items: (data['items'] as List)
          .map((row) => Volunteer.fromJson(row))
          .toList(),
      approved: data['counts']['approved'] as int? ?? 0,
      pending: data['counts']['pending'] as int? ?? 0,
      matchedApproved: data['filtered']['approved'] as int? ?? 0,
      matchedPending: data['filtered']['pending'] as int? ?? 0,
    );
  }

  static Future<int> pendingCount() async {
    final result = await ApiService.get<dynamic>(
      '${ApiConfig.v2VolunteersEndpoint}?status=pending&view=count',
    );
    final data = result.data;
    if (data is List) return data.length;
    if (data is Map) return data['count'] as int;
    throw Exception(result.error);
  }

  static Future<List<Volunteer>> getVolunteers({
    String? search,
    String? village,
    String? ward,
    bool forceRefresh = false,
  }) async {
    final hasFilters =
        (search?.trim().isNotEmpty ?? false) ||
        (village?.trim().isNotEmpty ?? false) ||
        (ward?.trim().isNotEmpty ?? false);

    if (hasFilters) {
      return _fetchVolunteers(search: search, village: village, ward: ward);
    }

    if (forceRefresh) AppCache.invalidate(_keyAll);
    return AppCache.get<List<Volunteer>>(
      _keyAll,
      ttl: _ttl,
      loader: () => _fetchVolunteers(),
    );
  }

  static Future<List<Volunteer>> _fetchVolunteers({
    String? search,
    String? village,
    String? ward,
  }) async {
    final query = <String, String>{};
    if (search?.trim().isNotEmpty == true) query['search'] = search!.trim();
    if (village?.trim().isNotEmpty == true) query['village'] = village!.trim();
    if (ward?.trim().isNotEmpty == true) query['ward'] = ward!.trim();

    final uri = Uri.parse(
      ApiConfig.v2VolunteersEndpoint,
    ).replace(queryParameters: query.isEmpty ? null : query);

    final result = await ApiService.get<List<dynamic>>(uri.toString());
    if (result.isSuccess && result.data != null) {
      return result.data!
          .map((json) => Volunteer.fromJson(json as Map<String, dynamic>))
          .toList();
    }

    throw Exception(result.error ?? 'Failed to fetch volunteers');
  }

  static Future<Volunteer> getVolunteerById(String id) async {
    final result = await ApiService.get<Map<String, dynamic>>(
      '${ApiConfig.v2VolunteersEndpoint}/$id',
    );
    if (result.isSuccess && result.data != null) {
      return Volunteer.fromJson(result.data!);
    }
    throw Exception(result.error ?? 'Failed to fetch volunteer');
  }

  static Future<Volunteer> createVolunteer(Volunteer volunteer) async {
    final result = await ApiService.post<Map<String, dynamic>>(
      ApiConfig.v2VolunteersEndpoint,
      body: volunteer.toJson(),
    );
    if (result.isSuccess && result.data != null) {
      AppCache.invalidatePrefix(_prefix);
      return Volunteer.fromJson(result.data!);
    }
    throw Exception(result.error ?? 'Failed to create volunteer');
  }

  static Future<Volunteer> updateVolunteer(
    String id,
    Volunteer volunteer,
  ) async {
    final result = await ApiService.put<Map<String, dynamic>>(
      '${ApiConfig.v2VolunteersEndpoint}/$id',
      body: volunteer.toJson(),
    );
    if (result.isSuccess && result.data != null) {
      AppCache.invalidatePrefix(_prefix);
      return Volunteer.fromJson(result.data!);
    }
    throw Exception(result.error ?? 'Failed to update volunteer');
  }

  static Future<bool> deleteVolunteer(String id) async {
    final result = await ApiService.delete(
      '${ApiConfig.v2VolunteersEndpoint}/$id',
    );
    if (result.isSuccess) {
      AppCache.invalidatePrefix(_prefix);
      return true;
    }
    throw Exception(result.error ?? 'Failed to delete volunteer');
  }

  static Future<Volunteer> reviewApplication(String id, String status) async {
    final result = await ApiService.patch<Map<String, dynamic>>(
      '${ApiConfig.v2VolunteersEndpoint}/$id/application',
      body: {'status': status},
    );
    if (result.isSuccess && result.data != null) {
      AppCache.invalidatePrefix(_prefix);
      return Volunteer.fromJson(result.data!);
    }
    throw Exception(result.error ?? 'Failed to review volunteer application');
  }
}
