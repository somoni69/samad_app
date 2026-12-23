import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Lightweight network connectivity monitor for the WebView shell.
class ConnectivityService {
  ConnectivityService({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  /// Emits `true` when any network interface is active, `false` when offline.
  Stream<bool> get onStatusChanged => _connectivity.onConnectivityChanged
      .map(_hasActiveInterface)
      .distinct();

  /// Checks current network interface state.
  Future<bool> checkOnline() async {
    try {
      final results = await _connectivity.checkConnectivity();
      return _hasActiveInterface(results);
    } catch (_) {
      // Avoid falsely blocking the WebView if plugin lookup fails transiently.
      return true;
    }
  }

  /// Performs a fast DNS reachability check for [uri.host].
  Future<bool> isHostReachable(
    Uri uri, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final host = uri.host.trim();
    if (host.isEmpty) {
      return false;
    }
    try {
      final lookup = await InternetAddress.lookup(host).timeout(timeout);
      return lookup.isNotEmpty && lookup.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static bool _hasActiveInterface(List<ConnectivityResult> results) {
    return results.any((result) => result != ConnectivityResult.none);
  }
}
