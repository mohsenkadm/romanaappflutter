import 'dart:convert';
import 'dart:io';

import 'package:firebase_app_installations/firebase_app_installations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:romanaappflutter/Constant/PushNotificationHandler.dart';
import 'package:romanaappflutter/Constant/session_storage.dart';
import 'package:romanaappflutter/linkapi.dart';

const String kFcmApp = 'user';
const String kAndroidChannelId = 'romana_user_high_importance';

@pragma('vm:entry-point')
Future<void> customerFirebaseBackground(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await FirebasePushService.showTrayNotification(message);
}

class FirebasePushService {
  FirebasePushService._();

  static const _fidKey = 'fcmFid';
  static const _enabledKey = 'notificationsEnabled';
  static bool ready = false;
  static String? _liveFid;
  static final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  static Future<void> init() async {
    try {
      await Firebase.initializeApp();
    } catch (_) {
      ready = false;
      return;
    }
    ready = true;
    FirebaseMessaging.onBackgroundMessage(customerFirebaseBackground);

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings();
    await _local.initialize(
      const InitializationSettings(android: android, iOS: ios),
      onDidReceiveNotificationResponse: (response) {
        final raw = response.payload;
        if (raw == null || raw.isEmpty) return;
        try {
          final data = Map<String, dynamic>.from(jsonDecode(raw) as Map);
          if (_belongsToThisApp(data)) {
            PushNotificationHandler.handleOpen(data);
          }
        } catch (_) {}
      },
    );
    const channel = AndroidNotificationChannel(
      kAndroidChannelId,
      'إشعارات الزبون',
      description: 'حالات الطلب',
      importance: Importance.high,
    );
    await _local
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    FirebaseMessaging.onMessage.listen(presentForeground);
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      final data = Map<String, dynamic>.from(message.data);
      if (_belongsToThisApp(data)) PushNotificationHandler.handleOpen(data);
    });
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final data = Map<String, dynamic>.from(initial.data);
        if (_belongsToThisApp(data)) PushNotificationHandler.handleOpen(data);
      });
    }

    FirebaseMessaging.instance.onRegistered.listen((fid) {
      _liveFid = fid;
      _saveFid(fid);
    });
    await _registerOrRememberInstallation();
  }

  /// على المحاكي قد يفشل register قبل وصول رمز APNs. التطبيق يكمل ويحفظ FID.
  static Future<void> _registerOrRememberInstallation() async {
    try {
      await FirebaseMessaging.instance.register();
    } catch (_) {
      if (_liveFid != null && _liveFid!.isNotEmpty) return;
      try {
        final fid = await FirebaseInstallations.instance.getId();
        if (fid.isEmpty) return;
        _liveFid = fid;
        await _saveFid(fid);
      } catch (_) {}
    }
  }

  static bool notificationsEnabled() {
    final value = GetStorage().read(_enabledKey);
    if (value is bool) return value;
    return true;
  }

  static Future<void> syncCurrentUser() async {
    if (!ready) return;
    final box = GetStorage();
    if (!SessionStorage.isLoggedIn(box)) return;
    try {
      if (_liveFid == null || _liveFid!.isEmpty) {
        await FirebaseMessaging.instance.register();
        for (var i = 0; i < 15 && (_liveFid == null || _liveFid!.isEmpty); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
      }
      final fid = (_liveFid != null && _liveFid!.isNotEmpty)
          ? _liveFid!
          : await FirebaseInstallations.instance.getId();
      await _saveFid(fid);
    } catch (_) {}
  }

  static Future<void> _saveFid(String fid) async {
    if (fid.isEmpty) return;
    _liveFid = fid;
    final box = GetStorage();
    if (!SessionStorage.isLoggedIn(box)) return;
    final previous = box.read(_fidKey)?.toString();
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    final permission = settings.authorizationStatus ==
            AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
    await http.post(
      Uri.https(AppLink.apiUrl, AppLink.saveFcmToken),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${SessionStorage.token(box)}',
      },
      body: jsonEncode({
        'personId': SessionStorage.userId(box),
        'fcmToken': fid,
        'oldFcmToken':
            previous != null && previous.isNotEmpty && previous != fid
                ? previous
                : null,
        'platform': Platform.isIOS ? 'ios' : 'android',
        'notificationsEnabled': notificationsEnabled() && permission,
        'app': kFcmApp,
      }),
    );
    await box.write(_fidKey, fid);
  }

  static Future<void> removeCurrentUser() async {
    final box = GetStorage();
    final personId = SessionStorage.userId(box);
    final jwt = SessionStorage.token(box);
    final fid = box.read(_fidKey)?.toString() ?? _liveFid ?? '';
    if (ready && personId > 0 && jwt.isNotEmpty && fid.isNotEmpty) {
      try {
        await http.post(
          Uri.https(AppLink.apiUrl, AppLink.removeFcmToken),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $jwt',
          },
          body: jsonEncode({
            'personId': personId,
            'fcmToken': fid,
            'app': kFcmApp,
          }),
        );
      } catch (_) {}
    }
    await box.remove(_fidKey);
    _liveFid = null;
    if (!ready) return;
    try {
      await FirebaseMessaging.instance.unregister();
    } catch (_) {}
  }

  static bool _belongsToThisApp(Map<String, dynamic> data) {
    final app = (data['app'] ?? data['App'] ?? '').toString();
    return app.isEmpty || app == kFcmApp;
  }

  static Future<void> showTrayNotification(RemoteMessage message) async {
    final data = Map<String, dynamic>.from(message.data);
    if (!_belongsToThisApp(data)) return;
    final plugin = FlutterLocalNotificationsPlugin();
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await plugin.initialize(const InitializationSettings(android: android));
    final title = message.notification?.title ??
        data['title']?.toString() ??
        data['statusText']?.toString() ??
        'إشعار جديد';
    final body = message.notification?.body ??
        data['message']?.toString() ??
        data['body']?.toString() ??
        '';
    await plugin.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          kAndroidChannelId,
          'إشعارات الزبون',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      payload: jsonEncode(data),
    );
  }

  static Future<void> presentForeground(RemoteMessage message) async {
    final data = Map<String, dynamic>.from(message.data);
    if (!_belongsToThisApp(data)) return;
    final title = message.notification?.title ??
        data['title']?.toString() ??
        'إشعار جديد';
    final body = message.notification?.body ??
        data['message']?.toString() ??
        data['body']?.toString() ??
        '';
    await showTrayNotification(message);
    await PushNotificationHandler.handleForeground(
      title: title,
      body: body,
      data: data,
    );
  }
}
