import 'dart:io';
import 'dart:ui';
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:geolocator/geolocator.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:sensors_plus/sensors_plus.dart';

void main() {
  runApp(const AurlysUIApp());
}

class AurlysUIApp extends StatelessWidget {
  const AurlysUIApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Partner Tracker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF050505),
        textTheme: GoogleFonts.interTextTheme(Theme.of(context).textTheme).apply(
          bodyColor: Colors.white,
          displayColor: Colors.white,
        ),
      ),
      home: const LoginScreen(),
    );
  }
}

// ==========================================
// 1. LOGIN SCREEN
// ==========================================
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool isRegistering = false;
  final _emailController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  void doLogin() async {
    if (_emailController.text.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    String? existingId = prefs.getString('myId');
    if (existingId == null) {
      existingId = DateTime.now().millisecondsSinceEpoch.toString();
      await prefs.setString('myId', existingId);
    }
    await prefs.setBool('isLoggedIn', true);
    String name = isRegistering ? _usernameController.text : _emailController.text.split('@')[0];
    if (name.isEmpty) name = "User";
    await prefs.setString('myName', name);
    
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const MainNavigator()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: Image.network('https://images.unsplash.com/photo-1557683316-973673baf926?q=80&w=1000&auto=format&fit=crop', fit: BoxFit.cover)),
          Positioned.fill(child: Container(color: Colors.black.withOpacity(0.6))),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(30),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.favorite, color: Colors.pinkAccent, size: 80),
                  const SizedBox(height: 20),
                  Text("Partner Tracker", style: GoogleFonts.inter(fontSize: 28, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 40),
                  TextField(
                    controller: _emailController,
                    decoration: InputDecoration(hintText: "Email Google", prefixIcon: const Icon(Icons.email), filled: true, fillColor: Colors.white.withOpacity(0.1), border: OutlineInputBorder(borderRadius: BorderRadius.circular(15))),
                  ),
                  const SizedBox(height: 15),
                  if (isRegistering) ...[
                    TextField(
                      controller: _usernameController,
                      decoration: InputDecoration(hintText: "Username", prefixIcon: const Icon(Icons.person), filled: true, fillColor: Colors.white.withOpacity(0.1), border: OutlineInputBorder(borderRadius: BorderRadius.circular(15))),
                    ),
                    const SizedBox(height: 15),
                    TextField(
                      controller: _passwordController,
                      obscureText: true,
                      decoration: InputDecoration(hintText: "Password", prefixIcon: const Icon(Icons.lock), filled: true, fillColor: Colors.white.withOpacity(0.1), border: OutlineInputBorder(borderRadius: BorderRadius.circular(15))),
                    ),
                    const SizedBox(height: 25),
                  ] else ...[ const SizedBox(height: 10) ],
                  SizedBox(
                    width: double.infinity, height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
                      onPressed: doLogin,
                      child: Text(isRegistering ? "Daftar & Login" : "Login with Google", style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 15),
                  TextButton(
                    onPressed: () => setState(() => isRegistering = !isRegistering),
                    child: Text(isRegistering ? "Udah punya akun? Login" : "Belum punya akun? Daftar", style: const TextStyle(color: Colors.white70)),
                  )
                ],
              ),
            ),
          )
        ],
      ),
    );
  }
}

// ==========================================
// 2. MAIN NAVIGATOR
// ==========================================
class MainNavigator extends StatefulWidget {
  const MainNavigator({super.key});
  @override
  State<MainNavigator> createState() => _MainNavigatorState();
}

class _MainNavigatorState extends State<MainNavigator> {
  int _currentIndex = 0;
  final String backendUrl = 'https://backend-mobile.fly.dev'; 
  
  late IO.Socket socket;
  String myUserId = ""; 
  String myName = "User";
  String? partnerId; 
  
  LatLng? myLocation;
  LatLng? partnerLocation;
  double partnerSpeed = 0.0;
  int partnerBattery = 0;
  int myBattery = 0;
  bool isPartnerCharging = false;
  String partnerActivity = "Diam";
  List<Map<String, dynamic>> chatMessages = [];
  String? customBgPath;
  bool isSocketConnected = false;
  
  LatLng? safeZone;
  bool isInsideSafeZone = true;
  DateTime? lastCrashTime;
  String partnerMood = "😐";
  DateTime? anniversaryDate;

  @override
  void initState() {
    super.initState();
    loadUserData();
  }

