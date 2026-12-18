import 'package:flutter/material.dart';

import '../../../data/models/app_models.dart';
import '../../../data/repositories/auth_repository.dart';

class AuthViewModel extends ChangeNotifier {
  AuthViewModel({required AuthRepository repository}) : _repository = repository;

  final AuthRepository _repository;

  AuthSession? _session;
  AuthSession? get session => _session;

  bool _initializing = true;
  bool get initializing => _initializing;

  bool _loading = false;
  bool get loading => _loading;

  bool _serverOnline = false;
  bool get serverOnline => _serverOnline;

  String? _error;
  String? get error => _error;

  String _apiUrl = 'http://10.0.2.2:8000';
  String get apiUrl => _apiUrl;

  Future<void> init() async {
    _initializing = true;
    notifyListeners();
    try {
      _apiUrl = await _repository.loadApiUrl();
      _session = await _repository.restoreSession();
      _serverOnline = await _repository.checkServerOnline();
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  Future<void> refreshServerStatus() async {
    _serverOnline = await _repository.checkServerOnline();
    notifyListeners();
  }

  Future<void> setApiUrl(String url) async {
    await _repository.saveApiUrl(url);
    _apiUrl = url.trim();
    _serverOnline = await _repository.checkServerOnline();
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _session = await _repository.login(email: email, password: password);
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> register({
    required String email,
    required String password,
    required String nom,
    required String prenom,
    required String dateNaissance,
  }) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _session = await _repository.register(
        email: email,
        password: password,
        nom: nom,
        prenom: prenom,
        dateNaissance: dateNaissance,
      );
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> signInWithGoogle() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _session = await _repository.signInWithGoogle();
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> completeOrUpdateProfile({
    required String nom,
    required String prenom,
    required String dateNaissance,
  }) async {
    final current = _session;
    if (current == null) return;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _session = await _repository.updateProfile(
        current: current,
        nom: nom,
        prenom: prenom,
        dateNaissance: dateNaissance,
      );
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    await _repository.logout();
    _session = null;
    _error = null;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}
