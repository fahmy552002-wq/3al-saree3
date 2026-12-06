import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:cloud_functions/cloud_functions.dart';

const _gold = Color(0xFFFFC928);
const _ink = Color(0xFF101010);

class AuthGate extends StatefulWidget {
  final Widget child;
  const AuthGate({super.key, required this.child});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _auth = FirebaseAuth.instance;
  final _phone = TextEditingController(text: '+20');
  final _otp = TextEditingController();
  final _name = TextEditingController();
  String? _verificationId;
  String? _error;
  bool _busy = false;
  bool _codeSent = false;
  bool _needsName = false;
  bool _authorized = false;
  User? _user;

  @override
  void dispose() {
    _phone.dispose();
    _otp.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final phone = _phone.text.trim().replaceAll(' ', '');
    if (!phone.startsWith('+') || phone.length < 10) {
      setState(() => _error = 'اكتب رقم الهاتف بكود الدولة، مثال: +2010xxxxxxxx');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phone,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (credential) async {
          await _auth.signInWithCredential(credential);
        },
        verificationFailed: (e) {
          if (mounted) setState(() { _busy = false; _error = e.message ?? 'تعذر إرسال كود التحقق'; });
        },
        codeSent: (verificationId, resendToken) {
          if (mounted) setState(() { _verificationId = verificationId; _codeSent = true; _busy = false; });
        },
        codeAutoRetrievalTimeout: (verificationId) {
          _verificationId = verificationId;
        },
      );
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = 'حصل خطأ أثناء إرسال الكود: $e'; });
    }
  }

  Future<void> _verifyCode() async {
    if (_verificationId == null || _otp.text.trim().length < 6) {
      setState(() => _error = 'اكتب كود التحقق المكوّن من 6 أرقام');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: _verificationId!, smsCode: _otp.text.trim());
      await _auth.signInWithCredential(credential);
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = 'الكود غير صحيح أو انتهت صلاحيته'; });
    }
  }

  Future<void> _finishProfile() async {
    final name = _name.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'اكتب اسم مستخدم صحيح');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('saveProfile').call({
        'displayName': name,
        'appType': '$appType',
      });
      await _auth.currentUser?.getIdToken(true);
      if (mounted) setState(() { _needsName = false; _authorized = true; _busy = false; });
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = 'تعذر حفظ بيانات الحساب. تأكد من نشر وظائف Firebase. $e'; });
    }
  }

  Future<void> _checkUser(User user) async {
    setState(() { _busy = true; _user = user; _error = null; });
    try {
      final snap = await FirebaseDatabase.instance.ref('users/${user.uid}/displayName').get();
      if (snap.exists && snap.value is String && (snap.value as String).trim().isNotEmpty) {
        if (mounted) setState(() { _authorized = true; _needsName = false; _busy = false; });
      } else {
        if (mounted) setState(() { _needsName = true; _busy = false; });
      }
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = 'تعذر التحقق من الحساب: $e'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _auth.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(backgroundColor: _ink, body: Center(child: CircularProgressIndicator(color: _gold)));
        }
        final user = snapshot.data;
        if (user != null && !_authorized && !_needsName && !_busy) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _user?.uid != user.uid) _checkUser(user);
          });
        }
        if (user != null && _authorized) return widget.child;
        if (user != null && _needsName) return _page(
          title: 'اختار اسم المستخدم',
          subtitle: 'الاسم ده هيظهر في حسابك داخل عالسريع',
          fields: [TextField(controller: _name, textDirection: TextDirection.rtl,
            decoration: const InputDecoration(labelText: 'اسم المستخدم', prefixIcon: Icon(Icons.person)))],
          actionText: 'حفظ ومتابعة', action: _finishProfile);

        return _page(
          title: 'تسجيل الدخول - $appLabel',
          subtitle: _codeSent ? 'اكتب كود التحقق الذي وصلك برسالة SMS على رقمك' : 'سجل برقم موبايلك فقط، من غير كلمة مرور',
          fields: _codeSent
            ? [TextField(controller: _otp, keyboardType: TextInputType.number, textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'كود التحقق', prefixIcon: Icon(Icons.sms)))]
            : [TextField(controller: _phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'رقم الموبايل +20', prefixIcon: Icon(Icons.phone)))],
          actionText: _codeSent ? 'تأكيد الكود' : 'إرسال كود التحقق',
          action: _codeSent ? _verifyCode : _sendCode,
        );
      },
    );
  }

  Widget _page({required String title, required String subtitle,
    required List<Widget> fields, required String actionText, required Future<void> Function() action}) {
    return Directionality(textDirection: TextDirection.rtl, child: Scaffold(
      backgroundColor: _ink,
      body: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.local_taxi, color: _gold, size: 64),
            const SizedBox(height: 18),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(color: _gold, fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 24),
            ...fields,
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: _ink, padding: const EdgeInsets.all(16)),
              onPressed: _busy ? null : () => action(),
              child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: _ink))
                : Text(actionText, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            if (_codeSent && _user == null) TextButton(
              onPressed: _busy ? null : () => setState(() { _codeSent = false; _otp.clear(); _error = null; }),
              child: const Text('تغيير رقم الهاتف')),
            if (_user != null) TextButton(
              onPressed: () async { await _auth.signOut(); if (mounted) setState(() { _authorized = false; _needsName = false; _user = null; _codeSent = false; }); },
              child: const Text('تسجيل الخروج')),
          ],
        ),
      ))),
    ));
  }
}


const String appType = 'customer';
const String appLabel = 'العميل';
