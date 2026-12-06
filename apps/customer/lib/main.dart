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
    title: 'عالسريع',
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: ink,
      colorScheme: ColorScheme.fromSeed(seedColor: gold, brightness: Brightness.dark),
      useMaterial3: true,
    ),
    home: AuthGate(child: const Directionality(textDirection: TextDirection.rtl, child: CustomerMapScreen())),
  );
}

class CustomerMapScreen extends StatefulWidget {
  const CustomerMapScreen({super.key});
  @override
  State<CustomerMapScreen> createState() => _CustomerMapScreenState();
}

class _CustomerMapScreenState extends State<CustomerMapScreen> {
  final MapController mapController = MapController();
  LatLng? pickup;
  LatLng? destination;
  String selecting = 'pickup';
  bool locating = false;

  Future<void> locateMe() async {
    setState(() => locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('شغّل خدمة الموقع في الهاتف أولاً');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        throw Exception('اسمح للتطبيق باستخدام الموقع من إعدادات الهاتف');
      }
      final pos = await Geolocator.getCurrentPosition();
      final point = LatLng(pos.latitude, pos.longitude);
      setState(() => pickup = point);
      mapController.move(point, 16);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  void onMapTap(TapPosition tap, LatLng point) {
    setState(() {
      if (selecting == 'pickup') {
        pickup = point;
        selecting = 'destination';
      } else {
        destination = point;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final markers = <Marker>[
      if (pickup != null) Marker(point: pickup!, width: 48, height: 48, child: const Icon(Icons.location_on, color: Colors.green, size: 44)),
      if (destination != null) Marker(point: destination!, width: 48, height: 48, child: const Icon(Icons.flag, color: gold, size: 38)),
    ];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: ink,
        title: const Text('عالسريع', style: TextStyle(color: gold, fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [IconButton(onPressed: locateMe, icon: const Icon(Icons.my_location, color: gold), tooltip: 'موقعي الحالي')],
      ),
      body: Stack(children: [
        FlutterMap(
          mapController: mapController,
          options: MapOptions(initialCenter: initialPlace, initialZoom: 12.5, onTap: onMapTap),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.alsaree3.customer',
              maxZoom: 19,
            ),
            if (pickup != null && destination != null)
              PolylineLayer(polylines: [Polyline(points: [pickup!, destination!], strokeWidth: 4, color: gold)]),
            MarkerLayer(markers: markers),
            RichAttributionWidget(
              attributions: [TextSourceAttribution('© OpenStreetMap contributors')],
              alignment: AttributionAlignment.bottomLeft,
            ),
          ],
        ),
        Positioned(
          top: 12, left: 12, right: 12,
          child: Card(
            color: const Color(0xEE171717),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('حدد مكان مشوارك على الخريطة', style: TextStyle(color: gold, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: ChoiceChip(label: const Text('مكان الركوب'), selected: selecting == 'pickup', onSelected: (_) => setState(() => selecting = 'pickup'))),
                  const SizedBox(width: 8),
                  Expanded(child: ChoiceChip(label: const Text('الوجهة'), selected: selecting == 'destination', onSelected: (_) => setState(() => selecting = 'destination'))),
                ]),
                Text('الركوب: ${pickup == null ? 'لم يتم التحديد' : '${pickup!.latitude.toStringAsFixed(5)}, ${pickup!.longitude.toStringAsFixed(5)}'}', style: const TextStyle(fontSize: 12)),
                Text('الوجهة: ${destination == null ? 'لم يتم التحديد' : '${destination!.latitude.toStringAsFixed(5)}, ${destination!.longitude.toStringAsFixed(5)}'}', style: const TextStyle(fontSize: 12)),
              ]),
            ),
          ),
        ),
        Positioned(
          bottom: 12, left: 12, right: 12,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: ink, padding: const EdgeInsets.symmetric(vertical: 15)),
            onPressed: locating ? null : () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('الخريطة وتحديد النقطتين يعملان. إرسال الرحلة يحتاج إكمال تسجيل الدخول وربط الرحلات بالخادم.'))),
            icon: const Icon(Icons.local_taxi),
            label: const Text('اطلب عالسريع', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
        if (locating) const Center(child: CircularProgressIndicator(color: gold)),
      ]),
    );
  }
}
