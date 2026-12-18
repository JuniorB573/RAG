import 'dart:async';
import 'dart:io';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_models.dart';
import '../services/api_service.dart';
import '../services/offline_auth_service.dart';

class AuthRepository {
  AuthRepository({
    required ApiService api,
    required OfflineAuthService offlineAuth,
  })  : _api = api,
        _offlineAuth = offlineAuth;

  final ApiService _api;
  final OfflineAuthService _offlineAuth;
  static const _apiUrlKey = 'codenumbj_api_url';

  Future<String> loadApiUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_apiUrlKey);
    if (saved != null && saved.isNotEmpty) {
      _api.setBaseUrl(saved);
      return saved;
    }
    return _api.baseUrl;
  }

  Future<void> saveApiUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_apiUrlKey, url.trim());
    _api.setBaseUrl(url);
  }

  Future<AuthSession?> restoreSession() => _offlineAuth.loadSession();

  Future<void> logout() => _offlineAuth.saveSession(null);

  Future<bool> checkServerOnline() => _api.isReachable();

  Future<AuthSession> register({
    required String email,
    required String password,
    required String nom,
    required String prenom,
    required String dateNaissance,
  }) async {
    try {
      final session = await _api.register(
        email: email,
        password: password,
        nom: nom,
        prenom: prenom,
        dateNaissance: dateNaissance,
      );
      await _offlineAuth.cacheUserCredentials(user: session.user, password: password);
      await _offlineAuth.saveSession(session);
      return session;
    } on SocketException {
      return _offlineAuth.registerOffline(
        email: email,
        password: password,
        nom: nom,
        prenom: prenom,
        dateNaissance: dateNaissance,
      );
    } on TimeoutException {
      return _offlineAuth.registerOffline(
        email: email,
        password: password,
        nom: nom,
        prenom: prenom,
        dateNaissance: dateNaissance,
      );
    }
  }

  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    try {
      final session = await _api.login(email: email, password: password);
      await _offlineAuth.cacheUserCredentials(user: session.user, password: password);
      await _offlineAuth.saveSession(session);
      return session;
    } on SocketException {
      return _offlineAuth.loginOffline(email: email, password: password);
    } on TimeoutException {
      return _offlineAuth.loginOffline(email: email, password: password);
    }
  }

  Future<AuthSession> signInWithGoogle() async {
    final googleSignIn = GoogleSignIn(scopes: ['email', 'profile']);
    final account = await googleSignIn.signIn();
    if (account == null) {
      throw Exception('Connexion Google annulée.');
    }
    final auth = await account.authentication;
    final idToken = auth.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw Exception(
        "Impossible d'obtenir le jeton Google (idToken). Vérifiez le Client ID OAuth dans Google Cloud Console.",
      );
    }

    final nameParts = (account.displayName ?? '').trim().split(RegExp(r'\s+'));
    final prenom = nameParts.isNotEmpty ? nameParts.first : '';
    final nom = nameParts.length > 1 ? nameParts.sublist(1).join(' ') : '';

    final session = await _api.googleLogin(
      idToken: idToken,
      nom: nom.isNotEmpty ? nom : null,
      prenom: prenom.isNotEmpty ? prenom : null,
    );
    await _offlineAuth.cacheUserCredentials(user: session.user);
    await _offlineAuth.saveSession(session);
    return session;
  }

  Future<AuthSession> updateProfile({
    required AuthSession current,
    required String nom,
    required String prenom,
    required String dateNaissance,
  }) async {
    try {
      final updated = await _api.updateProfile(
        token: current.token,
        nom: nom,
        prenom: prenom,
        dateNaissance: dateNaissance,
      );
      final next = AuthSession(token: current.token, user: updated);
      await _offlineAuth.cacheUserCredentials(user: updated);
      await _offlineAuth.saveSession(next);
      return next;
    } catch (e) {
      if (e is SocketException || e is TimeoutException || current.token.startsWith('offline-')) {
        final updated = UserProfile(
          id: current.user.id,
          email: current.user.email,
          nom: nom.trim(),
          prenom: prenom.trim(),
          dateNaissance: dateNaissance,
          authProvider: current.user.authProvider,
          profileComplete: true,
          pendingSync: true,
        );
        final next = AuthSession(token: current.token, user: updated);
        await _offlineAuth.cacheUserCredentials(user: updated);
        await _offlineAuth.saveSession(next);
        return next;
      }
      rethrow;
    }
  }
}
