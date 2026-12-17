import 'package:flutter/foundation.dart';

import '../data/auth_repository.dart';
import '../models/auth_models.dart';
import '../services/android_device_service.dart';
import '../services/biometric_auth_service.dart';
import '../services/password_hasher.dart';

/// ينسق التسجيل والدخول بكلمة المرور أو المصادقة الحيوية ويربط المستخدم بالجهاز.
class AuthViewModel extends ChangeNotifier {
  AuthViewModel({
    AuthRepository? repository,
    AndroidDeviceService deviceService = const AndroidDeviceService(),
    PasswordHasher? passwordHasher,
    BiometricAuthService? biometricService,
  })  : _repository = repository ?? AuthRepository(),
        _deviceService = deviceService,
        _passwordHasher = passwordHasher ?? PasswordHasher(),
        _biometricService = biometricService ?? BiometricAuthService();

  final AuthRepository _repository;
  final AndroidDeviceService _deviceService;
  final PasswordHasher _passwordHasher;
  final BiometricAuthService _biometricService;

  AuthStatus status = AuthStatus.loading;
  bool isBusy = false;
  bool biometricEnabled = false;
  bool biometricAvailable = false;
  bool biometricBusy = false;
  String? biometricMessage;
  String? errorMessage;
  String? _androidId;
  Map<String, Object?>? currentUser;
  Map<String, Object?>? currentInstitution;

  PasswordType get passwordType => PasswordType.fromStorage(
        currentUser?['password_type'] as String?,
      );

  Future<void> initialize() async {
    try {
      _androidId = await _deviceService.readAndroidId();
      final institution = await _repository.getInstitution();
      currentInstitution = institution;
      if (institution == null) {
        status = AuthStatus.institutionRegistration;
      } else if (!await _repository.hasUsers()) {
        status = AuthStatus.firstUserRegistration;
      } else {
        final registeredUser = await _repository.getUserForDevice(_androidId!);
        if (registeredUser != null) {
          currentUser = registeredUser;
          status = AuthStatus.login;
          await _loadBiometricSettings();
        } else {
          status = AuthStatus.deviceBlocked;
        }
      }
    } catch (error) {
      status = AuthStatus.error;
      errorMessage = error.toString().replaceFirst('Bad state: ', '');
    }
    notifyListeners();
  }

  /// يحمّل حالة البصمة ويتحقق من توفر وسيلة حيوية مسجلة على الجهاز.
  Future<void> _loadBiometricSettings() async {
    biometricEnabled = await _repository.isBiometricLoginEnabled();
    biometricAvailable = await _biometricService.isAvailable();
  }

  /// يعيد فحص توفر البصمة عند فتح صفحة الإعدادات.
  Future<void> refreshBiometricAvailability() async {
    biometricAvailable = await _biometricService.isAvailable();
    notifyListeners();
  }

  /// يتطلب تحققاً حيوياً ناجحاً قبل تفعيل الدخول بالبصمة أو يحفظ إيقافه.
  Future<bool> setBiometricLoginEnabled(bool enabled) async {
    if (biometricBusy) return false;
    biometricBusy = true;
    biometricMessage = null;
    notifyListeners();
    try {
      if (enabled) {
        biometricAvailable = await _biometricService.isAvailable();
        if (!biometricAvailable) {
          biometricMessage = 'لا توجد بصمة أو وسيلة تحقق حيوية مسجلة على الجهاز';
          return false;
        }
        final verified = await _biometricService.authenticate(
          reason: 'تحقق من هويتك لتفعيل الدخول ببصمة الجوال',
        );
        if (!verified) {
          biometricMessage = 'لم يتم التحقق من البصمة';
          return false;
        }
      }
      await _repository.setBiometricLoginEnabled(enabled);
      biometricEnabled = enabled;
      return true;
    } catch (_) {
      biometricMessage = 'تعذر حفظ إعداد البصمة';
      return false;
    } finally {
      biometricBusy = false;
      notifyListeners();
    }
  }

