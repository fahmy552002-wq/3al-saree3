import 'package:flutter/material.dart';
import 'auth_gate.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const Saree3App());
}

const gold = Color(0xFFFFC928);
const ink = Color(0xFF101010);
const initialPlace = LatLng(30.0444, 31.2357);

class Saree3App extends StatelessWidget {
  const Saree3App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'عالسريع - الإدارة',
    theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: ink,
      colorScheme: ColorScheme.fromSeed(seedColor: gold, brightness: Brightness.dark), useMaterial3: true),
    home: AuthGate(child: const Directionality(textDirection: TextDirection.rtl, child: AdminMapScreen())),
  );
}

class AdminMapScreen extends StatelessWidget {
  const AdminMapScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(backgroundColor: ink, centerTitle: true,
      title: const Text('عالسريع - الإدارة', style: TextStyle(color: gold, fontWeight: FontWeight.bold))),
    body: Stack(children: [
      FlutterMap(
        options: const MapOptions(initialCenter: initialPlace, initialZoom: 11.5),
        children: [
          TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.alsaree3.admin', maxZoom: 19),
          RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap contributors')],
            alignment: AttributionAlignment.bottomLeft),
        ],
      ),
      Positioned(top: 12, left: 12, right: 12,
        child: Card(color: const Color(0xEE171717), child: Padding(padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
            Text('خريطة تشغيل عالسريع', style: TextStyle(color: gold, fontWeight: FontWeight.bold, fontSize: 18)),
            SizedBox(height: 5),
            Text('الخريطة الأساسية جاهزة. عرض مواقع الكباتن والرحلات الفعلية سيظهر بعد ربط تسجيل الدخول وبث المواقع بقاعدة البيانات.',
              style: TextStyle(color: Colors.white70)),
          ])))),
    ]),
  );
}