  void loadUserData() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      myName = prefs.getString('myName') ?? "User";
      myUserId = prefs.getString('myId') ?? "";
      partnerId = prefs.getString('partnerId');
      customBgPath = prefs.getString('custom_bg');
      if (prefs.getString('safe_zone_lat') != null) {
        safeZone = LatLng(prefs.getDouble('safe_zone_lat')!, prefs.getDouble('safe_zone_lng')!);
      }
      if (prefs.getString('anniv_date') != null) {
        anniversaryDate = DateTime.parse(prefs.getString('anniv_date')!);
      }
    });
    initSocket();
    startCrashDetection();
  }

  void initSocket() {
    socket = IO.io(backendUrl, IO.OptionBuilder().setTransports(['websocket']).build());
    
    socket.onConnect((_) {
      setState(() => isSocketConnected = true);
      socket.emit('join', myUserId);
      startLocationTracking();
      startBatteryTracking();
    });
    
    socket.onDisconnect((_) => setState(() => isSocketConnected = false));

    socket.on('pair-success', (data) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('partnerId', data['partnerId']);
      setState(() => partnerId = data['partnerId']);
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Berhasil terhubung!"), backgroundColor: Colors.green));
    });

    socket.on('receive-location', (data) {
      setState(() {
        partnerLocation = LatLng(data['lat'], data['lng']);
        partnerSpeed = data['speed'];
        partnerActivity = partnerSpeed > 25 ? "Motor / Mobil" : (partnerSpeed > 5 ? "Jalan Kaki" : "Diam");
      });
    });

    socket.on('receive-battery', (data) {
      setState(() {
        partnerBattery = data['level'];
        isPartnerCharging = data['isCharging'];
      });
    });

    socket.on('receive-message', (data) {
      setState(() => chatMessages.add({'sender': 'partner', 'text': data['text']}));
    });

    socket.on('receive-ping', (data) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Pacar lu nge-ping! Semangat!"), backgroundColor: Colors.pinkAccent));
    });

    socket.on('receive-sos', (data) {
      _showEmergencyDialog("PANGGILAN DARURAT (SOS)", "Pacar lu ngerasa dalam bahaya! Segera hubungi atau cek lokasinya!", Colors.red[900]!);
    });

    socket.on('receive-crash', (data) {
      _showEmergencyDialog("PERINGATAN KECELAKAAN", "Terdeteksi benturan keras di HP pacar lu! Segera cek kondisinya!", Colors.red[900]!);
    });

    socket.on('receive-geofence', (data) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(data['message']), backgroundColor: Colors.orange));
    });

    socket.on('receive-mood', (data) {
      setState(() => partnerMood = data['mood']);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Pacar lu update mood: ${data['mood']}"), backgroundColor: Colors.purpleAccent));
    });

    socket.on('receive-note', (data) {
      HapticFeedback.heavyImpact();
      _showEmergencyDialog("💌 LOVE NOTE", data['text'], Colors.pinkAccent.withOpacity(0.9));
    });
  }

  void _showEmergencyDialog(String title, String message, Color color) {
    HapticFeedback.vibrate();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: color,
        title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text(message, style: const TextStyle(color: Colors.white)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Tutup", style: TextStyle(color: Colors.white)),
          )
        ],
      ),
    );
  }

  void startLocationTracking() async {
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }
    
    Geolocator.getPositionStream(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10)).listen((pos) {
      setState(() => myLocation = LatLng(pos.latitude, pos.longitude));
      
      if (partnerId != null) {
        socket.emit('send-location', {
          'userId': myUserId, 'partnerId': partnerId,
          'lat': pos.latitude, 'lng': pos.longitude, 'speed': pos.speed * 3.6,
        });
      }

      if (safeZone != null) {
        double distance = Geolocator.distanceBetween(pos.latitude, pos.longitude, safeZone!.latitude, safeZone!.longitude);
        bool currentlyInside = distance <= 500;

        if (isInsideSafeZone && !currentlyInside) {
          isInsideSafeZone = false;
          if (partnerId != null) socket.emit('send-geofence', {'userId': myUserId, 'partnerId': partnerId, 'message': "$myName keluar dari Zona Aman"});
        } else if (!isInsideSafeZone && currentlyInside) {
          isInsideSafeZone = true;
          if (partnerId != null) socket.emit('send-geofence', {'userId': myUserId, 'partnerId': partnerId, 'message': "$myName udah masuk Zona Aman"});
        }
      }
    });
  }

  void startBatteryTracking() async {
    Battery battery = Battery();
    setState(() => myBattery = await battery.batteryLevel);
    battery.onBatteryStateChanged.listen((state) async {
      int level = await battery.batteryLevel;
      bool charging = (state == BatteryState.charging || state == BatteryState.full);
      setState(() { myBattery = level; isPartnerCharging = charging; });
      if (partnerId != null) {
        socket.emit('send-battery', {'userId': myUserId, 'partnerId': partnerId, 'level': level, 'isCharging': charging});
      }
    });
  }

  void startCrashDetection() {
    // PERBAIKAN: Menggunakan userAccelerometerEventStream() untuk sensors_plus v6+
    userAccelerometerEventStream().listen((event) {
      double gForce = sqrt(event.x * event.x + event.y * event.y + event.z * event.z);
      if (gForce > 35 && (lastCrashTime == null || DateTime.now().difference(lastCrashTime!).inMinutes > 1)) {
        lastCrashTime = DateTime.now();
        if (partnerId != null) {
          socket.emit('send-crash', {'userId': myUserId, 'partnerId': partnerId});
          HapticFeedback.heavyImpact();
          _showEmergencyDialog("KECELAKAAN TERDETEKSI", "HP lu ngedeteksi benturan keras. Peringatan udah dikirim ke pacar lu.", Colors.red[900]!);
        }
      }
    });
  }

  void triggerSOS() {
    if (partnerId == null) return;
    socket.emit('send-sos', {'userId': myUserId, 'partnerId': partnerId});
    HapticFeedback.vibrate();
    _showEmergencyDialog("SOS TERKIRIM", "Pacar lu udah dapet peringatan darurat. Tetap tenang.", Colors.red[900]!);
  }

  void sendPing() {
    if (partnerId == null) return;
    socket.emit('send-ping', {'senderId': myUserId, 'receiverId': partnerId});
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Ping terkirim!"), backgroundColor: Colors.green));
  }

  void sendMood(String mood) {
    if (partnerId == null) return;
    socket.emit('send-mood', {'userId': myUserId, 'partnerId': partnerId, 'mood': mood});
    setState(() => partnerMood = mood);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Mood lu udah diupdate!"), backgroundColor: Colors.purpleAccent));
  }

  void sendLoveNote(String text) {
    if (partnerId == null) return;
    socket.emit('send-note', {'userId': myUserId, 'partnerId': partnerId, 'text': text});
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Love Note terkirim!"), backgroundColor: Colors.pinkAccent));
  }

  void showLoveNoteDialog() {
    TextEditingController noteController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A24),
        title: const Text("Kirim Love Note 💌", style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: noteController,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(hintText: "Ketik pesan romantis...", hintStyle: TextStyle(color: Colors.grey)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Batal")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.pinkAccent),
            onPressed: () { sendLoveNote(noteController.text); Navigator.pop(context); },
            child: const Text("Kirim", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void showPairingDialog() {
    showDialog(context: context, barrierDismissible: false, builder: (context) => PairingDialog(socket: socket, myId: myUserId));
  }

  void setSafeZone(LatLng loc) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('safe_zone_lat', loc.latitude);
    await prefs.setDouble('safe_zone_lng', loc.longitude);
    setState(() => safeZone = loc);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Zona Aman berhasil di-set!"), backgroundColor: Colors.green));
  }

  void setAnniversaryDate(DateTime date) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('anniv_date', date.toIso8601String());
    setState(() => anniversaryDate = date);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          _currentIndex == 2 ? "Chat" : (_currentIndex == 3 ? "Profil" : "Dashboard"), 
          style: GoogleFonts.inter(fontWeight: FontWeight.w600)
        ),
        centerTitle: true,
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          DashboardScreen(
            myName: myName,
            partnerBattery: partnerBattery == 0 ? myBattery : partnerBattery,
            isCharging: isPartnerCharging,
            partnerSpeed: partnerSpeed,
            partnerActivity: partnerActivity,
            partnerLocation: partnerLocation,
            onPing: sendPing,
            onSOS: triggerSOS,
            customBgPath: customBgPath,
            isConnected: isSocketConnected,
            isPaired: partnerId != null,
            onPair: showPairingDialog,
            partnerMood: partnerMood,
            onSetMood: sendMood,
            anniversaryDate: anniversaryDate,
            onSendNote: showLoveNoteDialog,
          ),
          MapScreen(myLocation: myLocation, partnerLocation: partnerLocation, safeZone: safeZone, onSetSafeZone: setSafeZone),
          ChatScreen(socket: socket, myId: myUserId, partnerId: partnerId, messages: chatMessages, setMessages: (msg) { setState(() { chatMessages.add(msg); }); }),
          ProfileScreen(
            onBgChanged: (path) => setState(() => customBgPath = path),
            anniversaryDate: anniversaryDate,
            onDateChanged: setAnniversaryDate,
          ),
        ],
      ),
      bottomNavigationBar: GlassBottomNav(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
      ),
    );
  }
}

// (SISA KODE DASHBOARD, MAP, CHAT, PROFILE, DLL SAMA PERSIS KAYAK SEBELUMNYA)
// GUNAKAN KODE DARI PESAN SEBELUMNYA UNTUK BAGIAN INI