  /// ينقل المستخدم إلى لوحة التحكم بعد نجاح التحقق الحيوي على الجهاز المسجل.
  Future<bool> loginWithBiometrics() async {
    if (!biometricEnabled || biometricBusy || _androidId == null) return false;
    biometricBusy = true;
    biometricMessage = null;
    notifyListeners();
    try {
      final verified = await _biometricService.authenticate(
        reason: 'تحقق من هويتك للدخول إلى سوق الجملة',
      );
      if (!verified) return false;

      final user = await _repository.getUserForDevice(_androidId!);
      if (user == null) {
        status = AuthStatus.deviceBlocked;
        return false;
      }
      currentUser = user;
      status = AuthStatus.dashboard;
      return true;
    } catch (_) {
      biometricMessage = 'تعذر التحقق بالبصمة';
      return false;
    } finally {
      biometricBusy = false;
      notifyListeners();
    }
  }

  Future<bool> registerInstitution({
    required String name,
    required String latinName,
    required String currencyName,
    required String currencySymbol,
    String? phone,
    String? address,
    String? owner,
    List<int>? logoWebp,
  }) async {
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      await _repository.createInstitution(
        name: name,
        latinName: latinName,
        currencyName: currencyName,
        currencySymbol: currencySymbol,
        phone: phone,
        address: address,
        owner: owner,
        logoWebp: logoWebp,
      );
      currentInstitution = await _repository.getInstitution();
      status = AuthStatus.firstUserRegistration;
      return true;
    } catch (error) {
      errorMessage = error.toString().replaceFirst('Bad state: ', '');
      return false;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<bool> registerFirstUser({
    required String username,
    required String password,
    required PasswordType passwordType,
    required String job,
    required String fullName,
    String? phone,
    String? address,
    List<int>? photo,
  }) async {
    if (_androidId == null) return false;
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      final digest = await _passwordHasher.hash(password);
      currentUser = await _repository.createFirstUserWithDevice(
        username: username,
        password: digest,
        passwordType: passwordType.storageValue,
        job: job,
        fullName: fullName,
        phone: phone,
        address: address,
        photo: photo,
        androidId: _androidId!,
      );
      status = AuthStatus.dashboard;
      return true;
    } catch (error) {
      errorMessage = error.toString().replaceFirst('Bad state: ', '');
      return false;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<bool> login(String password) async {
    if (_androidId == null) return false;
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      final user = await _repository.getUserForDevice(_androidId!);
      if (user == null) {
        status = AuthStatus.deviceBlocked;
        return false;
      }
      final valid = await _passwordHasher.verify(
        password: password,
        encodedHash: user['password_hash'] as String,
        encodedSalt: user['password_salt'] as String,
      );
      if (!valid) return false;
      currentUser = user;
      status = AuthStatus.dashboard;
      return true;
    } catch (error) {
      errorMessage = error.toString();
      return false;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }


  /// يحفظ بيانات المستخدم الحالية دون المساس بكلمة المرور أو ربط الجهاز.
  Future<bool> updateCurrentUser({
    required String username,
    required String job,
    required String fullName,
    String? phone,
    String? address,
    List<int>? photo,
    String? password,
    PasswordType? passwordType,
  }) async {
    final userId = currentUser?['id'] as String?;
    if (userId == null || isBusy) return false;
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      final digest = password == null || password.isEmpty
          ? null
          : await _passwordHasher.hash(password);
      currentUser = await _repository.updateUser(
        id: userId,
        username: username,
        job: job,
        fullName: fullName,
        phone: phone,
        address: address,
        photo: photo,
        password: digest,
        passwordType: digest == null ? null : passwordType?.storageValue,
      );
      return true;
    } catch (error) {
      errorMessage = error.toString().replaceFirst('Bad state: ', '');
      return false;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  /// يحدّث بيانات المؤسسة الحالية ويُشعر الواجهات المرتبطة بها بالتغيير.
  void updateCurrentInstitution(Map<String, Object?> institution) {
    currentInstitution = institution;
    notifyListeners();
  }

  void logout() {
    errorMessage = null;
    status = AuthStatus.login;
    notifyListeners();
  }

  Future<void> retryInitialization() => initialize();
}
