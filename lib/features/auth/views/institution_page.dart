import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_text_form_field.dart';
import '../../../shared/widgets/app_toast.dart';
import '../data/auth_repository.dart';

/// تعرض بيانات المؤسسة الحالية وتتيح تعديلها وحفظها في سجلها نفسه.
class InstitutionPage extends StatefulWidget {
  const InstitutionPage({super.key});

  @override
  State<InstitutionPage> createState() => _InstitutionPageState();
}

class _InstitutionPageState extends State<InstitutionPage> {
  final _repository = AuthRepository();
  final _picker = ImagePicker();
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _latinName = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _owner = TextEditingController();
  final _currencyName = TextEditingController();
  final _currencySymbol = TextEditingController();

  String? _institutionId;
  Uint8List? _logoBytes;
  XFile? _newLogo;
  bool _loading = true;
  bool _busy = false;
  bool _currencyLocked = false;

  @override
  void initState() {
    super.initState();
    _loadInstitution();
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _latinName,
      _phone,
      _address,
      _owner,
      _currencyName,
      _currencySymbol,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// يحمّل بيانات المؤسسة المحفوظة مسبقاً لعرضها في حقول التعديل.
  Future<void> _loadInstitution() async {
    try {
      final results = await Future.wait([
        _repository.getInstitution(),
        _repository.hasAnyOperations(),
      ]);
      final institution = results[0] as Map<String, Object?>?;
      if (!mounted) return;
      if (institution == null) {
        AppToast.show(
          context,
          message: 'بيانات المؤسسة غير مسجلة',
          type: ToastType.error,
        );
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _institutionId = institution['id'] as String?;
        _currencyLocked = results[1] as bool;
        _name.text = institution['name'] as String? ?? '';
        _latinName.text = institution['latin_name'] as String? ?? '';
        _phone.text = institution['phone'] as String? ?? '';
        _address.text = institution['address'] as String? ?? '';
        _owner.text = institution['owner'] as String? ?? '';
        _currencyName.text = institution['currency_name'] as String? ?? '';
        _currencySymbol.text = institution['currency_symbol'] as String? ?? '';
        final logo = institution['logo_webp'];
        _logoBytes = logo is List ? Uint8List.fromList(logo.cast<int>()) : null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.show(
        context,
        message: error.toString().replaceFirst('Bad state: ', ''),
        type: ToastType.error,
      );
    }
  }

  /// يختار شعاراً جديداً من المعرض مع إبقاء الصورة الحالية حتى الحفظ.
  Future<void> _pickLogo() async {
    final file = await _picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _newLogo = file;
      _logoBytes = bytes;
    });
  }

  /// يضغط الشعار المختار بصيغة WebP لتخزينه في قاعدة البيانات.
  Future<List<int>?> _compressedLogo() async {
    if (_newLogo == null) return null;
    final bytes = await FlutterImageCompress.compressWithFile(
      _newLogo!.path,
      format: CompressFormat.webp,
      quality: 68,
      minWidth: 512,
      minHeight: 512,
    );
    if (bytes == null || bytes.isEmpty) {
      throw StateError('تعذر تحويل الشعار إلى WebP');
    }
    return bytes;
  }

  /// يتحقق من الحقول ثم يحدث سجل المؤسسة الحالي دون إنشاء سجل جديد.
  Future<void> _save() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    final id = _institutionId;
    if (id == null) return;

    setState(() => _busy = true);
    try {
      final compressedLogo = await _compressedLogo();
      final institution = await _repository.updateInstitution(
        id: id,
        name: _name.text,
        latinName: _latinName.text,
        currencyName: _currencyName.text,
        currencySymbol: _currencySymbol.text,
        phone: _phone.text,
        address: _address.text,
        owner: _owner.text,
        logoWebp: compressedLogo ?? _existingLogoBytes(),
      );
      if (!mounted) return;
      AppToast.show(
        context,
        message: 'تم حفظ بيانات المؤسسة بنجاح',
        type: ToastType.success,
      );
      Navigator.of(context).pop(institution);
    } catch (error) {
      if (!mounted) return;
      AppToast.show(
        context,
        message: error.toString().replaceFirst('Bad state: ', ''),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// يعيد الصورة الأصلية المخزنة عندما لا يختَر المستخدم شعاراً جديداً.
  List<int>? _existingLogoBytes() => _logoBytes;

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    String? Function(String?)? validator,
    bool enabled = true,
  }) =>
      AppControlSpacing.wrap(
        AppTextFormField(
          controller: controller,
          label: label,
          keyboardType: keyboardType,
          validator: validator,
          enabled: enabled,
          decoration: AppInputStyles.decoration(label: label),
        ),
      );

