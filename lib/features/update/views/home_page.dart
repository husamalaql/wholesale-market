import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_container_styles.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_text_box_styles.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../shared/widgets/app_message_dialog.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../auth/models/auth_models.dart';
import '../../auth/viewmodels/auth_view_model.dart';
import '../../auth/views/auth_widgets.dart';
import '../viewmodels/update_view_model.dart';

/// يحدد شاشة التأسيس أو الدخول بحسب محتويات قاعدة البيانات والجهاز الحالي.
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.viewModel});

  final UpdateViewModel viewModel;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final AuthViewModel _auth;
  final _institutionFormKey = GlobalKey<FormState>();
  final _userFormKey = GlobalKey<FormState>();

  final _institutionName = TextEditingController();
  final _latinName = TextEditingController();
  final _institutionPhone = TextEditingController();
  final _institutionAddress = TextEditingController();
  final _owner = TextEditingController();

  final _username = TextEditingController();
  final _password = TextEditingController();
  final _job = TextEditingController();
  final _fullName = TextEditingController();
  final _userPhone = TextEditingController();
  final _userAddress = TextEditingController();
  final _loginPassword = TextEditingController();

  final _loginFocus = FocusNode();
  final _registrationPasswordFocus = FocusNode();
  final _loginPasswordKey = GlobalKey<AuthPasswordFieldState>();
  final _picker = ImagePicker();

  PasswordType _passwordType = PasswordType.text;
  XFile? _logoFile;
  Uint8List? _logoPreview;
  Uint8List? _userPhoto;
  bool _loginPending = false;

  @override
  void initState() {
    super.initState();
    _auth = AuthViewModel();
    _auth.initialize();
  }

  @override
  void dispose() {
    _auth.dispose();
    for (final controller in [
      _institutionName,
      _latinName,
      _institutionPhone,
      _institutionAddress,
      _owner,
      _username,
      _password,
      _job,
      _fullName,
      _userPhone,
      _userAddress,
      _loginPassword,
    ]) {
      controller.dispose();
    }
    _loginFocus.dispose();
    _registrationPasswordFocus.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    final file = await _picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _logoFile = file;
      _logoPreview = bytes;
    });
  }

  Future<void> _pickUserPhoto() async {
    final file = await _picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() => _userPhoto = bytes);
  }

  Future<List<int>?> _compressedLogo() async {
    if (_logoFile == null) return null;
    final bytes = await FlutterImageCompress.compressWithFile(
      _logoFile!.path,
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

  Future<void> _registerInstitution() async {
    if (!_institutionFormKey.currentState!.validate()) return;
    try {
      final logo = await _compressedLogo();
      final saved = await _auth.registerInstitution(
        name: _institutionName.text,
        latinName: _latinName.text,
        phone: _institutionPhone.text,
        address: _institutionAddress.text,
        owner: _owner.text,
        logoWebp: logo,
      );
      if (!mounted) return;
      if (saved) {
        AppToast.show(context, message: 'تم تسجيل المؤسسة', type: ToastType.success);
      } else {
        AppToast.show(
          context,
          message: _auth.errorMessage ?? 'تعذر تسجيل المؤسسة',
          type: ToastType.error,
        );
      }
    } catch (error) {
      if (!mounted) return;
      AppToast.show(
        context,
        message: error.toString().replaceFirst('Bad state: ', ''),
        type: ToastType.error,
      );
    }
  }

  Future<void> _registerFirstUser() async {
    if (!_userFormKey.currentState!.validate()) return;
    final password = _password.text;
    final requiredLength = _passwordType.digitCount;
    if (password.isEmpty ||
        (requiredLength != null && password.length != requiredLength)) {
      AppToast.show(
        context,
        message: requiredLength == null
            ? 'أدخل كلمة المرور'
            : 'كلمة المرور يجب أن تتكون من $requiredLength أرقام',
        type: ToastType.error,
      );
      return;
    }

    final saved = await _auth.registerFirstUser(
      username: _username.text,
      password: password,
      passwordType: _passwordType,
      job: _job.text,
      fullName: _fullName.text,
      phone: _userPhone.text,
      address: _userAddress.text,
      photo: _userPhoto,
    );
    if (!mounted) return;
    if (saved) {
      _password.clear();
      AppToast.show(context, message: 'تم تسجيل المستخدم والجهاز', type: ToastType.success);
    } else {
      AppToast.show(
        context,
        message: _auth.errorMessage ?? 'تعذر تسجيل المستخدم',
        type: ToastType.error,
      );
    }
  }

  Future<void> _login() async {
    if (_loginPending || _loginPassword.text.isEmpty) return;
    _loginPending = true;
    final valid = await _auth.login(_loginPassword.text);
    _loginPending = false;
    if (!mounted) return;
    if (valid) {
      _loginPassword.clear();
      FocusScope.of(context).unfocus();
      return;
    }

    if (_auth.status == AuthStatus.deviceBlocked) return;
    _loginPasswordKey.currentState?.showInvalid();
    _loginPassword.clear();
    _loginFocus.requestFocus();
    unawaited(HapticFeedback.vibrate());
    AppToast.show(
      context,
      message: 'كلمة المرور غير صحيحة',
      type: ToastType.error,
      shake: true,
    );
  }

  Future<void> _onUpdatePressed() async {
    final state = widget.viewModel.state;

    if (state == UpdateUiState.patchAvailable) {
      AppToast.show(context, message: 'تطبيق التحديث', type: ToastType.warning);
      await widget.viewModel.applyPatch();
      if (mounted && widget.viewModel.state == UpdateUiState.updated) {
        AppToast.show(
          context,
          message: 'تم التحديث. سيُفعّل عند إعادة فتح التطبيق',
          type: ToastType.success,
        );
      }
      return;
    }

    if (state == UpdateUiState.apkAvailable) {
      final manifest = widget.viewModel.apkManifest;
      if (manifest == null) return;
      final accepted = await AppMessageDialog.show(
        context: context,
        title: 'تحديث التطبيق',
        message: 'يتوفر إصدار جديد ${manifest.version}\n'
            'حجم الملف: ${manifest.formattedSize}\n\n'
            '${manifest.releaseNotes}',
        confirmText: 'تنزيل وتثبيت',
        cancelText: 'إلغاء',
        type: MessageDialogType.warning,
      );
      if (!accepted || !mounted) return;
      AppToast.show(context, message: 'جار تنزيل تحديث التطبيق');
      await widget.viewModel.installApk();
      if (!mounted) return;
      if (widget.viewModel.state == UpdateUiState.updated) {
        AppToast.show(
          context,
          message: 'تم فتح مثبت Android لإكمال التثبيت',
          type: ToastType.success,
        );
      } else if (widget.viewModel.state == UpdateUiState.error) {
        AppToast.show(
          context,
          message: 'تعذر تنزيل التحديث',
          type: ToastType.error,
        );
      }
      return;
    }

    AppToast.show(context, message: 'جار البحث عن تحديث', type: ToastType.info);
    await widget.viewModel.checkForUpdates();
    if (!mounted) return;
    switch (widget.viewModel.state) {
      case UpdateUiState.patchAvailable:
      case UpdateUiState.apkAvailable:
        AppToast.show(context, message: 'هناك تحديث جديد', type: ToastType.warning);
      case UpdateUiState.upToDate:
        AppToast.show(context, message: 'أنت في آخر إصدار', type: ToastType.success);
      case UpdateUiState.error:
        AppToast.show(context, message: 'تعذر البحث عن التحديث', type: ToastType.error);
      default:
        break;
    }
  }

  Widget _card(String title, Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: AppContainerStyles.authCard,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 18),
            child,
          ],
        ),
      );

  Widget _submitButton(String label, VoidCallback onPressed) => SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          style: AppButtonStyles.primary(AppColors.primary),
          onPressed: _auth.isBusy ? null : onPressed,
          child: _auth.isBusy
              ? const SizedBox(
                  width: 21,
                  height: 21,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(label),
        ),
      );

  Widget _imagePicker({
    required String label,
    required Uint8List? bytes,
    required VoidCallback onTap,
  }) =>
      Column(
        children: [
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(48),
            child: CircleAvatar(
              radius: 39,
              backgroundColor: AppColors.primary.withOpacity(0.09),
              backgroundImage: bytes == null ? null : MemoryImage(bytes),
              child: bytes == null
                  ? const Icon(Icons.add_photo_alternate_outlined,
                      color: AppColors.primary, size: 29)
                  : null,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );

  Widget _institutionForm() => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: _card(
              'تسجيل المؤسسة',
              Form(
                key: _institutionFormKey,
                child: Column(
                  children: [
                    _imagePicker(
                      label: 'شعار المؤسسة',
                      bytes: _logoPreview,
                      onTap: _pickLogo,
                    ),
                    const SizedBox(height: 18),
                    AuthTextField(
                      controller: _institutionName,
                      label: 'اسم المؤسسة',
                      textCapitalization: TextCapitalization.words,
                      validator: (value) => value == null || value.trim().isEmpty
                          ? 'أدخل اسم المؤسسة'
                          : null,
                    ),
                    const SizedBox(height: 13),
                    AuthTextField(
                      controller: _latinName,
                      label: 'الاسم اللاتيني',
                      validator: (value) => value == null || value.trim().isEmpty
                          ? 'أدخل الاسم اللاتيني'
                          : null,
                    ),
                    const SizedBox(height: 13),
                    AuthTextField(
                      controller: _institutionPhone,
                      label: 'الهاتف',
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 13),
                    AuthTextField(
                      controller: _institutionAddress,
                      label: 'العنوان',
                    ),
                    const SizedBox(height: 13),
                    AuthTextField(
                      controller: _owner,
                      label: 'المالك',
                      textCapitalization: TextCapitalization.words,
                    ),
                    const SizedBox(height: 18),
                    _submitButton('تسجيل المؤسسة', _registerInstitution),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  Widget _firstUserForm() => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: _card(
              'تسجيل أول مستخدم',
              Form(
                key: _userFormKey,
                child: Column(
                  children: [
                    _imagePicker(
                      label: 'الصورة الشخصية',
                      bytes: _userPhoto,
                      onTap: _pickUserPhoto,
                    ),
                    const SizedBox(height: 18),
                    AuthTextField(
                      controller: _username,
                      label: 'اسم المستخدم',
                      validator: (value) => value == null || value.trim().isEmpty
                          ? 'أدخل اسم المستخدم'
                          : null,
                    ),
                    const SizedBox(height: 13),
                    DropdownButtonFormField<PasswordType>(
                      initialValue: _passwordType,
                      decoration: AppInputStyles.decoration(label: 'نوع كلمة المرور'),
                      items: const [
                        DropdownMenuItem(
                          value: PasswordType.text,
                          child: Text('نصية'),
                        ),
                        DropdownMenuItem(
                          value: PasswordType.fourDigits,
                          child: Text('4 أرقام'),
                        ),
                        DropdownMenuItem(
                          value: PasswordType.sixDigits,
                          child: Text('6 أرقام'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() {
                          _passwordType = value;
                          _password.clear();
                        });
                      },
                    ),
                    const SizedBox(height: 13),
                    AuthPasswordField(
                      controller: _password,
                      focusNode: _registrationPasswordFocus,
                      type: _passwordType,
                      label: 'كلمة المرور',
                    ),
                    const SizedBox(height: 13),
                    AuthTextField(
                      controller: _job,
                      label: 'الوظيفة',
                      textCapitalization: TextCapitalization.words,
                      validator: (value) => value == null || value.trim().isEmpty
                          ? 'أدخل الوظيفة'
                          : null,
                    ),
                    const SizedBox(height: 13),
                    AuthTextField(
                      controller: _fullName,
                      label: 'الاسم الكامل',
                      textCapitalization: TextCapitalization.words,
                      validator: (value) => value == null || value.trim().isEmpty
                          ? 'أدخل الاسم الكامل'
                          : null,
                    ),
                    const SizedBox(height: 13),
                    AuthTextField(
                      controller: _userPhone,
                      label: 'الهاتف',
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 13),
                    AuthTextField(
                      controller: _userAddress,
                      label: 'العنوان',
                    ),
                    const SizedBox(height: 18),
                    _submitButton('تسجيل المستخدم', _registerFirstUser),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  Widget _loginForm() => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: _card(
              'تسجيل الدخول',
              Column(
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 42,
                    color: AppColors.primary,
                  ),
                  const SizedBox(height: 16),
                  AuthPasswordField(
                    key: _loginPasswordKey,
                    controller: _loginPassword,
                    focusNode: _loginFocus,
                    type: _auth.passwordType,
                    label: 'كلمة المرور',
                    onChanged: (value) {
                      final length = _auth.passwordType.digitCount;
                      if (length != null && value.length == length) _login();
                    },
                    onSubmitted: (_) => _login(),
                  ),
                  const SizedBox(height: 18),
                  _submitButton('دخول', _login),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _blockedPage() => Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: _card(
            'الجهاز غير مسجل',
            Column(
              children: const [
                Icon(Icons.phonelink_erase_outlined,
                    color: AppColors.error, size: 42),
                SizedBox(height: 14),
                Text(
                  'هذا الجهاز غير مرتبط بالمستخدم المسجل. لا يمكن تسجيل الدخول من هذا الجهاز.',
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    height: 1.7,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _dashboard() => Scaffold(
        appBar: AppBar(
          title: const Text('لوحة التحكم'),
          actions: [
            IconButton(
              tooltip: 'تسجيل الخروج',
              onPressed: _auth.logout,
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ),
        body: Center(
          child: Text(
            'مرحباً ${_auth.currentUser?['full_name'] ?? ''}',
            textDirection: TextDirection.rtl,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );

  Widget _content() {
    switch (_auth.status) {
      case AuthStatus.loading:
        return const Center(child: CircularProgressIndicator());
      case AuthStatus.institutionRegistration:
        return _institutionForm();
      case AuthStatus.firstUserRegistration:
        return _firstUserForm();
      case AuthStatus.login:
        return _loginForm();
      case AuthStatus.deviceBlocked:
        return _blockedPage();
      case AuthStatus.dashboard:
        return _dashboard();
      case AuthStatus.error:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _auth.errorMessage ?? 'تعذر تهيئة التطبيق',
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _auth.retryInitialization,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        );
    }
  }

  Widget _updateFooter() => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: widget.viewModel,
                builder: (context, _) => SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: AppButtonStyles.primary(widget.viewModel.buttonColor),
                    onPressed: widget.viewModel.isBusy ? null : _onUpdatePressed,
                    child: Text(widget.viewModel.buttonLabel),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'الإصدار : ${widget.viewModel.version}',
                style: AppTextBoxStyles.version,
                textDirection: TextDirection.rtl,
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _auth,
        builder: (context, _) => Scaffold(
          body: SafeArea(child: _content()),
          bottomNavigationBar: _updateFooter(),
        ),
      );
}
