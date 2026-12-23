import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../config/app_config.dart';

/// Current state of a native document download.
enum DownloadPhase { idle, downloading, completed, failed }

/// Immutable snapshot describing the latest download operation.
class DownloadStatus {
  const DownloadStatus({
    required this.phase,
    this.fileName,
    this.filePath,
    this.mimeType,
    this.progress,
    this.bytesReceived,
    this.totalBytes,
    this.errorMessage,
  });

  const DownloadStatus.idle()
    : phase = DownloadPhase.idle,
      fileName = null,
      filePath = null,
      mimeType = null,
      progress = null,
      bytesReceived = null,
      totalBytes = null,
      errorMessage = null;

  final DownloadPhase phase;
  final String? fileName;
  final String? filePath;
  final String? mimeType;
  final double? progress;
  final int? bytesReceived;
  final int? totalBytes;
  final String? errorMessage;

  bool get isIdle => phase == DownloadPhase.idle;
  bool get isDownloading => phase == DownloadPhase.downloading;
  bool get isCompleted => phase == DownloadPhase.completed;
  bool get isFailed => phase == DownloadPhase.failed;
}

/// Outcome of opening, sharing, or saving a downloaded document.
class FileActionResult {
  const FileActionResult({
    required this.success,
    this.errorMessage,
    this.cancelled = false,
    this.savedUri,
  });

  const FileActionResult.ok({this.savedUri})
    : success = true,
      errorMessage = null,
      cancelled = false;

  const FileActionResult.cancelled()
    : success = false,
      errorMessage = null,
      cancelled = true,
      savedUri = null;

  const FileActionResult.failure(String message)
    : success = false,
      errorMessage = message,
      cancelled = false,
      savedUri = null;

  final bool success;
  final String? errorMessage;
  final bool cancelled;
  final Uri? savedUri;
}

