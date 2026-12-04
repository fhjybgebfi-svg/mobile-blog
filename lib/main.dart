import 'dart:io';
import 'dart:ui';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:geolocator/geolocator.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:battery_plus/battery_plus.dart';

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
// 1. LOGIN SCREEN (Simulasi Google)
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
    await prefs.setBool('isLoggedIn', true);
    await prefs.setString('myId', DateTime.now().millisecondsSinceEpoch.toString()); // ID unik sementara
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
// 2. MAIN NAVIGATOR & SOCKET STATE
// ==========================================
class MainNavigator extends StatefulWidget {
  const MainNavigator({super.key});
  @override
  State<MainNavigator> createState() => _MainNavigatorState();
}

class _MainNavigatorState extends State<MainNavigator> {
  int _currentIndex = 0;
  
  // URL RAILWAY LU UDAH MASUK DI SINI
  final String backendUrl = 'https://backend-mobile-production.up.railway.app'; 
  
  late IO.Socket socket;
  String myUserId = "user_A"; 
  String partnerId = "user_B"; // Di aplikasi nyata, ini didapat dari Scan QR

  // State Data Real-time
  LatLng? myLocation;
  LatLng? partnerLocation;
  double partnerSpeed = 0.0;
  int partnerBattery = 100;
  bool isPartnerCharging = false;
  String partnerActivity = "Diam";
  List<Map<String, dynamic>> chatMessages = [];

  @override
  void initState() {
    super.initState();
    initSocket();
    startLocationTracking();
    startBatteryTracking();
  }

  void initSocket() {
    socket = IO.io(backendUrl, IO.OptionBuilder().setTransports(['websocket']).build());
    
    socket.onConnect((_) {
      print("Connected to Socket!");
      socket.emit('join', myUserId);
    });

    socket.on('receive-location', (data) {
      setState(() {
        partnerLocation = LatLng(data['lat'], data['lng']);
        partnerSpeed = data['speed'];
        if (partnerSpeed > 25) {
          partnerActivity = "Motor / Mobil";
        } else if (partnerSpeed > 5) {
          partnerActivity = "Jalan Kaki";
        } else {
          partnerActivity = "Diam";
        }
      });
    });

    socket.on('receive-battery', (data) {
      setState(() {
        partnerBattery = data['level'];
        isPartnerCharging = data['isCharging'];
      });
    });

    socket.on('receive-message', (data) {
      setState(() {
        chatMessages.add({'sender': 'partner', 'text': data['text']});
      });
    });

    socket.on('receive-ping', (data) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Pacar lu nge-ping! Semangat!"), backgroundColor: Colors.pinkAccent));
    });
  }

  void startLocationTracking() async {
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }
    
    Geolocator.getPositionStream(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10)).listen((pos) {
      setState(() {
        myLocation = LatLng(pos.latitude, pos.longitude);
      });
      socket.emit('send-location', {
        'userId': myUserId,
        'partnerId': partnerId,
        'lat': pos.latitude,
        'lng': pos.longitude,
        'speed': pos.speed * 3.6, // m/s ke km/h
      });
    });
  }

  void startBatteryTracking() async {
    Battery battery = Battery();
    battery.onBatteryStateChanged.listen((state) async {
      int level = await battery.batteryLevel;
      bool charging = (state == BatteryState.charging || state == BatteryState.full);
      socket.emit('send-battery', {
        'userId': myUserId,
        'partnerId': partnerId,
        'level': level,
        'isCharging': charging,
      });
    });
  }

  void sendPing() {
    socket.emit('send-ping', {'senderId': myUserId, 'receiverId': partnerId});
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Ping terkirim!"), backgroundColor: Colors.green));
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
            partnerBattery: partnerBattery,
            isCharging: isPartnerCharging,
            partnerSpeed: partnerSpeed,
            partnerActivity: partnerActivity,
            partnerLocation: partnerLocation,
            onPing: sendPing,
          ),
          MapScreen(myLocation: myLocation, partnerLocation: partnerLocation),
          ChatScreen(socket: socket, myId: myUserId, partnerId: partnerId, messages: chatMessages, setMessages: (msg) { setState(() { chatMessages.add(msg); }); }),
          const ProfileScreen(),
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
// 3. DASHBOARD SCREEN
// ==========================================
class DashboardScreen extends StatefulWidget {
  final int partnerBattery;
  final bool isCharging;
  final double partnerSpeed;
  final String partnerActivity;
  final LatLng? partnerLocation;
  final VoidCallback onPing;

