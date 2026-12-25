/// إعدادات جغرافية قابلة للضبط في مكان واحد (تنبيه اختلاف الموقع / العتبات).
class DeliveryGeoConfig {
  DeliveryGeoConfig._();

  /// إذا تجاوزت المسافة بين عنوان التوصيل وموقع الجهاز هذا الحد (كم)
  /// يُعرض تنبيه معلوماتي دون منع الطلب.
  static const double addressDeviceMismatchWarnKm = 1.5;

  /// تأخير التحقق من التغطية بعد توقف تحريك الخريطة (مللي ثانية).
  static const int mapCoverageDebounceMs = 700;
}
