import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_models.dart';

/// Stockage et authentification locale hors ligne via SharedPreferences + SHA-256 salé.
class OfflineAuthService {
  static const _sessionKey = 'codenumbj_session_v1';
  static const _usersKey = 'codenumbj_local_users_v1';

  String _hash(String salt, String password) {
    final bytes = utf8.encode('$salt:$password');
    return sha256.convert(bytes).toString();
  }

  Future<AuthSession?> loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_sessionKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return AuthSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSession(AuthSession? session) async {
    final prefs = await SharedPreferences.getInstance();
    if (session == null) {
      await prefs.remove(_sessionKey);
    } else {
      await prefs.setString(_sessionKey, jsonEncode(session.toJson()));
    }
  }

  Future<List<Map<String, dynamic>>> _loadUsers() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_usersKey);
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List<dynamic>)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<void> cacheUserCredentials({
    required UserProfile user,
    String? password,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final users = await _loadUsers();
    final email = user.email.trim().toLowerCase();
    final idx = users.indexWhere((u) => u['email'] == email);
    final salt = idx >= 0
        ? (users[idx]['salt'] as String)
        : List.generate(12, (_) => Random().nextInt(36).toRadixString(36)).join();
    final pwHash = password != null
        ? _hash(salt, password)
        : (idx >= 0 ? (users[idx]['passwordHash'] ?? '') as String : '');

    final record = {
      'id': user.id,
      'email': email,
      'nom': user.nom,
      'prenom': user.prenom,
      'date_naissance': user.dateNaissance,
      'auth_provider': user.authProvider,
      'lang': user.lang,
      'pending_sync': user.pendingSync,
      'salt': salt,
      'passwordHash': pwHash,
    };
    if (idx >= 0) {
      users[idx] = record;
    } else {
      users.add(record);
    }
    await prefs.setString(_usersKey, jsonEncode(users));
  }

  Future<AuthSession> registerOffline({
    required String email,
    required String password,
    required String nom,
    required String prenom,
    required String dateNaissance,
    String lang = 'fr',
  }) async {
    final emailClean = email.trim().toLowerCase();
    if (!emailClean.contains('@')) {
      throw Exception(lang == 'en' ? 'Invalid email address.' : 'Adresse email invalide.');
    }
    if (password.length < 6) {
      throw Exception(
        lang == 'en'
            ? 'Password must contain at least 6 characters.'
            : 'Le mot de passe doit contenir au moins 6 caractères.',
      );
    }
    if (nom.trim().isEmpty || prenom.trim().isEmpty || dateNaissance.isEmpty) {
      throw Exception(
        lang == 'en'
            ? 'Last name, first name and date of birth are required.'
            : 'Nom, prénom et date de naissance sont obligatoires.',
      );
    }

    final users = await _loadUsers();
    if (users.any((u) => u['email'] == emailClean)) {
      throw Exception(
        lang == 'en'
            ? 'A local account already exists with this email.'
            : 'Un compte local existe déjà avec cet email.',
      );
    }

    final user = UserProfile(
      id: 'local-${DateTime.now().millisecondsSinceEpoch}',
      email: emailClean,
      nom: nom.trim(),
      prenom: prenom.trim(),
      dateNaissance: dateNaissance,
      authProvider: 'offline-local',
      profileComplete: true,
      lang: lang == 'en' ? 'en' : 'fr',
      pendingSync: true,
    );
    await cacheUserCredentials(user: user, password: password);
    final session = AuthSession(token: 'offline-${user.id}', user: user);
    await saveSession(session);
    return session;
  }

  Future<AuthSession> loginOffline({
    required String email,
    required String password,
  }) async {
    final emailClean = email.trim().toLowerCase();
    final users = await _loadUsers();
    final found = users.cast<Map<String, dynamic>?>().firstWhere(
          (u) => u?['email'] == emailClean,
          orElse: () => null,
        );
    if (found == null || (found['passwordHash'] ?? '').toString().isEmpty) {
      throw Exception('Compte introuvable hors ligne. Créez un compte ou reconnectez-vous.');
    }
    final expected = _hash(found['salt'] as String, password);
    if (expected != found['passwordHash']) {
      throw Exception('Email ou mot de passe incorrect.');
    }
    final user = UserProfile.fromJson(found);
    final session = AuthSession(token: 'offline-${user.id}', user: user);
    await saveSession(session);
    return session;
  }
}
