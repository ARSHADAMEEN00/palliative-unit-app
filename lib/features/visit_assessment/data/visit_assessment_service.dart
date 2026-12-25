import 'package:oruma_app/features/visit_assessment/domain/visit_assessment.dart';
import 'package:oruma_app/services/api_config.dart';
import 'package:oruma_app/services/api_service.dart';

class VisitAssessmentService {
  VisitAssessmentService._();

  static Future<List<VisitAssessment>> getAssessments({
    String? patientId,
    String? homeVisitId,
    bool latest = false,
    bool light = false,
  }) async {
    final query = <String, String>{
      if (latest) 'view': 'latest' else if (light) 'view': 'light',
      if (patientId?.isNotEmpty == true) 'patientId': patientId!,
      if (homeVisitId?.isNotEmpty == true) 'homeVisitId': homeVisitId!,
    };
    final uri = Uri.parse(
      ApiConfig.v2VisitAssessmentsEndpoint,
    ).replace(queryParameters: query.isEmpty ? null : query);
    final result = await ApiService.get<List<dynamic>>(uri.toString());
    if (result.isSuccess && result.data != null) {
      return result.data!
          .whereType<Map>()
          .map(
            (item) => VisitAssessment.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList();
    }
    throw Exception(result.error ?? 'Failed to fetch visit assessments');
  }

  /// Saving replaces the whole examination, so an assessment loaded without its
  /// photos would erase them on the server.
  static void _requireMedia(VisitAssessment assessment) {
    if (assessment.hasOmittedMedia) {
      throw StateError('Load the full assessment before saving');
    }
  }

  static Future<VisitAssessment> saveDraft(VisitAssessment assessment) async {
    _requireMedia(assessment);
    final endpoint = assessment.id == null
        ? ApiConfig.v2VisitAssessmentsEndpoint
        : '${ApiConfig.v2VisitAssessmentsEndpoint}/${assessment.id}';
    final result = assessment.id == null
        ? await ApiService.post<Map<String, dynamic>>(
            endpoint,
            body: assessment.toJson(),
          )
        : await ApiService.put<Map<String, dynamic>>(
            endpoint,
            body: assessment.toJson(),
          );
    if (result.isSuccess && result.data != null) {
      return VisitAssessment.fromJson(result.data!);
    }
    throw Exception(result.error ?? 'Failed to save assessment draft');
  }

  static Future<VisitAssessment> submit(VisitAssessment assessment) async {
    if (assessment.id == null) {
      throw StateError('Save the draft before submitting');
    }
    _requireMedia(assessment);
    final result = await ApiService.post<Map<String, dynamic>>(
      '${ApiConfig.v2VisitAssessmentsEndpoint}/${assessment.id}/submit',
      body: assessment.toJson(),
    );
    if (result.isSuccess && result.data != null) {
      return VisitAssessment.fromJson(result.data!);
    }
    throw Exception(result.error ?? 'Failed to submit visit assessment');
  }

  static Future<bool> deleteAssessment(String id) async {
    final result = await ApiService.delete(
      '${ApiConfig.v2VisitAssessmentsEndpoint}/$id',
    );
    if (result.isSuccess) {
      return true;
    }
    throw Exception(result.error ?? 'Failed to delete visit assessment');
  }
}
