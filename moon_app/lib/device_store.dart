import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

abstract interface class DeviceStore {
  Future<DeviceEndpoint?> load();

  Future<void> save(DeviceEndpoint endpoint);
}

/// Помнит последний успешно подключённый адрес светильника.
class SharedPrefsDeviceStore implements DeviceStore {
  const SharedPrefsDeviceStore();

  static const String _key = 'moon_endpoint_v1';

  @override
  Future<DeviceEndpoint?> load() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_key);
    if (raw == null) return null;
    try {
      return DeviceEndpoint.fromJson(jsonDecode(raw));
    } on Object {
      return null;
    }
  }

  @override
  Future<void> save(DeviceEndpoint endpoint) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_key, jsonEncode(endpoint.toJson()));
  }
}