  const DashboardScreen({
    super.key, required this.partnerBattery, required this.isCharging, 
    required this.partnerSpeed, required this.partnerActivity, 
    required this.partnerLocation, required this.onPing
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String? customBgPath;

  @override
  void initState() {
    super.initState();
    loadBackground();
  }

  void loadBackground() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      customBgPath = prefs.getString('custom_bg');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: customBgPath != null 
            ? Image.file(File(customBgPath!), fit: BoxFit.cover)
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
                            Text("Sarah", style: GoogleFonts.inter(fontSize: 22, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(widget.isCharging ? Icons.battery_charging_full : Icons.battery_full, color: widget.partnerBattery < 20 ? Colors.red : Colors.greenAccent, size: 16),
                                const SizedBox(width: 4),
                                Text("${widget.partnerBattery}%", style: TextStyle(color: Colors.grey[300], fontSize: 13)),
                                const SizedBox(width: 12),
                                const Icon(Icons.location_on, color: Colors.pinkAccent, size: 16),
                                const SizedBox(width: 4),
                                Text(widget.partnerLocation != null ? "Live" : "Mencari...", style: TextStyle(color: Colors.grey[300], fontSize: 13)),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: Colors.green.withOpacity(0.2), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.greenAccent.withOpacity(0.5))),
                        child: const Text("Online", style: TextStyle(color: Colors.greenAccent, fontSize: 12)),
                      )
                    ],
                  ),
                ),
                const SizedBox(height: 15),
                Row(
                  children: [
                    Expanded(child: _GlassCard(padding: const EdgeInsets.symmetric(vertical: 25), child: Column(children: [const Icon(Icons.favorite, color: Colors.redAccent, size: 35), const SizedBox(height: 10), Text("86", style: GoogleFonts.inter(fontSize: 32, fontWeight: FontWeight.bold)), Text("BPM (Simulasi)", style: TextStyle(color: Colors.grey[300], fontSize: 12))]))),
                    const SizedBox(width: 15),
                    Expanded(child: _GlassCard(padding: const EdgeInsets.symmetric(vertical: 25), child: Column(children: [const Icon(Icons.speed, color: Colors.blueAccent, size: 35), const SizedBox(height: 10), Text(widget.partnerSpeed.toStringAsFixed(0), style: GoogleFonts.inter(fontSize: 32, fontWeight: FontWeight.bold)), Text("km/h (Real)", style: TextStyle(color: Colors.grey[300], fontSize: 12))]))),
                  ],
                ),
                const SizedBox(height: 15),
                _GlassCard(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _ActivityIcon(icon: Icons.two_wheeler, label: "Motor", active: widget.partnerActivity == "Motor / Mobil"),
                      _ActivityIcon(icon: Icons.directions_walk, label: "Jalan", active: widget.partnerActivity == "Jalan Kaki"),
                      _ActivityIcon(icon: Icons.night_shelter, label: "Diam", active: widget.partnerActivity == "Diam"),
                    ],
                  ),
                ),
                const SizedBox(height: 15),
                _GlassCard(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text("Kirim Getaran (Nudge)", style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
                      IconButton(onPressed: widget.onPing, icon: const Icon(Icons.notifications_active, color: Colors.yellowAccent, size: 30)),
                    ],
                  ),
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
// 4. MAP SCREEN (OpenStreetMap)
// ==========================================
class MapScreen extends StatelessWidget {
  final LatLng? myLocation;
  final LatLng? partnerLocation;

  const MapScreen({super.key, this.myLocation, this.partnerLocation});

  @override
  Widget build(BuildContext context) {
    final center = myLocation ?? const LatLng(-6.175392, 106.827153); 

    return FlutterMap(
      options: MapOptions(
        initialCenter: center,
        initialZoom: 15.0,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.example.mobile_blog',
        ),
        MarkerLayer(
          markers: [
            if (myLocation != null)
              Marker(
                point: myLocation!,
                width: 40, height: 40,
                child: const Icon(Icons.my_location, color: Colors.blueAccent, size: 30),
              ),
            if (partnerLocation != null)
              Marker(
                point: partnerLocation!,
                width: 50, height: 50,
                child: const Icon(Icons.location_on, color: Colors.redAccent, size: 40),
              ),
          ],
        ),
      ],
    );
  }
}

// ==========================================
// 5. CHAT SCREEN
// ==========================================
class ChatScreen extends StatefulWidget {
  final IO.Socket socket;
  final String myId;
  final String partnerId;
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
    if (_msgController.text.trim().isEmpty) return;
    widget.socket.emit('send-message', {'senderId': widget.myId, 'receiverId': widget.partnerId, 'text': _msgController.text});
    widget.setMessages({'sender': 'me', 'text': _msgController.text});
    _msgController.clear();
    setState(() { _showEmoji = false; });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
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
        if (_showEmoji)
          SizedBox(height: 250, child: EmojiPicker(onEmojiSelected: (category, emoji) => setState(() { _msgController.text += emoji.emoji; }))),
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
// 6. PROFILE SCREEN
// ==========================================
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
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
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Latar belakang diubah! Cek tab Home.")));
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
          const Center(child: Text("Sarah", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold))),
          const Center(child: Text("sarah@email.com", style: TextStyle(color: Colors.grey))),
          const SizedBox(height: 40),
          _buildSettingsTile(Icons.wallpaper, "Ganti Latar Belakang", changeBackground),
          _buildSettingsTile(Icons.notifications, "Suara Notifikasi", () {}),
          _buildSettingsTile(Icons.lock, "Ubah Password", () {}),
          _buildSettingsTile(Icons.logout, "Logout", () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen())), color: Colors.redAccent),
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