/// Downloads Samad documents safely with origin-scoped cookie forwarding and
/// sanitized filenames.
class DownloadService {
  DownloadService({
    required this.config,
    http.Client? client,
    Future<List<WebViewCookie>> Function(Uri uri)? cookieProvider,
    Future<String?> Function(Uri uri)? rawCookieHeaderProvider,
    Future<Directory> Function()? directoryProvider,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _hasCustomCookieProvider = cookieProvider != null,
       _hasCustomRawCookieProvider = rawCookieHeaderProvider != null,
       _cookieProvider = cookieProvider ?? _defaultCookieProvider,
       _rawCookieHeaderProvider =
           rawCookieHeaderProvider ?? _defaultRawCookieHeaderProvider,
       _directoryProvider = directoryProvider ?? _defaultDirectoryProvider;

  /// Android MethodChannel returning the verbatim `CookieManager.getCookie`
  /// header string (avoids upstream `split('=')` truncation of `=` in values).
  static const MethodChannel cookieChannel = MethodChannel(
    'tj.samad.samad_app/cookies',
  );

  final AppConfig config;
  final http.Client _client;
  final bool _ownsClient;
  final bool _hasCustomCookieProvider;
  final bool _hasCustomRawCookieProvider;
  final Future<List<WebViewCookie>> Function(Uri uri) _cookieProvider;
  final Future<String?> Function(Uri uri) _rawCookieHeaderProvider;
  final Future<Directory> Function() _directoryProvider;

  static const int _maxRedirects = 5;
  static const int _maxFileNameLength = 100;
  static const String _downloadsFolderName = 'downloads';

  static const Set<String> _windowsReservedNames = <String>{
    'CON',
    'PRN',
    'AUX',
    'NUL',
    'COM1',
    'COM2',
    'COM3',
    'COM4',
    'COM5',
    'COM6',
    'COM7',
    'COM8',
    'COM9',
    'LPT1',
    'LPT2',
    'LPT3',
    'LPT4',
    'LPT5',
    'LPT6',
    'LPT7',
    'LPT8',
    'LPT9',
  };

  static const Map<String, String> _mimeToExtension = <String, String>{
    'application/pdf': 'pdf',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document':
        'docx',
    'application/msword': 'doc',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': 'xlsx',
    'application/vnd.ms-excel': 'xls',
    'text/csv': 'csv',
    'application/csv': 'csv',
    'image/png': 'png',
    'image/jpeg': 'jpg',
    'image/webp': 'webp',
    'text/plain': 'txt',
    'application/zip': 'zip',
  };

  static Future<List<WebViewCookie>> _defaultCookieProvider(Uri uri) {
    return WebViewCookieManager().getCookies(domain: uri);
  }

  static Future<String?> _defaultRawCookieHeaderProvider(Uri uri) async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return null;
    }
    try {
      return await cookieChannel.invokeMethod<String>(
        'getRawCookieHeader',
        <String, Object>{'url': uri.toString()},
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<Directory> _defaultDirectoryProvider() async {
    try {
      return await getApplicationDocumentsDirectory();
    } catch (_) {
      return getTemporaryDirectory();
    }
  }

  /// Downloads [uri] into the app's managed downloads directory.
  ///
  /// Cookies are attached ONLY when the current hop matches
  /// [AppConfig.isAllowedInternalUri]. Redirects are followed manually so
  /// cookies are never leaked to a third-party redirect target.
  Future<DownloadStatus> downloadUrl(
    Uri uri, {
    String? suggestedFileName,
    void Function(DownloadStatus status)? onProgress,
  }) async {
    final initialName = sanitizeFileName(
      suggestedFileName ?? (uri.pathSegments.isNotEmpty ? uri.pathSegments.last : ''),
    );

    void report(DownloadStatus status) => onProgress?.call(status);

    report(
      DownloadStatus(
        phase: DownloadPhase.downloading,
        fileName: initialName,
      ),
    );

    if (!_isAllowedDownloadScheme(uri)) {
      final fail = DownloadStatus(
        phase: DownloadPhase.failed,
        fileName: initialName,
        errorMessage: 'Небезопасная ссылка для скачивания.',
      );
      report(fail);
      return fail;
    }

    File? partFile;
    IOSink? sink;

    try {
      final response = await _sendWithSafeRedirects(uri);
      final statusCode = response.statusCode;
      if (statusCode < 200 || statusCode >= 300) {
        await response.stream.drain<void>();
        final fail = DownloadStatus(
          phase: DownloadPhase.failed,
          fileName: initialName,
          errorMessage: _httpDownloadError(statusCode),
        );
        report(fail);
        return fail;
      }

      final contentLength = response.contentLength;
      if (contentLength != null && contentLength > AppConfig.maxDownloadBytes) {
        await response.stream.drain<void>();
        final fail = DownloadStatus(
          phase: DownloadPhase.failed,
          fileName: initialName,
          errorMessage: 'Файл слишком большой (лимит 50 МБ).',
        );
        report(fail);
        return fail;
      }

      final rawMime = response.headers['content-type']?.split(';').first.trim();
      final mimeType = (rawMime != null && rawMime.isNotEmpty)
          ? rawMime.toLowerCase()
          : null;
      final headerName = parseContentDispositionFileName(
        response.headers['content-disposition'],
      );
      final finalName = sanitizeFileName(
        headerName ?? suggestedFileName ?? '',
        fallbackName: initialName,
        mimeType: mimeType,
      );

      final downloadsDir = await _ensureDownloadsDir();
      final destination = await _uniqueFilePath(downloadsDir, finalName);
      final localPartFile = File('${destination.path}.part');
      final localSink = localPartFile.openWrite();
      partFile = localPartFile;
      sink = localSink;

      var bytesReceived = 0;
      var lastReportedPercent = -1;

      await for (final chunk in response.stream.timeout(
        AppConfig.downloadTimeout,
      )) {
        bytesReceived += chunk.length;
        if (bytesReceived > AppConfig.maxDownloadBytes) {
          await localSink.close();
          sink = null;
          if (await localPartFile.exists()) {
            await localPartFile.delete();
          }
          partFile = null;
          final fail = DownloadStatus(
            phase: DownloadPhase.failed,
            fileName: finalName,
            errorMessage: 'Превышен допустимый размер файла (50 МБ).',
          );
          report(fail);
          return fail;
        }
        localSink.add(chunk);

        if (contentLength != null && contentLength > 0) {
          final progress = bytesReceived / contentLength;
          final percent = (progress * 100).round();
          if (percent != lastReportedPercent && percent % 5 == 0) {
            lastReportedPercent = percent;
            report(
              DownloadStatus(
                phase: DownloadPhase.downloading,
                fileName: finalName,
                mimeType: mimeType,
                progress: progress.clamp(0.0, 1.0),
                bytesReceived: bytesReceived,
                totalBytes: contentLength,
              ),
            );
          }
        }
      }

      await localSink.flush();
      await localSink.close();
      sink = null;

      await localPartFile.rename(destination.path);
      partFile = null;

      final done = DownloadStatus(
        phase: DownloadPhase.completed,
        fileName: destination.uri.pathSegments.last,
        filePath: destination.path,
        mimeType: mimeType,
        progress: 1.0,
        bytesReceived: bytesReceived,
        totalBytes: contentLength ?? bytesReceived,
      );
      report(done);
      return done;
    } on TimeoutException {
      await _cleanupPartFile(sink, partFile);
      final fail = DownloadStatus(
        phase: DownloadPhase.failed,
        fileName: initialName,
        errorMessage: 'Истекло время ожидания загрузки файла.',
      );
      report(fail);
      return fail;
    } on SocketException {
      await _cleanupPartFile(sink, partFile);
      final fail = DownloadStatus(
        phase: DownloadPhase.failed,
        fileName: initialName,
        errorMessage: 'Нет соединения для загрузки файла.',
      );
      report(fail);
      return fail;
    } catch (_) {
      await _cleanupPartFile(sink, partFile);
      final fail = DownloadStatus(
        phase: DownloadPhase.failed,
        fileName: initialName,
        errorMessage: 'Не удалось сохранить файл. Попробуйте снова.',
      );
      report(fail);
      return fail;
    }
  }

  /// Saves bytes captured from a same-origin `blob:` link via the JS bridge.
  Future<DownloadStatus> saveBytes({
    required Uint8List bytes,
    required String fileName,
    String? mimeType,
  }) async {
    final normalizedMime = mimeType?.split(';').first.trim().toLowerCase();
    final safeName = sanitizeFileName(fileName, mimeType: normalizedMime);

    if (bytes.isEmpty) {
      return DownloadStatus(
        phase: DownloadPhase.failed,
        fileName: safeName,
        errorMessage: 'Файл пуст.',
      );
    }
    if (bytes.length > AppConfig.maxBlobDownloadBytes) {
      return DownloadStatus(
        phase: DownloadPhase.failed,
        fileName: safeName,
        errorMessage: 'Файл слишком большой для сохранения (лимит 20 МБ).',
      );
    }

    try {
      final downloadsDir = await _ensureDownloadsDir();
      final destination = await _uniqueFilePath(downloadsDir, safeName);
      await destination.writeAsBytes(bytes, flush: true);

      return DownloadStatus(
        phase: DownloadPhase.completed,
        fileName: destination.uri.pathSegments.last,
        filePath: destination.path,
        mimeType: normalizedMime,
        progress: 1.0,
        bytesReceived: bytes.length,
        totalBytes: bytes.length,
      );
    } catch (_) {
      return DownloadStatus(
        phase: DownloadPhase.failed,
        fileName: safeName,
        errorMessage: 'Не удалось сохранить файл на устройство.',
      );
    }
  }

  /// Opens a downloaded file inside the managed downloads folder.
  Future<FileActionResult> openFile(String filePath, {String? mimeType}) async {
    final validatedPath = await _validateManagedFile(filePath);
    if (validatedPath == null) {
      return const FileActionResult.failure('Файл не найден или недоступен.');
    }

    try {
      final result = await OpenFilex.open(validatedPath, type: mimeType);
      return switch (result.type) {
        ResultType.done => const FileActionResult.ok(),
        ResultType.noAppToOpen => const FileActionResult.failure(
          'На устройстве нет приложения для открытия этого файла.',
        ),
        ResultType.fileNotFound => const FileActionResult.failure(
          'Файл не найден.',
        ),
        ResultType.permissionDenied => const FileActionResult.failure(
          'Недостаточно прав для открытия файла.',
        ),
        ResultType.error => const FileActionResult.failure(
          'Не удалось открыть файл.',
        ),
      };
    } catch (_) {
      return const FileActionResult.failure('Не удалось открыть файл.');
    }
  }

  /// Shares a downloaded file inside the managed downloads folder.
  Future<FileActionResult> shareFile(
    String filePath, {
    String? mimeType,
    String? text,
    Rect? sharePositionOrigin,
  }) async {
    final validatedPath = await _validateManagedFile(filePath);
    if (validatedPath == null) {
      return const FileActionResult.failure('Файл не найден или недоступен.');
    }

    try {
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(validatedPath, mimeType: mimeType)],
          text: text,
          sharePositionOrigin: sharePositionOrigin,
        ),
      );
      return const FileActionResult.ok();
    } catch (_) {
      return const FileActionResult.failure('Не удалось поделиться файлом.');
    }
  }

