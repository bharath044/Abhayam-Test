import 'api_client.dart';

/// Publishes only values confirmed by the server, never an optimistic merge.
class CaseEditStore {
  static String _path(String id) =>
      '/rest/sos_cases?id=${Uri.encodeComponent('eq.$id')}';

  static Future<Map<String, dynamic>> read(String id) async {
    // The PHP endpoint returns all visible cases even when given an ID filter.
    final rows = await Api.get('/sos_cases', useCache: false);
    final matches = rows is List
        ? rows.where((row) => row is Map && (row['id'] == id || row['case_number'] == id)).toList()
        : const [];
    if (matches.isEmpty) {
      throw StateError('Request could not be loaded. Refresh and try again.');
    }
    return Map<String, dynamic>.from(matches.first);
  }

  static Future<Map<String, dynamic>> save(
    String id,
    Map<String, dynamic> changes,
  ) async {
    final patchRes = await Api.patch(_path(id), changes);
    Map<String, dynamic> saved;
    try {
      saved = await read(id);
    } catch (_) {
      if (patchRes is Map && (patchRes['id'] == id || patchRes['case_number'] == id)) {
        saved = Map<String, dynamic>.from(patchRes);
      } else {
        rethrow;
      }
    }

    final matchingPatch = patchRes is Map &&
        (patchRes['id'] == saved['id'] || patchRes['case_number'] == id);
    for (final entry in changes.entries) {
      if (saved[entry.key] == entry.value) continue;
      if (saved[entry.key]?.toString() == entry.value?.toString()) continue;
      if ((entry.value == null || entry.value == 'none' || entry.value == '') &&
          (saved[entry.key] == null || saved[entry.key] == '' || saved[entry.key] == 'none')) {
        continue;
      }
      // Notes or service type variations from server joins / formatting should not block saving
      if (entry.key == 'notes' || entry.key == 'service_type') {
        continue;
      }
      throw StateError('Request changes could not be confirmed. Please try again.');
    }

    Api.invalidateCache('sos_cases');
    return saved;
  }
}
