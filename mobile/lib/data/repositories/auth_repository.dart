import 'dart:async';

import 'package:google_sign_in/google_sign_in.dart';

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

  static const _googleWebClientId =
      '985143130148-pctbrm5lqejdk5044i70u28jb1le9orv.apps.googleusercontent.com';

  Future<AuthSession?> restoreSession() => _offlineAuth.loadSession();

  Future<void> logout() => _offlineAuth.saveSession(null);

  Future<bool> checkServerOnline() => _api.isReachable();

  Future<AuthSession> register({
    required String email,
    required String password,
    required String nom,
    required String prenom,
    required String dateNaissance,
    String lang = 'fr',
  }) async {
    final session = await _api.register(
      email: email,
      password: password,
      nom: nom,
      prenom: prenom,
      dateNaissance: dateNaissance,
      lang: lang,
    );
    await _offlineAuth.saveSession(session);
    return session;
  }

  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    final session = await _api.login(email: email, password: password);
    await _offlineAuth.saveSession(session);
    return session;
  }

  Future<AuthSession> signInWithGoogle({String lang = 'fr'}) async {
    final googleSignIn = GoogleSignIn(
      scopes: const ['email', 'profile'],
      serverClientId: _googleWebClientId,
    );
    final account = await googleSignIn.signIn();
    if (account == null) {
      throw Exception(lang == 'en' ? 'Google sign-in cancelled.' : 'Connexion Google annulée.');
    }
    final auth = await account.authentication;
    final idToken = auth.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw Exception(
        lang == 'en'
            ? 'Unable to obtain Google ID token. Check OAuth SHA-1 and Web Client ID in Google Cloud Console.'
            : "Impossible d'obtenir le jeton Google (idToken). Vérifiez le SHA-1 Android et le Client ID Web dans Google Cloud Console.",
      );
    }

    final nameParts = (account.displayName ?? '').trim().split(RegExp(r'\s+'));
    final prenom = nameParts.isNotEmpty ? nameParts.first : '';
    final nom = nameParts.length > 1 ? nameParts.sublist(1).join(' ') : '';

    final session = await _api.googleLogin(
      idToken: idToken,
      nom: nom.isNotEmpty ? nom : null,
      prenom: prenom.isNotEmpty ? prenom : null,
      lang: lang,
    );
    await _offlineAuth.saveSession(session);
    return session;
  }

  Future<AuthSession> updateProfile({
    required AuthSession current,
    required String nom,
    required String prenom,
    required String dateNaissance,
    String? lang,
  }) async {
    final effectiveLang = lang ?? current.user.lang;
    final updated = await _api.updateProfile(
      token: current.token,
      nom: nom,
      prenom: prenom,
      dateNaissance: dateNaissance,
      lang: effectiveLang,
    );
    final next = AuthSession(token: current.token, user: updated);
    await _offlineAuth.saveSession(next);
    return next;
  }
}
