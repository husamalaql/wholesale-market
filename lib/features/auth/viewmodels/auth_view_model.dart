import 'package:flutter/foundation.dart';

import '../data/auth_repository.dart';
import '../models/auth_models.dart';
import '../services/android_device_service.dart';
import '../services/password_hasher.dart';

/// ينسق حالة التسجيل والدخول ويربط المستخدم بالجهاز الحالي.
class AuthViewModel extends ChangeNotifier {
  AuthViewModel({
    AuthRepository? repository,
    AndroidDeviceService deviceService = const AndroidDeviceService(),
    PasswordHasher? passwordHasher,
  })  : _repository = repository ?? AuthRepository(),
        _deviceService = deviceService,
        _passwordHasher = passwordHasher ?? PasswordHasher();

  final AuthRepository _repository;
  final AndroidDeviceService _deviceService;
  final PasswordHasher _passwordHasher;

  AuthStatus status = AuthStatus.loading;
  bool isBusy = false;
  String? errorMessage;
  String? _androidId;
  Map<String, Object?>? currentUser;

  PasswordType get passwordType => PasswordType.fromStorage(
        currentUser?['password_type'] as String?,
      );

  Future<void> initialize() async {
    try {
      _androidId = await _deviceService.readAndroidId();
      final institution = await _repository.getInstitution();
      if (institution == null) {
        status = AuthStatus.institutionRegistration;
      } else if (!await _repository.hasUsers()) {
        status = AuthStatus.firstUserRegistration;
      } else {
        final registeredUser = await _repository.getUserForDevice(_androidId!);
        if (registeredUser != null) {
          currentUser = registeredUser;
          status = AuthStatus.login;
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

  Future<bool> registerInstitution({
    required String name,
    required String latinName,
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
        phone: phone,
        address: address,
        owner: owner,
        logoWebp: logoWebp,
      );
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

  void logout() {
    errorMessage = null;
    status = AuthStatus.login;
    notifyListeners();
  }

  Future<void> retryInitialization() => initialize();
}
