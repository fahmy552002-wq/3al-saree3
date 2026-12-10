import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:cloud_functions/cloud_functions.dart';

const _gold = Color(0xFFFFC928);
const _ink = Color(0xFF101010);
const String appType = 'customer';
const String appLabel = 'العميل';

class AuthGate extends StatefulWidget {
  final Widget child;
  const AuthGate({super.key, required this.child});
  @override
  State<AuthGate> createState() => _AuthGateState();
}
class _AuthGateState extends State<AuthGate> {
  final _auth = FirebaseAuth.instance;
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _name = TextEditingController();
  bool _register = true;
  bool _busy = false, _authorized = false, _pending = false;
  String? _error;
  @override
  void dispose() { _phone.dispose(); _password.dispose(); _confirm.dispose(); _name.dispose(); super.dispose(); }

  String? _phoneE164() {
    var p = _phone.text.replaceAll(RegExp(r'[^0-9+]'), '');
    if (p.startsWith('00')) p = '+${p.substring(2)}';
    if (p.startsWith('0')) p = '+20${p.substring(1)}';
    if (RegExp(r'^[0-9]+$').hasMatch(p)) p = '+$p';
    return RegExp(r'^\+[1-9][0-9]{8,14}$').hasMatch(p) ? p : null;
  }
  String _email(String p) => '${p.substring(1)}@login.alsaree3.invalid';

  Future<void> _submit() async {
    final phone = _phoneE164(), pass = _password.text;
    if (phone == null) { setState(() => _error = 'اكتب رقم موبايل صحيح، مثال +2010xxxxxxxx'); return; }
    if (pass.length < 8) { setState(() => _error = 'كلمة المرور لازم تكون 8 أحرف على الأقل'); return; }
    if (_register) {
      if (_name.text.trim().length < 2) { setState(() => _error = 'اكتب اسم المستخدم'); return; }
      if (_confirm.text != pass) { setState(() => _error = 'تأكيد كلمة المرور غير مطابق'); return; }
    }
    setState(() { _busy = true; _error = null; });
    try {
      final mail = _email(phone);
      UserCredential result;
      if (_register) {
        result = await _auth.createUserWithEmailAndPassword(email: mail, password: pass);
        await FirebaseDatabase.instance.ref('users/${result.user!.uid}').set({
          'displayName': _name.text.trim(),
          'appType': appType,
          'phoneNumber': phone,
          'createdAt': ServerValue.timestamp,
          'updatedAt': ServerValue.timestamp,
        });
        await result.user!.getIdToken(true);
      } else {
        result = await _auth.signInWithEmailAndPassword(email: mail, password: pass);
      }
      final profileSnap = await FirebaseDatabase.instance.ref('users/${result.user!.uid}').get();
      final profile = profileSnap.value is Map ? Map<String, dynamic>.from(profileSnap.value as Map) : <String, dynamic>{};
      final displayName = _register ? _name.text.trim() : (profile['displayName']?.toString() ?? 'عميل');
      await FirebaseFunctions.instanceFor(region: 'europe-west1').httpsCallable('saveProfile').call({
        'displayName': displayName, 'phoneNumber': phone, 'appType': 'customer',
      });
      await _authorize(result.user!);
    } on FirebaseAuthException catch (e) {
      final msg = switch (e.code) {
        'email-already-in-use' => 'الحساب موجود بالفعل. اختار تسجيل الدخول.',
        'user-not-found' || 'wrong-password' || 'invalid-credential' => 'رقم الموبايل أو كلمة المرور غير صحيحة.',
        'weak-password' => 'اختار كلمة مرور أقوى.',
        _ => 'تعذر إتمام العملية: ${e.message ?? e.code}',
      };
      if (mounted) setState(() { _busy = false; _error = msg; });
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = 'حدث خطأ أثناء إعداد الحساب: $e'; });
    }
  }

  Future<void> _authorize(User user) async {
    final profile = (await FirebaseDatabase.instance.ref('users/${user.uid}').get()).value;
    final role = user == null ? null : (profile is Map ? profile['appType'] : null);
    if (role == 'customer') {
      if (mounted) setState(() { _authorized = true; _busy = false; });
    } else {
      await _auth.signOut();
      if (mounted) setState(() { _busy = false; _error = 'الحساب غير مفعل كعميل.'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_authorized) return widget.child;
    if (_pending) return _page('الحساب قيد المراجعة', 'تم إنشاء الحساب. انتظر اعتماد الإدارة قبل استقبال الرحلات.',
      [], 'تسجيل الخروج', () async { await _auth.signOut(); if (mounted) setState(() { _pending = false; _register = false; }); });
    return StreamBuilder<User?>(
      stream: _auth.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const Scaffold(backgroundColor: _ink, body: Center(child: CircularProgressIndicator(color: _gold)));
        final user = snap.data;
        if (user != null && !_authorized && !_pending && !_busy) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_busy && !_authorized && !_pending) {
              setState(() => _busy = true);
              _authorize(user).catchError((e) { if (mounted) setState(() { _busy = false; _error = 'تعذر التحقق من الصلاحيات: $e'; }); });
            }
          });
          return const Scaffold(backgroundColor: _ink, body: Center(child: CircularProgressIndicator(color: _gold)));
        }
        final fields = <Widget>[
          TextField(controller: _phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'رقم الموبايل', hintText: '+2010xxxxxxxx', prefixIcon: Icon(Icons.phone))),
          if (_register) TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسم المستخدم', prefixIcon: Icon(Icons.person))),
          TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور', prefixIcon: Icon(Icons.lock))),
          if (_register) TextField(controller: _confirm, obscureText: true, decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور', prefixIcon: Icon(Icons.lock_outline))),
        ];
        return _page(_register ? 'إنشاء حساب - $appLabel' : 'تسجيل الدخول - $appLabel',
          'استخدم رقم الموبايل وكلمة المرور. لا يتم إرسال SMS.',
          fields, _register ? 'إنشاء الحساب' : 'دخول', _submit,
          footer: TextButton(onPressed: _busy ? null : () => setState(() { _register = !_register; _error = null; }), child: Text(_register ? 'لديك حساب؟ تسجيل الدخول' : 'ليس لديك حساب؟ إنشاء حساب جديد')));
      },
    );
  }

  Widget _page(String title, String subtitle, List<Widget> fields, String button, Future<void> Function() action, {Widget? footer}) =>
    Directionality(textDirection: TextDirection.rtl, child: Scaffold(backgroundColor: _ink,
      body: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.local_taxi, color: _gold, size: 64), const SizedBox(height: 18),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(color: _gold, fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8), Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 24), ...fields,
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
            const SizedBox(height: 18), FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: _ink, padding: const EdgeInsets.all(16)),
              onPressed: _busy ? null : () => action(),
              child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: _ink)) : Text(button)),
            if (footer != null) footer,
          ]))))));
}
