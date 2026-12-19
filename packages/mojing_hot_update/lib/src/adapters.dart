import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:mojing_hot_update_core/mojing_hot_update_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// [KeyValueStore] backed by SharedPreferences (state persistence across kills).
class SharedPrefsStore implements KeyValueStore {
  final SharedPreferences prefs;
  SharedPrefsStore(this.prefs);

  @override
  String? getString(String key) => prefs.getString(key);
  @override
  Future<void> setString(String key, String value) => prefs.setString(key, value);
  @override
  int? getInt(String key) => prefs.getInt(key);
  @override
  Future<void> setInt(String key, int value) => prefs.setInt(key, value);
  @override
  bool? getBool(String key) => prefs.getBool(key);
  @override
  Future<void> setBool(String key, bool value) => prefs.setBool(key, value);
  @override
  Future<void> remove(String key) => prefs.remove(key);
}

/// [NetworkInfo] backed by connectivity_plus (>= 6, list based API).
class ConnectivityNetworkInfo implements NetworkInfo {
  final Connectivity _c = Connectivity();

  @override
  Future<NetworkType> current() async {
    try {
      final List<ConnectivityResult> r = await _c.checkConnectivity();
      if (r.contains(ConnectivityResult.wifi) || r.contains(ConnectivityResult.ethernet)) return NetworkType.wifi;
      if (r.contains(ConnectivityResult.mobile)) return NetworkType.cellular;
      if (r.isEmpty || r.every((e) => e == ConnectivityResult.none)) return NetworkType.none;
      return NetworkType.other;
    } catch (_) {
      // Unknown: treat as metered so we never burn mobile data silently.
      return NetworkType.cellular;
    }
  }
}
