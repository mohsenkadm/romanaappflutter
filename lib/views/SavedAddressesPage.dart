import 'package:awesome_dialog/awesome_dialog.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:romanaappflutter/Controller/DeliveryAddressController.dart';
import 'package:romanaappflutter/Model/DeliveryAddressModel.dart';
import 'package:romanaappflutter/main.dart';
import 'package:romanaappflutter/views/CoverageGate.dart';

/// إدارة عناوين التوصيل المحفوظة للزبون الحالي.
class SavedAddressesPage extends StatefulWidget {
  /// عند true: اختيار عنوان ثم الرجوع بالنتيجة (من شاشة إتمام الطلب).
  final bool selectMode;

  const SavedAddressesPage({super.key, this.selectMode = false});

  @override
  State<SavedAddressesPage> createState() => _SavedAddressesPageState();
}

class _SavedAddressesPageState extends State<SavedAddressesPage> {
  late final DeliveryAddressController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = Get.isRegistered<DeliveryAddressController>()
        ? Get.find<DeliveryAddressController>()
        : Get.put(DeliveryAddressController());
    // تأجيل التحديث حتى لا يُحدَّث Obx في شاشة إنهاء الطلب أثناء بناء التنقل
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ctrl.reload();
    });
  }

  Future<void> _openMap({DeliveryAddressModel? editing}) async {
    final result = await Get.to<dynamic>(
      () => CoverageGate(
        mode: CoverageGateMode.pickAddress,
        editingAddress: editing,
      ),
      duration: const Duration(milliseconds: 400),
      transition: Transition.rightToLeftWithFade,
    );
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _ctrl.reload();
      if (widget.selectMode && result is DeliveryAddressModel) {
        Get.back(result: result);
      }
    });
  }

  Future<void> _onSelect(DeliveryAddressModel address) async {
    // في وضع الاختيار: نرجع بالنتيجة فقط، والتطبيق يتم بعد إغلاق الصفحة
    // لتجنب setState/Obx أثناء بناء واجهة التنقل.
    if (widget.selectMode) {
      Get.back(result: address);
      return;
    }
    await _ctrl.selectAddress(address);
  }

  void _confirmDelete(DeliveryAddressModel address) {
    AwesomeDialog(
      context: context,
      dialogType: DialogType.warning,
      animType: AnimType.bottomSlide,
      title: 'حذف العنوان',
      desc: 'هل تريد حذف «${address.name}»؟',
      reverseBtnOrder: true,
      btnOkText: 'حذف',
      btnCancelText: 'إلغاء',
      btnOkOnPress: () => _ctrl.deleteAddress(address),
      btnCancelOnPress: () {},
    ).show();
  }

  @override
  Widget build(BuildContext context) {
    final primary = myTheme.primaryColor;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 2,
        leading: IconButton(
          onPressed: () => Get.back(),
          icon: Icon(Icons.arrow_back_ios, color: primary),
        ),
        centerTitle: true,
        title: Text(
          widget.selectMode ? 'اختيار عنوان التوصيل' : 'عناوين التوصيل',
          style: GoogleFonts.cairo(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: primary,
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openMap(),
        backgroundColor: primary,
        icon: const Icon(Icons.add_location_alt, color: Colors.white),
        label: Text(
          'إضافة موقع جديد',
          style: GoogleFonts.cairo(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: Obx(() {
        final items = _ctrl.addresses;
        if (items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.location_off, size: 72, color: primary),
                  const SizedBox(height: 16),
                  Text(
                    'لا توجد عناوين محفوظة',
                    style: GoogleFonts.cairo(fontSize: 18),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'أضف عنوان البيت أو العمل لتسهيل الطلبات القادمة',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.cairo(
                      fontSize: 13,
                      color: Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: () => _openMap(),
                    icon: const Icon(Icons.add_location_alt, color: Colors.white),
                    label: Text(
                      'إضافة موقع جديد',
                      style: GoogleFonts.cairo(color: Colors.white),
                    ),
                    style: ElevatedButton.styleFrom(backgroundColor: primary),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final a = items[index];
            final isSelected = _ctrl.selected.value?.id == a.id;
            return Card(
              margin: const EdgeInsets.symmetric(vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: isSelected ? primary : Colors.grey.shade200,
                  width: isSelected ? 1.5 : 1,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _onSelect(a),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  child: Row(
                    children: [
                      PopupMenuButton<String>(
                        onSelected: (v) async {
                          if (v == 'edit') {
                            await _openMap(editing: a);
                          } else if (v == 'default') {
                            await _ctrl.setDefault(a);
                          } else if (v == 'delete') {
                            _confirmDelete(a);
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'edit',
                            child: Text('تعديل', style: GoogleFonts.cairo()),
                          ),
                          PopupMenuItem(
                            value: 'default',
                            child: Text(
                              'تعيين كافتراضي',
                              style: GoogleFonts.cairo(),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text(
                              'حذف',
                              style: GoogleFonts.cairo(color: Colors.red),
                            ),
                          ),
                        ],
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (a.isDefault)
                                  Container(
                                    margin: const EdgeInsets.only(left: 8),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: primary.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      'افتراضي',
                                      style: GoogleFonts.cairo(
                                        fontSize: 11,
                                        color: primary,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                Text(
                                  a.name,
                                  style: GoogleFonts.cairo(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: primary,
                                  ),
                                ),
                              ],
                            ),
                            if (a.details.trim().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                a.details,
                                textAlign: TextAlign.right,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.cairo(
                                  fontSize: 12,
                                  color: Colors.grey[700],
                                ),
                              ),
                            ],
                            const SizedBox(height: 4),
                            Text(
                              '${a.latitude.toStringAsFixed(5)}, ${a.longitude.toStringAsFixed(5)}',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey[500],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        isSelected
                            ? Icons.radio_button_checked
                            : Icons.location_on_outlined,
                        color: primary,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      }),
    );
  }
}
