import 'package:flutter/foundation.dart';

import '../i18n/i18n.dart';
import '../models/admin_user.dart';
import 'api_client.dart';
import 'token_storage.dart';

class AdminSession extends ChangeNotifier {
  AdminSession(this.api, this.storage);

  final ApiClient api;
  final TokenStorage storage;

  AdminUser? user;
  bool initialized = false;
  bool busy = false;
  String? error;
  String? startupError;
  String? sellerStoreId;

  void clearError() {
    error = null;
    notifyListeners();
  }

  Future<void> initialize() async {
    initialized = false;
    startupError = null;
    notifyListeners();
    final token = await storage.read();
    if (token == null || token.isEmpty) {
      user = null;
      initialized = true;
      notifyListeners();
      return;
    }
    api.setToken(token);
    sellerStoreId = await storage.readSellerStoreId();
    api.setSellerStoreId(sellerStoreId);
    try {
      final data = await api.get('/api/auth/me');
      _setUser(data);
      api.setAudience('admin');
    } on ApiException catch (exception) {
      if (exception.statusCode == 401 || exception.statusCode == 403) {
        await _clearLocalSession();
      } else {
        startupError = exception.message;
      }
    } catch (_) {
      startupError = 'Something went wrong while restoring your session.';
    } finally {
      initialized = true;
      notifyListeners();
    }
  }

  Future<bool> login({required String email, required String password}) async {
    api.setAudience('admin');
    busy = true;
    error = null;
    notifyListeners();
    try {
      final data = await api.post(
        '/api/auth/login',
        body: {
          'email': email.trim().toLowerCase(),
          'password': password,
          'audience': 'admin',
        },
      );
      if (data is! Map || data['token'] is! String || data['user'] is! Map) {
        throw const ApiException('The server did not return a valid session.');
      }
      final nextUser = AdminUser.fromJson(
        Map<String, dynamic>.from(data['user'] as Map),
      );
      if (!['customer', 'seller', 'admin'].contains(nextUser.role)) {
        throw const ApiException(
          'This account does not have business workspace access.',
          statusCode: 403,
        );
      }
      final token = data['token'] as String;
      api.setToken(token);
      await storage.write(token);
      user = nextUser;
      busy = false;
      initialized = true;
      notifyListeners();
      return true;
    } on ApiException catch (exception) {
      error = exception.message;
    } catch (_) {
      error = 'Sign-in failed. Please try again.';
    }
    busy = false;
    notifyListeners();
    return false;
  }

  Future<bool> signUpSeller({
    required String name,
    required String email,
    required String password,
    required String businessName,
    required String phone,
  }) async {
    api.setAudience('admin');
    busy = true;
    error = null;
    notifyListeners();
    try {
      final data = await api.post(
        '/api/auth/signup',
        body: {
          'name': name.trim(),
          'email': email.trim().toLowerCase(),
          'password': password,
          'businessName': businessName.trim(),
          'phone': phone.trim(),
        },
      );
      if (data is! Map || data['token'] is! String || data['user'] is! Map) {
        throw const ApiException(
          'The server did not return a valid seller account.',
        );
      }
      final nextUser = AdminUser.fromJson(
        Map<String, dynamic>.from(data['user'] as Map),
      );
      if (nextUser.role != 'seller') {
        throw const ApiException('The server did not create a seller account.');
      }
      final store = data['store'];
      final storeId = store is Map ? store['_id']?.toString() : null;
      if (storeId == null || storeId.isEmpty) {
        throw const ApiException(
          'Your account was created, but its first store is missing.',
        );
      }

      final token = data['token'] as String;
      api.setToken(token);
      await storage.write(token);
      user = nextUser;
      await selectSellerStore(storeId);
      busy = false;
      initialized = true;
      notifyListeners();
      return true;
    } on ApiException catch (exception) {
      error = exception.message;
    } catch (_) {
      error = 'Seller sign-up failed. Please try again.';
    }
    busy = false;
    notifyListeners();
    return false;
  }

  Future<void> signOut() async {
    api.setAudience('admin');
    try {
      await api.post(
        '/api/auth/logout',
        body: const {'audience': 'admin'},
      );
    } catch (_) {
      // Local sign-out must work even while the API is offline.
    }
    await _clearLocalSession();
    startupError = null;
    initialized = true;
    notifyListeners();
  }

  Future<void> refreshUser() async {
    try {
      _setUser(await api.get('/api/auth/me'));
      notifyListeners();
    } catch (_) {
      // Keep the current session usable if the profile refresh is offline.
    }
  }

  /// Replaces the stored bearer token (used after a role upgrade such as
  /// completing seller onboarding) and refreshes the signed-in user.
  Future<void> applyToken(String token) async {
    api.setToken(token);
    await storage.write(token);
    await refreshUser();
  }

  Future<void> selectSellerStore(String? storeId) async {
    sellerStoreId = storeId;
    api.setSellerStoreId(storeId);
    if (storeId == null || storeId.isEmpty) {
      await storage.clearSellerStoreId();
      return;
    }
    await storage.writeSellerStoreId(storeId);
  }

  void _setUser(dynamic data) {
    if (data is! Map) {
      throw const ApiException('The server returned an invalid user.');
    }
    final nextUser = AdminUser.fromJson(Map<String, dynamic>.from(data));
    user = nextUser;
    api.setAudience('admin');
    currentAdminLocale = normalizeLocale(nextUser.language);
    if (nextUser.language.isNotEmpty) {
      storage.writeLanguage(nextUser.language).ignore();
    }
  }

  Future<void> _clearLocalSession() async {
    api.setToken(null);
    api.setSellerStoreId(null);
    sellerStoreId = null;
    user = null;
    await storage.clear();
  }
}
