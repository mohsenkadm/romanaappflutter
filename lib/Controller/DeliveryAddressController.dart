import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:romanaappflutter/Constant/ErrorMessage.dart';
import 'package:romanaappflutter/Constant/delivery_address_storage.dart';
import 'package:romanaappflutter/Constant/determine_position_location.dart';
import 'package:romanaappflutter/Constant/location_storage.dart';
import 'package:romanaappflutter/Constant/session_storage.dart';
import 'package:romanaappflutter/Model/DeliveryAddressModel.dart';
import 'package:romanaappflutter/core/api/api_client.dart';
import 'package:romanaappflutter/core/pricing/pricing_service.dart';

class DeliveryAddressController extends GetxController {
  final box = GetStorage();
  final addresses = <DeliveryAddressModel>[].obs;
  final Rxn<DeliveryAddressModel> selected = Rxn<DeliveryAddressModel>();
  final isBusy = false.obs;

  int get userId => SessionStorage.userId(box);

  @override
  void onInit() {
    super.onInit();
    reload();
  }

  void reload() {
    final uid = userId;
    if (uid <= 0) {
      addresses.clear();
      selected.value = null;
      return;
    }
    addresses.assignAll(DeliveryAddressStorage.listForUser(uid));
    selected.value = DeliveryAddressStorage.selectedForUser(uid);
  }

  Future<void> selectAddress(
    DeliveryAddressModel address, {
    bool verifyCoverage = true,
  }) async {
    if (address.userId != userId || userId <= 0) {
      ErrorMessage.SnackMessage(
        'لا يمكن استخدام عنوان لا يخص حسابك',
        Colors.red[400]!,
      );
      return;
    }
    if (isBusy.value) return;
    isBusy.value = true;
    try {
      if (verifyCoverage) {
        final api = ApiClient(token: box.read('token')?.toString());
        final coverage = await checkCoverage(
          api,
          lat: address.latitude,
          lng: address.longitude,
        );
        if (!coverage.covered) {
          ErrorMessage.SnackMessage(
            coverage.message ?? 'هذا العنوان خارج مناطق التغطية',
            Colors.orange[400]!,
          );
          return;
        }
        final zone = await resolveZone(
          api,
          lat: address.latitude,
          lng: address.longitude,
        );
        await LocationStorage.save(
          address.latitude,
          address.longitude,
          zoneId: zone?.zoneId ?? coverage.zoneId,
          zoneName: zone?.zoneName ?? coverage.zoneName,
        );
      } else {
        await LocationStorage.saveCoordinatesOnly(
          address.latitude,
          address.longitude,
        );
      }

      if (Get.isRegistered<determinePositionLocation>()) {
        Get.find<determinePositionLocation>()
            .apply(address.latitude, address.longitude);
      }

      await DeliveryAddressStorage.setSelectedId(address.id, userId: userId);
      selected.value = address;
      reload();
    } catch (e) {
      ErrorMessage.SnackMessage(
        e.toString().replaceFirst('Exception: ', ''),
        Colors.red[400]!,
      );
    } finally {
      isBusy.value = false;
    }
  }

  Future<void> setDefault(DeliveryAddressModel address) async {
    if (address.userId != userId) return;
    await DeliveryAddressStorage.setDefault(address.id, userId: userId);
    reload();
  }

  Future<void> deleteAddress(DeliveryAddressModel address) async {
    if (address.userId != userId) return;
    await DeliveryAddressStorage.delete(address.id, userId: userId);
    reload();
  }

  Future<DeliveryAddressModel?> saveFromMap({
    required String name,
    required double lat,
    required double lng,
    String details = '',
    String? editingId,
    bool makeDefault = false,
  }) async {
    final uid = userId;
    if (uid <= 0) {
      ErrorMessage.SnackMessage(
        'يجب تسجيل الدخول لحفظ العنوان',
        Colors.red[400]!,
      );
      return null;
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      ErrorMessage.SnackMessage('أدخل اسم الموقع', Colors.red[400]!);
      return null;
    }
    final saved = await DeliveryAddressStorage.upsert(
      DeliveryAddressModel(
        id: editingId ?? '',
        userId: uid,
        name: trimmed,
        latitude: lat,
        longitude: lng,
        details: details.trim(),
        isDefault: makeDefault,
      ),
      makeDefault: makeDefault,
    );
    await selectAddress(saved, verifyCoverage: false);
    reload();
    return saved;
  }
}
