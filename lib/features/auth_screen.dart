import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/sync_logic.dart';
import '../core/theme.dart';
import '../providers.dart';
import 'intro_screen.dart';

/// Masuk / daftar akun DompetKu (email & kata sandi).
///
/// Tampil sebagai layar awal (bisa "Lanjut tanpa akun"), atau dibuka dari
/// Profil — dalam hal itu layar ditutup setelah berhasil masuk.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.register = false});
  final bool register;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  late bool _register = widget.register;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  FirebaseAuth get _auth => FirebaseAuth.instance..setLanguageCode('id');

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      final email = _email.text.trim();
      if (_register) {
        final cred = await _auth.createUserWithEmailAndPassword(
            email: email, password: _password.text);
        await cred.user?.updateDisplayName(_name.text.trim());
        await cred.user?.reload();
      } else {
        await _auth.signInWithEmailAndPassword(
            email: email, password: _password.text);
      }
      if (navigator.canPop()) navigator.pop();
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = authErrorMessage(e.code));
    } catch (e) {
      if (mounted) setState(() => _error = 'Terjadi kesalahan: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    final messenger = ScaffoldMessenger.of(context);
    final controller = TextEditingController(text: _email.text.trim());
    final email = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Lupa kata sandi'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text(
              'Kami akan mengirim tautan untuk membuat kata sandi baru.'),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            keyboardType: TextInputType.emailAddress,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Email'),
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(dialog).pop(),
              child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.of(dialog).pop(controller.text.trim()),
            child: const Text('Kirim'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (email == null || email.isEmpty) return;
    try {
      await _auth.sendPasswordResetEmail(email: email);
      messenger.showSnackBar(SnackBar(
          content: Text('Jika $email terdaftar, tautan reset sudah dikirim. '
              'Periksa juga folder spam.')));
    } on FirebaseAuthException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(authErrorMessage(e.code))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return Scaffold(
      appBar: canPop ? AppBar() : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: AppLogo(size: 84)),
                      const SizedBox(height: 20),
                      Text(_register ? 'Buat akun' : 'Masuk ke DompetKu',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Text(
                          _register
                              ? 'Datamu tersimpan aman di akun dan bisa dibuka '
                                  'di perangkat lain.'
                              : 'Masuk untuk menyinkronkan datamu.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 13.5,
                              height: 1.4,
                              color: AppColors.textMuted)),
                      const SizedBox(height: 24),
                      if (_register) ...[
                        TextFormField(
                          controller: _name,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.name],
                          decoration: const InputDecoration(
                              labelText: 'Nama',
                              prefixIcon: Icon(Icons.person_outline)),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Isi namamu'
                              : (v.trim().length > 40
                                  ? 'Maksimal 40 karakter'
                                  : null),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        decoration: const InputDecoration(
                            labelText: 'Email',
                            prefixIcon: Icon(Icons.mail_outline)),
                        validator: (v) {
                          final t = v?.trim() ?? '';
                          if (t.isEmpty) return 'Isi email';
                          if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                              .hasMatch(t)) {
                            return 'Format email tidak valid';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        obscureText: !_showPassword,
                        textInputAction: TextInputAction.done,
                        autofillHints: [
                          _register
                              ? AutofillHints.newPassword
                              : AutofillHints.password
                        ],
                        onFieldSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'Kata sandi',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: _showPassword
                                ? 'Sembunyikan kata sandi'
                                : 'Tampilkan kata sandi',
                            icon: Icon(_showPassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined),
                            onPressed: () =>
                                setState(() => _showPassword = !_showPassword),
                          ),
                        ),
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'Isi kata sandi'
                            : (_register && v.length < 6
                                ? 'Minimal 6 karakter'
                                : null),
                      ),
                      if (!_register)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                              onPressed: _busy ? null : _forgotPassword,
                              child: const Text('Lupa kata sandi?')),
                        )
                      else
                        const SizedBox(height: 16),
                      if (_error != null) ...[
                        Text(_error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: AppColors.expense, fontSize: 13)),
                        const SizedBox(height: 12),
                      ],
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2.5, color: Colors.white))
                            : Text(_register ? 'Daftar' : 'Masuk'),
                      ),
                      const SizedBox(height: 12),
                      Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                                _register
                                    ? 'Sudah punya akun?'
                                    : 'Belum punya akun?',
                                style: TextStyle(color: AppColors.textMuted)),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => setState(() {
                                        _register = !_register;
                                        _error = null;
                                      }),
                              child: Text(_register ? 'Masuk' : 'Daftar'),
                            ),
                          ]),
                      if (!canPop) ...[
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => ref
                                  .read(settingsProvider.notifier)
                                  .setGuest(true),
                          child: Text('Lanjut tanpa akun',
                              style: TextStyle(color: AppColors.textMuted)),
                        ),
                        Text(
                            'Tanpa akun, data hanya tersimpan di perangkat ini. '
                            'Kamu bisa masuk kapan saja dari menu Profil.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 12, color: AppColors.textMuted)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
