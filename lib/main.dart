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
  final String backendUrl = 'https://backend-mobile-production.up.railway.app'; 
  
  late IO.Socket socket;
  String myUserId = ""; 
  String myName = "User";
  String? partnerId; 
  
  // State Data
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
  
  // State Safety & Geofence
  LatLng? safeZone;
  bool isInsideSafeZone = true;
  DateTime? lastCrashTime;

  // State Relationship (Tahap 7)
  String partnerMood = "😐"; // Default mood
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

    // Listeners Tahap 7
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
    
    Geolocator.getPositionStream(locationSettings: const LocationSettings(accuracy: Accuracy.high, distanceFilter: 10)).listen((pos) {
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
    userAccelerometerEvents.listen((event) {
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

  // Fungsi Tahap 7
  void sendMood(String mood) {
    if (partnerId == null) return;
    socket.emit('send-mood', {'userId': myUserId, 'partnerId': partnerId, 'mood': mood});
    setState(() => partnerMood = mood); // Update self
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

// ==========================================
// 3. PAIRING DIALOG
// ==========================================
class PairingDialog extends StatefulWidget {
  final IO.Socket socket;
  final String myId;
  const PairingDialog({super.key, required this.socket, required this.myId});

  @override
  State<PairingDialog> createState() => _PairingDialogState();
}

class _PairingDialogState extends State<PairingDialog> {
  String? myQrCode;
  bool isScanning = false;

  @override
  void initState() {
    super.initState();
    widget.socket.emit('generate-qr', widget.myId);
    widget.socket.on('qr-generated', (code) => setState(() => myQrCode = code));
    widget.socket.on('pair-failed', (msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.red)));
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF1A1A24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: isScanning 
          ? SizedBox(
              height: 400,
              child: Column(
                children: [
                  const Text("Arahkan kamera ke QR di HP pacar", style: TextStyle(color: Colors.white)),
                  const SizedBox(height: 10),
                  Expanded(
                    child: MobileScanner(
                      onDetect: (capture) {
                        for (final barcode in capture.barcodes) {
                          if (barcode.rawValue != null) {
                            widget.socket.emit('scan-qr', {'myId': widget.myId, 'partnerCode': barcode.rawValue});
                            setState(() => isScanning = false);
                          }
                        }
                      },
                    ),
                  ),
                  TextButton(onPressed: () => setState(() => isScanning = false), child: const Text("Batal Scan", style: TextStyle(color: Colors.redAccent))),
                ],
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text("Hubungkan dengan Pacar", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 20),
                if (myQrCode != null) ...[
                  Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)), child: QrImageView(data: myQrCode!, size: 200)),
                  const SizedBox(height: 10),
                  const Text("Minta pacar lu scan QR ini", style: TextStyle(color: Colors.grey)),
                ] else ...[ const CircularProgressIndicator(), const SizedBox(height: 10), const Text("Membuat QR...") ],
                const SizedBox(height: 20),
                const Text("ATAU", style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.pinkAccent, foregroundColor: Colors.white),
                  onPressed: () => setState(() => isScanning = true),
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text("Scan QR HP Pacar"),
                ),
                const SizedBox(height: 10),
                TextButton(onPressed: () => Navigator.pop(context), child: const Text("Tutup", style: TextStyle(color: Colors.grey))),
              ],
            ),
      ),
    );
  }
}

// ==========================================
// 4. DASHBOARD SCREEN
// ==========================================
class DashboardScreen extends StatelessWidget {
  final String myName;
  final int partnerBattery;
  final bool isCharging;
  final double partnerSpeed;
  final String partnerActivity;
  final LatLng? partnerLocation;
  final VoidCallback onPing;
  final VoidCallback onSOS;
  final String? customBgPath;
  final bool isConnected;
  final bool isPaired;
  final VoidCallback onPair;
  
  // Tahap 7 props
  final String partnerMood;
  final Function(String) onSetMood;
  final DateTime? anniversaryDate;
  final VoidCallback onSendNote;

  const DashboardScreen({
    super.key, required this.myName, required this.partnerBattery, required this.isCharging, 
    required this.partnerSpeed, required this.partnerActivity, 
    required this.partnerLocation, required this.onPing, required this.onSOS,
    this.customBgPath, required this.isConnected,
    required this.isPaired, required this.onPair,
    required this.partnerMood, required this.onSetMood, this.anniversaryDate, required this.onSendNote,
  });

