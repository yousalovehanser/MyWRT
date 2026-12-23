import 'package:flutter/services.dart';

/// Native Android SharedPreferences & lightweight OS bridge (package info &
/// SAF file picker/saver) with graceful in-memory fallback for tests.
class PrefsStore {
  PrefsStore({bool nativeChannel = true}) : _nativeAvailable = nativeChannel;

  PrefsStore.inMemory() : _nativeAvailable = false;

  static const _channel = MethodChannel('maofan_router/prefs');
  static const fallbackVersionName = '1.7.1.261223.12';
  static const fallbackBuildNumber = 36;

  final Map<String, Object?> _cache = {};
  final Map<String, String> _secrets = {};
  bool _nativeAvailable;

  bool get isNativeAvailable => _nativeAvailable;

  Future<void> init() async {
    if (!_nativeAvailable) return;
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>('getAll');
      if (raw != null) {
        _cache.clear();
        raw.forEach((k, v) {
          if (k != null) _cache[k.toString()] = v;
        });
      }
      try {
        final secRaw = await _channel.invokeMethod<Map<Object?, Object?>>(
          'getAllSecrets',
        );
        if (secRaw != null) {
          _secrets.clear();
          secRaw.forEach((k, v) {
            if (k != null && v != null) _secrets[k.toString()] = v.toString();
          });
        }
      } catch (_) {}
    } on MissingPluginException {
      _nativeAvailable = false;
    } on PlatformException {
      _nativeAvailable = false;
    }
  }

  String getSecret(String key, {String fallback = ''}) {
    return _secrets[key] ?? fallback;
  }

  Future<void> setSecret(String key, String value) async {
    if (value.isEmpty) {
      await removeSecret(key);
      return;
    }
    _secrets[key] = value;
    if (!_nativeAvailable) return;
    try {
      await _channel.invokeMethod<void>('setSecret', {
        'key': key,
        'value': value,
      });
    } catch (_) {}
  }

  Future<void> removeSecret(String key) async {
    _secrets.remove(key);
    if (!_nativeAvailable) return;
    try {
      await _channel.invokeMethod<void>('removeSecret', {'key': key});
    } catch (_) {}
  }

  String getString(String key, {String fallback = ''}) {
    final v = _cache[key];
    return v is String ? v : fallback;
  }

  int getInt(String key, {int fallback = 0}) {
    final v = _cache[key];
    return v is int ? v : fallback;
  }

  bool getBool(String key, {bool fallback = false}) {
    final v = _cache[key];
    return v is bool ? v : fallback;
  }

  Future<void> setString(String key, String value) async {
    _cache[key] = value;
    if (!_nativeAvailable) return;
    try {
      await _channel.invokeMethod<void>('setString', {
        'key': key,
        'value': value,
      });
    } catch (_) {}
  }

  Future<void> setInt(String key, int value) async {
    _cache[key] = value;
    if (!_nativeAvailable) return;
    try {
      await _channel.invokeMethod<void>('setInt', {
        'key': key,
        'value': value,
      });
    } catch (_) {}
  }

  Future<void> setBool(String key, bool value) async {
    _cache[key] = value;
    if (!_nativeAvailable) return;
    try {
      await _channel.invokeMethod<void>('setBool', {
        'key': key,
        'value': value,
      });
    } catch (_) {}
  }

  Future<void> remove(String key) async {
    _cache.remove(key);
    if (!_nativeAvailable) return;
    try {
      await _channel.invokeMethod<void>('remove', {'key': key});
    } catch (_) {}
  }

  Future<({String versionName, int versionCode})> getPackageInfo() async {
    if (!_nativeAvailable) {
      return (versionName: fallbackVersionName, versionCode: fallbackBuildNumber);
    }
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'getPackageInfo',
      );
      if (raw != null) {
        final name = raw['versionName']?.toString() ?? fallbackVersionName;
        final codeRaw = raw['versionCode'];
        final code = codeRaw is int
            ? codeRaw
            : int.tryParse(codeRaw?.toString() ?? '') ?? fallbackBuildNumber;
        return (versionName: name, versionCode: code);
      }
    } catch (_) {}
    return (versionName: fallbackVersionName, versionCode: fallbackBuildNumber);
  }

  Future<({String name, String path, int size})?> pickFile({
    String mimeType = '*/*',
  }) async {
    if (!_nativeAvailable) return null;
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'pickFile',
        {'mimeType': mimeType},
      );
      if (raw == null) return null;
      final path = raw['path']?.toString() ?? '';
      if (path.isEmpty) return null;
      final sizeRaw = raw['size'];
      final size = sizeRaw is int
          ? sizeRaw
          : int.tryParse(sizeRaw?.toString() ?? '') ?? 0;
      return (
        name: raw['name']?.toString() ?? 'upload.bin',
        path: path,
        size: size,
      );
    } catch (_) {
      return null;
    }
  }

  Future<bool> saveFile({
    required String srcPath,
    required String fileName,
    String mimeType = 'application/gzip',
  }) async {
    if (!_nativeAvailable) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('saveFile', {
        'srcPath': srcPath,
        'fileName': fileName,
        'mimeType': mimeType,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openUrl(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty || !_nativeAvailable) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('openUrl', {'url': trimmed});
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Returns the device's primary ABI (e.g. `arm64-v8a`, `armeabi-v7a`,
  /// `x86_64`) so the updater can pick the matching APK asset.
  Future<String> getAbi() async {
    if (!_nativeAvailable) return '';
    try {
      final abi = await _channel.invokeMethod<String>('getAbi');
      return (abi ?? '').trim();
    } catch (_) {
      return '';
    }
  }

  /// Downloads an APK to the app cache using the native HTTP stack and reports
  /// progress through [onProgress]. Returns the absolute local path.
  Future<String?> downloadApk({
    required String url,
    required String fileName,
    void Function(int downloaded, int total)? onProgress,
  }) async {
    if (!_nativeAvailable) return null;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'updateProgress') {
        final args = call.arguments;
        if (args is Map) {
          final downloaded = args['downloaded'];
          final total = args['total'];
          onProgress?.call(
            downloaded is num ? downloaded.toInt() : 0,
            total is num ? total.toInt() : 0,
          );
        }
      }
      return null;
    });
    try {
      final path = await _channel.invokeMethod<String>('downloadApk', {
        'url': url,
        'fileName': fileName,
      });
      return (path == null || path.isEmpty) ? null : path;
    } on PlatformException catch (e) {
      throw StateError(e.message ?? '下载失败');
    } finally {
      _channel.setMethodCallHandler(null);
    }
  }

  /// Opens the Android package installer for a downloaded APK.
  /// Returns `ok`, `permission` (settings page opened), `missing` or `error:…`.
  Future<String> installApk(String path) async {
    if (!_nativeAvailable) return 'unsupported';
    try {
      final status = await _channel.invokeMethod<String>('installApk', {
        'path': path,
      });
      return status ?? 'missing';
    } on PlatformException catch (e) {
      return 'error:${e.message ?? '安装失败'}';
    } catch (e) {
      return 'error:$e';
    }
  }
}
