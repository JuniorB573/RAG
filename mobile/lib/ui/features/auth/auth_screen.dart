import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'auth_view_model.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.viewModel});

  final AuthViewModel viewModel;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isRegister = false;
  final _formKey = GlobalKey<FormState>();

  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nomCtrl = TextEditingController();
  final _prenomCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nomCtrl.dispose();
    _prenomCtrl.dispose();
    _dobCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 22, 1, 1),
      firstDate: DateTime(1920),
      lastDate: now,
    );
    if (picked != null) {
      _dobCtrl.text =
          '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    }
  }

  Future<void> _openApiConfigDialog() async {
    final ctrl = TextEditingController(text: widget.viewModel.apiUrl);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Serveur API CodeNum BJ'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'URL FastAPI (ex: http://10.0.2.2:8000 ou URL Render)',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(
            onPressed: () async {
              await widget.viewModel.setApiUrl(ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Tester & Enregistrer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final needsProfile = vm.session != null && !vm.session!.user.profileComplete;

        if (needsProfile && _nomCtrl.text.isEmpty && _prenomCtrl.text.isEmpty) {
          _nomCtrl.text = vm.session!.user.nom;
          _prenomCtrl.text = vm.session!.user.prenom;
          _dobCtrl.text = vm.session!.user.dateNaissance;
        }

        return Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: AppTheme.emerald.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: AppTheme.gold.withValues(alpha: 0.45),
                                    ),
                                  ),
                                  child: const Icon(Icons.balance, color: AppTheme.gold),
                                ),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'CodeNum BJ',
                                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                                      ),
                                      Text(
                                        'Lois numériques & Code pénal',
                                        style: TextStyle(fontSize: 12, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                ),
                                ActionChip(
                                  avatar: Icon(
                                    vm.serverOnline ? Icons.wifi : Icons.wifi_off,
                                    size: 16,
                                    color: vm.serverOnline ? Colors.greenAccent : Colors.amber,
                                  ),
                                  label: Text(
                                    vm.serverOnline ? 'En ligne' : 'Hors ligne',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  onPressed: _openApiConfigDialog,
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),

                            if (needsProfile) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppTheme.emerald.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  'Compte Google connecté (${vm.session!.user.email}). Complétez vos informations pour continuer :',
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                              const SizedBox(height: 14),
                            ] else ...[
                              SegmentedButton<bool>(
                                segments: const [
                                  ButtonSegment(value: false, label: Text('Connexion')),
                                  ButtonSegment(value: true, label: Text('Inscription')),
                                ],
                                selected: {_isRegister},
                                onSelectionChanged: (s) {
                                  setState(() => _isRegister = s.first);
                                  vm.clearError();
                                },
                              ),
                              const SizedBox(height: 18),
                            ],

                            if (_isRegister || needsProfile) ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: _nomCtrl,
                                      decoration: const InputDecoration(
                                        labelText: 'Nom',
                                        prefixIcon: Icon(Icons.person_outline),
                                      ),
                                      validator: (v) =>
                                          (v == null || v.trim().isEmpty) ? 'Obligatoire' : null,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextFormField(
                                      controller: _prenomCtrl,
                                      decoration: const InputDecoration(labelText: 'Prénom'),
                                      validator: (v) =>
                                          (v == null || v.trim().isEmpty) ? 'Obligatoire' : null,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _dobCtrl,
                                readOnly: true,
                                onTap: _pickBirthDate,
                                decoration: const InputDecoration(
                                  labelText: 'Date de naissance (AAAA-MM-JJ)',
                                  prefixIcon: Icon(Icons.calendar_today_outlined),
                                ),
                                validator: (v) =>
                                    (v == null || v.trim().isEmpty) ? 'Date requise' : null,
                              ),
                              const SizedBox(height: 12),
                            ],

                            if (!needsProfile) ...[
                              TextFormField(
                                controller: _emailCtrl,
                                keyboardType: TextInputType.emailAddress,
                                decoration: const InputDecoration(
                                  labelText: 'Adresse email',
                                  prefixIcon: Icon(Icons.email_outlined),
                                ),
                                validator: (v) => (v == null || !v.contains('@'))
                                    ? 'Email invalide'
                                    : null,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _passwordCtrl,
                                obscureText: true,
                                decoration: const InputDecoration(
                                  labelText: 'Mot de passe',
                                  prefixIcon: Icon(Icons.lock_outline),
                                ),
                                validator: (v) => (v == null || v.length < 6)
                                    ? '6 caractères minimum'
                                    : null,
                              ),
                            ],

                            if (vm.error != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.red.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  vm.error!,
                                  style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                                ),
                              ),
                            ],

                            const SizedBox(height: 18),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTheme.emerald,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: vm.loading
                                  ? null
                                  : () async {
                                      if (!_formKey.currentState!.validate()) return;
                                      if (needsProfile) {
                                        await vm.completeOrUpdateProfile(
                                          nom: _nomCtrl.text,
                                          prenom: _prenomCtrl.text,
                                          dateNaissance: _dobCtrl.text,
                                        );
                                      } else if (_isRegister) {
                                        await vm.register(
                                          email: _emailCtrl.text,
                                          password: _passwordCtrl.text,
                                          nom: _nomCtrl.text,
                                          prenom: _prenomCtrl.text,
                                          dateNaissance: _dobCtrl.text,
                                        );
                                      } else {
                                        await vm.login(_emailCtrl.text, _passwordCtrl.text);
                                      }
                                    },
                              child: vm.loading
                                  ? const SizedBox(
                                      height: 18,
                                      width: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : Text(
                                      needsProfile
                                          ? "Accéder à l'assistant"
                                          : (_isRegister ? 'Créer mon compte' : 'Se connecter'),
                                      style: const TextStyle(fontWeight: FontWeight.w600),
                                    ),
                            ),

                            if (!needsProfile) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 14),
                                child: Row(
                                  children: [
                                    Expanded(child: Divider()),
                                    Padding(
                                      padding: EdgeInsets.symmetric(horizontal: 10),
                                      child: Text('ou', style: TextStyle(fontSize: 12)),
                                    ),
                                    Expanded(child: Divider()),
                                  ],
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: (vm.loading || !vm.serverOnline)
                                    ? null
                                    : () => vm.signInWithGoogle(),
                                icon: const Icon(Icons.g_mobiledata, size: 26),
                                label: Text(
                                  vm.serverOnline
                                      ? 'Continuer avec Google'
                                      : 'Google (nécessite connexion serveur)',
                                ),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ],

                            const SizedBox(height: 14),
                            const Text(
                              'Fonctionne en ligne (IA Gemini/Ollama) et 100 % hors ligne sur votre téléphone grâce à la base juridique embarquée.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 11, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