  int getDaysTogether() {
    if (anniversaryDate == null) return 0;
    return DateTime.now().difference(anniversaryDate!).inDays;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: customBgPath != null 
            ? Image.file(File(customBgPath!), fit: BoxFit.cover, key: UniqueKey())
            : Image.network('https://images.unsplash.com/photo-1618005182384-a83a8bd57fbe?q=80&w=1000&auto=format&fit=crop', fit: BoxFit.cover),
        ),
        Positioned.fill(child: Container(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black.withOpacity(0.2), Colors.black.withOpacity(0.8)])))),
        SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Column(
              children: [
                _GlassCard(
                  child: Row(
                    children: [
                      const CircleAvatar(radius: 35, backgroundImage: NetworkImage('https://i.pravatar.cc/150?img=32')),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(myName, style: GoogleFonts.inter(fontSize: 22, fontWeight: FontWeight.bold)),
                                const SizedBox(width: 10),
                                Text(partnerMood, style: const TextStyle(fontSize: 24)), // Mood Pacar
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(isCharging ? Icons.battery_charging_full : Icons.battery_full, color: partnerBattery < 20 ? Colors.red : Colors.greenAccent, size: 16),
                                const SizedBox(width: 4),
                                Text("$partnerBattery%", style: TextStyle(color: Colors.grey[300], fontSize: 13)),
                                const SizedBox(width: 12),
                                const Icon(Icons.location_on, color: Colors.pinkAccent, size: 16),
                                const SizedBox(width: 4),
                                Text(partnerLocation != null ? "Live" : "Mencari...", style: TextStyle(color: Colors.grey[300], fontSize: 13)),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isConnected ? Colors.green.withOpacity(0.2) : Colors.grey.withOpacity(0.2), 
                          borderRadius: BorderRadius.circular(20), 
                          border: Border.all(color: isConnected ? Colors.greenAccent.withOpacity(0.5) : Colors.grey)
                        ),
                        child: Text(isConnected ? "Online" : "Offline", style: TextStyle(color: isConnected ? Colors.greenAccent : Colors.grey, fontSize: 12)),
                      )
                    ],
                  ),
                ),
                
                // Anniversary Card
                if (anniversaryDate != null) ...[
                  const SizedBox(height: 15),
                  _GlassCard(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.favorite, color: Colors.pinkAccent, size: 20),
                        const SizedBox(width: 8),
                        Text("${getDaysTogether()} Hari Bersama", style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.pinkAccent)),
                      ],
                    ),
                  ),
                ],

                if (!isPaired) ...[
                  const SizedBox(height: 15),
                  GestureDetector(
                    onTap: onPair,
                    child: _GlassCard(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text("Belum terhubung ke pacar", style: TextStyle(color: Colors.orangeAccent)),
                          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.orangeAccent), onPressed: onPair, child: const Text("Hubungkan", style: TextStyle(color: Colors.black))),
                        ],
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 15),
                Row(
                  children: [
                    Expanded(child: _GlassCard(padding: const EdgeInsets.symmetric(vertical: 25), child: Column(children: [const Icon(Icons.favorite, color: Colors.redAccent, size: 35), const SizedBox(height: 10), Text("86", style: GoogleFonts.inter(fontSize: 32, fontWeight: FontWeight.bold)), Text("BPM (Simulasi)", style: TextStyle(color: Colors.grey[300], fontSize: 12))]))),
                    const SizedBox(width: 15),
                    Expanded(child: _GlassCard(padding: const EdgeInsets.symmetric(vertical: 25), child: Column(children: [const Icon(Icons.speed, color: Colors.blueAccent, size: 35), const SizedBox(height: 10), Text(partnerSpeed.toStringAsFixed(0), style: GoogleFonts.inter(fontSize: 32, fontWeight: FontWeight.bold)), Text("km/h (Real)", style: TextStyle(color: Colors.grey[300], fontSize: 12))]))),
                  ],
                ),
                const SizedBox(height: 15),
                _GlassCard(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _ActivityIcon(icon: Icons.two_wheeler, label: "Motor", active: partnerActivity == "Motor / Mobil"),
                      _ActivityIcon(icon: Icons.directions_walk, label: "Jalan", active: partnerActivity == "Jalan Kaki"),
                      _ActivityIcon(icon: Icons.night_shelter, label: "Diam", active: partnerActivity == "Diam"),
                    ],
                  ),
                ),
                const SizedBox(height: 15),
                
                // --- MOOD SELECTOR ---
                _GlassCard(
                  child: Column(
                    children: [
                      const Text("Ganti Mood Lu:", style: TextStyle(fontSize: 12, color: Colors.grey)),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          GestureDetector(onTap: () => onSetMood("😭"), child: const Text("😭", style: TextStyle(fontSize: 32))),
                          GestureDetector(onTap: () => onSetMood("😡"), child: const Text("😡", style: TextStyle(fontSize: 32))),
                          GestureDetector(onTap: () => onSetMood("🥰"), child: const Text("🥰", style: TextStyle(fontSize: 32))),
                          GestureDetector(onTap: () => onSetMood("😐"), child: const Text("😐", style: TextStyle(fontSize: 32))),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 15),

                // --- TOMBOL NUDGE, LOVE NOTE & SOS ---
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: onPing,
                        child: _GlassCard(
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          child: Column(
                            children: [
                              const Icon(Icons.notifications_active, color: Colors.yellowAccent, size: 24),
                              const SizedBox(height: 5),
                              Text("Nudge", style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 12)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: onSendNote,
                        child: _GlassCard(
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          child: Column(
                            children: [
                              const Icon(Icons.mail, color: Colors.pinkAccent, size: 24),
                              const SizedBox(height: 5),
                              Text("Love Note", style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 12)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: onSOS,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          decoration: BoxDecoration(
                            color: Colors.redAccent,
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [BoxShadow(color: Colors.redAccent.withOpacity(0.5), blurRadius: 10, spreadRadius: 2)],
                          ),
                          child: const Center(child: Text("SOS", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 100),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ==========================================
// 5. MAP SCREEN
// ==========================================
class MapScreen extends StatelessWidget {
  final LatLng? myLocation;
  final LatLng? partnerLocation;
  final LatLng? safeZone;
  final Function(LatLng) onSetSafeZone;

  const MapScreen({super.key, this.myLocation, this.partnerLocation, this.safeZone, required this.onSetSafeZone});

  @override
  Widget build(BuildContext context) {
    final center = myLocation ?? const LatLng(-6.175392, 106.827153); 

    return Stack(
      children: [
        FlutterMap(
          options: MapOptions(initialCenter: center, initialZoom: 15.0),
          children: [
            TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.example.mobile_blog'),
            if (safeZone != null)
              CircleLayer(
                circles: [CircleMarker(point: safeZone!, color: Colors.green.withOpacity(0.2), borderColor: Colors.green, borderStrokeWidth: 2, radius: 500)],
              ),
            MarkerLayer(
              markers: [
                if (safeZone != null) Marker(point: safeZone!, width: 40, height: 40, child: const Icon(Icons.home, color: Colors.green, size: 30)),
                if (myLocation != null) Marker(point: myLocation!, width: 40, height: 40, child: const Icon(Icons.my_location, color: Colors.blueAccent, size: 30)),
                if (partnerLocation != null) Marker(point: partnerLocation!, width: 50, height: 50, child: const Icon(Icons.location_on, color: Colors.redAccent, size: 40)),
              ],
            ),
          ],
        ),
        if (myLocation != null)
          Positioned(
            bottom: 100, right: 20,
            child: FloatingActionButton.extended(
              backgroundColor: Colors.green,
              onPressed: () => onSetSafeZone(myLocation!),
              icon: const Icon(Icons.shield, color: Colors.white),
              label: const Text("Set Zona Aman", style: TextStyle(color: Colors.white)),
            ),
          ),
      ],
    );
  }
}

// ==========================================
// 6. CHAT SCREEN
// ==========================================
class ChatScreen extends StatefulWidget {
  final IO.Socket socket;
  final String myId;
  final String? partnerId;
  final List<Map<String, dynamic>> messages;
  final Function(Map<String, dynamic>) setMessages;

  const ChatScreen({super.key, required this.socket, required this.myId, required this.partnerId, required this.messages, required this.setMessages});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _msgController = TextEditingController();
  bool _showEmoji = false;

  void sendMessage() {
    if (_msgController.text.trim().isEmpty || widget.partnerId == null) return;
    widget.socket.emit('send-message', {'senderId': widget.myId, 'receiverId': widget.partnerId, 'text': _msgController.text});
    widget.setMessages({'sender': 'me', 'text': _msgController.text});
    _msgController.clear();
    setState(() { _showEmoji = false; });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (widget.partnerId == null) const Padding(padding: EdgeInsets.only(top: 80), child: Text("Hubungkan ke pacar dulu buat mulai chat.", style: TextStyle(color: Colors.orangeAccent))),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(top: 80, left: 15, right: 15, bottom: 15),
            itemCount: widget.messages.length,
            itemBuilder: (context, index) {
              final isMe = widget.messages[index]['sender'] == 'me';
              return Align(
                alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
                  decoration: BoxDecoration(color: isMe ? Colors.pinkAccent.withOpacity(0.8) : Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(20)),
                  child: Text(widget.messages[index]['text'], style: const TextStyle(color: Colors.white, fontSize: 16)),
                ),
              );
            },
          ),
        ),
        if (_showEmoji) SizedBox(height: 250, child: EmojiPicker(onEmojiSelected: (category, emoji) => setState(() { _msgController.text += emoji.emoji; }))),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          color: Colors.black.withOpacity(0.5),
          child: Row(
            children: [
              IconButton(icon: Icon(_showEmoji ? Icons.keyboard : Icons.emoji_emotions_outlined, color: Colors.white), onPressed: () => setState(() => _showEmoji = !_showEmoji)),
              Expanded(
                child: TextField(
                  controller: _msgController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(hintText: "Ketik pesan...", hintStyle: const TextStyle(color: Colors.grey), filled: true, fillColor: Colors.white.withOpacity(0.1), border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 20)),
                ),
              ),
              IconButton(icon: const Icon(Icons.send, color: Colors.pinkAccent), onPressed: sendMessage),
            ],
          ),
        ),
      ],
    );
  }
}

// ==========================================
// 7. PROFILE SCREEN
// ==========================================
class ProfileScreen extends StatefulWidget {
  final Function(String) onBgChanged;
  final DateTime? anniversaryDate;
  final Function(DateTime) onDateChanged;
  
  const ProfileScreen({super.key, required this.onBgChanged, this.anniversaryDate, required this.onDateChanged});
  
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final ImagePicker _picker = ImagePicker();

  Future<void> changeBackground() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('custom_bg', image.path);
      widget.onBgChanged(image.path); 
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Latar belakang diubah! Cek tab Home.")));
    }
  }

  Future<void> pickDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: widget.anniversaryDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      widget.onDateChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Center(child: CircleAvatar(radius: 50, backgroundImage: NetworkImage('https://i.pravatar.cc/150?img=32'))),
          const SizedBox(height: 20),
          const Center(child: Text("Profil", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold))),
          const SizedBox(height: 40),
          _buildSettingsTile(Icons.wallpaper, "Ganti Latar Belakang", changeBackground),
          _buildSettingsTile(
            Icons.calendar_month, 
            widget.anniversaryDate == null ? "Set Tanggal Jadian" : "Ubah Tanggal Jadian", 
            pickDate
          ),
          _buildSettingsTile(Icons.notifications, "Suara Notifikasi", () {}),
          _buildSettingsTile(Icons.lock, "Ubah Password", () {}),
          _buildSettingsTile(Icons.logout, "Logout", () {
            SharedPreferences.getInstance().then((prefs) {
              prefs.clear();
              Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
            });
          }, color: Colors.redAccent),
        ],
      ),
    );
  }

  Widget _buildSettingsTile(IconData icon, String title, VoidCallback onTap, {Color color = Colors.white}) {
    return Card(
      color: Colors.white.withOpacity(0.05),
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(leading: Icon(icon, color: color), title: Text(title, style: TextStyle(color: color)), trailing: const Icon(Icons.chevron_right, color: Colors.grey), onTap: onTap),
    );
  }
}

