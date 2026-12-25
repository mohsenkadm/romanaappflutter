import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:romanaappflutter/Constant/delivery_geo_config.dart';
import 'package:romanaappflutter/Constant/determine_position_location.dart';
import 'package:romanaappflutter/Constant/location_guard.dart';
import 'package:romanaappflutter/Constant/location_storage.dart';
import 'package:romanaappflutter/Constant/reverse_geocode.dart';
import 'package:romanaappflutter/Controller/DeliveryAddressController.dart';
import 'package:romanaappflutter/Model/DeliveryAddressModel.dart';
import 'package:romanaappflutter/core/api/api_client.dart';
import 'package:romanaappflutter/core/pricing/pricing_service.dart';
import 'package:romanaappflutter/main.dart';
import 'package:romanaappflutter/views/CoverageRequestPage.dart';
import 'package:romanaappflutter/views/MainApp.dart';

enum _GatePhase { loadingGps, mapReady, checking, outsideZone, error }

enum CoverageGateMode {
  /// بوابة التغطية عند فتح التطبيق / تحديث الموقع.
  coverage,

  /// اختيار/حفظ عنوان توصيل مسمّى.
  pickAddress,
}

/// خريطة + موقع الزبون ثم فحص التغطية.
/// الدبوس ثابت في منتصف الشاشة؛ المستخدم يحرّك الخريطة خلفه.
class CoverageGate extends StatefulWidget {
  final CoverageGateMode mode;
  final DeliveryAddressModel? editingAddress;

  const CoverageGate({
    super.key,
    this.mode = CoverageGateMode.coverage,
    this.editingAddress,
  });

  @override
  State<CoverageGate> createState() => _CoverageGateState();
}

class _CoverageGateState extends State<CoverageGate> {
  final MapController _mapController = MapController();

  _GatePhase _phase = _GatePhase.loadingGps;
  String? _message;
  double? _lat;
  double? _lng;
  String? _zoneName;
  String? _addressText;
  bool _geocoding = false;
  bool _pinMoved = false;
  bool _ignoreNextMoveEnd = false;
  bool _liveChecking = false;
  int _coverageSeq = 0;
  Timer? _coverageDebounce;

  static const _presetNames = [
    'البيت',
    'العمل',
    'المحل',
    'منزل العائلة',
    'موقع آخر',
  ];

  bool get _isPickAddress => widget.mode == CoverageGateMode.pickAddress;

  @override
  void initState() {
    super.initState();
    _initLocation();
  }

