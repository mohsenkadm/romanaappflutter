import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:romanaappflutter/Constant/ErrorMessage.dart';
import 'package:romanaappflutter/Controller/RestaourantProfileController.dart';
import 'package:romanaappflutter/linkapi.dart';

/// Closed restaurants stay browsable. Ordering is blocked in the UI.
class ClosedRestaurantGuard {
  static bool isBlocked({int? restaurantId, bool? productFlag}) {
    if (productFlag == true) return true;
    if (!Get.isRegistered<RestaourantProfileController>()) return false;
    final profile = Get.find<RestaourantProfileController>();
    if (profile.item.value.isClosed != true) return false;
    final current =
        profile.item.value.restaurantId ?? int.tryParse(profile.resId);
    if (restaurantId == null || restaurantId <= 0 || current == null) {
      return true;
    }
    return restaurantId == current;
  }

  /// Returns true when the add must stop.
  static bool blockAdd({int? restaurantId, bool? productFlag}) {
    if (!isBlocked(restaurantId: restaurantId, productFlag: productFlag)) {
      return false;
    }
    ErrorMessage.SnackMessage('res.closed_no_order'.tr, Colors.red[400]!);
    return true;
  }

  /// يسأل السيرفر. `force` يُستخدم عند السلة وإنهاء الطلب حتى لو الصفحة ما زالت تقول مفتوح.
  static Future<bool> blockIfServerClosed(
    int? restaurantId, {
    bool force = false,
  }) async {
    if (restaurantId == null || restaurantId <= 0) return false;
    if (!force && _knownOpen(restaurantId)) return false;
    final closed = await _fetchClosed(restaurantId);
    if (!closed) return false;
    ErrorMessage.SnackMessage('res.closed_no_order'.tr, Colors.red[400]!);
    return true;
  }

  static bool _knownOpen(int restaurantId) {
    if (!Get.isRegistered<RestaourantProfileController>()) return false;
    final profile = Get.find<RestaourantProfileController>();
    if (profile.item.value.isClosed != false) return false;
    final current =
        profile.item.value.restaurantId ?? int.tryParse(profile.resId);
    return current == restaurantId;
  }

  static Future<bool> _fetchClosed(int restaurantId) async {
    try {
      final response = await http.get(
        Uri.https(
          AppLink.apiUrl,
          AppLink.getRestaurantById,
          {'Id': restaurantId.toString()},
        ),
      );
      if (response.statusCode != 200) return false;
      final decoded = json.decode(response.body);
      final data = decoded is Map ? decoded['data'] : null;
      if (data is Map && data['isClosed'] == true) return true;
    } catch (_) {}
    return false;
  }
}
