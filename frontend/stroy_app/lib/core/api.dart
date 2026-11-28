import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';

class Api {
  static String get baseUrl {
    const configured = String.fromEnvironment('API_BASE_URL');
    if (configured.isNotEmpty) return configured.replaceFirst(RegExp(r'/$'), '');
    if (kIsWeb) {
      return 'http://localhost:5000/api';
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      // Direct connection via WiFi - firewall port 5000 is now open
      return 'http://10.202.20.126:5000/api';
    }
    return 'http://localhost:5000/api';
  }

  static Future<Map<String, String>> get headers async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('pss_token');
    return {
      'Content-Type': 'application/json',
      'Bypass-Tunnel-Reminder': 'true', // Required for localtunnel
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  static Future<dynamic> request(String path,
      {String method = 'GET', Map<String, dynamic>? body,
      Duration timeout = const Duration(seconds: 20)}) async {
    final uri = Uri.parse('$baseUrl$path');
    final h = await headers;
    http.Response response;

    try {
      if (method == 'POST') {
        response = await http
            .post(uri, headers: h, body: body != null ? jsonEncode(body) : null)
            .timeout(timeout);
      } else if (method == 'PUT') {
        response = await http
            .put(uri, headers: h, body: body != null ? jsonEncode(body) : null)
            .timeout(timeout);
      } else if (method == 'PATCH') {
        response = await http
            .patch(uri, headers: h, body: body != null ? jsonEncode(body) : null)
            .timeout(timeout);
      } else if (method == 'DELETE') {
        response = await http.delete(uri, headers: h).timeout(timeout);
      } else {
        response = await http
            .get(uri, headers: h)
            .timeout(timeout);
      }
    } catch (e) {
      throw Exception('Желі қатесі: $e');
    }

    dynamic data;
    if (response.headers['content-type']?.contains('application/json') ?? false) {
      data = jsonDecode(response.body);
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return data;
    } else {
      throw Exception(data?['message'] ?? 'Сұраныс сәтсіз: ${response.statusCode}');
    }
  }
}

// ─── Auth ─────────────────────────────────────────────────────────────────────
class AuthApi {
  static Future<dynamic> register(Map<String, dynamic> data) async {
    final res = await Api.request('/auth/register', method: 'POST', body: data);
    if (res['token'] != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('pss_token', res['token']);
    }
    return res;
  }

  static Future<dynamic> login(Map<String, dynamic> data) async {
    final res = await Api.request('/auth/login', method: 'POST', body: data);
    if (res['token'] != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('pss_token', res['token']);
    }
    return res;
  }

  static Future<dynamic> oauthMock(String provider) async {
    final res = await Api.request('/auth/oauth-mock', method: 'POST', body: {'provider': provider});
    if (res['token'] != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('pss_token', res['token']);
    }
    return res;
  }

  static Future<dynamic> me() => Api.request('/auth/me');

  static Future<void> logout() async {
    try {
      await Api.request('/auth/logout', method: 'POST');
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('pss_token');
  }
}

// ─── Materials ────────────────────────────────────────────────────────────────
class MaterialsApi {
  static Future<dynamic> list({String? search}) =>
      Api.request('/materials${search != null ? '?search=${Uri.encodeComponent(search)}' : ''}');

  static Future<dynamic> summary() => Api.request('/materials/summary');
}

class WarehouseApi {
  static Future<dynamic> warehouses() => Api.request('/inventory/warehouses');
  static Future<dynamic> createWarehouse(Map<String, dynamic> data) =>
      Api.request('/inventory/warehouses', method: 'POST', body: data);
  static Future<dynamic> balances(int id, {String search = ''}) =>
      Api.request('/inventory/warehouses/$id/materials?search=${Uri.encodeQueryComponent(search)}');
  static Future<dynamic> analyze(List<String> images, String mode) =>
      Api.request('/inventory/scan', method: 'POST',
          body: {'images': images, 'mode': mode}, timeout: const Duration(seconds: 100));
  static Future<dynamic> receive(Map<String, dynamic> data) =>
      Api.request('/inventory/receipts', method: 'POST', body: data,
          timeout: const Duration(seconds: 60));
  static Future<dynamic> adjust(Map<String, dynamic> data) =>
      Api.request('/inventory/adjustments', method: 'POST', body: data);
  static Future<dynamic> projects() => Api.request('/projects');
}

// ─── Requests ─────────────────────────────────────────────────────────────────
class RequestsApi {
  static Future<dynamic> list({String? status}) =>
      Api.request('/requests${status != null ? '?status=$status' : ''}');

  static Future<dynamic> createSimple(Map<String, dynamic> data) =>
      Api.request('/requests/simple', method: 'POST', body: data);
  static Future<dynamic> details(int id) => Api.request('/requests/$id');
  static Future<dynamic> create(Map<String, dynamic> data) =>
      Api.request('/requests', method: 'POST', body: data);
  static Future<dynamic> accept(int id, int warehouseId) =>
      Api.request('/requests/$id/accept', method: 'POST', body: {'warehouse_id': warehouseId});
  static Future<dynamic> dispatch(int id, Map<String, dynamic> data) =>
      Api.request('/requests/$id/dispatches', method: 'POST', body: data);
  static Future<dynamic> confirm(int id, {String? notes}) =>
      Api.request('/requests/$id/confirm', method: 'POST', body: {'notes': notes});
}

// ─── Dashboard ────────────────────────────────────────────────────────────────
class DashboardApi {
  static Future<dynamic> stats() => Api.request('/dashboard/stats');
  static Future<dynamic> alerts() => Api.request('/dashboard/alerts');

  static Future<dynamic> aiChat(String message) =>
      Api.request('/dashboard/ai-chat', method: 'POST', body: {'message': message});

  static Future<dynamic> aiAnalyze({String? imageBase64, String? mimeType}) =>
      Api.request('/dashboard/ai-analyze',
          method: 'POST',
          body: {'imageBase64': imageBase64, 'mimeType': mimeType});
}

// ─── Users ────────────────────────────────────────────────────────────────────
class UsersApi {
  static Future<dynamic> list() => Api.request('/users');
  static Future<dynamic> createEmployee(Map<String, dynamic> data) =>
      Api.request('/users/create-employee', method: 'POST', body: data);
  static Future<dynamic> delete(dynamic id) =>
      Api.request('/users/$id', method: 'DELETE');
  static Future<dynamic> approve(dynamic id) =>
      Api.request('/users/$id/approve', method: 'PATCH');
  static Future<dynamic> updateProfile(Map<String, dynamic> data) =>
      Api.request('/users/profile', method: 'PUT', body: data);
  static Future<dynamic> updatePassword(String oldPassword, String newPassword) =>
      Api.request('/users/profile/password',
          method: 'PUT',
          body: {'oldPassword': oldPassword, 'newPassword': newPassword});
}
