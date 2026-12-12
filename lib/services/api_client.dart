import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.data});

  final String message;
  final int? statusCode;
  final dynamic data;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  String? _token;
  String _audience = 'admin';
  String? _sellerStoreId;

  void setToken(String? token) => _token = token;
  void setAudience(String audience) => _audience = audience;
  void setSellerStoreId(String? storeId) => _sellerStoreId = storeId;

  Future<dynamic> get(
    String path, {
    Map<String, String> query = const {},
  }) async {
    final base = Uri.parse(AppConfig.apiBaseUrl);
    final uri = base.replace(
      path: '${base.path.replaceFirst(RegExp(r'/$'), '')}$path',
      queryParameters: query.isEmpty ? null : query,
    );
    final response = await _send(() => _client.get(uri, headers: _headers()));
    return _parse(response);
  }

  Future<dynamic> post(String path, {Map<String, dynamic>? body}) async {
    final uri = Uri.parse(
      '${AppConfig.apiBaseUrl.replaceFirst(RegExp(r'/$'), '')}$path',
    );
    final response = await _send(
      () =>
          _client.post(uri, headers: _headers(), body: jsonEncode(body ?? {})),
    );
    return _parse(response);
  }

  Future<dynamic> patch(String path, {Map<String, dynamic>? body}) async {
    final uri = Uri.parse(
      '${AppConfig.apiBaseUrl.replaceFirst(RegExp(r'/$'), '')}$path',
    );
    final response = await _send(
      () =>
          _client.patch(uri, headers: _headers(), body: jsonEncode(body ?? {})),
    );
    return _parse(response);
  }

  Future<dynamic> delete(String path) async {
    final uri = Uri.parse(
      '${AppConfig.apiBaseUrl.replaceFirst(RegExp(r'/$'), '')}$path',
    );
    final response = await _send(
      () => _client.delete(uri, headers: _headers()),
    );
    return _parse(response);
  }

  Future<dynamic> uploadFile(
    Uint8List bytes, {
    required String filename,
    String? instanceId,
    String? subfolder,
  }) async {
    final base = Uri.parse(AppConfig.apiBaseUrl);
    final uri = base.replace(
      path: '${base.path.replaceFirst(RegExp(r'/$'), '')}/api/upload/s3',
    );
    final request = http.MultipartRequest('POST', uri);
    final headers = _headers()..remove('Content-Type');
    request.headers.addAll(headers);
    if (instanceId != null && instanceId.isNotEmpty) {
      request.fields['instanceId'] = instanceId;
    }
    if (subfolder != null && subfolder.isNotEmpty) {
      request.fields['subfolder'] = subfolder;
    }
    request.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    );
    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 120));
      return _parse(await http.Response.fromStream(streamed));
    } on http.ClientException {
      throw const ApiException(
        'Cannot upload the image. Check your connection.',
      );
    } on Exception catch (error) {
      if (error is ApiException) rethrow;
      throw const ApiException('The image upload could not be completed.');
    }
  }

  Map<String, String> _headers() => {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
    'x-auth-audience': _audience,
    if (_sellerStoreId != null && _sellerStoreId!.isNotEmpty)
      'x-seller-store-id': _sellerStoreId!,
    if (_token != null && _token!.isNotEmpty) 'Authorization': 'Bearer $_token',
  };

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(const Duration(seconds: 20));
    } on http.ClientException {
      throw const ApiException(
        'Cannot reach the Novaorizon API. Check your connection.',
      );
    } on Exception catch (error) {
      if (error is ApiException) rethrow;
      throw const ApiException('The request could not be completed.');
    }
  }

  dynamic _parse(http.Response response) {
    dynamic decoded;
    try {
      decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body);
    } on FormatException {
      throw const ApiException('The server returned an invalid response.');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map
          ? (decoded['error'] ?? decoded['message'] ?? 'Request failed')
                .toString()
          : 'Request failed (${response.statusCode})';
      final fieldErrors = decoded is Map ? decoded['fieldErrors'] : null;
      final details = fieldErrors is Map
          ? fieldErrors.values
                .whereType<List>()
                .expand((items) => items.map((item) => item.toString()))
                .join(' ')
          : '';
      throw ApiException(
        details.isEmpty ? message : '$message: $details',
        statusCode: response.statusCode,
        data: decoded is Map ? decoded['data'] : null,
      );
    }
    if (decoded is Map && decoded.containsKey('data')) return decoded['data'];
    return decoded;
  }
}
