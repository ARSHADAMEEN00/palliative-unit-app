import '../models/medicine_supply.dart';
import 'api_config.dart';
import 'api_service.dart';
import 'app_cache.dart';

/// MedicineSupply service for CRUD operations via the backend API.
class MedicineSupplyService {
  MedicineSupplyService._();

  static const _prefix = 'med_supplies:';
  static const _keyAll = 'med_supplies:all';
  static const _ttl = Duration(minutes: 5);

  /// Page complete patient and ward histories so a return stays with its supply.
  static Future<({List<MedicineSupply> items, bool hasMore})> page(
    int offset,
    Map<String, String> filters,
  ) async {
    final url = Uri.parse(ApiConfig.v2MedicineSuppliesEndpoint).replace(
      queryParameters: {'view': 'histories', 'offset': '$offset', ...filters},
    );
    final result = await ApiService.get<dynamic>(url.toString());
    final data = result.data;
    if (data == null) throw Exception(result.error);
    final rows = data is List ? data : data['items'] as List;
    return (
      items: rows.map((row) => MedicineSupply.fromJson(row)).toList(),
      hasMore: data is Map && data['hasMore'] == true,
    );
  }

  static Future<List<MedicineSupply>> getAllMedicineSupplies({
    bool forceRefresh = false,
    String? localBody,
    String? wardId,
  }) async {
    if (forceRefresh) {
      AppCache.invalidate(_keyAll);
    }
    if (localBody?.trim().isNotEmpty == true ||
        wardId?.trim().isNotEmpty == true) {
      return _fetchAllMedicineSupplies(localBody: localBody, wardId: wardId);
    }
    return AppCache.get<List<MedicineSupply>>(
      _keyAll,
      ttl: _ttl,
      loader: _fetchAllMedicineSupplies,
    );
  }

  static Future<List<MedicineSupply>> _fetchAllMedicineSupplies({
    String? existingPatient,
    String? localBody,
    String? wardId,
  }) async {
    final query = <String, String>{
      if (existingPatient != null) ...{
        'view': 'existing',
        'patient': existingPatient,
      },
      if (localBody?.trim().isNotEmpty == true) 'localBody': localBody!.trim(),
      if (wardId?.trim().isNotEmpty == true) 'wardId': wardId!.trim(),
    };
    final url = Uri.parse(
      ApiConfig.v2MedicineSuppliesEndpoint,
    ).replace(queryParameters: query.isEmpty ? null : query).toString();
    final result = await ApiService.get<List<dynamic>>(url);

    if (result.isSuccess && result.data != null) {
      return result.data!
          .map((json) => MedicineSupply.fromJson(json as Map<String, dynamic>))
          .toList();
    }

    throw Exception(result.error ?? 'Failed to fetch medicine supplies');
  }

  /// Get a single medicine supply by ID (not cached).
  static Future<MedicineSupply> getMedicineSupplyById(String id) async {
    final result = await ApiService.get<Map<String, dynamic>>(
      '${ApiConfig.v2MedicineSuppliesEndpoint}/$id',
    );

    if (result.isSuccess && result.data != null) {
      return MedicineSupply.fromJson(result.data!);
    }

    throw Exception(result.error ?? 'Failed to fetch medicine supply');
  }

  /// Create a new medicine supply and invalidate the cache.
  static Future<MedicineSupply> createMedicineSupply(
    MedicineSupply supply,
  ) async {
    final existingSupply = await _findExistingPatientSupply(supply);
    if (existingSupply?.id != null) {
      final existingItems = _itemsOwnedBySupply(existingSupply!);
      final appendedItems = [
        ...existingItems,
        ...supply.items.map(
          (item) => item.copyWith(givenAt: item.givenAt ?? supply.givenAt),
        ),
      ];
      final latestGivenAt = _latestDate([
        existingSupply.givenAt,
        supply.givenAt,
        ...appendedItems.map((item) => item.givenAt),
      ]);
      final updatedSupply = existingSupply.copyWith(
        medicineId: appendedItems.isNotEmpty
            ? appendedItems.first.medicineId
            : supply.medicineId,
        givenByStaff: supply.givenByStaff,
        givenAt: latestGivenAt,
        qtyGiven: appendedItems.fold<int>(
          0,
          (sum, item) => sum + item.qtyGiven,
        ),
        items: appendedItems,
        status: _aggregateStatus(appendedItems),
        staffNote: supply.staffNote ?? existingSupply.staffNote,
        prescribedBy: supply.prescribedBy ?? existingSupply.prescribedBy,
        doctorPrescription:
            supply.doctorPrescription ?? existingSupply.doctorPrescription,
        supplyDays: supply.supplyDays ?? existingSupply.supplyDays,
      );
      return updateMedicineSupply(existingSupply.id!, updatedSupply);
    }

    final result = await ApiService.post<Map<String, dynamic>>(
      ApiConfig.v2MedicineSuppliesEndpoint,
      body: supply.toJson(),
    );

    if (result.isSuccess && result.data != null) {
      AppCache.invalidatePrefix(_prefix);
      AppCache.invalidatePrefix('medicines:');
      AppCache.invalidatePrefix('medicine_stock_entries:');
      return MedicineSupply.fromJson(result.data!);
    }

    throw Exception(result.error ?? 'Failed to create medicine supply');
  }

