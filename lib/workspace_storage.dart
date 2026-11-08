import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart' hide Hmac;
import 'package:cryptography/cryptography.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'google_oauth_config.dart';

Future<List<int>> _derivePinBytes(String pin, List<int> salt) async {
  final derivation = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 310000,
    bits: 256,
  );
  final key = await derivation.deriveKeyFromPassword(
    password: pin,
    nonce: salt,
  );
  return key.extractBytes();
}

class WorkspaceLocation {
  const WorkspaceLocation({required this.value});

  final String value;
}

class WorkspaceFile {
  const WorkspaceFile({
    required this.id,
    required this.name,
    required this.modified,
    required this.mimeType,
  });

  final String id;
  final String name;
  final DateTime modified;
  final String mimeType;

  bool get isFolder => mimeType == 'application/vnd.google-apps.folder';
  bool get isText {
    if (isFolder) return false;
    final normalizedMimeType = mimeType.toLowerCase();
    final extension = name.split('.').last.toLowerCase();
    if (extension == 'svg' || normalizedMimeType == 'image/svg+xml') {
      return true;
    }
    if (_binaryMimePrefixes.any(normalizedMimeType.startsWith) ||
        _binaryMimeTypes.contains(normalizedMimeType) ||
        _binaryExtensions.contains(extension)) {
      return false;
    }
    return true;
  }

  static const _binaryMimePrefixes = ['image/', 'audio/', 'video/', 'font/'];

  static const _binaryMimeTypes = {
    'application/pdf',
    'application/zip',
    'application/x-7z-compressed',
    'application/x-bzip',
    'application/x-bzip2',
    'application/x-executable',
    'application/x-gzip',
    'application/x-msdownload',
    'application/x-rar-compressed',
    'application/x-sharedlib',
    'application/x-tar',
    'application/x-xz',
    'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  };

  static const _binaryExtensions = {
    '7z',
    'a',
    'apk',
    'avi',
    'bin',
    'bmp',
    'class',
    'dll',
    'dmg',
    'doc',
    'docx',
    'exe',
    'gif',
    'gz',
    'ico',
    'jar',
    'jpeg',
    'jpg',
    'mp3',
    'mp4',
    'o',
    'otf',
    'pdf',
    'png',
    'so',
    'svgz',
    'tar',
    'tif',
    'tiff',
    'wasm',
    'webp',
    'woff',
    'woff2',
    'xls',
    'xlsx',
    'zip',
  };
}

class WorkspaceStorageException implements Exception {
  const WorkspaceStorageException(this.message);

  final String message;

  @override
  String toString() => message;
}

class WorkspaceBinaryFileException extends WorkspaceStorageException {
  const WorkspaceBinaryFileException()
    : super('A fájl bináris, ezért nem nyitható meg szövegként.');
}

String _decodeTextBytes(List<int> bytes) {
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    return _decodeUtf16(bytes.skip(2).toList(), littleEndian: true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return _decodeUtf16(bytes.skip(2).toList(), littleEndian: false);
  }
  final zeroBytes = bytes.where((byte) => byte == 0).length;
  if (zeroBytes > bytes.length ~/ 4) {
    final evenZeroes =
        [
          for (var index = 0; index < bytes.length; index += 2)
            if (bytes[index] == 0) 1,
        ].length;
    final oddZeroes =
        [
          for (var index = 1; index < bytes.length; index += 2)
            if (bytes[index] == 0) 1,
        ].length;
    return _decodeUtf16(bytes, littleEndian: oddZeroes >= evenZeroes);
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

String _decodeUtf16(List<int> bytes, {required bool littleEndian}) {
  if (bytes.length.isOdd) throw const WorkspaceBinaryFileException();
  final units = <int>[];
  for (var index = 0; index < bytes.length; index += 2) {
    units.add(
      littleEndian
          ? bytes[index] | (bytes[index + 1] << 8)
          : (bytes[index] << 8) | bytes[index + 1],
    );
  }
  return String.fromCharCodes(units);
}

class WorkspaceStorage {
  WorkspaceStorage({
    SharedPreferencesAsync? preferences,
    GoogleSignIn? googleSignIn,
    http.Client? httpClient,
  }) : _preferences = preferences ?? SharedPreferencesAsync(),
       _googleSignIn = googleSignIn ?? GoogleSignIn.instance,
       _httpClient = httpClient ?? http.Client();

  static const _folderKey = 'workspace.drive.folderId';
  static const _sessionKey = 'workspace.session.v1';
  static const _themeKey = 'workspace.theme';
  static const _profileFolderName = 'D_profile';
  static const _profileFileName = 'settings.json';
  static const _appDataFolderName = 'appdata';
  static const _appDataFileName = 'x.json';
  static const _sharedPinFileName = 'shared_pin.json';
  static const _driveScope = 'https://www.googleapis.com/auth/drive.file';
  static const _folderMimeType = 'application/vnd.google-apps.folder';
  static const _folderName = 'D';
  static const _oauthScopes =
      'openid email profile https://www.googleapis.com/auth/drive.file';

  final SharedPreferencesAsync _preferences;
  final GoogleSignIn _googleSignIn;
  final http.Client _httpClient;

  Future<String?> loadCachedTheme() => _preferences.getString(_themeKey);

  Future<void> saveCachedTheme(String theme) =>
      _preferences.setString(_themeKey, theme);

  http.Client? _authorizedClient;
  Future<void>? _androidInitialization;
  String? _linuxRefreshToken;
  String? _profileFolderId;
  String? _profileFileId;
  String? _appDataFolderId;
  String? _appDataFileId;
  String? _sharedPinFileId;
  Map<String, dynamic> _identity = const {};

  Future<SecretKey> _pinKey(String pin, List<int> salt) async =>
      SecretKeyData(await Isolate.run(() => _derivePinBytes(pin, salt)));

  List<int> _secureRandomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  Map<String, dynamic> _identityFromIdToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return const {};
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is! Map<String, dynamic>) return const {};
      return {
        'name': payload['name'],
        'email': payload['email'],
        'picture': payload['picture'],
      };
    } on FormatException {
      return const {};
    }
  }

