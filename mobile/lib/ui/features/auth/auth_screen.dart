import 'package:flutter/material.dart';

import '../../core/birth_date_field.dart';
import '../../core/i18n.dart';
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
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  final _formKey = GlobalKey<FormState>();

  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  final _nomCtrl = TextEditingController();
  final _prenomCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _nomCtrl.dispose();
    _prenomCtrl.dispose();
    _dobCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final t = AppStrings.of(vm.lang);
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
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.asset(
                                    'assets/logo.png',
                                    width: 44,
                                    height: 44,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'CodeNum BJ',
                                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                                      ),
                                      Text(
                                        t.subtitle,
                                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                ),
                                StatusPill(isOnline: vm.serverOnline, lang: vm.lang),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Sélecteur "Langues" contenant Français & English
                            DropdownButtonFormField<String>(
                              initialValue: vm.lang,
                              decoration: InputDecoration(
                                labelText: t.languageLabel,
                                prefixIcon: const Icon(Icons.language),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                              ),
                              items: const [
                                DropdownMenuItem(value: 'fr', child: Text('Français')),
                                DropdownMenuItem(value: 'en', child: Text('English')),
                              ],
                              onChanged: (v) {
                                if (v != null) vm.setLang(v);
                              },
                            ),
                            const SizedBox(height: 16),

                            if (needsProfile) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppTheme.emerald.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  t.googleConnectedHint(vm.session!.user.email),
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                              const SizedBox(height: 14),
                            ] else ...[
                              SegmentedButton<bool>(
                                segments: [
                                  ButtonSegment(value: false, label: Text(t.login)),
                                  ButtonSegment(value: true, label: Text(t.register)),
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
                                      textCapitalization: TextCapitalization.words,
                                      decoration: InputDecoration(
                                        labelText: t.lastName,
                                        prefixIcon: const Icon(Icons.person_outline),
                                      ),
                                      validator: (v) =>
                                          (v == null || v.trim().isEmpty) ? t.requiredField : null,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextFormField(
                                      controller: _prenomCtrl,
                                      textCapitalization: TextCapitalization.words,
                                      decoration: InputDecoration(labelText: t.firstName),
                                      validator: (v) =>
                                          (v == null || v.trim().isEmpty) ? t.requiredField : null,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              BirthDateField(
                                value: _dobCtrl.text,
                                onChanged: (v) => setState(() => _dobCtrl.text = v),
                                lang: vm.lang,
                                label: t.birthDate,
                              ),
                              const SizedBox(height: 12),
                            ],

                            if (!needsProfile) ...[
                              TextFormField(
                                controller: _emailCtrl,
                                keyboardType: TextInputType.emailAddress,
                                decoration: InputDecoration(
                                  labelText: t.email,
                                  prefixIcon: const Icon(Icons.email_outlined),
                                ),
                                validator: (v) =>
                                    (v == null || !v.contains('@')) ? t.invalidEmail : null,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _passwordCtrl,
                                obscureText: _obscurePassword,
                                decoration: InputDecoration(
                                  labelText: t.password,
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  suffixIcon: IconButton(
                                    tooltip: _obscurePassword ? t.showPassword : t.hidePassword,
                                    onPressed: () => setState(() {
                                      _obscurePassword = !_obscurePassword;
                                    }),
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                  ),
                                ),
                                validator: (v) =>
                                    (v == null || v.length < 6) ? t.minChars : null,
                              ),
                              if (_isRegister) ...[
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _confirmPasswordCtrl,
                                  obscureText: _obscureConfirm,
                                  decoration: InputDecoration(
                                    labelText: t.confirmPassword,
                                    prefixIcon: const Icon(Icons.lock_outline),
                                    suffixIcon: IconButton(
                                      tooltip: _obscureConfirm ? t.showPassword : t.hidePassword,
                                      onPressed: () => setState(() {
                                        _obscureConfirm = !_obscureConfirm;
                                      }),
                                      icon: Icon(
                                        _obscureConfirm
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                    ),
                                  ),
                                  validator: (v) =>
                                      (v == null || v != _passwordCtrl.text)
                                          ? t.passwordMismatch
                                          : null,
                                ),
                              ],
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
                                          lang: vm.lang,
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
                                          ? t.continueBtn
                                          : (_isRegister ? t.createAccountBtn : t.signInBtn),
                                      style: const TextStyle(fontWeight: FontWeight.w600),
                                    ),
                            ),

                            if (!needsProfile && vm.serverOnline) ...[
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                child: Row(
                                  children: [
                                    const Expanded(child: Divider()),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 10),
                                      child: Text(t.orLabel, style: const TextStyle(fontSize: 12)),
                                    ),
                                    const Expanded(child: Divider()),
                                  ],
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: vm.loading ? null : () => vm.signInWithGoogle(),
                                icon: const Icon(Icons.g_mobiledata, size: 26),
                                label: Text(t.googleContinue),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ],

                            const SizedBox(height: 14),
                            Text(
                              t.authDisclaimer,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 11, color: Colors.grey),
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