  static Future<MedicineSupply?> _findExistingPatientSupply(
    MedicineSupply supply,
  ) async {
    final targetKey = _patientIdentityKey(supply);
    if (targetKey == null) return null;

    final supplies = await _fetchAllMedicineSupplies(
      existingPatient: supply.patientDbId,
    );
    final matches =
        supplies
            .where((item) => _patientIdentityKey(item) == targetKey)
            .toList()
          ..sort((a, b) => b.givenAt.compareTo(a.givenAt));
    return matches.isEmpty ? null : matches.first;
  }

  static List<MedicineSupplyItem> _itemsOwnedBySupply(MedicineSupply supply) {
    final supplyId = supply.id;
    final owned = supply.items
        .where((item) => item.supplyId == null || item.supplyId == supplyId)
        .map((item) => item.copyWith(givenAt: item.givenAt ?? supply.givenAt))
        .toList();
    if (owned.isNotEmpty) return owned;
    return supply.items
        .map((item) => item.copyWith(givenAt: item.givenAt ?? supply.givenAt))
        .toList();
  }

  static DateTime _latestDate(Iterable<DateTime?> values) {
    DateTime? latest;
    for (final value in values) {
      if (value == null) continue;
      if (latest == null || value.isAfter(latest)) {
        latest = value;
      }
    }
    return latest ?? DateTime.now();
  }

  static String _aggregateStatus(List<MedicineSupplyItem> items) {
    if (items.isEmpty) return 'given';
    final statuses = items.map((item) => item.status).toList();
    if (statuses.every((status) => status == 'cancelled')) return 'cancelled';
    if (statuses.every((status) => status == 'returned')) return 'returned';
    if (statuses.every((status) => status == 'given')) return 'given';
    return 'partially_given';
  }

  static String? _patientIdentityKey(MedicineSupply supply) {
    final register = supply.patientRegisterId?.trim().toLowerCase();
    if (register != null && register.isNotEmpty) return 'reg:$register';

    final name = _normalizeName(supply.patientName);
    final phone = _digitsOnly(supply.patientPhone);
    if (name.isNotEmpty && phone.isNotEmpty) return 'name_phone:$name|$phone';
    if (name.isNotEmpty && name != 'unknown') return 'name:$name';

    final id = _fieldId(supply.patientId);
    return id == null ? null : 'id:$id';
  }

