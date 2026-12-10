import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'auth_gate.dart';

Future<void> main() async { WidgetsFlutterBinding.ensureInitialized(); await Firebase.initializeApp(); runApp(const Saree3App()); }
const gold = Color(0xFFFFC928), ink = Color(0xFF101010);
const initialPlace = LatLng(30.0444, 31.2357);

class Saree3App extends StatelessWidget {
  const Saree3App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(debugShowCheckedModeBanner: false, title: 'عالسريع - الإدارة',
    theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: ink, colorScheme: ColorScheme.fromSeed(seedColor: gold, brightness: Brightness.dark), useMaterial3: true),
    home: AuthGate(child: const Directionality(textDirection: TextDirection.rtl, child: AdminMapScreen())));
}

class AdminMapScreen extends StatefulWidget {
  const AdminMapScreen({super.key});
  @override
  State<AdminMapScreen> createState() => _AdminMapScreenState();
}
class _AdminMapScreenState extends State<AdminMapScreen> {
  final db = FirebaseDatabase.instance;
  final functions = FirebaseFunctions.instanceFor(region: 'europe-west1');
  final Map<String, String> selectedDrivers = {};
  final Set<String> assigning = {};

  Future<void> approveDriver(String uid) async {
    try {
      await functions.httpsCallable('setUserRole').call({'uid': uid, 'role': 'driver'});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم اعتماد الكابتن وتفعيله لاستقبال الرحلات.')));
    } on FirebaseFunctionsException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'تعذر اعتماد الكابتن.')));
    }
  }

  Widget driverApprovalList() => SizedBox(height: 112, child: StreamBuilder<DatabaseEvent>(
    stream: db.ref('users').onValue,
    builder: (context, snap) {
      if (!snap.hasData || snap.data!.snapshot.value is! Map) return const Center(child: Text('تحميل قائمة الكباتن...'));
      final raw = snap.data!.snapshot.value as Map;
      final list = raw.entries.where((e) => e.value is Map && e.value['appType'] == 'driver').toList();
      if (list.isEmpty) return const Center(child: Text('لا يوجد كباتن مسجلون بعد.'));
      return ListView(scrollDirection: Axis.horizontal, children: list.map<Widget>((e) {
        final data = Map<String, dynamic>.from(e.value as Map);
        return SizedBox(width: 210, child: Card(child: Padding(padding: const EdgeInsets.all(8), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(data['displayName']?.toString() ?? 'كابتن'),
          TextButton(onPressed: () => approveDriver(e.key.toString()), child: const Text('اعتماد / تفعيل الكابتن')),
        ]))));
      }).toList());
    },
  ));

  Future<void> assign(String rideId) async {
    final driverUid = selectedDrivers[rideId];
    if (driverUid == null || driverUid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اختار كابتن أولاً.'))); return;
    }
    setState(() => assigning.add(rideId));
    try {
      await functions.httpsCallable('assignRide').call({'rideId': rideId, 'driverUid': driverUid});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تعيين الرحلة للكابتن.')));
    } on FirebaseFunctionsException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'تعذر تعيين الرحلة.')));
    } finally { if (mounted) setState(() => assigning.remove(rideId)); }
  }

  Widget rideCard(String id, Map ride, List<MapEntry<String, dynamic>> drivers) {
    final options = drivers.map((d) => DropdownMenuItem<String>(value: d.key, child: Text((d.value as Map)['displayName']?.toString() ?? d.key))).toList();
    final vehicle = ride['vehicle'] == 'car' ? 'سيارة • 4 أفراد' : 'سكوتر • فرد واحد';
    return Card(color: const Color(0xFF1B1B1B), child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('طلب جديد • $vehicle', style: const TextStyle(color: gold, fontWeight: FontWeight.bold)),
      Text('الركوب: ${ride['pickup'] ?? '—'}'),
      Text('الوجهة: ${ride['destination'] ?? '—'}'),
      Text('السعر التقديري: ${ride['total'] ?? ride['estimatedTotal'] ?? '—'} جنيه'),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(value: selectedDrivers[id], isExpanded: true, decoration: const InputDecoration(labelText: 'تعيين كابتن يدويًا'),
        items: options, onChanged: (v) => setState(() => selectedDrivers[id] = v ?? '')),
      const SizedBox(height: 8),
      FilledButton(onPressed: assigning.contains(id) || drivers.isEmpty ? null : () => assign(id),
        style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: ink),
        child: Text(assigning.contains(id) ? 'جارٍ التعيين...' : 'تعيين الرحلة للكابتن')),
    ])));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(backgroundColor: ink, centerTitle: true, title: const Text('عالسريع - الإدارة', style: TextStyle(color: gold, fontWeight: FontWeight.bold)),
      ),
    body: Column(children: [
      SizedBox(height: 160, child: FlutterMap(options: const MapOptions(initialCenter: initialPlace, initialZoom: 11.5), children: [
        TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.alsaree3.admin', maxZoom: 19),
        RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap contributors')], alignment: AttributionAlignment.bottomLeft),
      ])),
      const Padding(padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4), child: Align(alignment: Alignment.centerRight, child: Text('اعتماد الكباتن', style: TextStyle(color: gold, fontWeight: FontWeight.bold)))),
      driverApprovalList(),
      const Padding(padding: EdgeInsets.all(10), child: Align(alignment: Alignment.centerRight, child: Text('جدول طلبات الرحلات الجديدة', style: TextStyle(color: gold, fontWeight: FontWeight.bold, fontSize: 18)))),
      Expanded(child: StreamBuilder<DatabaseEvent>(
        stream: db.ref('users').onValue,
        builder: (context, userSnap) {
          if (userSnap.hasError) return Center(child: Text('تعذر تحميل الكباتن: ${userSnap.error}'));
          if (!userSnap.hasData) return const Center(child: CircularProgressIndicator(color: gold));
          final usersRaw = userSnap.data!.snapshot.value;
          final drivers = <MapEntry<String, dynamic>>[];
          if (usersRaw is Map) {
            for (final e in usersRaw.entries) {
              if (e.value is Map && e.value['appType'] == 'driver') drivers.add(MapEntry(e.key.toString(), e.value));
            }
          }
          return StreamBuilder<DatabaseEvent>(
            stream: db.ref('rideRequests').onValue,
            builder: (context, rideSnap) {
              if (rideSnap.hasError) return Center(child: Text('تعذر تحميل الرحلات: ${rideSnap.error}'));
              if (!rideSnap.hasData) return const Center(child: CircularProgressIndicator(color: gold));
              final raw = rideSnap.data!.snapshot.value;
              if (raw is! Map || raw.isEmpty) return const Center(child: Text('لا توجد طلبات جديدة حالياً'));
              final entries = raw.entries.where((e) => e.value is Map).toList();
              return ListView(children: entries.map<Widget>((e) => rideCard(e.key.toString(), Map<String, dynamic>.from(e.value as Map), drivers)).toList());
            },
          );
        },
      )),
    ]),
  );
}
