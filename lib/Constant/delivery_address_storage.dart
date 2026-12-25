import 'dart:convert';

import 'package:get_storage/get_storage.dart';
import 'package:romanaappflutter/Constant/session_storage.dart';
import 'package:romanaappflutter/Model/DeliveryAddressModel.dart';

/// عناوين التوصيل المحفوظة لكل مستخدم على حدة (GetStorage محلي).
class DeliveryAddressStorage {
  DeliveryAddressStorage._();

  static String _listKey(int userId) => 'delivery_addresses_u$userId';
  static String _selectedKey(int userId) => 'delivery_address_selected_u$userId';

  static int _currentUserId([GetStorage? box]) {
    final b = box ?? GetStorage();
    return SessionStorage.userId(b);
  }

  static List<DeliveryAddressModel> listForUser(int userId) {
    if (userId <= 0) return [];
    final raw = GetStorage().read(_listKey(userId));
    if (raw == null) return [];
    try {
      final List decoded = raw is String ? jsonDecode(raw) : (raw as List);
      return decoded
          .whereType<Map>()
          .map((e) => DeliveryAddressModel.fromJson(
                Map<String, dynamic>.from(e),
              ))
          .where((a) => a.userId == userId && a.id.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static List<DeliveryAddressModel> listCurrent() =>
      listForUser(_currentUserId());

  static Future<void> _write(int userId, List<DeliveryAddressModel> items) async {
    final scoped = items
        .where((a) => a.userId == userId)
        .map((a) => a.toJson())
        .toList();
    await GetStorage().write(_listKey(userId), jsonEncode(scoped));
  }

  static String? selectedIdForUser(int userId) {
    if (userId <= 0) return null;
    return GetStorage().read(_selectedKey(userId))?.toString();
  }

  static String? selectedIdCurrent() => selectedIdForUser(_currentUserId());

  static DeliveryAddressModel? selectedForUser(int userId) {
    final id = selectedIdForUser(userId);
    final items = listForUser(userId);
    if (items.isEmpty) return null;
    if (id != null) {
      for (final a in items) {
        if (a.id == id) return a;
      }
    }
    for (final a in items) {
      if (a.isDefault) return a;
    }
    return items.first;
  }

  static DeliveryAddressModel? selectedCurrent() =>
      selectedForUser(_currentUserId());

  static Future<void> setSelectedId(String id, {int? userId}) async {
    final uid = userId ?? _currentUserId();
    if (uid <= 0) return;
    final items = listForUser(uid);
    if (!items.any((a) => a.id == id)) return;
    await GetStorage().write(_selectedKey(uid), id);
  }

  static Future<DeliveryAddressModel> upsert(
    DeliveryAddressModel address, {
    bool makeDefault = false,
  }) async {
    final uid = address.userId > 0 ? address.userId : _currentUserId();
    if (uid <= 0) {
      throw StateError('لا يمكن حفظ العنوان بدون تسجيل الدخول');
    }
    var items = listForUser(uid);
    final id = address.id.isEmpty
        ? DateTime.now().millisecondsSinceEpoch.toString()
        : address.id;
    var next = address.copyWith(id: id, userId: uid);

    final isFirst = items.isEmpty;
    final forceDefault = makeDefault || isFirst || next.isDefault;
    if (forceDefault) {
      items = items.map((a) => a.copyWith(isDefault: false)).toList();
      next = next.copyWith(isDefault: true);
    }

    final idx = items.indexWhere((a) => a.id == id);
    if (idx >= 0) {
      items[idx] = next;
    } else {
      items.add(next);
    }

    await _write(uid, items);
    if (next.isDefault || selectedIdForUser(uid) == null) {
      await setSelectedId(next.id, userId: uid);
    }
    return next;
  }

  static Future<void> setDefault(String id, {int? userId}) async {
    final uid = userId ?? _currentUserId();
    if (uid <= 0) return;
    var items = listForUser(uid);
    if (!items.any((a) => a.id == id)) return;
    items = items
        .map((a) => a.copyWith(isDefault: a.id == id))
        .toList();
    await _write(uid, items);
    await setSelectedId(id, userId: uid);
  }

  static Future<void> delete(String id, {int? userId}) async {
    final uid = userId ?? _currentUserId();
    if (uid <= 0) return;
    var items = listForUser(uid).where((a) => a.id != id).toList();
    if (items.isNotEmpty && !items.any((a) => a.isDefault)) {
      items = [
        items.first.copyWith(isDefault: true),
        ...items.skip(1),
      ];
    }
    await _write(uid, items);
    final selected = selectedIdForUser(uid);
    if (selected == id) {
      if (items.isEmpty) {
        await GetStorage().remove(_selectedKey(uid));
      } else {
        final def = items.firstWhere(
          (a) => a.isDefault,
          orElse: () => items.first,
        );
        await setSelectedId(def.id, userId: uid);
      }
    }
  }
}