  static String? _fieldId(dynamic value) {
    if (value == null) return null;
    if (value is String && value.trim().isNotEmpty) return value.trim();
    if (value is Map && value['_id'] != null) return value['_id'].toString();
    if (value is Map && value['id'] != null) return value['id'].toString();
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static String _normalizeName(String value) {
    return value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  static String _digitsOnly(String value) {
    return value.replaceAll(RegExp(r'\D'), '');
  }

  /// Update an existing medicine supply and invalidate the cache.
  static Future<MedicineSupply> updateMedicineSupply(
    String id,
    MedicineSupply supply,
  ) async {
    final result = await ApiService.put<Map<String, dynamic>>(
      '${ApiConfig.v2MedicineSuppliesEndpoint}/$id',
      body: supply.toJson(),
    );

    if (result.isSuccess && result.data != null) {
      AppCache.invalidatePrefix(_prefix);
      AppCache.invalidatePrefix('medicines:');
      AppCache.invalidatePrefix('medicine_stock_entries:');
      return MedicineSupply.fromJson(result.data!);
    }

    throw Exception(result.error ?? 'Failed to update medicine supply');
  }

  static Future<MedicineSupply> returnMedicineSupply(
    String id, {
    required int qtyReturned,
    required DateTime returnedAt,
    required DateTime expiryDate,
    String? staffNote,
  }) async {
    final result = await ApiService.post<Map<String, dynamic>>(
      '${ApiConfig.v2MedicineSuppliesEndpoint}/$id/return',
      body: {
        'qtyReturned': qtyReturned,
        'returnedAt': returnedAt.toIso8601String(),
        'expiryDate': expiryDate.toIso8601String(),
        if (staffNote?.trim().isNotEmpty == true)
          'staffNote': staffNote!.trim(),
      },
    );

    if (result.isSuccess && result.data != null) {
      AppCache.invalidatePrefix(_prefix);
      AppCache.invalidatePrefix('medicines:');
      AppCache.invalidatePrefix('medicine_stock_entries:');
      return MedicineSupply.fromJson(result.data!);
    }

    throw Exception(result.error ?? 'Failed to return medicine supply');
  }

  static Future<MedicineSupply> returnMedicineSupplyItem(
    String supplyId,
    String itemId, {
    required int qtyReturned,
    required DateTime returnedAt,
    required DateTime expiryDate,
    String? staffNote,
  }) async {
    final result = await ApiService.post<Map<String, dynamic>>(
      '${ApiConfig.v2MedicineSuppliesEndpoint}/$supplyId/items/$itemId/return',
      body: {
        'qtyReturned': qtyReturned,
        'returnedAt': returnedAt.toIso8601String(),
        'expiryDate': expiryDate.toIso8601String(),
        if (staffNote?.trim().isNotEmpty == true)
          'staffNote': staffNote!.trim(),
      },
    );

    if (result.isSuccess && result.data != null) {
      AppCache.invalidatePrefix(_prefix);
      AppCache.invalidatePrefix('medicines:');
      AppCache.invalidatePrefix('medicine_stock_entries:');
      return MedicineSupply.fromJson(result.data!);
    }

    throw Exception(result.error ?? 'Failed to return medicine item');
  }

  static Future<MedicineSupply> cancelMedicineSupply(String id) async {
    final result = await ApiService.post<Map<String, dynamic>>(
      '${ApiConfig.v2MedicineSuppliesEndpoint}/$id/cancel',
      body: const {},
    );

    if (result.isSuccess && result.data != null) {
      AppCache.invalidatePrefix(_prefix);
      AppCache.invalidatePrefix('medicines:');
      AppCache.invalidatePrefix('medicine_stock_entries:');
      return MedicineSupply.fromJson(result.data!);
    }

    throw Exception(result.error ?? 'Failed to cancel medicine supply');
  }

  static Future<MedicineSupply> cancelMedicineSupplyItem(
    String supplyId,
    String itemId, {
    String? staffNote,
  }) async {
    final result = await ApiService.post<Map<String, dynamic>>(
      '${ApiConfig.v2MedicineSuppliesEndpoint}/$supplyId/items/$itemId/cancel',
      body: {
        if (staffNote?.trim().isNotEmpty == true)
          'staffNote': staffNote!.trim(),
      },
    );

    if (result.isSuccess && result.data != null) {
      AppCache.invalidatePrefix(_prefix);
      AppCache.invalidatePrefix('medicines:');
      AppCache.invalidatePrefix('medicine_stock_entries:');
      return MedicineSupply.fromJson(result.data!);
    }

    throw Exception(result.error ?? 'Failed to cancel medicine item');
  }

  /// Delete a medicine supply and invalidate the cache.
  static Future<bool> deleteMedicineSupply(String id) async {
    final result = await ApiService.delete(
      '${ApiConfig.v2MedicineSuppliesEndpoint}/$id',
    );

    if (result.isSuccess) {
      AppCache.invalidatePrefix(_prefix);
      AppCache.invalidatePrefix('medicines:');
      AppCache.invalidatePrefix('medicine_stock_entries:');
      AppCache.invalidatePrefix('patients:');
      return true;
    }

    throw Exception(result.error ?? 'Failed to delete medicine supply');
  }

  /// Delete a single medicine supply item (Admin only).
  /// Completely removes the item from the supply document and restores stock.
  /// If the supply has no other items left, the entire supply document is deleted.
  static Future<MedicineSupply?> deleteMedicineSupplyItem(
    String supplyId,
    String itemId,
  ) async {
    final result = await ApiService.delete(
      '${ApiConfig.v2MedicineSuppliesEndpoint}/$supplyId/items/$itemId',
    );

    if (result.isSuccess) {
      AppCache.invalidatePrefix(_prefix);
      AppCache.invalidatePrefix('medicines:');
      AppCache.invalidatePrefix('medicine_stock_entries:');
      AppCache.invalidatePrefix('patients:');

      try {
        return await getMedicineSupplyById(supplyId);
      } catch (_) {
        return null;
      }
    }

    throw Exception(result.error ?? 'Failed to delete medicine item');
  }

  /// Delete all medicine supplies for a patient (Admin only).
  /// Restores all stock and removes all supply records for this patient.
  static Future<bool> deletePatientSupplies(MedicineSupply supply) async {
    final patientId = supply.patientDbId;
    bool deletedAny = false;

    if (patientId != null && patientId.isNotEmpty) {
      final res = await ApiService.delete(
        '${ApiConfig.v2MedicineSuppliesEndpoint}/patient/$patientId',
      );
      if (res.isSuccess) {
        deletedAny = true;
      }
    }

    final supplyIds = <String>{};
    if (supply.id != null && supply.id!.isNotEmpty) {
      supplyIds.add(supply.id!);
    }
    for (final item in supply.items) {
      if (item.supplyId != null && item.supplyId!.isNotEmpty) {
        supplyIds.add(item.supplyId!);
      }
    }

    for (final sId in supplyIds) {
      try {
        await deleteMedicineSupply(sId);
        deletedAny = true;
      } catch (_) {}
    }

    AppCache.invalidatePrefix(_prefix);
    AppCache.invalidatePrefix('medicines:');
    AppCache.invalidatePrefix('medicine_stock_entries:');
    AppCache.invalidatePrefix('patients:');
    return deletedAny;
  }
}
