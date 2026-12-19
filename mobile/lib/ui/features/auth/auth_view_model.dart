import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/models/app_models.dart';
import '../../../data/repositories/auth_repository.dart';

class AuthViewModel extends ChangeNotifier {
  AuthViewModel({required AuthRepository repository}) : _repository = repository;

  static const _langPrefKey = 'codenumbj_lang_v1';

  final AuthRepository _repository;

  AuthSession? _session;
  AuthSession? get session => _session;

  bool _initializing = true;
  bool get initializing => _initializing;

  bool _loading = false;
  bool get loading => _loading;

  bool _serverOnline = false;
  bool get serverOnline => _serverOnline;

  String _lang = 'fr';
  String get lang => _lang;

  String? _error;
  String? get error => _error;

  Future<void> init() async {
    _initializing = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedLang = prefs.getString(_langPrefKey);
      if (savedLang == 'en' || savedLang == 'fr') {
        _lang = savedLang!;
      }
      _session = await _repository.restoreSession();
      if (_session != null &&
          (_session!.user.lang == 'en' || _session!.user.lang == 'fr')) {
        _lang = _session!.user.lang;
      }
      _serverOnline = await _repository.checkServerOnline();
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  Future<void> setLang(String nextLang) async {
    final normalized = nextLang == 'en' ? 'en' : 'fr';
    if (_lang == normalized) return;
    _lang = normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_langPrefKey, normalized);
    notifyListeners();

    final current = _session;
    if (current != null && current.user.profileComplete) {
      try {
        _session = await _repository.updateProfile(
          current: current,
          nom: current.user.nom,
          prenom: current.user.prenom,
          dateNaissance: current.user.dateNaissance,
          lang: normalized,
        );
        notifyListeners();
      } catch (_) {}
    }
  }

  Future<void> refreshServerStatus() async {
    final next = await _repository.checkServerOnline();
    if (_serverOnline != next) {
      _serverOnline = next;
      notifyListeners();
    }
  }

  void setServerOnline(bool value) {
    if (_serverOnline != value) {
      _serverOnline = value;
      notifyListeners();
    }
  }

  Future<void> login(String email, String password) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _session = await _repository.login(email: email, password: password);
      if (_session != null) {
        _lang = _session!.user.lang == 'en' ? 'en' : _lang;
      }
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
        lang: _lang,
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
      _session = await _repository.signInWithGoogle(lang: _lang);
      if (_session != null &&
          (_session!.user.lang == 'en' || _session!.user.lang == 'fr')) {
        _lang = _session!.user.lang;
      }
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
    String? lang,
  }) async {
    final current = _session;
    if (current == null) return;
    final targetLang = lang ?? _lang;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _session = await _repository.updateProfile(
        current: current,
        nom: nom,
        prenom: prenom,
        dateNaissance: dateNaissance,
        lang: targetLang,
      );
      _lang = targetLang;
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
