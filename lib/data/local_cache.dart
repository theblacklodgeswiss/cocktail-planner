import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _clearKey = 'clearFirestoreCache';

/// Marks the Firestore cache on this device for deletion. The cache cannot
/// be deleted while Firestore is in use, so [clearLocalCacheIfRequested]
/// does it at the next app start.
Future<void> requestLocalCacheClear() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_clearKey, true);
  } catch (e) {
    debugPrint('Could not request the cache clear: $e');
  }
}

/// Deletes the cached Firestore data after a sign-out. Must run before the
/// first Firestore use. On failure the request stays for the next start.
Future<void> clearLocalCacheIfRequested({Future<void> Function()? clear}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_clearKey) ?? false)) return;
    await (clear ?? FirebaseFirestore.instance.clearPersistence)().timeout(
      const Duration(seconds: 3),
    );
    await prefs.remove(_clearKey);
  } catch (e) {
    debugPrint('Could not clear the Firestore cache: $e');
  }
}
