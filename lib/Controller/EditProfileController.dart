import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:romanaappflutter/Constant/ErrorMessage.dart';
import 'package:romanaappflutter/Constant/session_storage.dart';
import 'package:romanaappflutter/Constant/token_refresh_service.dart';
import 'package:romanaappflutter/Controller/ProfileuserController.dart';
import 'package:romanaappflutter/Model/UsersModel.dart';
import 'package:romanaappflutter/core/api/api_client.dart';
import 'package:romanaappflutter/linkapi.dart';
import 'package:romanaappflutter/views/ConfirmPhoneChangeView.dart';

class EditProfileController extends GetxController {
  final nameController = TextEditingController();
  final phoneController = TextEditingController();
  final addressController = TextEditingController();
  final functionPointController = TextEditingController();
  final isSaving = false.obs;
  final box = GetStorage();

  @override
  void onClose() {
    nameController.dispose();
    phoneController.dispose();
    addressController.dispose();
    functionPointController.dispose();
    super.onClose();
  }

  void loadFromSession() {
    final user = SessionStorage.userFromBox(box);
    nameController.text = user.Name;
    phoneController.text = user.Phone;
    addressController.text = user.Address?.toString() ?? '';
    functionPointController.text = user.FunctionPoint;
  }

  String? validateName(String? value) {
    final name = (value ?? '').trim();
    if (name.isEmpty) return 'profile.name_required'.tr;
    final phone = phoneController.text.trim();
    if (name == phone || RegExp(r'^\d+$').hasMatch(name)) {
      return 'profile.name_not_phone'.tr;
    }
    return null;
  }

  String? validateAddress(String? value) {
    if ((value ?? '').trim().isEmpty) return 'profile.address_required'.tr;
    return null;
  }

  String? validateFunctionPoint(String? value) {
    if ((value ?? '').trim().isEmpty) {
      return 'profile.function_point_required'.tr;
    }
    return null;
  }

  String? validatePhone(String? value) {
    final p = (value ?? '').trim();
    if (!RegExp(r'^\d{11}$').hasMatch(p)) {
      return 'profile.phone_invalid'.tr;
    }
    return null;
  }

  ApiClient? _clientOrLogout() {
    final token = SessionStorage.token(box);
    if (token.isEmpty) {
      ErrorMessage.SnackMessage(
          'غير مصرح — سجّل الدخول مجدداً', Colors.red[400]!);
      TokenRefreshService.forceLogout();
      return null;
    }
    return ApiClient(token: token);
  }