  Future<bool> hasSavedSession() async =>
      await _preferences.getString(_sessionKey) != null;

  Map<String, dynamic> get signedInIdentity => Map.unmodifiable(_identity);

  Future<bool> hasSharedPin(WorkspaceLocation location) async =>
      await _findSharedPinRecord() != null;

  Future<void> establishSharedPin(
    WorkspaceLocation location,
    String pin,
  ) async {
    _validatePin(pin);
    final existing = await _readSharedPinRecord();
    if (existing != null) {
      if (!await _matchesSharedPin(pin, existing)) {
        throw const WorkspaceStorageException(
          'Ehhez a Google-fiókhoz már tartozik közös PIN. Add meg azt a PIN-t.',
        );
      }
      return;
    }

    final salt = _secureRandomBytes(16);
    final key = await _pinKey(pin, salt);
    final record = <String, Object>{
      'version': 1,
      'salt': base64UrlEncode(salt),
      'verifier': base64UrlEncode(
        sha256.convert(await key.extractBytes()).bytes,
      ),
    };
    final folderId = await _findOrCreateProfileFolder();
    final response = await _createTextFile(
      folderId,
      _sharedPinFileName,
      jsonEncode(record),
    );
    final data = _decodeJson(response);
    _sharedPinFileId = data['id'] as String?;
  }

  Future<void> replaceSharedPin(WorkspaceLocation location, String pin) async {
    _validatePin(pin);
    final salt = _secureRandomBytes(16);
    final key = await _pinKey(pin, salt);
    final record = <String, Object>{
      'version': 1,
      'salt': base64UrlEncode(salt),
      'verifier': base64UrlEncode(
        sha256.convert(await key.extractBytes()).bytes,
      ),
    };
    final folderId = await _findOrCreateProfileFolder();
    final existingId = await _findSharedPinRecord();
    if (existingId == null) {
      final response = await _createTextFile(
        folderId,
        _sharedPinFileName,
        jsonEncode(record),
      );
      _sharedPinFileId = _decodeJson(response)['id'] as String?;
    } else {
      await _updateTextFile(existingId, _sharedPinFileName, jsonEncode(record));
    }
  }

  Future<void> changeSharedPin(
    WorkspaceLocation location, {
    required String currentPin,
    required String newPin,
  }) async {
    _validatePin(newPin);
    final record = await _readSharedPinRecord();
    if (record == null || !await _matchesSharedPin(currentPin, record)) {
      throw const WorkspaceStorageException('A jelenlegi közös PIN hibás.');
    }

    final localEnvelope = await _encodeSessionWithPin(newPin);
    final salt = _secureRandomBytes(16);
    final key = await _pinKey(newPin, salt);
    final updated = <String, Object>{
      'version': 1,
      'salt': base64UrlEncode(salt),
      'verifier': base64UrlEncode(
        sha256.convert(await key.extractBytes()).bytes,
      ),
    };
    final id = _sharedPinFileId;
    if (id == null) {
      throw const WorkspaceStorageException(
        'Nem található a közös PIN Drive-beállítása.',
      );
    }
    await _updateTextFile(id, _sharedPinFileName, jsonEncode(updated));
    await _preferences.setString(_sessionKey, localEnvelope);
  }

