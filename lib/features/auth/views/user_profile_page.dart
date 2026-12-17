import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../../shared/widgets/app_toast.dart';
import '../models/auth_models.dart';
import '../viewmodels/auth_view_model.dart';
import '../../../shared/widgets/app_selection_dialog.dart';

/// يتيح تعديل بيانات المستخدم المسجل وصورته مع الإبقاء على بيانات الدخول الحساسة.
class UserProfilePage extends StatefulWidget {
  const UserProfilePage({super.key, required this.authViewModel});

  final AuthViewModel authViewModel;

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _job = TextEditingController();
  final _fullName = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  final _picker = ImagePicker();
  Uint8List? _photo;
  late PasswordType _passwordType;
  bool _showPassword = false;
  bool _showConfirmPassword = false;

  @override
  void initState() {
    super.initState();
    final user = widget.authViewModel.currentUser ?? {};
    _passwordType = PasswordType.fromStorage(user['password_type'] as String?);
    _username.text = (user['username'] ?? '').toString();
    _job.text = (user['job'] ?? '').toString();
    _fullName.text = (user['full_name'] ?? '').toString();
    _phone.text = (user['phone'] ?? '').toString();
    _address.text = (user['address'] ?? '').toString();
    final photo = user['photo'];
    if (photo is List) _photo = Uint8List.fromList(photo.cast<int>());
  }

  @override
  void dispose() {
    for (final controller in [_username, _job, _fullName, _phone, _address, _password, _confirmPassword]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final file = await _picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() => _photo = bytes);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final saved = await widget.authViewModel.updateCurrentUser(
      username: _username.text,
      job: _job.text,
      fullName: _fullName.text,
      phone: _phone.text,
      address: _address.text,
      photo: _photo?.toList(),
      password: _password.text.isEmpty ? null : _password.text,
      passwordType: _passwordType,
    );
    if (!mounted) return;
    if (saved) {
      AppToast.show(
        context,
        message: 'تم تحديث بيانات المستخدم',
        type: ToastType.success,
      );
      Navigator.of(context).pop();
    } else {
      AppToast.show(
        context,
        message: widget.authViewModel.errorMessage ??
            'تعذر تحديث بيانات المستخدم',
        type: ToastType.error,
      );
    }
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool requiredField = false,
  }) =>
      AppControlSpacing.wrap(
        TextFormField(
          controller: controller,
          style: AppInputStyles.inputText,
          decoration: AppInputStyles.decoration(label: label),
          validator: requiredField
              ? (value) => value == null || value.trim().isEmpty
                  ? 'هذا الحقل مطلوب'
                  : null
              : null,
        ),
      );

  /// يعرض كلمة المرور والتأكيد بنفس نمط حقل الدخول ونوع لوحة المفاتيح.
  Widget _passwordField(
    TextEditingController controller,
    String label, {
    required bool confirmation,
    required bool visible,
    required VoidCallback toggleVisibility,
  }) {
    final digitCount = _passwordType.digitCount;
    final numeric = digitCount != null;
    return AppControlSpacing.wrap(TextFormField(
      controller: controller,
      obscureText: !visible,
      obscuringCharacter: '●',
      keyboardType:
          numeric ? TextInputType.number : TextInputType.visiblePassword,
      textDirection: numeric ? TextDirection.ltr : TextDirection.rtl,
      textAlign: numeric ? TextAlign.center : TextAlign.start,
      inputFormatters: [
        if (numeric) FilteringTextInputFormatter.digitsOnly,
        if (digitCount != null)
          LengthLimitingTextInputFormatter(digitCount),
      ],
      maxLength: digitCount,
      style: AppInputStyles.passwordTextStyle(numeric: numeric),
      decoration: AppInputStyles.passwordDecoration(
        label: label,
        digitCount: digitCount,
      ).copyWith(
        suffixIcon: IconButton(
          onPressed: toggleVisibility,
          icon: Icon(
            visible ? Icons.visibility_off : Icons.visibility,
          ),
        ),
      ),
      validator: (value) {
        final entered = value ?? '';
        if (confirmation) {
          if (_password.text.isEmpty && entered.isEmpty) return null;
          if (entered != _password.text) {
            return 'كلمتا المرور غير متطابقتين';
          }
          return null;
        }
        if (entered.isEmpty) return null;
        if (digitCount != null && entered.length != digitCount) {
          return 'كلمة المرور يجب أن تتكون من $digitCount أرقام';
        }
        return null;
      },
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: AppColors.pageAppBar,
          foregroundColor: AppColors.pageAppBarForeground,
          surfaceTintColor: AppColors.pageAppBar,
          title: const Text('بيانات المستخدم'),
          centerTitle: true,
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.dashboardBarIcon),
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('رجوع'),
                  SizedBox(width: 8),
                  AppSvgIcon(name: 'arrow-left', size: 20, color: AppColors.dashboardBarIcon),
                ],
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            _field(
                              _username,
                              'اسم المستخدم',
                              requiredField: true,
                            ),
                            _field(
                              _job,
                              'الوظيفة',
                              requiredField: true,
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: AppControlSpacing.wrap(
                            InkWell(
                              onTap: _pickPhoto,
                              borderRadius: BorderRadius.circular(48),
                              child: CircleAvatar(
                                radius: 48,
                                backgroundColor:
                                    AppColors.primary.withValues(alpha: .10),
                                backgroundImage:
                                    _photo == null ? null : MemoryImage(_photo!),
                                child: _photo == null
                                    ? const AppSvgIcon(
                                        name: 'user',
                                        size: 40,
                                        color: AppColors.primary,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  _field(
                    _fullName,
                    'الاسم الكامل',
                    requiredField: true,
                  ),
                  _field(_phone, 'الهاتف'),
                  _field(_address, 'العنوان'),
                  AppControlSpacing.wrap(AppSelectionField(
                    label: 'نوع كلمة المرور',
                    selectedValue: _passwordType.name,
                    options: const [
                      AppSelectionOption(value: 'text', label: 'نصية'),
                      AppSelectionOption(value: 'fourDigits', label: '4 أرقام'),
                      AppSelectionOption(value: 'sixDigits', label: '6 أرقام'),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        _passwordType = PasswordType.values.byName(value);
                        _password.clear();
                        _confirmPassword.clear();
                      });
                    },
                    decoration: AppInputStyles.decoration(
                      label: 'نوع كلمة المرور',
                    ),
                  )),
                  _passwordField(
                    _password,
                    'كلمة المرور الجديدة',
                    confirmation: false,
                    visible: _showPassword,
                    toggleVisibility: () => setState(
                      () => _showPassword = !_showPassword,
                    ),
                  ),
                  _passwordField(
                    _confirmPassword,
                    'تأكيد كلمة المرور',
                    confirmation: true,
                    visible: _showConfirmPassword,
                    toggleVisibility: () => setState(
                      () => _showConfirmPassword = !_showConfirmPassword,
                    ),
                  ),
                  AppControlSpacing.wrap(
                    ElevatedButton(
                      style: AppButtonStyles.primary(AppColors.primary),
                      onPressed: widget.authViewModel.isBusy ? null : _save,
                      child: widget.authViewModel.isBusy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('حفظ البيانات'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
