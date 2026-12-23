import 'package:app_links/app_links.dart';

import '../navigation/url_policy.dart';

/// Handles Universal Links / Android App Links with strict [UrlPolicy] checks
/// so only trusted first-party Samad routes can enter the WebView.
class DeepLinkService {
  DeepLinkService({
    required this.urlPolicy,
    AppLinks? appLinks,
    Future<Uri?> Function()? initialLinkProvider,
    Stream<Uri>? linkStream,
  }) : _appLinks =
           appLinks ??
           ((initialLinkProvider != null && linkStream != null)
               ? null
               : AppLinks()),
       _initialLinkProvider = initialLinkProvider,
       _linkStream = linkStream;

  final UrlPolicy urlPolicy;
  final AppLinks? _appLinks;
  final Future<Uri?> Function()? _initialLinkProvider;
  final Stream<Uri>? _linkStream;

  /// Returns [uri] only if [urlPolicy] allows it inside the Samad WebView.
  Uri? validateIncomingUri(Uri? uri) {
    if (uri == null) {
      return null;
    }
    final action = urlPolicy.classifyUri(uri);
    if (action is AllowInWebView && action.uri.scheme.toLowerCase() != 'about') {
      return action.uri;
    }
    return null;
  }

  /// Reads and validates the cold-start App Link / Universal Link, if any.
  Future<Uri?> getInitialSafeLink() async {
    try {
      final raw = await (_initialLinkProvider?.call() ??
          _appLinks?.getInitialLink());
      return validateIncomingUri(raw);
    } catch (_) {
      return null;
    }
  }

  /// Stream of validated first-party Samad deep links while the app runs.
  Stream<Uri> get safeLinkStream {
    final source = _linkStream ?? _appLinks?.uriLinkStream ?? const Stream<Uri>.empty();
    return source
        .map(validateIncomingUri)
        .where((uri) => uri != null)
        .cast<Uri>();
  }
}
