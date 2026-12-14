import 'dart:convert';

import 'package:http/http.dart' as http;

// Docker Compose publishes the API on host port 8083 by default.
// Override with --dart-define=API=... when using a different API host or port.
const apiBaseUrl = String.fromEnvironment(
  'API',
  defaultValue: 'http://10.0.2.2:8083',
);

/// REST client for the metadata driven CRUD API.
class ApiClient {
  static String? token;
  static String? roleName;
  static Map<String, dynamic> metadata = {};

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  static Future<dynamic> call(String method, String path,
      [Object? body]) async {
    final uri = Uri.parse('$apiBaseUrl/api$path');
    final response = switch (method) {
      'GET' => await http.get(uri, headers: _headers),
      'POST' => await http.post(uri, headers: _headers, body: jsonEncode(body)),
      'PUT' => await http.put(uri, headers: _headers, body: jsonEncode(body)),
      _ => await http.delete(uri, headers: _headers),
    };
    final data = response.body.isEmpty
        ? null
        : jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode >= 400) {
      throw data is Map && data['error'] != null
          ? data['error']
          : 'Error ${response.statusCode}';
    }
    return data;
  }

  static Map<String, dynamic> entity(String name) =>
      (metadata['entities'] as List).cast<Map<String, dynamic>>().firstWhere(
            (entry) => entry['name'] == name,
          );

  static bool can(String entity, String action) =>
      (metadata['perms'][entity] ?? {})[action] == true;

  static Future<List<Map<String, dynamic>>> listRows(String path) async {
    final result = await call('GET', path);
    final rows = result is Map ? result['rows'] as List : result as List;
    return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  static Future<Map<String, Map>> lookups(Map entity) async {
    final result = <String, Map>{};
    for (final field in entity['fields']) {
      final reference = field['ref'];
      if (field['kind'] == 'select' && !result.containsKey(reference)) {
        // A read-only user may lack access to a referenced entity. In that
        // case the list can still display the raw foreign key without leaking
        // the contents of the referenced table.
        if (!can(reference, 'r')) {
          result[reference] = {};
          continue;
        }
        final rows = await call('GET', '/lookup/$reference') as List;
        result[reference] = {
          for (final row in rows) row['id']: row['label'],
        };
      }
    }
    return result;
  }
}