  /// Exports a downloaded file from the managed directory via the OS save dialog
  /// (using streamed writes when supported to avoid high memory usage).
  Future<FileActionResult> saveToDevice(
    String filePath, {
    String? fileName,
    String? mimeType,
  }) async {
    final validatedPath = await _validateManagedFile(filePath);
    if (validatedPath == null) {
      return const FileActionResult.failure('Файл не найден или недоступен.');
    }

    final file = File(validatedPath);
    final safeName = sanitizeFileName(
      fileName ?? file.uri.pathSegments.last,
      mimeType: mimeType,
    );
    final effectiveMime =
        (mimeType != null && mimeType.trim().isNotEmpty)
            ? mimeType.split(';').first.trim().toLowerCase()
            : 'application/octet-stream';

    try {
      final Uri? savedUri;
      if (FilePicker.supportsSaveFileFromStream) {
        savedUri = await FilePicker.saveFileFromStream(
          fileName: safeName,
          data: file.openRead().map(Uint8List.fromList),
          mimeType: effectiveMime,
        );
      } else {
        final bytes = await file.readAsBytes();
        savedUri = await FilePicker.saveFile(
          fileName: safeName,
          bytes: bytes,
          mimeType: effectiveMime,
        );
      }
      if (savedUri == null) {
        return const FileActionResult.cancelled();
      }
      return FileActionResult.ok(savedUri: savedUri);
    } catch (_) {
      return const FileActionResult.failure(
        'Не удалось сохранить файл на устройство.',
      );
    }
  }

