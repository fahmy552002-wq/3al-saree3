import 'dart:async';
import 'package:flutter/material.dart';
import 'auth_gate.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';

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
    title: 'عالسريع - كابتن',
    theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: ink,
      colorScheme: ColorScheme.fromSeed(seedColor: gold, brightness: Brightness.dark), useMaterial3: true),
    home: AuthGate(child: const Directionality(textDirection: TextDirection.rtl, child: DriverMapScreen())),
  );
}

class DriverMapScreen extends StatefulWidget {
  const DriverMapScreen({super.key});
  @override
  State<DriverMapScreen> createState() => _DriverMapScreenState();
}

class _DriverMapScreenState extends State<DriverMapScreen> {
  final MapController mapController = MapController();
  StreamSubscription<Position>? positionSubscription;
  LatLng? currentPosition;
  bool online = false;
  bool loading = false;

  Future<void> toggleOnline() async {
    if (online) {
      await positionSubscription?.cancel();
      positionSubscription = null;
      setState(() => online = false);
      return;
    }
    setState(() => loading = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw Exception('شغّل خدمة الموقع أولاً');
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        throw Exception('اسمح للتطبيق باستخدام الموقع');
      }
      final first = await Geolocator.getCurrentPosition();
      final point = LatLng(first.latitude, first.longitude);
      setState(() { currentPosition = point; online = true; });
      mapController.move(point, 16);
      positionSubscription = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10),
      ).listen((p) {
        if (mounted) setState(() => currentPosition = LatLng(p.latitude, p.longitude));
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    positionSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(backgroundColor: ink, centerTitle: true,
      title: const Text('عالسريع - كابتن', style: TextStyle(color: gold, fontWeight: FontWeight.bold))),
    body: Stack(children: [
      FlutterMap(
        mapController: mapController,
        options: const MapOptions(initialCenter: initialPlace, initialZoom: 12.5),
        children: [
          TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.alsaree3.captain', maxZoom: 19),
          if (currentPosition != null)
            MarkerLayer(markers: [Marker(point: currentPosition!, width: 52, height: 52,
              child: const Icon(Icons.navigation, color: gold, size: 42))]),
          RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap contributors')],
            alignment: AttributionAlignment.bottomLeft),
        ],
      ),
      Positioned(top: 12, left: 12, right: 12,
        child: Card(color: const Color(0xEE171717), child: Padding(padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(online ? 'أنت متاح على الخريطة' : 'أنت غير متصل حالياً',
              style: TextStyle(color: online ? Colors.greenAccent : gold, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text('تحديث موقعك ظاهر على هذا الجهاز فقط حالياً؛ ربط الموقع المباشر بالخادم قيد الاستكمال.',
              style: TextStyle(fontSize: 12, color: Colors.white70)),
          ]))),
      ),
      Positioned(bottom: 18, left: 16, right: 16,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: ink, padding: const EdgeInsets.symmetric(vertical: 16)),
          onPressed: loading ? null : toggleOnline,
          icon: Icon(online ? Icons.pause_circle : Icons.play_circle),
          label: Text(loading ? 'جارٍ تحديد الموقع...' : online ? 'إيقاف التوفر' : 'ابدأ استقبال الرحلات'),
        )),
    ]),
  );
}