  Widget _logoPicker() => AppControlSpacing.wrap(
        InkWell(
          onTap: _busy ? null : _pickLogo,
          borderRadius: BorderRadius.circular(AppStyles.imagePickerRadius),
          child: Container(
            height: 116,
            width: double.infinity,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AppStyles.imagePickerRadius),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.22),
              ),
            ),
            alignment: Alignment.center,
            child: _logoBytes == null
                ? const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppSvgIcon(
                        name: 'store',
                        color: AppColors.primary,
                        size: 34,
                      ),
                      SizedBox(height: 5),
                      Text('صورة المؤسسة'),
                    ],
                  )
                : Image.memory(
                    _logoBytes!,
                    width: double.infinity,
                    height: 116,
                    fit: BoxFit.contain,
                  ),
          ),
        ),
      );

  Widget _saveButton() => AppControlSpacing.wrap(
        SizedBox(
          width: double.infinity,
          height: AppButtonStyles.controlHeight,
          child: ElevatedButton.icon(
            onPressed: _busy ? null : _save,
            style: AppButtonStyles.primary(AppColors.primary),
            icon: _busy
                ? const SizedBox(
                    width: 19,
                    height: 19,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const AppSvgIcon(
                    name: 'save',
                    color: Colors.white,
                    size: 20,
                  ),
            label: Text(
              _busy ? 'جارٍ الحفظ...' : 'حفظ',
              style: const TextStyle(
                fontSize: AppStyles.fontSize,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          centerTitle: true,
          title: const Text('بيانات المؤسسة أو الوكالة'),
          actions: const [AppBackButton()],
        ),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                children: [
                                  _field(
                                    _name,
                                    'اسم المؤسسة أو الوكالة',
                                    validator: (value) =>
                                        value == null || value.trim().isEmpty
                                            ? 'أدخل اسم المؤسسة'
                                            : null,
                                  ),
                                  _field(
                                    _latinName,
                                    'الاسم اللاتيني',
                                    validator: (value) =>
                                        value == null || value.trim().isEmpty
                                            ? 'أدخل الاسم اللاتيني'
                                            : null,
                                  ),
                                ],
                              ),
                            ),
                            Expanded(child: _logoPicker()),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: _field(
                                _phone,
                                'الهاتف',
                                keyboardType: TextInputType.phone,
                              ),
                            ),
                            Expanded(child: _field(_address, 'العنوان')),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              flex: 4,
                              child: _field(_owner, 'اسم المالك'),
                            ),
                            Expanded(
                              flex: 2,
                              child: _field(
                                _currencyName,
                                'العملة',
                                validator: (value) =>
                                    value == null || value.trim().isEmpty
                                        ? 'أدخل العملة'
                                        : null,
                              ),
                            ),
                            Expanded(
                              flex: 1,
                              child: _field(
                                _currencySymbol,
                                'رمزها',
                                validator: (value) =>
                                    value == null || value.trim().isEmpty
                                        ? 'أدخل الرمز'
                                        : null,
                              ),
                            ),
                          ],
                        ),
                        if (_currencyLocked)
                          const Padding(
                            padding: EdgeInsetsDirectional.only(start: 4, end: 4, bottom: 4),
                            child: Text(
                              'العملة ورمزها غير قابلين للتعديل لوجود عمليات مسجلة',
                              textAlign: TextAlign.start,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        _saveButton(),
                      ],
                    ),
                  ),
                ),
        ),
      );
}
