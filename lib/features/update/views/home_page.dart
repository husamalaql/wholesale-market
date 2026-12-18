import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_button_styles.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_container_styles.dart';
import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_styles.dart';
import '../../../core/theme/app_text_sizes.dart';
import '../../../core/theme/app_toast_styles.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/app_selection_dialog.dart';
import '../../../shared/widgets/app_svg_icon.dart';
import '../../auth/models/auth_models.dart';
import '../../auth/viewmodels/auth_view_model.dart';
import '../../auth/views/auth_widgets.dart';
import '../viewmodels/update_view_model.dart';
import 'settings_page.dart';
import '../../accounts/views/account_entry_page.dart';
import '../../dashboard/views/dashboard_drawer.dart';
import '../../dashboard/views/dashboard_overview.dart';
import '../../auth/views/user_profile_page.dart';
import '../../auth/views/institution_page.dart';
import '../../vehicles/views/vehicle_entry_page.dart';
import '../../vehicles/views/vehicle_return_entry_page.dart';
import '../../vehicles/views/vehicle_closure_page.dart';
import '../../expenses/views/expense_operations_page.dart';
import '../../sales/views/sales_entry_page.dart';
import '../../sales/views/sales_return_entry_page.dart';
import '../../vouchers/views/voucher_operations_page.dart';
import '../../reports/views/financial_report_page.dart';
import '../../messages/views/message_composer_page.dart';
import '../../messages/views/whatsapp_settings_page.dart';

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
  final _currencyName = TextEditingController();
  final _currencySymbol = TextEditingController();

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
  final _registrationPasswordKey = GlobalKey<AuthPasswordFieldState>();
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
      _currencyName,
      _currencySymbol,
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
        currencyName: _currencyName.text,
        currencySymbol: _currencySymbol.text,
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
      _registrationPasswordKey.currentState?.showInvalid();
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
    if (_loginPending) return;
    if (_loginPassword.text.isEmpty) {
      _loginPasswordKey.currentState?.showInvalid();
      AppToast.show(context, message: 'أدخل كلمة المرور', type: ToastType.error);
      return;
    }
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

  Future<void> _loginWithBiometrics() async {
    if (_loginPending || !_auth.biometricEnabled) return;
    _loginPending = true;
    final valid = await _auth.loginWithBiometrics();
    _loginPending = false;
    if (!mounted) return;
    if (!valid && _auth.status == AuthStatus.deviceBlocked) {
      AppToast.show(
        context,
        message: 'هذا الجهاز غير مسجل',
        type: ToastType.error,
      );
    }
  }

  Widget _card(String title, Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppStyles.authCardPadding),
        decoration: AppContainerStyles.authCard,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: AppTextSizes.title,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppStyles.authCardTitleGap),
            child,
          ],
        ),
      );

  Widget _submitButton(String label, VoidCallback onPressed) => AppControlSpacing.wrap(SizedBox(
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
      ));

  Widget _imagePicker({
    required Uint8List? bytes,
    required VoidCallback onTap,
    required String placeholderIcon,
  }) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppStyles.imagePickerRadius),
        child: Container(
          width: AppStyles.imagePickerSize,
          height: AppStyles.imagePickerSize,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(AppStyles.imagePickerRadius),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.18),
            ),
          ),
          alignment: Alignment.center,
          child: bytes == null
              ? AppSvgIcon(
                  name: placeholderIcon,
                  color: AppColors.primary,
                  size: AppStyles.imagePickerIconSize,
                )
              : Image.memory(
                  bytes,
                  width: 96,
                  height: 96,
                  fit: BoxFit.contain,
                ),
        ),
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
                      bytes: _logoPreview,
                      onTap: _pickLogo,
                      placeholderIcon: 'store',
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
                    const SizedBox(height: 0),
                    AuthTextField(
                      controller: _latinName,
                      label: 'الاسم اللاتيني',
                      validator: (value) => value == null || value.trim().isEmpty
                          ? 'أدخل الاسم اللاتيني'
                          : null,
                    ),
                    const SizedBox(height: 0),
                    AuthTextField(
                      controller: _institutionPhone,
                      label: 'الهاتف',
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 0),
                    AuthTextField(
                      controller: _institutionAddress,
                      label: 'العنوان',
                    ),
                    const SizedBox(height: 0),
                    AuthTextField(
                      controller: _owner,
                      label: 'المالك',
                      textCapitalization: TextCapitalization.words,
                    ),
                    const SizedBox(height: 0),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: AuthTextField(
                            controller: _currencyName,
                            label: 'اسم العملة',
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                    ? 'أدخل اسم العملة'
                                    : null,
                          ),
                        ),
                        Expanded(
                          flex: 1,
                          child: AuthTextField(
                            controller: _currencySymbol,
                            label: 'رمز العملة',
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                    ? 'أدخل رمز العملة'
                                    : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 0),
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
                      bytes: _userPhoto,
                      onTap: _pickUserPhoto,
                      placeholderIcon: 'user',
                    ),
                    const SizedBox(height: 18),
                    AuthTextField(
                      controller: _username,
                      label: 'اسم المستخدم',
                      validator: (value) => value == null || value.trim().isEmpty
                          ? 'أدخل اسم المستخدم'
                          : null,
                    ),
                    const SizedBox(height: 0),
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
                        });
                      },
                      decoration: AppInputStyles.decoration(label: 'نوع كلمة المرور'),
                    )),
                    const SizedBox(height: 0),
                    AuthPasswordField(
                      key: _registrationPasswordKey,
                      controller: _password,
                      focusNode: _registrationPasswordFocus,
                      type: _passwordType,
                      label: 'كلمة المرور',
                    ),
                    const SizedBox(height: 0),
                    AuthTextField(
                      controller: _job,
                      label: 'الوظيفة',
                      textCapitalization: TextCapitalization.words,
                      validator: (value) => value == null || value.trim().isEmpty
                          ? 'أدخل الوظيفة'
                          : null,
                    ),
                    const SizedBox(height: 0),
                    AuthTextField(
                      controller: _fullName,
                      label: 'الاسم الكامل',
                      textCapitalization: TextCapitalization.words,
                      validator: (value) => value == null || value.trim().isEmpty
                          ? 'أدخل الاسم الكامل'
                          : null,
                    ),
                    const SizedBox(height: 0),
                    AuthTextField(
                      controller: _userPhone,
                      label: 'الهاتف',
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 0),
                    AuthTextField(
                      controller: _userAddress,
                      label: 'العنوان',
                    ),
                    const SizedBox(height: 0),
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
                  const AppSvgIcon(
                    name: 'lock',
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
                  if (_auth.biometricEnabled) ...[
                    const SizedBox(height: 0),
                    SizedBox(
                      width: double.infinity,
                      child: AppControlSpacing.wrap(OutlinedButton.icon(
                        onPressed: _loginPending || _auth.biometricBusy
                            ? null
                            : _loginWithBiometrics,
                        style: AppButtonStyles.outlined(
                          foregroundColor: AppColors.primary,
                          backgroundColor: Colors.white,
                        ),
                        icon: const AppSvgIcon(name: 'fingerprint', color: AppColors.primary),
                        label: const Text('الدخول بالبصمة'),
                      )),
                    ),
                  ],
                  const SizedBox(height: 0),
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
            const Column(
              children: [
                AppSvgIcon(
                  name: 'smartphone',
                  color: AppColors.error,
                  size: 42,
                ),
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

  /// يعرض هوية المؤسسة في الشريط العلوي ويوفر التنقل عبر القائمة الجانبية.
  Widget _dashboard() => Scaffold(
        backgroundColor: const Color(0xFFEEF2EF),
        appBar: AppBar(
          backgroundColor: AppColors.dashboardBar,
          foregroundColor: AppColors.dashboardBarIcon,
          surfaceTintColor: AppColors.dashboardBar,
          systemOverlayStyle: const SystemUiOverlayStyle(
            statusBarColor: AppColors.dashboardBar,
            statusBarIconBrightness: Brightness.light,
            statusBarBrightness: Brightness.dark,
          ),
          elevation: 0,
          automaticallyImplyLeading: false,
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_auth.currentInstitution?['logo_webp'] is List)
                ClipOval(
                  child: SizedBox(
                    width: 46,
                    height: 46,
                    child: Image.memory(
                      Uint8List.fromList(
                        (_auth.currentInstitution!['logo_webp'] as List).cast<int>(),
                      ),
                      fit: BoxFit.contain,
                    ),
                  ),
                )
              else
                const CircleAvatar(
                  radius: 23,
                  child: AppSvgIcon(name: 'store', size: 24),
                ),
              const SizedBox(width: 9),
              Flexible(
                child: Text(
                  (_auth.currentInstitution?['name'] ?? 'سوق الجملة').toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 20,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            Builder(
              builder: (context) => IconButton(
                tooltip: 'القائمة',
                onPressed: () => Scaffold.of(context).openEndDrawer(),
                icon: const AppSvgIcon(
                  name: 'drawer-menu',
                  size: 25,
                  color: AppColors.dashboardBarIcon,
                ),
              ),
            ),
          ],
        ),
        endDrawer: DashboardDrawer(
          user: _auth.currentUser,
          onEditProfile: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => UserProfilePage(authViewModel: _auth),
              ),
            );
          },
          onOpenSettings: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SettingsPage(
                  viewModel: widget.viewModel,
                  authViewModel: _auth,
                ),
              ),
            );
          },
          onLogout: _auth.logout,
          onOpenVehicle: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const VehicleEntryPage(),
            ),
          ),
          onOpenVehicleReturn: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const VehicleReturnEntryPage(),
            ),
          ),
          onOpenVehicleClosure: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const VehicleClosurePage(),
            ),
          ),
          onOpenTruckExpenses: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const ExpenseOperationsPage(type: 'truck'),
            ),
          ),
          onOpenGeneralExpenses: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const ExpenseOperationsPage(type: 'general'),
            ),
          ),
          onOpenSales: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const SalesEntryPage(),
            ),
          ),
          onOpenSalesReturn: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const SalesReturnEntryPage(),
            ),
          ),
          onOpenInstitution: () async {
            final institution = await Navigator.of(context).push<Map<String, Object?>>(
              MaterialPageRoute<Map<String, Object?>>(
                builder: (_) => const InstitutionPage(),
              ),
            );
            if (institution != null) {
              _auth.updateCurrentInstitution(institution);
            }
          },
          onOpenAccount: (type) => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AccountEntryPage(type: type),
            ),
          ),
          onOpenReceipts: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const VoucherOperationsPage(type: 'receipt'),
            ),
          ),
          onOpenJournals: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const VoucherOperationsPage(type: 'journal'),
            ),
          ),
          onOpenReport: (reportType) => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => FinancialReportPage(reportType: reportType),
            ),
          ),
          onOpenSms: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const MessageComposerPage(channel: 'sms'),
            ),
          ),
          onOpenWhatsapp: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const MessageComposerPage(channel: 'whatsapp'),
            ),
          ),
          onOpenWhatsappSettings: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const WhatsappSettingsPage(),
            ),
          ),
        ),
        body: const DashboardOverview(),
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
                AppControlSpacing.wrap(ElevatedButton(
                  onPressed: _auth.retryInitialization,
                  child: const Text('إعادة المحاولة'),
                )),
              ],
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _auth,
        builder: (context, _) {
          final content = _content();
          return Scaffold(
            // يوفّر اللون الأخضر خلف شريط الحالة الشفاف في وضع العرض من الحافة إلى الحافة.
            backgroundColor: _auth.status == AuthStatus.dashboard
                ? AppColors.dashboardBar
                : AppColors.pageBackground,
            body: _auth.status == AuthStatus.dashboard
                ? content
                : SafeArea(child: content),
          );
        },
      );
}