  Future<Map<String, dynamic>?> _readSharedPinRecord() async {
    final id = await _findSharedPinRecord();
    if (id == null) return null;
    final response = await _request(
      'GET',
      Uri.https(
        'www.googleapis.com',
        '/drive/v3/files/${Uri.encodeComponent(id)}',
        const {'alt': 'media'},
      ),
    );
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic> ||
        decoded['version'] != 1 ||
        decoded['salt'] is! String ||
        decoded['verifier'] is! String) {
      throw const WorkspaceStorageException(
        'A Drive közös PIN-beállítása hibás vagy nem támogatott.',
      );
    }
    return decoded;
  }

  Future<String?> _findSharedPinRecord() async {
    final cached = _sharedPinFileId;
    if (cached != null) return cached;
    final folderId = await _findOrCreateProfileFolder();
    final response = await _request(
      'GET',
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'q':
            "'$folderId' in parents and name = '$_sharedPinFileName' "
            "and trashed = false",
        'pageSize': '1',
        'fields': 'files(id)',
      }),
    );
    final files = _decodeJson(response)['files'];
    if (files is List<Object?> && files.isNotEmpty) {
      final first = files.first;
      if (first is Map<String, dynamic> && first['id'] is String) {
        return _sharedPinFileId = first['id'] as String;
      }
    }
    return null;
  }

  Future<bool> _matchesSharedPin(
    String pin,
    Map<String, dynamic> record,
  ) async {
    final salt = base64Url.decode(record['salt'] as String);
    final key = await _pinKey(pin, salt);
    final candidate = sha256.convert(await key.extractBytes()).bytes;
    final expected = base64Url.decode(record['verifier'] as String);
    if (candidate.length != expected.length) return false;
    var difference = 0;
    for (var index = 0; index < candidate.length; index++) {
      difference |= candidate[index] ^ expected[index];
    }
    return difference == 0;
  }

  void _validatePin(String pin) {
    if (pin.length < 6 || !RegExp(r'^\d+$').hasMatch(pin)) {
      throw const WorkspaceStorageException(
        'A PIN legalább 6 számjegyű legyen.',
      );
    }
  }

  Future<Map<String, dynamic>> loadProfile(WorkspaceLocation location) async {
    final folderId = await _findOrCreateProfileFolder();
    final response = await _request(
      'GET',
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'q':
            "'$folderId' in parents and name = '$_profileFileName' "
            "and trashed = false",
        'pageSize': '1',
        'fields': 'files(id,name)',
      }),
    );
    final files = _decodeJson(response)['files'];
    if (files is List<Object?> && files.isNotEmpty) {
      final file = files.first;
      if (file is Map<String, dynamic> && file['id'] is String) {
        _profileFileId = file['id'] as String;
        final contentResponse = await _request(
          'GET',
          Uri.https(
            'www.googleapis.com',
            '/drive/v3/files/${Uri.encodeComponent(_profileFileId!)}',
            const {'alt': 'media'},
          ),
        );
        final decoded = jsonDecode(utf8.decode(contentResponse.bodyBytes));
        if (decoded is Map<String, dynamic>) return decoded;
      }
    }
    final defaults = <String, dynamic>{
      'theme': 'porcelain',
      'profileImageUrl': _identity['picture'],
      'profileImageFileId': null,
      'recentFiles': <Object?>[],
      'favoriteFiles': <Object?>[],
    };
    await saveProfile(location, defaults);
    return defaults;
  }

  Future<void> saveProfile(
    WorkspaceLocation location,
    Map<String, dynamic> profile,
  ) async {
    final folderId = await _findOrCreateProfileFolder();
    final contents = jsonEncode(profile);
    final existingId = _profileFileId ?? await _findProfileFile(folderId);
    if (existingId == null) {
      final response = await _createTextFile(
        folderId,
        _profileFileName,
        contents,
      );
      final data = _decodeJson(response);
      _profileFileId = data['id'] as String?;
    } else {
      await _updateTextFile(existingId, _profileFileName, contents);
      _profileFileId = existingId;
    }
  }

  Future<Map<String, dynamic>> loadAppData(WorkspaceLocation location) async {
    final folderId = await _findOrCreateAppDataFolder(location);
    final fileId = _appDataFileId ?? await _findAppDataFile(folderId);
    if (fileId == null) return <String, dynamic>{};
    _appDataFileId = fileId;
    final response = await _request(
      'GET',
      Uri.https(
        'www.googleapis.com',
        '/drive/v3/files/${Uri.encodeComponent(fileId)}',
        const {'alt': 'media'},
      ),
    );
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! Map<String, dynamic>) {
      throw const WorkspaceStorageException(
        'A D/appdata/x.json fájl formátuma érvénytelen.',
      );
    }
    return data;
  }

  Future<void> saveAppData(
    WorkspaceLocation location,
    Map<String, dynamic> appData,
  ) async {
    final folderId = await _findOrCreateAppDataFolder(location);
    final contents = jsonEncode(appData);
    final existingId = _appDataFileId ?? await _findAppDataFile(folderId);
    if (existingId == null) {
      final response = await _createTextFile(
        folderId,
        _appDataFileName,
        contents,
      );
      final id = _decodeJson(response)['id'];
      if (id is! String) {
        throw const WorkspaceStorageException(
          'A Drive nem adott vissza azonosítót az appadatokhoz.',
        );
      }
      _appDataFileId = id;
      return;
    }
    await _updateTextFile(existingId, _appDataFileName, contents);
    _appDataFileId = existingId;
  }

  Future<WorkspaceFile> uploadAppDataFile(
    WorkspaceLocation location, {
    required String name,
    required List<int> bytes,
  }) async {
    final folderId = await _findOrCreateAppDataFolder(location);
    return uploadFile(location, parentId: folderId, name: name, bytes: bytes);
  }

  Future<String?> _findAppDataFile(String folderId) async {
    final response = await _request(
      'GET',
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'q':
            "'$folderId' in parents and name = '$_appDataFileName' "
            "and trashed = false",
        'pageSize': '1',
        'fields': 'files(id)',
      }),
    );
    final files = _decodeJson(response)['files'];
    if (files is List<Object?> && files.isNotEmpty) {
      final first = files.first;
      if (first is Map<String, dynamic> && first['id'] is String) {
        return first['id'] as String;
      }
    }
    return null;
  }

  Future<String> _findOrCreateAppDataFolder(WorkspaceLocation location) async {
    final cached = _appDataFolderId;
    if (cached != null) return cached;
    final response = await _request(
      'GET',
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'q':
            "'${location.value}' in parents and name = '$_appDataFolderName' "
            "and mimeType = '$_folderMimeType' and trashed = false",
        'pageSize': '1',
        'fields': 'files(id)',
      }),
    );
    final files = _decodeJson(response)['files'];
    if (files is List<Object?> && files.isNotEmpty) {
      final first = files.first;
      if (first is Map<String, dynamic> && first['id'] is String) {
        return _appDataFolderId = first['id'] as String;
      }
    }
    final created = await _request(
      'POST',
      Uri.https('www.googleapis.com', '/drive/v3/files', {'fields': 'id'}),
      headers: const {'content-type': 'application/json; charset=utf-8'},
      body: utf8.encode(
        jsonEncode({
          'name': _appDataFolderName,
          'mimeType': _folderMimeType,
          'parents': [location.value],
        }),
      ),
    );
    final id = _decodeJson(created)['id'];
    if (id is! String) {
      throw const WorkspaceStorageException(
        'Nem sikerült létrehozni a D/appdata mappát.',
      );
    }
    return _appDataFolderId = id;
  }

  Future<WorkspaceFile> uploadProfileImage(
    WorkspaceLocation location, {
    required String name,
    required List<int> bytes,
  }) async {
    final folderId = await _findOrCreateProfileFolder();
    return uploadFile(location, parentId: folderId, name: name, bytes: bytes);
  }

  Future<String?> _findProfileFile(String folderId) async {
    final response = await _request(
      'GET',
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'q':
            "'$folderId' in parents and name = '$_profileFileName' "
            "and trashed = false",
        'pageSize': '1',
        'fields': 'files(id)',
      }),
    );
    final files = _decodeJson(response)['files'];
    if (files is List<Object?> && files.isNotEmpty) {
      final first = files.first;
      if (first is Map<String, dynamic> && first['id'] is String) {
        return first['id'] as String;
      }
    }
    return null;
  }

  Future<String> _findOrCreateProfileFolder() async {
    final cached = _profileFolderId;
    if (cached != null) return cached;
    final response = await _request(
      'GET',
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'q':
            "name = '$_profileFolderName' and mimeType = '$_folderMimeType' "
            "and 'root' in parents and trashed = false",
        'pageSize': '1',
        'fields': 'files(id)',
      }),
    );
    final files = _decodeJson(response)['files'];
    if (files is List<Object?> && files.isNotEmpty) {
      final first = files.first;
      if (first is Map<String, dynamic> && first['id'] is String) {
        return _profileFolderId = first['id'] as String;
      }
    }
    final created = await _request(
      'POST',
      Uri.https('www.googleapis.com', '/drive/v3/files', {'fields': 'id'}),
      headers: const {'content-type': 'application/json; charset=utf-8'},
      body: utf8.encode(
        jsonEncode({
          'name': _profileFolderName,
          'mimeType': _folderMimeType,
          'parents': ['root'],
        }),
      ),
    );
    final id = _decodeJson(created)['id'];
    if (id is! String) {
      throw const WorkspaceStorageException(
        'Nem sikerült létrehozni a D_profile mappát.',
      );
    }
    return _profileFolderId = id;
  }

  Future<void> saveSessionWithPin(String pin) async {
    _validatePin(pin);
    await _preferences.setString(_sessionKey, await _encodeSessionWithPin(pin));
  }

  Future<String> _encodeSessionWithPin(String pin) async {
    final folderId = await _preferences.getString(_folderKey);
    if (folderId == null || folderId.isEmpty) {
      throw const WorkspaceStorageException(
        'Előbb csatlakozz a Google Drive-hoz.',
      );
    }
    final payload = <String, Object?>{
      'folderId': folderId,
      'platform': Platform.operatingSystem,
      'identity': _identity,
    };
    if (Platform.isLinux) {
      final refreshToken = _linuxRefreshToken;
      if (refreshToken == null || refreshToken.isEmpty) {
        throw const WorkspaceStorageException(
          'Hiányzik a Google-munkamenet. Jelentkezz be újra.',
        );
      }
      payload['refreshToken'] = refreshToken;
    }
    final salt = _secureRandomBytes(16);
    final nonce = _secureRandomBytes(12);
    final key = await _pinKey(pin, salt);
    final secretBox = await AesGcm.with256bits().encrypt(
      utf8.encode(jsonEncode(payload)),
      secretKey: key,
      nonce: nonce,
    );
    return jsonEncode({
      'salt': base64UrlEncode(salt),
      'nonce': base64UrlEncode(nonce),
      'cipherText': base64UrlEncode(secretBox.cipherText),
      'mac': base64UrlEncode(secretBox.mac.bytes),
    });
  }

  Future<void> _ensureSharedPin(WorkspaceLocation location, String pin) async {
    final record = await _readSharedPinRecord();
    if (record == null) {
      await establishSharedPin(location, pin);
    } else if (!await _matchesSharedPin(pin, record)) {
      throw const WorkspaceStorageException(
        'A közös PIN megváltozott ezen a fiókon. Csatlakozz újra a Google-fiókkal, majd add meg az új PIN-t.',
      );
    }
  }

  Future<void> _persistSessionFolder(String folderId) =>
      _preferences.setString(_folderKey, folderId);

  Future<WorkspaceLocation> unlockSession(String pin) async {
    final encoded = await _preferences.getString(_sessionKey);
    if (encoded == null) {
      throw const WorkspaceStorageException('Nincs mentett D-profil.');
    }
    try {
      final envelope = jsonDecode(encoded);
      if (envelope is! Map<String, dynamic>) {
        throw const FormatException('Invalid session envelope');
      }
      final salt = base64Url.decode(envelope['salt'] as String);
      final nonce = base64Url.decode(envelope['nonce'] as String);
      final secretBox = SecretBox(
        base64Url.decode(envelope['cipherText'] as String),
        nonce: nonce,
        mac: Mac(base64Url.decode(envelope['mac'] as String)),
      );
      final key = await _pinKey(pin, salt);
      final clearText = await AesGcm.with256bits().decrypt(
        secretBox,
        secretKey: key,
      );
      final payload = jsonDecode(utf8.decode(clearText));
      if (payload is! Map<String, dynamic> || payload['folderId'] is! String) {
        throw const FormatException('Invalid session payload');
      }
      final folderId = payload['folderId'] as String;
      final location = WorkspaceLocation(value: folderId);
      if (Platform.isLinux) {
        final refreshToken = payload['refreshToken'];
        if (refreshToken is! String || refreshToken.isEmpty) {
          throw const FormatException('Missing refresh token');
        }
        final clientId = GoogleOAuthConfig.linuxDesktopClientId;
        if (clientId.isEmpty) {
          throw const WorkspaceStorageException(
            'Hiányzik a Linux Google OAuth kliensazonosítója.',
          );
        }
        _linuxRefreshToken = refreshToken;
        final identity = payload['identity'];
        _identity =
            identity is Map<String, dynamic>
                ? identity
                : const <String, dynamic>{};
        _authorizedClient = await clientViaRefreshToken(
          _linuxClientId(clientId),
          refreshToken,
          const [_driveScope],
          baseClient: _httpClient,
        );
      } else if (Platform.isAndroid) {
        await _initializeAndroidSignIn();
        final account = await _googleSignIn.attemptLightweightAuthentication();
        if (account == null) {
          throw const WorkspaceStorageException(
            'A Google-fiók nem érhető el. Csatlakozz újra a Drive-hoz.',
          );
        }
        _identity = {
          'name': account.displayName,
          'email': account.email,
          'picture': account.photoUrl,
        };
        final authorization = await account.authorizationClient
            .authorizationForScopes(const [_driveScope]);
        if (authorization == null) {
          throw const WorkspaceStorageException(
            'A Drive-hozzáférés lejárt. Jelentkezz be újra.',
          );
        }
        _authorizedClient = _AndroidAuthorizedClient(
          account: account,
          scopes: const [_driveScope],
          inner: _httpClient,
        );
      }
      await _persistSessionFolder(folderId);
      await _ensureSharedPin(location, pin);
      return location;
    } on SecretBoxAuthenticationError {
      throw const WorkspaceStorageException('Hibás PIN.');
    } on FormatException {
      throw const WorkspaceStorageException(
        'Nem sikerült feloldani a D-profilt. Ellenőrizd a PIN-t.',
      );
    }
  }

  Future<void> clearSavedSession() async {
    await _preferences.remove(_sessionKey);
    await _preferences.remove(_folderKey);
    _linuxRefreshToken = null;
    _profileFolderId = null;
    _profileFileId = null;
    _appDataFolderId = null;
    _appDataFileId = null;
    _sharedPinFileId = null;
    _identity = const {};
    _authorizedClient?.close();
    _authorizedClient = null;
  }

  Future<WorkspaceLocation?> restoreLocation() async {
    final folderId = await _preferences.getString(_folderKey);
    if (folderId == null || folderId.isEmpty) return null;

    if (Platform.isAndroid) {
      if (GoogleOAuthConfig.androidServerClientId.isEmpty) {
        throw const WorkspaceStorageException(
          'Ehhez az Android buildhez egy Google OAuth Web application '
          'Client ID szükséges. A megadott D Drive Access azonosító Desktop '
          'típusú, ezért Androidon nem használható.',
        );
      }
      await _initializeAndroidSignIn();
      final account = await _googleSignIn.attemptLightweightAuthentication();
      if (account == null) return null;
      final authorization = await account.authorizationClient
          .authorizationForScopes(const [_driveScope]);
      if (authorization == null) return null;
      _authorizedClient = _AndroidAuthorizedClient(
        account: account,
        scopes: const [_driveScope],
        inner: _httpClient,
      );
    } else if (Platform.isLinux) {
      final clientId = GoogleOAuthConfig.linuxDesktopClientId;
      final refreshToken = _linuxRefreshToken;
      if (clientId.isEmpty || refreshToken == null) return null;
      final client = _linuxClientId(clientId);
      try {
        _authorizedClient = await clientViaRefreshToken(
          client,
          refreshToken,
          const [_driveScope],
          baseClient: _httpClient,
        );
      } catch (error) {
        _linuxRefreshToken = null;
        throw WorkspaceStorageException(
          'A korábbi Google-bejelentkezés már nem érvényes. '
          'Próbálj újra csatlakozni. ($error)',
        );
      }
    } else {
      throw const WorkspaceStorageException(
        'A Google Drive-kapcsolat jelenleg Androidon és Linuxon támogatott.',
      );
    }

    return WorkspaceLocation(value: folderId);
  }

  Future<WorkspaceLocation?> chooseLocation() async {
    if (Platform.isAndroid) {
      await _connectAndroid();
    } else if (Platform.isLinux) {
      await _connectLinux();
    } else {
      throw const WorkspaceStorageException(
        'A Google Drive-kapcsolat jelenleg Androidon és Linuxon támogatott.',
      );
    }

    final folderId = await _findOrCreateWorkspaceFolder();
    return WorkspaceLocation(value: folderId);
  }

  Future<void> saveLocation(WorkspaceLocation location) async {
    await _preferences.setString(_folderKey, location.value);
  }

  Future<void> signOut() async {
    _authorizedClient?.close();
    _authorizedClient = null;
    _linuxRefreshToken = null;
    _profileFolderId = null;
    _profileFileId = null;
    _appDataFolderId = null;
    _identity = const {};
    await _preferences.remove(_folderKey);
    if (Platform.isAndroid) {
      await _initializeAndroidSignIn();
      await _googleSignIn.signOut();
    }
  }

  Future<List<WorkspaceFile>> listFiles(
    WorkspaceLocation location, {
    String? parentId,
  }) async {
    final files = <WorkspaceFile>[];
    String? pageToken;
    do {
      final query = <String, String>{
        'q': "'${parentId ?? location.value}' in parents and trashed = false",
        'pageSize': '1000',
        'orderBy': 'folder,name',
        'fields': 'nextPageToken,files(id,name,mimeType,modifiedTime)',
      };
      if (pageToken != null) query['pageToken'] = pageToken;
      final response = await _request(
        'GET',
        Uri.https('www.googleapis.com', '/drive/v3/files', query),
      );
      final data = _decodeJson(response);
      final items = data['files'];
      if (items is List<Object?>) {
        for (final item in items) {
          if (item is! Map<String, dynamic>) continue;
          final name = item['name'];
          final id = item['id'];
          final mimeType = item['mimeType'];
          if (name is! String || id is! String || mimeType is! String) {
            continue;
          }
          files.add(
            WorkspaceFile(
              id: id,
              name: name,
              modified:
                  DateTime.tryParse(item['modifiedTime'] as String? ?? '') ??
                  DateTime.fromMillisecondsSinceEpoch(0),
              mimeType: mimeType,
            ),
          );
        }
      }
      pageToken = data['nextPageToken'] as String?;
    } while (pageToken != null);

    return files..sort((a, b) {
      if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }

  Future<List<WorkspaceFile>> listTextFiles(WorkspaceLocation location) async {
    final files = await listFiles(location);
    return files.where((file) => !file.isFolder && file.isText).toList();
  }

  Future<String> readTextFile(
    WorkspaceLocation location,
    WorkspaceFile file,
  ) async {
    final response = await _request(
      'GET',
      Uri.https(
        'www.googleapis.com',
        '/drive/v3/files/${Uri.encodeComponent(file.id)}',
        const {'alt': 'media'},
      ),
    );
    final bytes = response.bodyBytes;
    try {
      final content = _decodeTextBytes(bytes);
      if (content.runes.any(
        (rune) =>
            rune < 0x20 &&
            rune != 0x09 &&
            rune != 0x0A &&
            rune != 0x0C &&
            rune != 0x0D,
      )) {
        throw const WorkspaceBinaryFileException();
      }
      return content;
    } on FormatException {
      throw const WorkspaceBinaryFileException();
    }
  }

  Future<WorkspaceFile> saveTextFile(
    WorkspaceLocation location, {
    String? fileId,
    String? parentId,
    required String name,
    required String content,
  }) async {
    final safeName = _textFileName(name);
    final response =
        fileId == null
            ? await _createTextFile(
              parentId ?? location.value,
              safeName,
              content,
            )
            : await _updateTextFile(fileId, safeName, content);
    final data = _decodeJson(response);
    final id = data['id'];
    if (id is! String) {
      throw const WorkspaceStorageException(
        'A Drive nem adott vissza azonosítót a mentett fájlhoz.',
      );
    }
    return WorkspaceFile(
      id: id,
      name: data['name'] as String? ?? safeName,
      modified:
          DateTime.tryParse(data['modifiedTime'] as String? ?? '') ??
          DateTime.now(),
      mimeType: 'text/plain',
    );
  }

  Future<WorkspaceFile> createFolder(
    WorkspaceLocation location, {
    required String parentId,
    required String name,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty ||
        trimmedName.contains('/') ||
        trimmedName.contains(r'\')) {
      throw const WorkspaceStorageException('Adj meg egy érvényes mappanevet.');
    }
    final response = await _request(
      'POST',
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'fields': 'id,name,mimeType,modifiedTime',
      }),
      headers: const {'content-type': 'application/json; charset=utf-8'},
      body: utf8.encode(
        jsonEncode({
          'name': trimmedName,
          'mimeType': _folderMimeType,
          'parents': [parentId],
        }),
      ),
    );
    final data = _decodeJson(response);
    final id = data['id'];
    if (id is! String) {
      throw const WorkspaceStorageException(
        'Nem sikerült létrehozni a mappát.',
      );
    }
    return WorkspaceFile(
      id: id,
      name: data['name'] as String? ?? trimmedName,
      modified:
          DateTime.tryParse(data['modifiedTime'] as String? ?? '') ??
          DateTime.now(),
      mimeType: _folderMimeType,
    );
  }

  Future<WorkspaceFile> uploadFile(
    WorkspaceLocation location, {
    required String parentId,
    required String name,
    required List<int> bytes,
  }) async {
    final boundary = 'd-${DateTime.now().microsecondsSinceEpoch}';
    final metadata = jsonEncode({
      'name': name,
      'mimeType': 'application/octet-stream',
      'parents': [parentId],
    });
    final payload = <int>[
      ...utf8.encode(
        '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$metadata\r\n'
        '--$boundary\r\n'
        'Content-Type: application/octet-stream\r\n'
        'Content-Transfer-Encoding: binary\r\n\r\n',
      ),
      ...bytes,
      ...utf8.encode('\r\n--$boundary--'),
    ];

    final response = await _request(
      'POST',
      Uri.https('www.googleapis.com', '/upload/drive/v3/files', {
        'uploadType': 'multipart',
        'fields': 'id,name,mimeType,modifiedTime',
      }),
      headers: {'content-type': 'multipart/related; boundary=$boundary'},
      body: payload,
    );
    return _workspaceFileFromJson(_decodeJson(response));
  }

  Future<List<int>> downloadFile(WorkspaceFile file) async {
    final response = await _request(
      'GET',
      Uri.https(
        'www.googleapis.com',
        '/drive/v3/files/${Uri.encodeComponent(file.id)}',
        const {'alt': 'media'},
      ),
    );
    return response.bodyBytes;
  }

  Future<void> renameFile(WorkspaceFile file, String name) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty ||
        trimmedName.contains('/') ||
        trimmedName.contains(r'\')) {
      throw const WorkspaceStorageException('Adj meg egy érvényes nevet.');
    }
    await _request(
      'PATCH',
      Uri.https(
        'www.googleapis.com',
        '/drive/v3/files/${Uri.encodeComponent(file.id)}',
        const {'fields': 'id'},
      ),
      headers: const {'content-type': 'application/json; charset=utf-8'},
      body: utf8.encode(jsonEncode({'name': trimmedName})),
    );
  }

  Future<void> deleteFile(WorkspaceFile file) async {
    await _request(
      'DELETE',
      Uri.https(
        'www.googleapis.com',
        '/drive/v3/files/${Uri.encodeComponent(file.id)}',
      ),
    );
  }

  WorkspaceFile _workspaceFileFromJson(Map<String, dynamic> data) {
    final id = data['id'];
    if (id is! String) {
      throw const WorkspaceStorageException(
        'A Drive nem adott vissza azonosítót a fájlhoz.',
      );
    }
    return WorkspaceFile(
      id: id,
      name: data['name'] as String? ?? 'Fájl',
      modified:
          DateTime.tryParse(data['modifiedTime'] as String? ?? '') ??
          DateTime.now(),
      mimeType: data['mimeType'] as String? ?? 'application/octet-stream',
    );
  }

  Future<void> _connectAndroid() async {
    final serverClientId = GoogleOAuthConfig.androidServerClientId;
    if (serverClientId.isEmpty) {
      throw const WorkspaceStorageException(
        'Ehhez az Android buildhez egy Google OAuth Web application '
        'Client ID szükséges. A megadott D Drive Access azonosító Desktop '
        'típusú, ezért Androidon nem használható. Lásd a README 3. lépését.',
      );
    }
    await _initializeAndroidSignIn();
    final account = await _googleSignIn.authenticate(
      scopeHint: const [_driveScope],
    );
    _identity = {
      'name': account.displayName,
      'email': account.email,
      'picture': account.photoUrl,
    };
    await account.authorizationClient.authorizeScopes(const [_driveScope]);
    _authorizedClient = _AndroidAuthorizedClient(
      account: account,
      scopes: const [_driveScope],
      inner: _httpClient,
    );
  }

  Future<void> _initializeAndroidSignIn() =>
      _androidInitialization ??= _googleSignIn.initialize(
        serverClientId: GoogleOAuthConfig.androidServerClientId,
      );

  Future<void> _connectLinux() async {
    final clientId = GoogleOAuthConfig.linuxDesktopClientId;
    if (clientId.isEmpty) {
      throw const WorkspaceStorageException(
        'Hiányzik a Linux Google OAuth asztali kliensazonosítója. '
        'Olvasd el a README Google Drive beállításait.',
      );
    }
    final oauthClient = _linuxClientId(clientId);

    final refreshToken = _linuxRefreshToken;
    if (refreshToken != null) {
      try {
        _authorizedClient = await clientViaRefreshToken(
          oauthClient,
          refreshToken,
          const [_driveScope],
          baseClient: _httpClient,
        );
      } catch (error) {
        _linuxRefreshToken = null;
        throw WorkspaceStorageException(
          'A korábbi Google-bejelentkezés már nem érvényes. '
          'Nyomd meg újra a Drive-csatlakoztatást. ($error)',
        );
      }
      return;
    }

    final authorizationCode = await _authorizeLinux(clientId);
    _linuxRefreshToken = authorizationCode.credentials.refreshToken;
    final idToken = authorizationCode.credentials.idToken;
    _identity = idToken == null ? const {} : _identityFromIdToken(idToken);
    _authorizedClient = autoRefreshingClient(
      oauthClient,
      authorizationCode.credentials,
      _httpClient,
    );
  }

  ClientId _linuxClientId(String clientId) {
    final clientSecret = GoogleOAuthConfig.linuxDesktopClientSecret;
    if (clientSecret.isEmpty) {
      throw const WorkspaceStorageException(
        'Ehhez a Google OAuth-klienshez client secret is szükséges. '
        'A build.sh újraindításakor add meg a Desktop kliens titkos kulcsát '
        'a terminálban.',
      );
    }
    return ClientId(clientId, clientSecret);
  }

  Future<_LinuxAuthorizationCode> _authorizeLinux(String clientId) async {
    final server = await HttpServer.bind('localhost', 0);
    final redirectUri = 'http://localhost:${server.port}';
    final random = Random.secure();
    String randomUrlToken(int byteCount) => base64Url
        .encode(List<int>.generate(byteCount, (_) => random.nextInt(256)))
        .replaceAll('=', '');

    final state = randomUrlToken(32);
    final verifier = randomUrlToken(64);
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    final authorizationUrl =
        Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
          'client_id': clientId,
          'redirect_uri': redirectUri,
          'response_type': 'code',
          'scope': _oauthScopes,
          'state': state,
          'code_challenge': challenge,
          'code_challenge_method': 'S256',
          'access_type': 'offline',
          'prompt': 'consent',
        });

    try {
      final callback = server.first.timeout(const Duration(minutes: 5));
      final launched = await launchUrl(
        authorizationUrl,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw const WorkspaceStorageException(
          'Nem sikerült megnyitni a böngészőt a Google-belépéshez.',
        );
      }

      final request = await callback;
      final query = request.uri.queryParameters;
      if (query['state'] != state) {
        request.response
          ..statusCode = HttpStatus.badRequest
          ..write(
            'A bejelentkezési kérés érvénytelen. Zárd be ezt az ablakot.',
          );
        await request.response.close();
        throw const WorkspaceStorageException(
          'A Google-belépési válasz nem egyezik az elindított kéréssel.',
        );
      }
      if (query['error'] != null) {
        request.response
          ..statusCode = HttpStatus.badRequest
          ..write(
            'A Google-bejelentkezés nem fejeződött be. Zárd be ezt az ablakot.',
          );
        await request.response.close();
        throw WorkspaceStorageException(
          'A Google nem engedélyezte a Drive-hozzáférést: ${query['error']}',
        );
      }
      final code = query['code'];
      if (code == null || code.isEmpty) {
        request.response
          ..statusCode = HttpStatus.badRequest
          ..write('Hiányzik az engedélyezési kód. Zárd be ezt az ablakot.');
        await request.response.close();
        throw const WorkspaceStorageException(
          'A Google-belépésből hiányzik az engedélyezési kód.',
        );
      }
      try {
        final tokenResponse = await _httpClient.post(
          Uri.https('oauth2.googleapis.com', '/token'),
          headers: const {'content-type': 'application/x-www-form-urlencoded'},
          body: {
            'client_id': clientId,
            if (GoogleOAuthConfig.linuxDesktopClientSecret.isNotEmpty)
              'client_secret': GoogleOAuthConfig.linuxDesktopClientSecret,
            'code': code,
            'code_verifier': verifier,
            'grant_type': 'authorization_code',
            'redirect_uri': redirectUri,
          },
        );
        if (tokenResponse.statusCode < 200 || tokenResponse.statusCode >= 300) {
          throw WorkspaceStorageException(
            'A Google-belépés tokenváltása sikertelen '
            '(${tokenResponse.statusCode}): '
            '${_oauthErrorMessage(tokenResponse.body)}',
          );
        }
        final tokenData = jsonDecode(tokenResponse.body);
        if (tokenData is! Map<String, dynamic> ||
            tokenData['access_token'] is! String ||
            tokenData['token_type'] is! String ||
            tokenData['expires_in'] is! int ||
            tokenData['refresh_token'] is! String ||
            tokenData['scope'] is! String) {
          throw const WorkspaceStorageException(
            'A Google-belépés tokenválasza hiányos. '
            'Csatlakozz újra, és ha ismétlődik, másold ki az appban '
            'megjelenő pontos hibaüzenetet.',
          );
        }
        final refreshToken = tokenData['refresh_token'] as String;
        if (refreshToken.isEmpty) {
          throw const WorkspaceStorageException(
            'A Google nem adott tartós bejelentkezési tokent. '
            'Ellenőrizd az OAuth-beállításokat, majd próbáld újra.',
          );
        }
        final scopes = (tokenData['scope'] as String).split(' ');
        final credentials = AccessCredentials(
          AccessToken(
            tokenData['token_type'] as String,
            tokenData['access_token'] as String,
            DateTime.now().toUtc().add(
              Duration(seconds: tokenData['expires_in'] as int),
            ),
          ),
          refreshToken,
          scopes,
          idToken: tokenData['id_token'] as String?,
        );
        if (credentials.idToken != null) {
          _identity = _identityFromIdToken(credentials.idToken!);
        }
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.html
          ..write(
            '<!doctype html><meta charset="utf-8">'
            '<title>D</title>'
            '<p>A bejelentkezés kész. Visszatérhetsz a D appba.</p>',
          );
        await request.response.close();
        return _LinuxAuthorizationCode(credentials);
      } catch (error) {
        request.response
          ..statusCode = HttpStatus.internalServerError
          ..headers.contentType = ContentType.html
          ..write(
            '<!doctype html><meta charset="utf-8">'
            '<title>D</title>'
            '<p>A Google-belépés nem fejeződött be. '
            'A részleteket a D appban találod.</p>',
          );
        await request.response.close();
        rethrow;
      }
    } on TimeoutException {
      throw const WorkspaceStorageException(
        'A Google-belépés öt perc után lejárt. Próbálj újra csatlakozni.',
      );
    } finally {
      await server.close(force: true);
    }
  }

  Future<String> _findOrCreateWorkspaceFolder() async {
    final response = await _request(
      'GET',
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'q':
            "name = '$_folderName' and mimeType = '$_folderMimeType' "
            "and 'root' in parents and trashed = false",
        'pageSize': '10',
        'fields': 'files(id,name,mimeType)',
      }),
    );
    final data = _decodeJson(response);
    final folders = data['files'];
    if (folders is List<Object?> && folders.isNotEmpty) {
      final first = folders.first;
      if (first is Map<String, dynamic> && first['id'] is String) {
        return first['id'] as String;
      }
    }

    final created = await _request(
      'POST',
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'fields': 'id,name,mimeType',
      }),
      headers: const {'content-type': 'application/json; charset=utf-8'},
      body: utf8.encode(
        jsonEncode({
          'name': _folderName,
          'mimeType': _folderMimeType,
          'parents': ['root'],
        }),
      ),
    );
    final createdData = _decodeJson(created);
    final folderId = createdData['id'];
    if (folderId is! String) {
      throw const WorkspaceStorageException(
        'Nem sikerült létrehozni a D mappát a Google Drive-ban.',
      );
    }
    return folderId;
  }

  Future<http.Response> _createTextFile(
    String parentId,
    String name,
    String content,
  ) {
    final boundary = 'd-${DateTime.now().microsecondsSinceEpoch}';
    final metadata = jsonEncode({
      'name': name,
      'mimeType': 'text/plain',
      'parents': [parentId],
    });
    final payload = utf8.encode(
      '--$boundary\r\n'
      'Content-Type: application/json; charset=UTF-8\r\n\r\n'
      '$metadata\r\n'
      '--$boundary\r\n'
      'Content-Type: text/plain; charset=UTF-8\r\n\r\n'
      '$content\r\n'
      '--$boundary--',
    );
    return _request(
      'POST',
      Uri.https('www.googleapis.com', '/upload/drive/v3/files', {
        'uploadType': 'multipart',
        'fields': 'id,name,modifiedTime',
      }),
      headers: {'content-type': 'multipart/related; boundary=$boundary'},
      body: payload,
    );
  }

  Future<http.Response> _updateTextFile(
    String fileId,
    String name,
    String content,
  ) {
    final boundary = 'd-${DateTime.now().microsecondsSinceEpoch}';
    final metadata = jsonEncode({'name': name});
    final payload = utf8.encode(
      '--$boundary\r\n'
      'Content-Type: application/json; charset=UTF-8\r\n\r\n'
      '$metadata\r\n'
      '--$boundary\r\n'
      'Content-Type: text/plain; charset=UTF-8\r\n\r\n'
      '$content\r\n'
      '--$boundary--',
    );
    return _request(
      'PATCH',
      Uri.https(
        'www.googleapis.com',
        '/upload/drive/v3/files/${Uri.encodeComponent(fileId)}',
        const {'uploadType': 'multipart', 'fields': 'id,name,modifiedTime'},
      ),
      headers: {'content-type': 'multipart/related; boundary=$boundary'},
      body: payload,
    );
  }

  Future<http.Response> _request(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    final client = _authorizedClient;
    if (client == null) {
      throw const WorkspaceStorageException(
        'Nincs Google Drive-kapcsolat. Jelentkezz be újra.',
      );
    }
    final request = http.Request(method, uri)..headers.addAll(headers);
    if (body != null) request.bodyBytes = body;
    final response = await http.Response.fromStream(await client.send(request));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 401) {
        if (Platform.isLinux) {
          _linuxRefreshToken = null;
        }
        _authorizedClient?.close();
        _authorizedClient = null;
        throw const WorkspaceStorageException(
          'A Google Drive-kapcsolat lejárt. Csatlakozz újra a Drive-hoz.',
        );
      }
      throw WorkspaceStorageException(
        'A Google Drive hibát adott (${response.statusCode}): '
        '${_apiErrorMessage(response.body)}',
      );
    }
    return response;
  }

  Map<String, dynamic> _decodeJson(http.Response response) {
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const WorkspaceStorageException(
        'A Google Drive érvénytelen választ adott.',
      );
    }
    return decoded;
  }

  String _apiErrorMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> &&
          decoded['error'] is Map<String, dynamic>) {
        return (decoded['error'] as Map<String, dynamic>)['message']
                as String? ??
            'Ismeretlen hiba.';
      }
    } on FormatException {
      return 'Ismeretlen hiba.';
    }
    return 'Ismeretlen hiba.';
  }

  String _oauthErrorMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        return decoded['error_description'] as String? ??
            decoded['error'] as String? ??
            'Ismeretlen hiba.';
      }
    } on FormatException {
      return 'Ismeretlen hiba.';
    }
    return 'Ismeretlen hiba.';
  }

  String _textFileName(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty || trimmed == '.' || trimmed == '..') {
      throw const WorkspaceStorageException('Adj meg egy fájlnevet.');
    }
    if (trimmed.contains('/') || trimmed.contains(r'\')) {
      throw const WorkspaceStorageException(
        'A fájlnév nem tartalmazhat mappaelválasztót.',
      );
    }
    return trimmed;
  }
}

class _LinuxAuthorizationCode {
  const _LinuxAuthorizationCode(this.credentials);

  final AccessCredentials credentials;
}

class _AndroidAuthorizedClient extends http.BaseClient {
  _AndroidAuthorizedClient({
    required this.account,
    required this.scopes,
    required this.inner,
  });

  final GoogleSignInAccount account;
  final List<String> scopes;
  final http.Client inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final authorization = await account.authorizationClient
        .authorizationForScopes(scopes);
    if (authorization == null) {
      throw const WorkspaceStorageException(
        'A Google Drive-hozzáférés lejárt. Csatlakozz újra a Drive-hoz.',
      );
    }
    request.headers['authorization'] = 'Bearer ${authorization.accessToken}';
    return inner.send(request);
  }
}
