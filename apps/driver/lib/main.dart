import 'dart:async';
import 'package:flutter/material.dart';
import 'auth_gate.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';

Future<void> main() async { WidgetsFlutterBinding.ensureInitialized(); await Firebase.initializeApp(); runApp(const Saree3App()); }
const gold = Color(0xFFFFC928), ink = Color(0xFF101010);
const initialPlace = LatLng(30.0444, 31.2357);

class Saree3App extends StatelessWidget {
  const Saree3App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(debugShowCheckedModeBanner: false, title: 'عالسريع - كابتن',
    theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: ink, colorScheme: ColorScheme.fromSeed(seedColor: gold, brightness: Brightness.dark), useMaterial3: true),
    home: AuthGate(child: const Directionality(textDirection: TextDirection.rtl, child: DriverMapScreen())));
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
  bool online = false, loading = false;
  final db = FirebaseDatabase.instance;
  final functions = FirebaseFunctions.instanceFor(region: 'europe-west1');

  Future<void> sendLocation(double lat, double lng, bool isOnline) async {
    try { await functions.httpsCallable('updateDriverLocation').call({'lat': lat, 'lng': lng, 'online': isOnline}); } catch (_) {}
  }

  Future<void> toggleOnline() async {
    if (online) {
      await positionSubscription?.cancel(); positionSubscription = null;
      if (currentPosition != null) await sendLocation(currentPosition!.latitude, currentPosition!.longitude, false);
      setState(() => online = false); return;
    }
    setState(() => loading = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw Exception('شغّل خدمة الموقع أولاً');
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) throw Exception('اسمح للتطبيق باستخدام الموقع');
      final p = await Geolocator.getCurrentPosition();
      final point = LatLng(p.latitude, p.longitude);
      setState(() { currentPosition = point; online = true; }); mapController.move(point, 16);
      await sendLocation(point.latitude, point.longitude, true);
      positionSubscription = Geolocator.getPositionStream(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10)).listen((p) {
        final pos = LatLng(p.latitude, p.longitude);
        if (mounted) setState(() => currentPosition = pos);
        sendLocation(p.latitude, p.longitude, true);
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally { if (mounted) setState(() => loading = false); }
  }

  Future<void> accept(String rideId) async {
    try {
      await functions.httpsCallable('acceptRide').call({'rideId': rideId});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم قبول الرحلة بنجاح.')));
    } on FirebaseFunctionsException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'تعذر قبول الرحلة')));
    }
  }

  @override
  void dispose() { positionSubscription?.cancel(); super.dispose(); }

  Widget rideCard(String id, Map data, {required bool assigned}) {
    final vehicle = data['vehicle'] == 'car' ? 'سيارة • حتى 4 أفراد' : 'سكوتر • فرد واحد';
    return Card(color: const Color(0xFF1B1B1B), child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(assigned ? 'رحلة مخصصة لك' : 'طلب رحلة جديد', style: const TextStyle(color: gold, fontWeight: FontWeight.bold)),
      Text('الركوب: ${data['pickup'] ?? 'موقع العميل'}'),
      Text('الوجهة: ${data['destination'] ?? 'الوجهة'}'),
      Text('وسيلة النقل: $vehicle'),
      Text('السعر التقديري: ${data['total'] ?? data['estimatedTotal'] ?? '—'} جنيه'),
      const SizedBox(height: 8),
      FilledButton(onPressed: () => accept(id), style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: ink),
        child: Text(assigned ? 'تأكيد واستلام الرحلة' : 'قبول الرحلة')),
    ])));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(backgroundColor: ink, centerTitle: true, title: const Text('عالسريع - كابتن', style: TextStyle(color: gold, fontWeight: FontWeight.bold))),
    body: Column(children: [
      SizedBox(height: 190, child: FlutterMap(mapController: mapController, options: const MapOptions(initialCenter: initialPlace, initialZoom: 12.5), children: [
        TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.alsaree3.captain', maxZoom: 19),
        if (currentPosition != null) MarkerLayer(markers: [Marker(point: currentPosition!, width: 52, height: 52, child: const Icon(Icons.navigation, color: gold, size: 42))]),
        RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap contributors')], alignment: AttributionAlignment.bottomLeft),
      ])),
      Padding(padding: const EdgeInsets.all(10), child: Row(children: [
        Expanded(child: Text(online ? 'أنت متاح لاستقبال الرحلات' : 'أنت غير متصل', style: TextStyle(color: online ? Colors.greenAccent : gold, fontWeight: FontWeight.bold))),
        FilledButton(onPressed: loading ? null : toggleOnline, style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: ink),
          child: Text(loading ? 'انتظر...' : online ? 'إيقاف التوفر' : 'ابدأ استقبال الرحلات')),
      ])),
      const Divider(),
      const Padding(padding: EdgeInsets.all(8), child: Align(alignment: Alignment.centerRight, child: Text('الطلبات المتاحة للكباتن', style: TextStyle(color: gold, fontWeight: FontWeight.bold, fontSize: 17)))),
      Expanded(child: StreamBuilder<DatabaseEvent>(
        stream: db.ref('rideRequests').onValue,
        builder: (context, snap) {
          if (!online) return const Center(child: Text('فعّل حالة التوفر حتى تظهر لك الطلبات الجديدة.'));
          if (snap.hasError) return Center(child: Text('تعذر تحميل الطلبات: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: gold));
          final raw = snap.data!.snapshot.value;
          if (raw is! Map || raw.isEmpty) return const Center(child: Text('لا توجد رحلات جديدة حالياً'));
          final entries = raw.entries.where((e) => e.value is Map).toList();
          return ListView(children: entries.map((e) => rideCard(e.key.toString(), Map<String, dynamic>.from(e.value as Map), assigned: false)).toList());
        },
      )),
      const Divider(),
      const Padding(padding: EdgeInsets.all(8), child: Align(alignment: Alignment.centerRight, child: Text('رحلات مخصصة لك', style: TextStyle(color: gold, fontWeight: FontWeight.bold)))),
      SizedBox(height: 170, child: StreamBuilder<DatabaseEvent>(
        stream: db.ref('driverRides/${FirebaseAuth.instance.currentUser!.uid}').onValue,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: gold));
          final raw = snap.data!.snapshot.value;
          if (raw is! Map || raw.isEmpty) return const Center(child: Text('لا توجد رحلات مخصصة لك حالياً'));
          final entries = raw.entries.where((e) => e.value is Map && (e.value['status'] == 'assigned')).toList();
          if (entries.isEmpty) return const Center(child: Text('لا توجد رحلات في انتظار التأكيد'));
          return ListView(children: entries.map((e) => rideCard(e.key.toString(), Map<String, dynamic>.from(e.value as Map), assigned: true)).toList());
        },
      )),
    ]),
  );
}