  @override
  void dispose() {
    _coverageDebounce?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  static const _fallbackLat = 33.3152;
  static const _fallbackLng = 44.3661;

  Future<void> _initLocation() async {
    setState(() {
      _phase = _GatePhase.loadingGps;
      _message = null;
      _pinMoved = false;
      _addressText = null;
    });

    if (widget.editingAddress != null) {
      final a = widget.editingAddress!;
      _applyCoords(a.latitude, a.longitude, geocode: true);
      setState(() => _phase = _GatePhase.mapReady);
      _scheduleLiveCoverageCheck();
      return;
    }

    if (LocationStorage.coverageVerified) {
      final saved = LocationStorage.read();
      if (saved != null) {
        _applyCoords(saved.lat, saved.lng, geocode: true);
        _zoneName = LocationStorage.zoneName;
        setState(() => _phase = _GatePhase.mapReady);
        _scheduleLiveCoverageCheck();
        return;
      }
    }

    final coords = await LocationGuard.ensureCoordinates(
      showSnackbar: false,
      allowSavedFallback: true,
    );
    if (coords != null) {
      _applyCoords(coords.lat, coords.lng, geocode: true);
      setState(() => _phase = _GatePhase.mapReady);
      _scheduleLiveCoverageCheck();
      return;
    }

    _applyCoords(_fallbackLat, _fallbackLng, geocode: true);
    setState(() {
      _phase = _GatePhase.mapReady;
      _message = 'تعذر قراءة GPS — حرّك الخريطة لتحديد موقعك';
    });
    _scheduleLiveCoverageCheck();
  }

  void _safeSetState(VoidCallback fn) {
    if (!mounted) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      setState(fn);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(fn);
    });
  }

  void _applyCoords(double lat, double lng, {bool geocode = false}) {
    _lat = lat;
    _lng = lng;
    _showOnMap(lat, lng);
    if (Get.isRegistered<determinePositionLocation>()) {
      Get.find<determinePositionLocation>().apply(lat, lng);
    }
    if (geocode) {
      _refreshAddressLabel(lat, lng);
    }
  }

  void _onMapEvent(MapEvent event) {
    if (event is! MapEventMoveEnd) return;
    // تجاهل التحريك البرمجي عبر MapController لتفادي setState أثناء البناء
    if (event.source == MapEventSource.mapController) return;
    if (_ignoreNextMoveEnd) {
      _ignoreNextMoveEnd = false;
      return;
    }
    if (_phase == _GatePhase.checking || _phase == _GatePhase.loadingGps) {
      return;
    }
    final center = event.camera.center;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_phase == _GatePhase.checking || _phase == _GatePhase.loadingGps) {
        return;
      }
      _pinMoved = true;
      _zoneName = null;
      _lat = center.latitude;
      _lng = center.longitude;
      if (Get.isRegistered<determinePositionLocation>()) {
        Get.find<determinePositionLocation>()
            .apply(center.latitude, center.longitude);
      }
      _safeSetState(() {
        _phase = _GatePhase.mapReady;
        _message = null;
      });
      _refreshAddressLabel(center.latitude, center.longitude);
      _scheduleLiveCoverageCheck();
    });
  }

  void _scheduleLiveCoverageCheck() {
    _coverageDebounce?.cancel();
    _coverageDebounce = Timer(
      const Duration(milliseconds: DeliveryGeoConfig.mapCoverageDebounceMs),
      _runLiveCoverageCheck,
    );
  }

  Future<void> _runLiveCoverageCheck() async {
    if (_lat == null || _lng == null) return;
    if (_phase == _GatePhase.loadingGps) return;
    final seq = ++_coverageSeq;
    _safeSetState(() => _liveChecking = true);
    try {
      final api = ApiClient();
      final coverage = await checkCoverage(api, lat: _lat!, lng: _lng!);
      if (!mounted || seq != _coverageSeq) return;
      if (!coverage.covered) {
        _safeSetState(() {
          _liveChecking = false;
          _phase = _GatePhase.outsideZone;
          _message = coverage.message ?? 'map.out_of_service'.tr;
          _zoneName = null;
        });
        return;
      }
      final zone = await resolveZone(api, lat: _lat!, lng: _lng!);
      if (!mounted || seq != _coverageSeq) return;
      _safeSetState(() {
        _liveChecking = false;
        _phase = _GatePhase.mapReady;
        _message = null;
        _zoneName = zone?.zoneName ?? coverage.zoneName;
      });
    } catch (_) {
      if (!mounted || seq != _coverageSeq) return;
      _safeSetState(() {
        _liveChecking = false;
        _phase = _GatePhase.error;
        _message = 'map.coverage_check_failed'.tr;
      });
    }
  }

  Future<void> _refreshAddressLabel(double lat, double lng) async {
    if (!mounted) return;
    _safeSetState(() => _geocoding = true);
    final text = await ReverseGeocode.lookup(lat, lng);
    if (!mounted) return;
    _safeSetState(() {
      _geocoding = false;
      if (text != null && text.isNotEmpty) {
        _addressText = text;
      }
    });
  }

  void _finishSuccess({DeliveryAddressModel? address}) {
    if (!mounted) return;
    final result = address ?? true;
    final canPop = Navigator.of(context).canPop();
    // بعد إغلاق الـ bottom sheet نرجع في الإطار التالي لتجنب
    // أخطاء InheritedWidget أثناء التفكيك.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (canPop) {
        Get.back(result: result);
      } else {
        Get.offAll(() => const MainApp());
      }
    });
  }

  void _showOnMap(double lat, double lng, {double? zoom}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _ignoreNextMoveEnd = true;
        final z = zoom ?? _safeZoom(fallback: 16);
        _mapController.move(LatLng(lat, lng), z);
      } catch (_) {}
    });
  }

  double _safeZoom({double fallback = 16}) {
    try {
      return _mapController.camera.zoom;
    } catch (_) {
      return fallback;
    }
  }

  void _zoomBy(double delta) {
    try {
      final camera = _mapController.camera;
      final next = (camera.zoom + delta).clamp(3.0, 19.0);
      _ignoreNextMoveEnd = true;
      _mapController.move(camera.center, next);
    } catch (_) {}
  }

  Future<void> _goToMyLocation() async {
    setState(() {
      _phase = _GatePhase.loadingGps;
      _message = null;
    });

    final coords = await LocationGuard.ensureCoordinates(
      showSnackbar: true,
      allowSavedFallback: false,
      preferSaved: false,
    );

    if (!mounted) return;

    if (coords == null) {
      setState(() {
        _phase = _GatePhase.mapReady;
        _message = 'تعذر قراءة موقعك الحالي — فعّل GPS أو حرّك الخريطة';
      });
      return;
    }

    _pinMoved = true;
    _zoneName = null;
    _applyCoords(coords.lat, coords.lng, geocode: true);
    _showOnMap(coords.lat, coords.lng, zoom: 16);
    setState(() {
      _phase = _GatePhase.mapReady;
      _message = null;
    });
  }

  Future<void> _syncCoordsFromMapCenter() async {
    try {
      final c = _mapController.camera.center;
      _lat = c.latitude;
      _lng = c.longitude;
    } catch (_) {}
  }

  Future<void> _checkCoverage() async {
    await _syncCoordsFromMapCenter();
    if (_lat == null || _lng == null) return;
    setState(() {
      _phase = _GatePhase.checking;
      _message = null;
    });

    try {
      final api = ApiClient();
      final coverage = await checkCoverage(api, lat: _lat!, lng: _lng!);

      if (!coverage.covered) {
        setState(() {
          _phase = _GatePhase.outsideZone;
          _message = coverage.message ?? 'map.out_of_service'.tr;
        });
        return;
      }

      final zone = await resolveZone(api, lat: _lat!, lng: _lng!);
      await LocationStorage.save(
        _lat!,
        _lng!,
        zoneId: zone?.zoneId ?? coverage.zoneId,
        zoneName: zone?.zoneName ?? coverage.zoneName,
      );
      if (Get.isRegistered<determinePositionLocation>()) {
        Get.find<determinePositionLocation>().apply(_lat!, _lng!);
      }

      if (!mounted) return;

      if (_isPickAddress) {
        setState(() => _phase = _GatePhase.mapReady);
        await _promptSaveAddress();
        return;
      }

      _finishSuccess();
    } catch (e) {
      setState(() {
        _phase = _GatePhase.error;
        _message = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _promptSaveAddress() async {
    final nameCtrl = TextEditingController(
      text: widget.editingAddress?.name ?? '',
    );
    final detailsCtrl = TextEditingController(
      text: widget.editingAddress?.details.isNotEmpty == true
          ? widget.editingAddress!.details
          : (_addressText ?? ''),
    );
    var selectedPreset = _presetNames.contains(nameCtrl.text)
        ? nameCtrl.text
        : (nameCtrl.text.isEmpty ? _presetNames.first : 'موقع آخر');
    var makeDefault = widget.editingAddress?.isDefault ??
        (Get.isRegistered<DeliveryAddressController>()
            ? Get.find<DeliveryAddressController>().addresses.isEmpty
            : true);

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final media = MediaQuery.of(ctx);
        final maxH = media.size.height * 0.75;
        return Padding(
          padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxH),
              child: Material(
                color: Colors.white,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(20)),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: StatefulBuilder(
                    builder: (sheetCtx, setSheet) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'حفظ عنوان التوصيل',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.cairo(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: _presetNames.map((n) {
                              final selected = selectedPreset == n;
                              return ChoiceChip(
                                label: Text(
                                  n,
                                  style: GoogleFonts.cairo(fontSize: 13),
                                ),
                                selected: selected,
                                onSelected: (_) {
                                  setSheet(() {
                                    selectedPreset = n;
                                    if (n != 'موقع آخر') {
                                      nameCtrl.text = n;
                                    } else if (_presetNames
                                        .contains(nameCtrl.text)) {
                                      nameCtrl.clear();
                                    }
                                  });
                                },
                              );
                            }).toList(),
                          ),
                          if (selectedPreset == 'موقع آخر') ...[
                            const SizedBox(height: 10),
                            TextField(
                              controller: nameCtrl,
                              textAlign: TextAlign.right,
                              decoration: InputDecoration(
                                labelText: 'اسم الموقع',
                                labelStyle: GoogleFonts.cairo(),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          TextField(
                            controller: detailsCtrl,
                            textAlign: TextAlign.right,
                            maxLines: 2,
                            decoration: InputDecoration(
                              labelText: 'تفاصيل إضافية (اختياري)',
                              labelStyle: GoogleFonts.cairo(),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              'تعيين كعنوان افتراضي',
                              style: GoogleFonts.cairo(fontSize: 14),
                              textAlign: TextAlign.right,
                            ),
                            value: makeDefault,
                            onChanged: (v) =>
                                setSheet(() => makeDefault = v),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            onPressed: () {
                              final name = selectedPreset == 'موقع آخر'
                                  ? nameCtrl.text.trim()
                                  : selectedPreset;
                              if (name.isEmpty) {
                                ScaffoldMessenger.of(sheetCtx).showSnackBar(
                                  const SnackBar(
                                    content: Text('أدخل اسم الموقع'),
                                  ),
                                );
                                return;
                              }
                              nameCtrl.text = name;
                              Navigator.of(sheetCtx).pop(true);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: myTheme.primaryColor,
                              padding:
                                  const EdgeInsets.symmetric(vertical: 14),
                            ),
                            child: Text(
                              'حفظ العنوان',
                              style: GoogleFonts.cairo(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    // اقرأ القيم قبل الإتلاف، وأخّر dispose حتى تنتهي حركة إغلاق الورقة
    final name = selectedPreset == 'موقع آخر'
        ? nameCtrl.text.trim()
        : selectedPreset;
    final details = detailsCtrl.text.trim();
    final shouldSave = confirmed == true && name.isNotEmpty;

    await Future<void>.delayed(const Duration(milliseconds: 350));
    nameCtrl.dispose();
    detailsCtrl.dispose();

    if (!shouldSave || !mounted) return;

    final ctrl = Get.isRegistered<DeliveryAddressController>()
        ? Get.find<DeliveryAddressController>()
        : Get.put(DeliveryAddressController());

    final saved = await ctrl.saveFromMap(
      name: name,
      lat: _lat!,
      lng: _lng!,
      details: details,
      editingId: widget.editingAddress?.id,
      makeDefault: makeDefault,
    );

    if (saved != null && mounted) {
      _finishSuccess(address: saved);
    }
  }

  void _openCoverageRequest() {
    if (_lat == null || _lng == null) return;
    Get.to(() => CoverageRequestPage(lat: _lat!, lng: _lng!));
  }

  @override
  Widget build(BuildContext context) {
    final primary = myTheme.primaryColor;
    final title = _isPickAddress
        ? (widget.editingAddress == null
            ? 'إضافة عنوان توصيل'
            : 'تعديل عنوان التوصيل')
        : 'تحديد موقعك';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          title,
          style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        automaticallyImplyLeading: false,
        leading: (_isPickAddress || (ModalRoute.of(context)?.canPop ?? false))
            ? IconButton(
                icon: Icon(Icons.arrow_back_ios, color: primary),
                onPressed: () => Get.back(),
              )
            : null,
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                if (_lat != null && _lng != null)
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: LatLng(_lat!, _lng!),
                      initialZoom: 16,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all,
                      ),
                      onMapEvent: _onMapEvent,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.alaman.romanaappflutter',
                      ),
                    ],
                  )
                else
                  const Center(child: CircularProgressIndicator()),
                // دبوس ثابت في منتصف الشاشة — الخريطة تتحرك خلفه
                if (_lat != null && _lng != null)
                  IgnorePointer(
                    child: Center(
                      child: Transform.translate(
                        offset: const Offset(0, -24),
                        child: Icon(
                          Icons.location_pin,
                          size: 52,
                          color: primary,
                          shadows: const [
                            Shadow(
                              color: Colors.black26,
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (_lat != null && _lng != null) ...[
                  Positioned(
                    right: 12,
                    bottom: 16,
                    child: _mapZoomControls(primary),
                  ),
                  Positioned(
                    left: 12,
                    bottom: 16,
                    child: _myLocationButton(primary),
                  ),
                ],
                // شريط تنبيه فوق منطقة الدبوس عند الخروج من الخدمة
                if (_phase == _GatePhase.outsideZone)
                  Positioned(
                    top: 12,
                    left: 14,
                    right: 14,
                    child: Material(
                      elevation: 5,
                      borderRadius: BorderRadius.circular(14),
                      color: Colors.orange.shade50,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.location_off,
                                    color: Colors.orange.shade800, size: 22),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _message ?? 'map.out_of_service'.tr,
                                    textAlign: TextAlign.right,
                                    style: GoogleFonts.cairo(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.orange.shade900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: _openCoverageRequest,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: primary,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 10),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: Text(
                                  'map.request_service'.tr,
                                  style: GoogleFonts.cairo(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (_liveChecking && _phase != _GatePhase.checking)
                  Positioned(
                    top: 12,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Material(
                        elevation: 3,
                        borderRadius: BorderRadius.circular(20),
                        color: Colors.white,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'map.checking_coverage'.tr,
                                style: GoogleFonts.cairo(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_phase == _GatePhase.loadingGps ||
                    _phase == _GatePhase.checking)
                  Container(
                    color: Colors.black26,
                    child: Center(
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const CircularProgressIndicator(),
                              const SizedBox(height: 12),
                              Text(
                                _phase == _GatePhase.checking
                                    ? 'map.checking_coverage'.tr
                                    : 'جاري تحديد موقعك...',
                                style: GoogleFonts.cairo(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _bottomPanel(primary),
        ],
      ),
    );
  }

  Widget _mapZoomControls(Color primary) {
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(12),
      color: Colors.white,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _mapIconButton(
            icon: Icons.add,
            tooltip: 'تكبير',
            onTap: () => _zoomBy(1),
            primary: primary,
          ),
          Container(width: 36, height: 1, color: Colors.grey.shade200),
          _mapIconButton(
            icon: Icons.remove,
            tooltip: 'تصغير',
            onTap: () => _zoomBy(-1),
            primary: primary,
          ),
        ],
      ),
    );
  }

  Widget _myLocationButton(Color primary) {
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(12),
      color: Colors.white,
      child: InkWell(
        onTap: _phase == _GatePhase.loadingGps || _phase == _GatePhase.checking
            ? null
            : _goToMyLocation,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.my_location, color: primary, size: 20),
              const SizedBox(width: 6),
              Text(
                'موقعي الحالي',
                style: GoogleFonts.cairo(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mapIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    required Color primary,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: primary),
        ),
      ),
    );
  }

  Widget _bottomPanel(Color primary) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_lat != null && _lng != null) ...[
            Text(
              'خط العرض: ${_lat!.toStringAsFixed(5)}  |  خط الطول: ${_lng!.toStringAsFixed(5)}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
            const SizedBox(height: 4),
            Text(
              'حرّك الخريطة — الدبوس ثابت في المنتصف',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey[500]),
            ),
          ],
          if (_geocoding) ...[
            const SizedBox(height: 8),
            const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ] else if (_addressText != null && _addressText!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _addressText!,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.cairo(fontSize: 13, color: Colors.grey[800]),
            ),
          ],
          if (_zoneName != null && _zoneName!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'الزون: $_zoneName',
              textAlign: TextAlign.center,
              style: GoogleFonts.cairo(
                fontWeight: FontWeight.bold,
                color: primary,
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                _message!,
                textAlign: TextAlign.center,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.cairo(
                  color: _phase == _GatePhase.outsideZone
                      ? Colors.orange[800]
                      : Colors.red[700],
                  fontSize: 14,
                ),
              ),
            ),
          // لا نعرض تأكيد الموقع عندما يكون خارج مناطق الخدمة
          if (_phase == _GatePhase.mapReady ||
              (_phase == _GatePhase.error && !_liveChecking))
            ElevatedButton(
              onPressed: (_phase == _GatePhase.checking || _liveChecking)
                  ? null
                  : () {
                      if (!_isPickAddress &&
                          LocationStorage.coverageVerified &&
                          _phase == _GatePhase.mapReady &&
                          !_pinMoved) {
                        _finishSuccess();
                      } else {
                        _checkCoverage();
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: Text(
                _isPickAddress
                    ? 'تأكيد الموقع'
                    : LocationStorage.coverageVerified && !_pinMoved
                        ? 'متابعة إلى التطبيق'
                        : 'تأكيد الموقع والتحقق من التغطية',
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
          if (_phase == _GatePhase.outsideZone) ...[
            ElevatedButton(
              onPressed: _openCoverageRequest,
              style: ElevatedButton.styleFrom(
                backgroundColor: primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: Text(
                'map.request_service'.tr,
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _scheduleLiveCoverageCheck,
              child: const Text('إعادة التحقق'),
            ),
          ] else if (_phase == _GatePhase.error) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _scheduleLiveCoverageCheck,
              child: const Text('إعادة المحاولة'),
            ),
            TextButton(
              onPressed: LocationGuard.openAppSettings,
              child: const Text('فتح إعدادات الموقع'),
            ),
          ],
        ],
      ),
    );
  }
}
