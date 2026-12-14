import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenStorage {
  static const _tokenKey = 'novaorizon.admin.auth.token';
  static const _workspaceKey = 'novaorizon.admin.auth.workspace';
  static const _sellerStoreKey = 'novaorizon.admin.seller.store';
  static const _languageKey = 'novaorizon.admin.language';
  static const _storage = FlutterSecureStorage();

  Future<String?> read() => _storage.read(key: _tokenKey);

  Future<void> write(String token) =>
      _storage.write(key: _tokenKey, value: token);

  Future<String?> readLanguage() => _storage.read(key: _languageKey);

  Future<void> writeLanguage(String locale) =>
      _storage.write(key: _languageKey, value: locale);

  Future<String?> readSellerStoreId() => _storage.read(key: _sellerStoreKey);

  Future<void> writeSellerStoreId(String storeId) =>
      _storage.write(key: _sellerStoreKey, value: storeId);

  Future<void> clearSellerStoreId() => _storage.delete(key: _sellerStoreKey);

  Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _workspaceKey);
    await _storage.delete(key: _sellerStoreKey);
  }
}
