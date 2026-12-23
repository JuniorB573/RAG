enum ProviderMode { auto, online, offline }

class UserProfile {
  const UserProfile({
    required this.id,
    required this.email,
    required this.nom,
    required this.prenom,
    required this.dateNaissance,
    required this.authProvider,
    required this.profileComplete,
    this.lang = 'fr',
    this.pendingSync = false,
  });

  final String id;
  final String email;
  final String nom;
  final String prenom;
  final String dateNaissance;
  final String authProvider;
  final bool profileComplete;
  final String lang;
  final bool pendingSync;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final nom = (json['nom'] ?? '').toString();
    final prenom = (json['prenom'] ?? '').toString();
    final dob = (json['date_naissance'] ?? '').toString();
    final rawLang = (json['lang'] ?? 'fr').toString().toLowerCase();
    return UserProfile(
      id: (json['id'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      nom: nom,
      prenom: prenom,
      dateNaissance: dob,
      authProvider: (json['auth_provider'] ?? 'local').toString(),
      profileComplete: json['profile_complete'] == true ||
          (nom.isNotEmpty && prenom.isNotEmpty && dob.isNotEmpty),
      lang: rawLang == 'en' ? 'en' : 'fr',
      pendingSync: json['pending_sync'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'nom': nom,
        'prenom': prenom,
        'date_naissance': dateNaissance,
        'auth_provider': authProvider,
        'profile_complete': profileComplete,
        'lang': lang,
        'pending_sync': pendingSync,
      };
}

class AuthSession {
  const AuthSession({required this.token, required this.user});

  final String token;
  final UserProfile user;

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
        token: (json['token'] ?? '').toString(),
        user: UserProfile.fromJson(json['user'] as Map<String, dynamic>),
      );

  Map<String, dynamic> toJson() => {
        'token': token,
        'user': user.toJson(),
      };
}

class SourceItem {
  const SourceItem({
    required this.label,
    required this.loi,
    required this.text,
    this.article,
    this.ctx = '',
    this.score,
    this.isCrossRef = false,
  });

  final String label;
  final String loi;
  final String? article;
  final String ctx;
  final double? score;
  final String text;
  final bool isCrossRef;

  factory SourceItem.fromJson(Map<String, dynamic> json) => SourceItem(
        label: (json['label'] ?? '').toString(),
        loi: (json['loi'] ?? '').toString(),
        article: json['article']?.toString(),
        ctx: (json['ctx'] ?? '').toString(),
        score: json['score'] is num ? (json['score'] as num).toDouble() : null,
        text: (json['text'] ?? '').toString(),
        isCrossRef: json['is_cross_ref'] == true,
      );

  Map<String, dynamic> toJson() => {
        'label': label,
        'loi': loi,
        'article': article,
        'ctx': ctx,
        'score': score,
        'text': text,
        'is_cross_ref': isCrossRef,
      };
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    this.createdAt,
    this.feedback,
    this.sources = const [],
    this.imageBase64,
    this.images = const [],
    this.provider,
    this.model,
    this.latencyS,
    this.refused = false,
  });

  final String id;
  final String role;
  final String content;
  final int? createdAt;
  final String? feedback; // 'up' | 'down' | null
  final List<SourceItem> sources;
  final String? imageBase64;
  final List<String> images;
  final String? provider;
  final String? model;
  final double? latencyS;
  final bool refused;

  List<String> get allImages =>
      images.isNotEmpty ? images : (imageBase64 != null && imageBase64!.isNotEmpty ? [imageBase64!] : const []);

  ChatMessage copyWith({
    String? content,
    int? createdAt,
    String? feedback,
    bool clearFeedback = false,
    List<SourceItem>? sources,
    String? imageBase64,
    List<String>? images,
    String? provider,
    String? model,
    double? latencyS,
    bool? refused,
  }) {
    return ChatMessage(
      id: id,
      role: role,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      feedback: clearFeedback ? null : (feedback ?? this.feedback),
      sources: sources ?? this.sources,
      imageBase64: imageBase64 ?? this.imageBase64,
      images: images ?? this.images,
      provider: provider ?? this.provider,
      model: model ?? this.model,
      latencyS: latencyS ?? this.latencyS,
      refused: refused ?? this.refused,
    );
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: (json['id'] ?? '').toString(),
        role: (json['role'] ?? 'user').toString(),
        content: (json['content'] ?? '').toString(),
        createdAt: json['createdAt'] is num ? (json['createdAt'] as num).toInt() : null,
        feedback: json['feedback']?.toString(),
        sources: (json['sources'] as List<dynamic>? ?? [])
            .map((e) => SourceItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        imageBase64: json['image_base64']?.toString(),
        images: (json['images'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .where((s) => s.isNotEmpty)
            .toList(),
        provider: json['provider']?.toString(),
        model: json['model']?.toString(),
        latencyS: json['latency_s'] is num
            ? (json['latency_s'] as num).toDouble()
            : null,
        refused: json['refused'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role,
        'content': content,
        if (createdAt != null) 'createdAt': createdAt,
        if (feedback != null) 'feedback': feedback,
        'sources': sources.map((s) => s.toJson()).toList(),
        'image_base64': imageBase64,
        if (images.isNotEmpty) 'images': images,
        'provider': provider,
        'model': model,
        'latency_s': latencyS,
        'refused': refused,
      };
}

class ChatResponsePayload {
  const ChatResponsePayload({
    required this.answer,
    required this.sources,
    required this.refused,
    this.provider,
    this.model,
    this.latencyS = 0.0,
  });

  final String answer;
  final List<SourceItem> sources;
  final bool refused;
  final String? provider;
  final String? model;
  final double latencyS;
}

class ConversationThread {
  const ConversationThread({
    required this.id,
    required this.title,
    required this.updatedAt,
    required this.messages,
    this.pinned = false,
  });

  final String id;
  final String title;
  final int updatedAt;
  final List<ChatMessage> messages;
  final bool pinned;

  ConversationThread copyWith({
    String? title,
    int? updatedAt,
    List<ChatMessage>? messages,
    bool? pinned,
  }) =>
      ConversationThread(
        id: id,
        title: title ?? this.title,
        updatedAt: updatedAt ?? this.updatedAt,
        messages: messages ?? this.messages,
        pinned: pinned ?? this.pinned,
      );

  factory ConversationThread.fromJson(Map<String, dynamic> json) =>
      ConversationThread(
        id: (json['id'] ?? '').toString(),
        title: (json['title'] ?? 'Discussion').toString(),
        updatedAt: (json['updatedAt'] is num)
            ? (json['updatedAt'] as num).toInt()
            : 0,
        pinned: json['pinned'] == true,
        messages: (json['messages'] as List<dynamic>? ?? [])
            .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'updatedAt': updatedAt,
        'pinned': pinned,
        'messages': messages.map((m) => m.toJson()).toList(),
      };
}
