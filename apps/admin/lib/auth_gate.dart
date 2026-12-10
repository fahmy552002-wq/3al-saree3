import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

const _gold = Color(0xFFFFC928), _ink = Color(0xFF101010);
class AuthGate extends StatefulWidget {
  final Widget child;
  const AuthGate({super.key, required this.child});
  @override
  State<AuthGate> createState() => _AuthGateState();
}
class _AuthGateState extends State<AuthGate> {
  final _auth = FirebaseAuth.instance;
  final _email = TextEditingController(), _password = TextEditingController();
  bool _busy = false, _authorized = false;
  String? _error;
  @override
  void dispose() { _email.dispose(); _password.dispose(); super.dispose(); }

  Future<void> _login() async {
    final email = _email.text.trim(), password = _password.text;
    if (!email.contains('@') || password.isEmpty) { setState(() => _error = 'اكتب الإيميل وكلمة المرور بشكل صحيح.'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      final credential = await _auth.signInWithEmailAndPassword(email: email, password: password);
      final token = await credential.user!.getIdTokenResult(true);
      if (token.claims?['role'] != 'admin') {
        await _auth.signOut();
        throw Exception('هذا الحساب ليس لديه صلاحية مدير.');
      }
      if (mounted) setState(() { _authorized = true; _busy = false; });
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() { _busy = false; _error = e.code == 'invalid-credential' || e.code == 'user-not-found' || e.code == 'wrong-password' ? 'الإيميل أو كلمة المرور غير صحيحة.' : (e.message ?? e.code); });
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = e.toString().replaceFirst('Exception: ', ''); });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_authorized) return widget.child;
    return Directionality(textDirection: TextDirection.rtl, child: Scaffold(backgroundColor: _ink,
      body: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.admin_panel_settings, color: _gold, size: 68),
          const SizedBox(height: 18),
          const Text('دخول الإدارة', textAlign: TextAlign.center, style: TextStyle(color: _gold, fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 24),
          TextField(controller: _email, keyboardType: TextInputType.emailAddress, textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'البريد الإلكتروني', prefixIcon: Icon(Icons.email))),
          const SizedBox(height: 12),
          TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور', prefixIcon: Icon(Icons.lock))),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
          const SizedBox(height: 18),
          FilledButton(onPressed: _busy ? null : _login, style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: _ink, padding: const EdgeInsets.all(16)),
            child: _busy ? const CircularProgressIndicator(color: _ink) : const Text('تسجيل الدخول')),
        ]))))));
  }
}