// ==========================================
// WIDGET PENDUKUNG
// ==========================================
class _GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const _GlassCard({required this.child, this.padding = const EdgeInsets.all(20)});
  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(padding: padding, decoration: BoxDecoration(color: Colors.white.withOpacity(0.08), borderRadius: BorderRadius.circular(24), border: Border.all(color: Colors.white.withOpacity(0.15), width: 1.5)), child: child),
      ),
    );
  }
}

class _ActivityIcon extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  const _ActivityIcon({required this.icon, required this.label, required this.active});
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: active ? Colors.orangeAccent.withOpacity(0.2) : Colors.transparent, shape: BoxShape.circle, border: Border.all(color: active ? Colors.orangeAccent : Colors.white.withOpacity(0.1), width: 1)), child: Icon(icon, color: active ? Colors.orangeAccent : Colors.grey, size: 28)),
        const SizedBox(height: 8),
        Text(label, style: TextStyle(color: active ? Colors.white : Colors.grey, fontSize: 12, fontWeight: active ? FontWeight.bold : FontWeight.normal)),
      ],
    );
  }
}

class GlassBottomNav extends StatelessWidget {
  final int currentIndex;
  final Function(int) onTap;
  const GlassBottomNav({super.key, required this.currentIndex, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 20, right: 20, bottom: 20),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(30), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.3), blurRadius: 20, offset: const Offset(0, 10))]),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            height: 65,
            decoration: BoxDecoration(color: Colors.white.withOpacity(0.1), border: Border.all(color: Colors.white.withOpacity(0.15), width: 1), borderRadius: BorderRadius.circular(30)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _NavItem(icon: Icons.home_filled, label: "Home", active: currentIndex == 0, onTap: () => onTap(0)),
                _NavItem(icon: Icons.map_outlined, label: "Lokasi", active: currentIndex == 1, onTap: () => onTap(1)),
                _NavItem(icon: Icons.chat_bubble_outline, label: "Chat", active: currentIndex == 2, onTap: () => onTap(2)),
                _NavItem(icon: Icons.person_outline, label: "Profil", active: currentIndex == 3, onTap: () => onTap(3)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _NavItem({required this.icon, required this.label, required this.active, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: active ? Colors.white : Colors.grey[400], size: 24),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: active ? Colors.white : Colors.grey[400], fontSize: 10, fontWeight: active ? FontWeight.bold : FontWeight.normal)),
        ],
      ),
    );
  }
}
