import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const Saree3App());
}

const gold = Color(0xFFFFC928);
const ink = Color(0xFF101010);

class Saree3App extends StatelessWidget {
  const Saree3App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'عالسريع',
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: ink,
      colorScheme: ColorScheme.fromSeed(seedColor: gold, brightness: Brightness.dark),
      useMaterial3: true,
    ),
    home: const Directionality(textDirection: TextDirection.rtl, child: HomeScreen()),
  );
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('عالسريع', style: TextStyle(color: gold, fontWeight: FontWeight.bold)),
      backgroundColor: ink,
      centerTitle: true,
    ),
    body: SafeArea(child: Padding(
      padding: const EdgeInsets.all(22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 22),
        const Icon(Icons.flash_on_rounded, color: gold, size: 76),
        const SizedBox(height: 12),
        const Text('تطبيق الإدارة', textAlign: TextAlign.center,
          style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('إدارة المنصة ومتابعة التشغيل', textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70)),
        const SizedBox(height: 30),
        Card(color: const Color(0xFF202020), child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
            Text('أهلاً بيك في عالسريع', style: TextStyle(color: gold, fontSize: 18, fontWeight: FontWeight.bold)),
            SizedBox(height: 8),
            Text('دي نسخة تجريبية للواجهة. تشغيل الرحلات الفعلي يحتاج ربط الخادم والخرائط والتحقق من التشغيل.'),
          ]),
        )),
        const Spacer(),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: ink,
            padding: const EdgeInsets.symmetric(vertical: 16)),
          onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('الواجهة التجريبية تعمل، ولم يتم إرسال طلب حقيقي.'))),
          icon: const Icon(Icons.rocket_launch),
          label: const Text('ابدأ', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      ]),
    )),
  );
}