  /// Removes all files cached in the managed downloads directory.
  Future<void> clearDownloads() async {
    try {
      final root = await _directoryProvider();
      final downloadsDir = Directory('${root.path}${Platform.pathSeparator}$_downloadsFolderName');
      if (await downloadsDir.exists()) {
        await downloadsDir.delete(recursive: true);
      }
    } catch (_) {
      // Best-effort cleanup during cache clear.
    }
  }

  /// Releases the underlying HTTP client if created by this service.
  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }

  /// Parses `filename*=` (RFC 5987) or `filename=` from a Content-Disposition header.
  static String? parseContentDispositionFileName(String? header) {
    if (header == null || header.trim().isEmpty) {
      return null;
    }

    final utf8Match = RegExp(
      r"filename\*\s*=\s*UTF-8''([^;\r\n]+)",
      caseSensitive: false,
    ).firstMatch(header);
    if (utf8Match != null) {
      final raw = utf8Match.group(1)?.trim();
      if (raw != null && raw.isNotEmpty) {
        try {
          return Uri.decodeComponent(raw);
        } catch (_) {
          return raw;
        }
      }
    }

    final quotedMatch = RegExp(
      r'filename\s*=\s*"([^"]+)"',
      caseSensitive: false,
    ).firstMatch(header);
    if (quotedMatch != null) {
      return quotedMatch.group(1)?.trim();
    }

    final plainMatch = RegExp(
      r'filename\s*=\s*([^;\r\n]+)',
      caseSensitive: false,
    ).firstMatch(header);
    return plainMatch?.group(1)?.trim();
  }

  /// Sanitizes an untrusted filename against traversal, invalid OS characters,
  /// reserved device names, and excessive length while preserving its extension.
  static String sanitizeFileName(
    String rawName, {
    String? fallbackName,
    String? mimeType,
  }) {
    final decoded = _safeDecodePercent(rawName.trim());
    var candidate = _stripDirectoryPrefix(decoded);
    candidate = candidate.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '');
    candidate = candidate.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
    candidate = candidate.replaceAll(RegExp(r'\s+'), ' ').trim();
    candidate = candidate.replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');

    if (candidate.isEmpty) {
      if (fallbackName != null &&
          fallbackName.trim().isNotEmpty &&
          fallbackName != rawName) {
        return sanitizeFileName(fallbackName, mimeType: mimeType);
      }
      candidate = 'samad-document';
    }

    final split = _splitStemAndExtension(candidate);
    var stem = split.stem.replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');
    var ext = split.extension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();

    if (ext.isEmpty && mimeType != null) {
      final normalizedMime = mimeType.split(';').first.trim().toLowerCase();
      ext = _mimeToExtension[normalizedMime] ?? '';
    }

    if (stem.isEmpty || stem == '.' || stem == '..') {
      stem = 'samad-document';
    }

    if (_windowsReservedNames.contains(stem.toUpperCase())) {
      stem = 'file_$stem';
    }

    final suffix = ext.isEmpty ? '' : '.$ext';
    final maxStemLength = (_maxFileNameLength - suffix.length).clamp(1, _maxFileNameLength);
    if (stem.length > maxStemLength) {
      stem = stem.substring(0, maxStemLength).trimRight();
      if (stem.isEmpty) {
        stem = 'file';
      }
    }

    return '$stem$suffix';
  }

  /// Parses a raw HTTP `Cookie` header splitting each pair on the **first** `=`
  /// only so `=` / `==` padding in cookie values is preserved verbatim.
  static List<WebViewCookie> parseRawCookieHeader(
    String raw, {
    required Uri domain,
  }) {
    if (raw.trim().isEmpty) {
      return const <WebViewCookie>[];
    }
    final cookies = <WebViewCookie>[];
    for (final segment in raw.split(';')) {
      final trimmed = segment.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final eqIndex = trimmed.indexOf('=');
      if (eqIndex <= 0) {
        continue;
      }
      final name = trimmed.substring(0, eqIndex).trim();
      final value = trimmed.substring(eqIndex + 1).trim();
      if (name.isEmpty ||
          _hasHeaderInjectionChars(name) ||
          _hasHeaderInjectionChars(value)) {
        continue;
      }
      cookies.add(
        WebViewCookie(
          name: name,
          value: value,
          domain: domain.host.toLowerCase(),
        ),
      );
    }
    return cookies;
  }

  /// Sanitizes a raw `Cookie` header string for outbound HTTP requests.
  static String? buildCookieHeaderFromRaw(
    String? raw, {
    required Uri targetUri,
  }) {
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }
    final parsed = parseRawCookieHeader(raw, domain: targetUri);
    return buildCookieHeader(parsed, targetUri);
  }

  /// Builds a RFC 6265 `Cookie` header from [cookies] matching [targetUri]'s path.
  @visibleForTesting
  static String? buildCookieHeader(
    List<WebViewCookie> cookies,
    Uri targetUri,
  ) {
    if (cookies.isEmpty) {
      return null;
    }
    final targetPath = targetUri.path.isEmpty ? '/' : targetUri.path;
    final pairs = <String>[];
    for (final cookie in cookies) {
      final name = cookie.name.trim();
      if (name.isEmpty) {
        continue;
      }
      // Reject CR/LF, NUL, or header-splitting characters.
      if (_hasHeaderInjectionChars(name) ||
          _hasHeaderInjectionChars(cookie.value)) {
        continue;
      }
      final cookiePath = cookie.path.isEmpty ? '/' : cookie.path;
      if (!_cookiePathMatches(targetPath, cookiePath)) {
        continue;
      }
      pairs.add('$name=${cookie.value}');
    }
    return pairs.isEmpty ? null : pairs.join('; ');
  }

  static bool _hasHeaderInjectionChars(String value) {
    if (value.contains(';') || value.contains('\r') || value.contains('\n')) {
      return true;
    }
    for (final unit in value.codeUnits) {
      if (unit < 0x20 || unit == 0x7F) {
        return true;
      }
    }
    return false;
  }

  Future<String?> _resolveCookieHeader(Uri targetUri) async {
    // Use the verbatim native CookieManager/WKHTTPCookieStore channel on
    // Android and iOS (unless a test explicitly injected only cookieProvider).
    if (_hasCustomRawCookieProvider ||
        (!_hasCustomCookieProvider &&
            !kIsWeb &&
            (Platform.isAndroid || Platform.isIOS))) {
      final raw = await _rawCookieHeaderProvider(targetUri);
      final fromRaw = buildCookieHeaderFromRaw(raw, targetUri: targetUri);
      if (fromRaw != null) {
        return fromRaw;
      }
    }
    final cookies = await _cookieProvider(targetUri);
    return buildCookieHeader(cookies, targetUri);
  }

  Future<http.StreamedResponse> _sendWithSafeRedirects(Uri startUri) async {
    var currentUri = startUri;

    for (var hop = 0; hop <= _maxRedirects; hop++) {
      if (!_isAllowedDownloadScheme(currentUri)) {
        throw const HttpException('Disallowed redirect scheme');
      }

      final request = http.Request('GET', currentUri)
        ..followRedirects = false
        ..headers['Accept'] = '*/*';

      // Strict origin boundary: NEVER forward cookies outside allowed internal hosts.
      if (config.isAllowedInternalUri(currentUri)) {
        final cookieHeader = await _resolveCookieHeader(currentUri);
        if (cookieHeader != null) {
          request.headers[HttpHeaders.cookieHeader] = cookieHeader;
        }
      }

      final response = await _client
          .send(request)
          .timeout(AppConfig.downloadTimeout);

      final isRedirect =
          response.statusCode == 301 ||
          response.statusCode == 302 ||
          response.statusCode == 303 ||
          response.statusCode == 307 ||
          response.statusCode == 308;

      if (!isRedirect) {
        return response;
      }

      final location = response.headers[HttpHeaders.locationHeader];
      await response.stream.drain<void>();
      if (location == null || location.trim().isEmpty || hop == _maxRedirects) {
        throw const HttpException('Invalid redirect response');
      }

      currentUri = currentUri.resolve(location.trim());
    }

    throw const HttpException('Too many redirects');
  }

  bool _isAllowedDownloadScheme(Uri uri) {
    if (uri.userInfo.isNotEmpty || uri.host.trim().isEmpty) {
      return false;
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https') {
      return true;
    }
    return scheme == 'http' && config.isDebug && config.isAllowedInternalUri(uri);
  }

  Future<Directory> _ensureDownloadsDir() async {
    final root = await _directoryProvider();
    final dir = Directory(
      '${root.path}${Platform.pathSeparator}$_downloadsFolderName',
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _uniqueFilePath(Directory dir, String fileName) async {
    final split = _splitStemAndExtension(fileName);
    var candidate = File('${dir.path}${Platform.pathSeparator}$fileName');
    var counter = 1;
    while (await candidate.exists() && counter < 100) {
      final numbered = split.extension.isEmpty
          ? '${split.stem} ($counter)'
          : '${split.stem} ($counter).${split.extension}';
      candidate = File('${dir.path}${Platform.pathSeparator}$numbered');
      counter++;
    }
    return candidate;
  }

  Future<String?> _validateManagedFile(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        return null;
      }
      final downloadsDir = await _ensureDownloadsDir();
      final canonicalDir = await downloadsDir.resolveSymbolicLinks();
      final canonicalFile = await file.resolveSymbolicLinks();
      final prefix = canonicalDir.endsWith(Platform.pathSeparator)
          ? canonicalDir
          : '$canonicalDir${Platform.pathSeparator}';
      if (!canonicalFile.startsWith(prefix)) {
        return null;
      }
      return canonicalFile;
    } catch (_) {
      return null;
    }
  }

  Future<void> _cleanupPartFile(IOSink? sink, File? partFile) async {
    try {
      await sink?.close();
    } catch (_) {}
    try {
      if (partFile != null && await partFile.exists()) {
        await partFile.delete();
      }
    } catch (_) {}
  }

  static String _httpDownloadError(int statusCode) {
    if (statusCode == 401 || statusCode == 403) {
      return 'Нет доступа к файлу. Войдите в систему повторно.';
    }
    if (statusCode == 404) {
      return 'Файл не найден на сервере.';
    }
    if (statusCode >= 500) {
      return 'Ошибка сервера при подготовке файла ($statusCode).';
    }
    return 'Не удалось скачать файл (код $statusCode).';
  }

  static String _safeDecodePercent(String input) {
    try {
      return Uri.decodeComponent(input);
    } catch (_) {
      return input;
    }
  }

  static String _stripDirectoryPrefix(String input) {
    // Handle both POSIX `/` and Windows `\` separators including `../`.
    final lastSlash = input.lastIndexOf('/');
    final lastBackslash = input.lastIndexOf('\\');
    final cut = lastSlash > lastBackslash ? lastSlash : lastBackslash;
    return cut >= 0 ? input.substring(cut + 1) : input;
  }

  static ({String stem, String extension}) _splitStemAndExtension(String name) {
    final dotIndex = name.lastIndexOf('.');
    if (dotIndex <= 0 || dotIndex >= name.length - 1) {
      return (stem: name, extension: '');
    }
    final ext = name.substring(dotIndex + 1);
    if (ext.length > 10) {
      return (stem: name, extension: '');
    }
    return (stem: name.substring(0, dotIndex), extension: ext);
  }

  static bool _cookiePathMatches(String requestPath, String cookiePath) {
    if (requestPath == cookiePath) {
      return true;
    }
    if (requestPath.startsWith(cookiePath)) {
      if (cookiePath.endsWith('/')) {
        return true;
      }
      return requestPath.length > cookiePath.length &&
          requestPath[cookiePath.length] == '/';
    }
    return false;
  }
}

/// Decodes a base64 string safely returning null on invalid input.
Uint8List? tryDecodeBase64(String input) {
  try {
    return base64Decode(input);
  } on FormatException {
    return null;
  }
}
