import 'package:flutter/material.dart';
import 'auth_gate.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_functions/cloud_functions.dart';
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
    debugShowCheckedModeBanner: false, title: 'عالسريع',
    theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: ink,
      colorScheme: ColorScheme.fromSeed(seedColor: gold, brightness: Brightness.dark), useMaterial3: true),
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
  LatLng? pickup, destination;
  String selecting = 'pickup', vehicle = 'motorcycle', area = 'crowded';
  bool locating = false, sending = false;
  String? rideMessage;

  Future<void> locateMe() async {
    setState(() => locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw Exception('شغّل خدمة الموقع في الهاتف أولاً');
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) throw Exception('اسمح للتطبيق باستخدام الموقع');
      final p = await Geolocator.getCurrentPosition();
      final point = LatLng(p.latitude, p.longitude);
      setState(() => pickup = point); mapController.move(point, 16);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally { if (mounted) setState(() => locating = false); }
  }

  void onMapTap(TapPosition tap, LatLng point) {
    setState(() { if (selecting == 'pickup') { pickup = point; selecting = 'destination'; } else { destination = point; } });
  }

  Future<void> requestRide() async {
    if (pickup == null || destination == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('حدد مكان الركوب والوجهة أولاً.'))); return;
    }
    final km = const Distance().as(LengthUnit.Kilometer, pickup!, destination!);
    if (km < 0.1) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('المسافة قصيرة جداً، حدد وجهة أبعد.'))); return;
    }
    setState(() { sending = true; rideMessage = null; });
    try {
      final call = FirebaseFunctions.instanceFor(region: 'europe-west1').httpsCallable('createRide');
      final result = await call.call({
        'pickup': 'موقع الركوب', 'destination': 'الوجهة المحددة',
        'pickupLat': pickup!.latitude, 'pickupLng': pickup!.longitude,
        'destinationLat': destination!.latitude, 'destinationLng': destination!.longitude,
        'vehicle': vehicle, 'area': area, 'distanceKm': km,
      });
      final id = result.data['rideId'];
      if (mounted) setState(() => rideMessage = 'تم إرسال الرحلة بنجاح. رقم الرحلة: $id');
    } on FirebaseFunctionsException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إرسال الرحلة: ${e.message ?? e.code}')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('حدث خطأ: $e')));
    } finally { if (mounted) setState(() => sending = false); }
  }

  @override
  Widget build(BuildContext context) {
    final markers = <Marker>[
      if (pickup != null) Marker(point: pickup!, width: 48, height: 48, child: const Icon(Icons.location_on, color: Colors.green, size: 44)),
      if (destination != null) Marker(point: destination!, width: 48, height: 48, child: const Icon(Icons.flag, color: gold, size: 38)),
    ];
    return Scaffold(
      appBar: AppBar(backgroundColor: ink, title: const Text('عالسريع', style: TextStyle(color: gold, fontWeight: FontWeight.bold)),
        centerTitle: true, actions: [IconButton(onPressed: locateMe, icon: const Icon(Icons.my_location, color: gold))]),
      body: Stack(children: [
        FlutterMap(mapController: mapController, options: MapOptions(initialCenter: initialPlace, initialZoom: 12.5, onTap: onMapTap),
          children: [
            TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.alsaree3.customer', maxZoom: 19),
            if (pickup != null && destination != null) PolylineLayer(polylines: [Polyline(points: [pickup!, destination!], strokeWidth: 4, color: gold)]),
            MarkerLayer(markers: markers),
            RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap contributors')], alignment: AttributionAlignment.bottomLeft),
          ]),
        Positioned(top: 10, left: 10, right: 10, child: Card(color: const Color(0xEE171717), child: Padding(padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('حدد مكان الركوب والوجهة', style: TextStyle(color: gold, fontWeight: FontWeight.bold)),
            Row(children: [
              Expanded(child: ChoiceChip(label: const Text('مكان الركوب'), selected: selecting == 'pickup', onSelected: (_) => setState(() => selecting = 'pickup'))),
              const SizedBox(width: 8),
              Expanded(child: ChoiceChip(label: const Text('الوجهة'), selected: selecting == 'destination', onSelected: (_) => setState(() => selecting = 'destination'))),
            ]),
            const SizedBox(height: 6),
            const Text('وسيلة النقل وعدد الركاب', style: TextStyle(fontWeight: FontWeight.bold)),
            SegmentedButton<String>(segments: const [
              ButtonSegment(value: 'motorcycle', label: Text('سكوتر • فرد'), icon: Icon(Icons.two_wheeler)),
              ButtonSegment(value: 'car', label: Text('سيارة • 4 أفراد'), icon: Icon(Icons.directions_car)),
            ], selected: {vehicle}, onSelectionChanged: (v) => setState(() => vehicle = v.first)),
            const SizedBox(height: 4),
            DropdownButtonFormField<String>(value: area, decoration: const InputDecoration(labelText: 'نوع المنطقة للتسعير'),
              items: const [DropdownMenuItem(value: 'crowded', child: Text('مزدحمة')), DropdownMenuItem(value: 'medium', child: Text('متوسطة')), DropdownMenuItem(value: 'quiet', child: Text('هادئة')), DropdownMenuItem(value: 'downtown', child: Text('وسط البلد'))],
              onChanged: (v) { if (v != null) setState(() => area = v); }),
            if (rideMessage != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(rideMessage!, style: const TextStyle(color: Colors.greenAccent))),
          ])))),
        Positioned(bottom: 12, left: 12, right: 12, child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: ink, padding: const EdgeInsets.symmetric(vertical: 15)),
          onPressed: sending || locating ? null : requestRide,
          icon: sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: ink)) : const Icon(Icons.local_taxi),
          label: Text(sending ? 'جارٍ إرسال الرحلة...' : 'اطلب عالسريع', style: const TextStyle(fontWeight: FontWeight.bold)),
        )),
      ]),
    );
  }
}