  Map<String, dynamic>? _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return null;
  }

  Future<void> _applyUser(UsersModel user) async {
    if (Get.isRegistered<ProfileuserController>()) {
      await Get.find<ProfileuserController>().applySession(user);
    } else {
      await SessionStorage.persistUser(box, user);
    }
  }

  UsersModel _userFromForm({required bool markComplete}) {
    final current = SessionStorage.userFromBox(box);
    final name = nameController.text.trim();
    final phone = phoneController.text.trim();
    final address = addressController.text.trim();
    final point = functionPointController.text.trim();
    final draft = UsersModel(
      userId: current.userId,
      Name: name,
      Phone: phone,
      Address: address,
      FunctionPoint: point,
      Token: current.Token,
      CityId: current.CityId,
      needsProfileCompletion: markComplete
          ? false
          : SessionStorage.computeNeedsCompletion(
              UsersModel(
                userId: current.userId,
                Name: name,
                Phone: phone,
                Address: address,
                FunctionPoint: point,
              ),
            ),
    );
    return draft;
  }

  UsersModel _mergeServerUser(UsersModel parsed, UsersModel fallback) {
    return UsersModel(
      userId: parsed.userId > 0 ? parsed.userId : fallback.userId,
      Name: parsed.Name.trim().isNotEmpty ? parsed.Name : fallback.Name,
      Phone: parsed.Phone.trim().isNotEmpty ? parsed.Phone : fallback.Phone,
      Address: (parsed.Address ?? '').trim().isNotEmpty
          ? parsed.Address
          : fallback.Address,
      FunctionPoint: parsed.FunctionPoint.trim().isNotEmpty
          ? parsed.FunctionPoint
          : fallback.FunctionPoint,
      Token: (parsed.Token ?? '').isNotEmpty ? parsed.Token : fallback.Token,
      CityId: parsed.CityId ?? fallback.CityId,
      Lat: parsed.Lat ?? fallback.Lat,
      Long: parsed.Long ?? fallback.Long,
      needsProfileCompletion: false,
    );
  }

  /// يعيد true عند نجاح الحفظ واكتمال الملف (إن كان مطلوباً).
  Future<bool> save({
    bool popOnSuccess = true,
    bool requireComplete = false,
    bool showSuccessSnack = true,
  }) async {
    if (isSaving.value) return false;
    final name = nameController.text.trim();
    final phone = phoneController.text.trim();
    if (validateName(name) != null) {
      ErrorMessage.SnackMessage(validateName(name)!, Colors.red[400]!);
      return false;
    }
    if (validatePhone(phone) != null) {
      ErrorMessage.SnackMessage(validatePhone(phone)!, Colors.red[400]!);
      return false;
    }
    if (requireComplete) {
      if (validateAddress(addressController.text) != null) {
        ErrorMessage.SnackMessage(
            validateAddress(addressController.text)!, Colors.red[400]!);
        return false;
      }
      if (validateFunctionPoint(functionPointController.text) != null) {
        ErrorMessage.SnackMessage(
            validateFunctionPoint(functionPointController.text)!,
            Colors.red[400]!);
        return false;
      }
    }

    final client = _clientOrLogout();
    if (client == null) return false;

    final address = addressController.text.trim();
    final point = functionPointController.text.trim();

    isSaving.value = true;
    try {
      // نفس تسمية حقول التسجيل (camelCase) + PascalCase للتوافق مع الخادم
      final res = await client.postMultipart(AppLink.updateProfile, {
        'name': name,
        'Name': name,
        'phone': phone,
        'Phone': phone,
        'address': address,
        'Address': address,
        'functionPoint': point,
        'FunctionPoint': point,
      });
      final msg = (res.msg ?? '').trim();
      if (!res.success) {
        ErrorMessage.SnackMessage(
            msg.isNotEmpty ? msg : 'error.generic'.tr, Colors.red[400]!);
        return false;
      }

      var data = _asMap(res.data);
      if (data != null && data['requiresPhoneVerification'] == true) {
        final pending = data['pendingPhone']?.toString() ?? '';
        final userMap = _asMap(data['user']);
        if (userMap != null) {
          await _applyUser(UsersModel.fromJson(userMap));
        }
        ErrorMessage.SnackMessage(
            msg.isNotEmpty ? msg : 'profile.otp_sent'.tr, Colors.green[400]!);
        if (pending.isEmpty) return false;
        Get.to(
          () => ConfirmPhoneChangeView(pendingPhone: pending),
          duration: const Duration(milliseconds: 400),
          transition: Transition.rightToLeftWithFade,
        );
        return false;
      }

      // فك تغليف data.user إن وُجد
      if (data != null) {
        final nested = _asMap(data['user']);
        if (nested != null) data = nested;
      }

      final fallback = _userFromForm(markComplete: requireComplete);
      UsersModel user;
      if (data != null &&
          (data.containsKey('userId') ||
              data.containsKey('UserId') ||
              data.containsKey('name') ||
              data.containsKey('Name') ||
              data.containsKey('phone') ||
              data.containsKey('Phone'))) {
        user = _mergeServerUser(UsersModel.fromJson(data), fallback);
      } else {
        // نجاح بدون جسم مستخدم — نحفظ ما أدخله الزبون محلياً
        user = fallback;
      }

      // بعد إدخال الحقول الإلزامية لا نُبقِي العلم true من استجابة قديمة
      if (!SessionStorage.computeNeedsCompletion(user)) {
        user.needsProfileCompletion = false;
      } else if (requireComplete) {
        // الحقول محققة محلياً قبل الإرسال — اعتمدها
        user = fallback;
        user.needsProfileCompletion = false;
      }

      await _applyUser(user);
      await box.write(
        'needsProfileCompletion',
        SessionStorage.computeNeedsCompletion(user),
      );

      if (showSuccessSnack) {
        ErrorMessage.SnackMessage(
            msg.isNotEmpty ? msg : 'common.success'.tr, Colors.green[400]!);
      }
      if (popOnSuccess) Get.back();
      return !SessionStorage.needsCompletion(box);
    } catch (_) {
      ErrorMessage.SnackMessage('error.fetch'.tr, Colors.red[400]!);
      return false;
    } finally {
      if (!isClosed) isSaving.value = false;
    }
  }
}
