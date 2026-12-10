// =============================================================
// RS AUTO SCAN - Car Diagnostic
// Step 1: all screens + DEMO MODE (no real Bluetooth yet)
// =============================================================
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RsAutoScanApp());
}

// -------------------------------------------------------------
// COLORS
// -------------------------------------------------------------
const Color kDark = Color(0xFF0B1426);
const Color kBlue = Color(0xFF1565C0);
const Color kOrange = Color(0xFFF57C00);
const Color kYellow = Color(0xFFFFC107);

// -------------------------------------------------------------
// STORAGE (saves text on the phone)
// -------------------------------------------------------------
class Store {
  static Future<String?> read(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  static Future<void> write(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }
}

// -------------------------------------------------------------
// BRANDS AND MODELS
// -------------------------------------------------------------
class Brand {
  final String name;
  final Color color;
  final List<String> models;
  const Brand(this.name, this.color, this.models);
}

// First 6 brands are shown as big cards on the Home screen.
const List<Brand> brands = [
  Brand('Toyota', Color(0xFF1565C0), [
    'Allion', 'Premio', 'Axio', 'Corolla', 'Corolla Cross', 'Aqua', 'Prius',
    'Noah', 'Voxy', 'Esquire', 'Sienta', 'Hiace', 'Harrier', 'RAV4',
    'Land Cruiser Prado', 'C-HR', 'Raize', 'Yaris', 'Camry', 'Fielder',
  ]),
  Brand('Honda', Color(0xFFD81B60), [
    'Grace/City', 'Civic', 'Vezel', 'Fit Hybrid', 'CR-V', 'HR-V', 'Insight',
    'BR-V',
  ]),
  Brand('Nissan', Color(0xFFEF6C00), [
    'X-Trail', 'Sunny', 'Note e-POWER', 'Dayz', 'Leaf (EV)', 'Juke', 'March',
    'Patrol',
  ]),
  Brand('Mitsubishi', Color(0xFF2E7D32), [
    'Pajero', 'Outlander', 'Xpander', 'Lancer', 'Eclipse Cross',
  ]),
  Brand('BYD Electric', Color(0xFF6A1B9A), [
    'Atto 3', 'Dolphin', 'Seal', 'Seal U', 'M6', 'Atto 2',
  ]),
  Brand('Suzuki', Color(0xFF00838F), [
    'Alto', 'Swift', 'Wagon R', 'Ciaz', 'Ertiga', 'Solio', 'Grand Vitara',
  ]),
  Brand('Hyundai', Color(0xFF283593), [
    'Tucson', 'Elantra', 'Sonata', 'Creta', 'Kona Electric', 'Ioniq 6',
  ]),
  Brand('Kia', Color(0xFFB71C1C), ['Sportage', 'Seltos', 'Sonet', 'Sorento']),
  Brand('Mazda', Color(0xFF5D4037), ['Axela', 'CX-5', 'CX-60', 'Mazda 3']),
  Brand('MG Electric', Color(0xFF00695C), ['ZS EV', 'Windsor EV']),
  Brand('Lexus', Color(0xFF455A64), ['RX', 'NX', 'ES', 'UX']),
  Brand('BMW', Color(0xFF0277BD), ['X1', 'X5', '3-Series', '5-Series']),
  Brand('Mercedes', Color(0xFF37474F), ['C-Class', 'E-Class', 'GLE']),
];

// Guess the fuel type. The mechanic can always change it.
String guessFuel(String brand, String model) {
  const electric = [
    'Leaf (EV)', 'Kona Electric', 'Ioniq 6', 'ZS EV', 'Windsor EV',
    'Atto 3', 'Dolphin', 'Seal', 'Atto 2',
  ];
  const hybrid = ['Aqua', 'Prius', 'Fit Hybrid', 'Insight', 'Note e-POWER'];
  if (electric.contains(model)) return 'Electric';
  if (hybrid.contains(model)) return 'Hybrid';
  return 'Petrol';
}

// -------------------------------------------------------------
// DTC (fault code) MEANINGS IN BENGALI
// -------------------------------------------------------------
const Map<String, String> dtcBn = {
  'P0010': 'Intake VVT সোলেনয়েড সার্কিট সমস্যা - Oil Control Valve ও তার চেক করুন',
  'P0011': 'Intake ক্যাম টাইমিং বেশি এডভান্স - ইঞ্জিন অয়েল ও VVT Valve চেক করুন',
  'P0016': 'Crank ও Cam সিগনাল মিলছে না - Timing Chain ও সেন্সর চেক করুন',
  'P0100': 'MAF সেন্সর সার্কিট সমস্যা - সেন্সর ও কানেক্টর চেক করুন',
  'P0101': 'MAF রিডিং ঠিক নেই - Air Filter, লিক, MAF পরিষ্কার চেক করুন',
  'P0113': 'Intake Air Temp সেন্সর সিগনাল হাই - সেন্সর ও তার চেক করুন',
  'P0115': 'Coolant Temp সেন্সর সার্কিট সমস্যা',
  'P0117': 'Coolant Temp সেন্সর সিগনাল লো - তার শর্ট কিনা চেক করুন',
  'P0118': 'Coolant Temp সেন্সর সিগনাল হাই - তার ছেঁড়া কিনা চেক করুন',
  'P0121': 'Throttle Position সেন্সর রিডিং ঠিক নেই',
  'P0128': 'ইঞ্জিন ঠিকমতো গরম হচ্ছে না - Thermostat চেক করুন',
  'P0130': 'O2 সেন্সর সার্কিট সমস্যা (Bank 1 Sensor 1)',
  'P0135': 'O2 সেন্সর হিটার সমস্যা (Bank 1 Sensor 1)',
  'P0136': 'O2 সেন্সর সার্কিট সমস্যা (Bank 1 Sensor 2)',
  'P0171': 'মিক্সচার Lean (Bank 1) - Air লিক, MAF, Fuel Pump চেক করুন',
  'P0172': 'মিক্সচার Rich (Bank 1) - Injector, MAF, O2 সেন্সর চেক করুন',
  'P0300': 'Random মিসফায়ার - Plug / Coil / Fuel Pressure চেক করুন',
  'P0301': 'সিলিন্ডার ১ মিসফায়ার - Spark Plug / Coil / Injector চেক করুন',
  'P0302': 'সিলিন্ডার ২ মিসফায়ার - Spark Plug / Coil / Injector চেক করুন',
  'P0303': 'সিলিন্ডার ৩ মিসফায়ার - Spark Plug / Coil / Injector চেক করুন',
  'P0304': 'সিলিন্ডার ৪ মিসফায়ার - Spark Plug / Coil / Injector চেক করুন',
  'P0325': 'Knock সেন্সর সার্কিট সমস্যা',
  'P0335': 'Crankshaft সেন্সর সার্কিট সমস্যা - সেন্সর ও তার চেক করুন',
  'P0340': 'Camshaft সেন্সর সার্কিট সমস্যা - সেন্সর ও তার চেক করুন',
  'P0401': 'EGR ফ্লো কম - EGR Valve ও পাইপ পরিষ্কার করুন',
  'P0420': 'Catalytic Converter দুর্বল - আগে Exhaust লিক ও O2 সেন্সর চেক করুন',
  'P0441': 'EVAP পার্জ ফ্লো ঠিক নেই - Purge Valve ও হোস চেক করুন',
  'P0455': 'EVAP বড় লিক - Fuel Cap ও হোস চেক করুন',
  'P0500': 'Vehicle Speed সেন্সর সমস্যা',
  'P0505': 'Idle Control সমস্যা - Throttle Body পরিষ্কার ও লিক চেক করুন',
  'P0562': 'সিস্টেম ভোল্টেজ কম - Battery / Alternator চেক করুন',
  'P0563': 'সিস্টেম ভোল্টেজ বেশি - Alternator Regulator চেক করুন',
  'P0700': 'Transmission সিস্টেমে ফল্ট আছে - TCM কোড আলাদা করে পড়ুন',
  'P0A08': 'DC-DC Converter সমস্যা (Hybrid/EV)',
  'P0A7F': 'Hybrid Battery দুর্বল হয়ে গেছে',
  'P0A80': 'Hybrid Battery খারাপ - Block voltage চেক করে প্যাক রিপেয়ার/বদল করুন',
  'P0A93': 'Inverter Cooling সমস্যা - Inverter Water Pump ও Coolant চেক করুন',
  'P0A94': 'DC-DC Converter পারফরম্যান্স সমস্যা',
  'P0AA6': 'High Voltage ইনসুলেশন লিক - বিপদ! শুধু HV ট্রেনিং পাওয়া লোক হাত দেবেন',
  'P3000': 'HV Battery সিস্টেম ফল্ট (Toyota) - সাব-কোড চেক করুন',
};

// Used when a code is not in our list.
String meaningOf(String code) {
  final known = dtcBn[code];
  if (known != null) return known;
  String area = 'অজানা সিস্টেম';
  if (code.startsWith('P')) area = 'Engine / Transmission';
  if (code.startsWith('C')) area = 'Chassis';
  if (code.startsWith('B')) area = 'Body';
  if (code.startsWith('U')) area = 'Network / Communication';
  return '$area কোড - এই কোডের অর্থ অ্যাপে নেই। Service manual দেখুন।';
}

// -------------------------------------------------------------
// OBD CONNECTION
// In Step 2 we add a real Bluetooth class with the same 3 methods.
// -------------------------------------------------------------
class LiveData {
  final int rpm, coolant, speed;
  final double voltage, hvVoltage, hvTemp, hvPercent;
  const LiveData(this.rpm, this.coolant, this.speed, this.voltage,
      this.hvVoltage, this.hvTemp, this.hvPercent);
}

abstract class ObdLink {
  Future<List<String>> readCodes(); // real car: command 03
  Future<void> clearCodes(); // real car: command 04
  Future<LiveData> readLive(); // real car: 010C, 0105, 010D, 0142
}

// Fake car for testing without an adapter.
class DemoLink implements ObdLink {
  final String fuel;
  final Random _r = Random();
  bool _cleared = false;
  DemoLink(this.fuel);

  @override
  Future<List<String>> readCodes() async {
    await Future.delayed(const Duration(seconds: 2));
    if (_cleared) return [];
    if (fuel == 'Hybrid') return ['P0A80', 'P3000'];
    if (fuel == 'Electric') return ['P0AA6', 'P0A94'];
    return ['P0301', 'P0171'];
  }

  @override
  Future<void> clearCodes() async {
    await Future.delayed(const Duration(seconds: 1));
    _cleared = true;
  }

  @override
  Future<LiveData> readLive() async {
    final electric = fuel == 'Electric';
    return LiveData(
      electric ? 0 : 750 + _r.nextInt(120),
      electric ? 35 + _r.nextInt(4) : 86 + _r.nextInt(6),
      0,
      13.8 + _r.nextDouble() * 0.4,
      (electric ? 390 : 201) + _r.nextDouble() * 4,
      32 + _r.nextDouble() * 3,
      58 + _r.nextDouble() * 3,
    );
  }
}

// -------------------------------------------------------------
// APP STATE (selected car, current tab, history)
// -------------------------------------------------------------
class Car {
  final String brand, model, fuel;
  final int year;
  const Car(this.brand, this.model, this.fuel, this.year);
  String get title => '$brand $model $year ($fuel)';
}

class ScanRecord {
  final String car, date;
  final List<String> codes;
  ScanRecord(this.car, this.date, this.codes);

  Map<String, dynamic> toJson() => {'car': car, 'date': date, 'codes': codes};

  static ScanRecord fromJson(Map<String, dynamic> j) =>
      ScanRecord(j['car'], j['date'], List<String>.from(j['codes']));
}

class AppState extends ChangeNotifier {
  int tab = 0;
  Car? car;
  ObdLink? link;
  List<ScanRecord> history = [];
  String garage = '';

  void openTab(int i) {
    tab = i;
    notifyListeners();
  }

  void selectCar(Car c) {
    car = c;
    link = DemoLink(c.fuel); // Step 2: use Bluetooth link when connected
    tab = 1; // go to Scan screen
    notifyListeners();
  }

  Future<void> load() async {
    try {
      garage = await Store.read('garage') ?? '';
      final text = await Store.read('history');
      if (text != null) {
        history = (jsonDecode(text) as List)
            .map((e) => ScanRecord.fromJson(e))
            .toList();
      }
    } catch (e) {
      debugPrint('Load failed: $e');
    }
    notifyListeners();
  }

  Future<void> _saveHistory() async {
    try {
      await Store.write(
          'history', jsonEncode(history.map((e) => e.toJson()).toList()));
    } catch (e) {
      debugPrint('Save failed: $e');
    }
  }

  Future<void> addScan(String carName, List<String> codes) async {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final date =
        '${two(n.day)}/${two(n.month)}/${n.year}  ${two(n.hour)}:${two(n.minute)}';
    history.insert(0, ScanRecord(carName, date, codes));
    if (history.length > 20) history = history.sublist(0, 20); // keep last 20
    notifyListeners();
    await _saveHistory();
  }

  Future<void> clearHistory() async {
    history = [];
    notifyListeners();
    await _saveHistory();
  }

  Future<void> saveGarage(String name) async {
    garage = name;
    notifyListeners();
    try {
      await Store.write('garage', name);
    } catch (e) {
      debugPrint('Save failed: $e');
    }
  }
}

final AppState app = AppState();

// -------------------------------------------------------------
// APP ROOT
// -------------------------------------------------------------
class RsAutoScanApp extends StatelessWidget {
  const RsAutoScanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RS Auto Scan',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: kBlue,
        scaffoldBackgroundColor: kDark,
      ),
      home: const MainShell(),
    );
  }
}

// Main screen with bottom navigation.
class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  @override
  void initState() {
    super.initState();
    app.load();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        // Not const, so the open page refreshes when data changes.
        final pages = <Widget>[HomePage(), ScanPage(), HistoryPage(), ProfilePage()];
        return Scaffold(
          body: SafeArea(child: pages[app.tab]),
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: app.tab,
            onTap: app.openTab,
            type: BottomNavigationBarType.fixed,
            backgroundColor: const Color(0xFF111D33),
            selectedItemColor: kYellow,
            unselectedItemColor: Colors.white60,
            iconSize: 30,
            items: const [
              BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
              BottomNavigationBarItem(icon: Icon(Icons.search), label: 'Scan'),
              BottomNavigationBarItem(
                  icon: Icon(Icons.history), label: 'History'),
              BottomNavigationBarItem(
                  icon: Icon(Icons.person), label: 'Profile'),
            ],
          ),
        );
      },
    );
  }
}

// -------------------------------------------------------------
// SHARED WIDGETS
// -------------------------------------------------------------
class BigButton extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap; // null = disabled
  const BigButton(this.text, this.icon, this.color, this.onTap, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SizedBox(
        width: double.infinity,
        height: 70,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18)),
          ),
          onPressed: onTap,
          icon: Icon(icon, size: 30),
          label: Text(text,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }
}

class DemoBanner extends StatelessWidget {
  const DemoBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
          color: kYellow, borderRadius: BorderRadius.circular(12)),
      child: const Text('DEMO MODE - এটা আসল গাড়ির data না',
          textAlign: TextAlign.center,
          style: TextStyle(
              color: Colors.black,
              fontSize: 16,
              fontWeight: FontWeight.bold)),
    );
  }
}

// -------------------------------------------------------------
// LOGO (drawn with code, no image file needed)
// -------------------------------------------------------------
class AppLogo extends StatelessWidget {
  const AppLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: CustomPaint(
        painter: LogoBackground(),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(
            children: [
              const Text.rich(
                TextSpan(children: [
                  TextSpan(text: 'R', style: TextStyle(color: Colors.blue)),
                  TextSpan(text: 'S', style: TextStyle(color: kOrange)),
                ]),
                style: TextStyle(
                    fontSize: 64,
                    height: 1.0,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic),
              ),
              const SizedBox(height: 8),
              CustomPaint(size: const Size(130, 80), painter: EnginePainter()),
              const SizedBox(height: 8),
              const Text('RS AUTO SCAN',
                  style: TextStyle(
                      fontSize: 24,
                      letterSpacing: 2,
                      fontWeight: FontWeight.bold,
                      color: Colors.white)),
              const Text('Car Diagnostic',
                  style: TextStyle(fontSize: 14, color: Colors.white70)),
            ],
          ),
        ),
      ),
    );
  }
}

// Yellow check-engine symbol with the word CHECK inside.
class EnginePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final p = Path()
      ..moveTo(w * .30, h * .02)
      ..lineTo(w * .66, h * .02)
      ..lineTo(w * .66, h * .13)
      ..lineTo(w * .54, h * .13)
      ..lineTo(w * .54, h * .24)
      ..lineTo(w * .72, h * .24)
      ..lineTo(w * .82, h * .40)
      ..lineTo(w * .88, h * .40)
      ..lineTo(w * .88, h * .28)
      ..lineTo(w * .99, h * .28)
      ..lineTo(w * .99, h * .88)
      ..lineTo(w * .88, h * .88)
      ..lineTo(w * .88, h * .74)
      ..lineTo(w * .82, h * .74)
      ..lineTo(w * .72, h * .98)
      ..lineTo(w * .30, h * .98)
      ..lineTo(w * .18, h * .78)
      ..lineTo(w * .11, h * .78)
      ..lineTo(w * .11, h * .88)
      ..lineTo(w * .01, h * .88)
      ..lineTo(w * .01, h * .36)
      ..lineTo(w * .11, h * .36)
      ..lineTo(w * .11, h * .50)
      ..lineTo(w * .18, h * .50)
      ..lineTo(w * .18, h * .24)
      ..lineTo(w * .42, h * .24)
      ..lineTo(w * .42, h * .13)
      ..lineTo(w * .30, h * .13)
      ..close();
    canvas.drawPath(p, Paint()..color = kYellow);

    final tp = TextPainter(
      text: const TextSpan(
          text: 'CHECK',
          style: TextStyle(
              color: Colors.black,
              fontSize: 18,
              fontWeight: FontWeight.w900)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((w - tp.width) / 2, h * .60 - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// Background: engine pistons and blue circuit lines.
class LogoBackground extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF07101F));

    // Pistons on both sides
    final metal = Paint()..color = const Color(0xFF2B3A52);
    final groove = Paint()
      ..color = const Color(0xFF07101F)
      ..strokeWidth = 3;
    for (final x in [w * .10, w * .90]) {
      final y = h * .30;
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(x, y), width: 46, height: 44),
              const Radius.circular(6)),
          metal);
      for (final dy in [-12.0, -5.0]) {
        canvas.drawLine(
            Offset(x - 23, y + dy), Offset(x + 23, y + dy), groove);
      }
      canvas.drawRect(Rect.fromLTWH(x - 6, y + 20, 12, 50), metal);
      canvas.drawCircle(Offset(x, y + 74), 14, metal);
      canvas.drawCircle(
          Offset(x, y + 74), 6, Paint()..color = const Color(0xFF07101F));
    }

    // Circuit lines
    final line = Paint()
      ..color = const Color(0x882196F3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final dot = Paint()..color = const Color(0xFF42A5F5);
    for (final f in [.12, .50, .88]) {
      for (final left in [true, false]) {
        final start = left ? 0.0 : w;
        final dir = left ? 1.0 : -1.0;
        final y = h * f;
        final end = Offset(start + dir * w * .27, y + 14);
        canvas.drawPath(
            Path()
              ..moveTo(start, y)
              ..lineTo(start + dir * w * .18, y)
              ..lineTo(end.dx, end.dy),
            line);
        canvas.drawCircle(end, 3, dot);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// -------------------------------------------------------------
// STEP 1: HOME - select brand
// -------------------------------------------------------------
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  Widget brandCard(BuildContext context, Brand b, double height, double font) {
    return Material(
      color: b.color,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => ModelPage(b))),
        child: SizedBox(
          height: height,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (height > 80)
                  const Icon(Icons.directions_car,
                      size: 36, color: Colors.white),
                Text(b.name,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: font,
                        fontWeight: FontWeight.bold,
                        color: Colors.white)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Puts cards 2 in a row.
  Widget grid(BuildContext context, List<Brand> list, double h, double font) {
    return LayoutBuilder(builder: (context, box) {
      final cardWidth = (box.maxWidth - 12) / 2;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final b in list)
            SizedBox(width: cardWidth, child: brandCard(context, b, h, font)),
        ],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const AppLogo(),
        const SizedBox(height: 16),
        const Text('গাড়ির Brand বেছে নিন',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        grid(context, brands.sublist(0, 6), 110, 20),
        const SizedBox(height: 18),
        const Text('অন্যান্য Brand', style: TextStyle(fontSize: 18)),
        const SizedBox(height: 10),
        grid(context, brands.sublist(6), 70, 18),
      ],
    );
  }
}

// -------------------------------------------------------------
// STEP 2: select model
// -------------------------------------------------------------
class ModelPage extends StatelessWidget {
  final Brand brand;
  const ModelPage(this.brand, {super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text('${brand.name} - Model বেছে নিন'),
          backgroundColor: brand.color),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            for (final m in brand.models)
              BigButton(m, Icons.directions_car, brand.color, () {
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => FuelYearPage(brand, m)));
              }),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// STEP 3: select fuel type and year
// -------------------------------------------------------------
class FuelYearPage extends StatefulWidget {
  final Brand brand;
  final String model;
  const FuelYearPage(this.brand, this.model, {super.key});
  @override
  State<FuelYearPage> createState() => _FuelYearPageState();
}

class _FuelYearPageState extends State<FuelYearPage> {
  late String fuel = guessFuel(widget.brand.name, widget.model);
  int? year;

  Widget chip(String text, bool selected, VoidCallback onTap) {
    return ChoiceChip(
      label: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Text(text, style: const TextStyle(fontSize: 18)),
      ),
      selected: selected,
      selectedColor: widget.brand.color,
      onSelected: (_) => onTap(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text('${widget.brand.name} ${widget.model}'),
          backgroundColor: widget.brand.color),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Fuel Type', style: TextStyle(fontSize: 20)),
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final f in ['Petrol', 'Hybrid', 'Electric'])
                chip(f, fuel == f, () => setState(() => fuel = f)),
            ]),
            const SizedBox(height: 24),
            const Text('সাল (Year)', style: TextStyle(fontSize: 20)),
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (int y = 2026; y >= 2015; y--)
                chip('$y', year == y, () => setState(() => year = y)),
            ]),
            const SizedBox(height: 24),
            BigButton(
              year == null ? 'আগে সাল বেছে নিন' : 'পরের ধাপ',
              Icons.arrow_forward,
              widget.brand.color,
              year == null
                  ? null
                  : () {
                      app.selectCar(
                          Car(widget.brand.name, widget.model, fuel, year!));
                      Navigator.popUntil(context, (r) => r.isFirst);
                    },
            ),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// STEP 4 and 5: connect and SCAN ENGINE
// -------------------------------------------------------------
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  bool busy = false;

  Future<void> scan() async {
    final car = app.car!;
    final link = app.link!;
    setState(() => busy = true);
    try {
      final codes = await link.readCodes();
      await app.addScan('${car.title} [DEMO]', codes);
      if (!mounted) return;
      setState(() => busy = false);
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => ResultPage(car, link, List.of(codes))));
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Scan হয়নি: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final car = app.car;
    if (car == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('আগে গাড়ি বেছে নিন', style: TextStyle(fontSize: 22)),
            BigButton('Home এ যান', Icons.home, kBlue, () => app.openTab(0)),
          ]),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const DemoBanner(),
        Card(
          child: ListTile(
            leading: const Icon(Icons.directions_car, size: 40),
            title: Text(car.title, style: const TextStyle(fontSize: 18)),
          ),
        ),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(14),
            child: Text(
              'Bluetooth ELM327 (পরের ধাপে যোগ হবে)\n'
              '1. Adapter গাড়ির OBD2 port এ লাগান\n'
              '2. Ignition ON করুন\n'
              '3. Phone এর Bluetooth setting এ OBDII / ELM327 pair করুন\n'
              '4. PIN: 1234 অথবা 0000',
              style: TextStyle(fontSize: 16, height: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (busy)
          const Padding(
            padding: EdgeInsets.all(30),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          BigButton('SCAN ENGINE করুন', Icons.search, kOrange, scan),
          BigButton('Live Data দেখুন', Icons.speed, kBlue, () {
            Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => LivePage(car, app.link!)));
          }),
          if (car.fuel != 'Petrol')
            BigButton('Hybrid / EV Battery', Icons.battery_charging_full,
                const Color(0xFF2E7D32), () {
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => HybridPage(car, app.link!)));
            }),
        ],
      ],
    );
  }
}

// -------------------------------------------------------------
// STEP 6: result, Bengali meaning, clear code
// -------------------------------------------------------------
class ResultPage extends StatefulWidget {
  final Car car;
  final ObdLink link;
  final List<String> codes;
  const ResultPage(this.car, this.link, this.codes, {super.key});
  @override
  State<ResultPage> createState() => _ResultPageState();
}

class _ResultPageState extends State<ResultPage> {
  late List<String> codes = widget.codes;
  bool busy = false;

  Future<void> clear() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Code মুছবেন?'),
        content: const Text(
            'আগে code লিখে রাখুন। Ignition ON, ইঞ্জিন বন্ধ রাখুন।\n'
            'সমস্যা ঠিক না করলে code আবার আসবে।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('না', style: TextStyle(fontSize: 18))),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('হ্যাঁ, মুছুন', style: TextStyle(fontSize: 18))),
        ],
      ),
    );
    if (yes != true || !mounted) return;

    setState(() => busy = true);
    try {
      await widget.link.clearCodes();
      final left = await widget.link.readCodes(); // check again
      if (!mounted) return;
      setState(() {
        codes = left;
        busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Clear হয়নি: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan Result')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            const DemoBanner(),
            Text(widget.car.title, style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 10),
            if (codes.isEmpty)
              const Card(
                color: Color(0xFF1B5E20),
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('কোনো fault code পাওয়া যায়নি ✅',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 20)),
                ),
              ),
            for (final c in codes)
              Card(
                color: const Color(0xFF4A1C1C),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c,
                          style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.bold,
                              color: kYellow)),
                      const SizedBox(height: 6),
                      Text(meaningOf(c),
                          style: const TextStyle(fontSize: 17, height: 1.4)),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 10),
            if (busy)
              const Center(child: CircularProgressIndicator())
            else if (codes.isNotEmpty)
              BigButton('Code মুছুন (Clear)', Icons.delete_forever,
                  Colors.red.shade700, clear),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// STEP 7: Live Data and Hybrid screens
// -------------------------------------------------------------

// Reads new data every second and gives it to "builder".
class LiveReader extends StatefulWidget {
  final ObdLink link;
  final Widget Function(LiveData) builder;
  const LiveReader(this.link, this.builder, {super.key});
  @override
  State<LiveReader> createState() => _LiveReaderState();
}

class _LiveReaderState extends State<LiveReader> {
  Timer? timer;
  LiveData? data;
  bool reading = false;

  @override
  void initState() {
    super.initState();
    update();
    timer = Timer.periodic(const Duration(seconds: 1), (_) => update());
  }

  Future<void> update() async {
    if (reading) return; // wait for the last reading to finish
    reading = true;
    try {
      final d = await widget.link.readLive();
      if (mounted) setState(() => data = d);
    } catch (e) {
      debugPrint('Live data error: $e');
    }
    reading = false;
  }

  @override
  void dispose() {
    timer?.cancel(); // stop reading when screen closes
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d == null) return const Center(child: CircularProgressIndicator());
    return widget.builder(d);
  }
}

Widget valueCard(String label, String value, String unit, Color color) {
  return Card(
    color: color,
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 18))),
          Text(value,
              style:
                  const TextStyle(fontSize: 34, fontWeight: FontWeight.bold)),
          const SizedBox(width: 6),
          Text(unit, style: const TextStyle(fontSize: 16)),
        ],
      ),
    ),
  );
}

class LivePage extends StatelessWidget {
  final Car car;
  final ObdLink link;
  const LivePage(this.car, this.link, {super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Live Data')),
      body: SafeArea(
        child: LiveReader(
          link,
          (d) => ListView(
            padding: const EdgeInsets.all(14),
            children: [
              const DemoBanner(),
              valueCard('RPM', '${d.rpm}', 'rpm', const Color(0xFF0D47A1)),
              valueCard('Coolant Temp', '${d.coolant}', '°C',
                  const Color(0xFFB23C00)),
              valueCard('Speed', '${d.speed}', 'km/h', const Color(0xFF1B5E20)),
              valueCard('Battery Voltage', d.voltage.toStringAsFixed(1), 'V',
                  const Color(0xFF4A148C)),
            ],
          ),
        ),
      ),
    );
  }
}

class HybridPage extends StatelessWidget {
  final Car car;
  final ObdLink link;
  const HybridPage(this.car, this.link, {super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Hybrid / EV Battery')),
      body: SafeArea(
        child: LiveReader(
          link,
          (d) => ListView(
            padding: const EdgeInsets.all(14),
            children: [
              const DemoBanner(),
              const Card(
                color: Color(0xFF8B0000),
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text(
                      '⚠ High Voltage! কমলা (orange) তারে হাত দেবেন না।',
                      style: TextStyle(fontSize: 17)),
                ),
              ),
              valueCard('HV Battery Voltage', d.hvVoltage.toStringAsFixed(1),
                  'V', const Color(0xFF4A148C)),
              valueCard('Battery Temp', d.hvTemp.toStringAsFixed(1), '°C',
                  const Color(0xFFB23C00)),
              valueCard('Battery %', d.hvPercent.toStringAsFixed(0), '%',
                  const Color(0xFF1B5E20)),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                  value: d.hvPercent / 100, minHeight: 18),
            ],
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// HISTORY (last 20 scans)
// -------------------------------------------------------------
class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    if (app.history.isEmpty) {
      return const Center(
          child: Text('এখনো কোনো scan নেই', style: TextStyle(fontSize: 20)));
    }
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text('শেষ ২০টা Scan',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        for (final r in app.history)
          Card(
            child: ListTile(
              title: Text(r.car, style: const TextStyle(fontSize: 17)),
              subtitle: Text(
                  '${r.date}\n${r.codes.isEmpty ? "No code" : r.codes.join(", ")}',
                  style: const TextStyle(fontSize: 16)),
              isThreeLine: true,
            ),
          ),
        BigButton('History মুছুন', Icons.delete, Colors.red.shade700,
            app.clearHistory),
      ],
    );
  }
}

// -------------------------------------------------------------
// PROFILE
// -------------------------------------------------------------
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final box = TextEditingController(text: app.garage);

  @override
  void dispose() {
    box.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Icon(Icons.garage, size: 90, color: kOrange),
        const SizedBox(height: 16),
        TextField(
          controller: box,
          style: const TextStyle(fontSize: 20),
          decoration: const InputDecoration(
              labelText: 'Garage এর নাম', border: OutlineInputBorder()),
        ),
        BigButton('Save করুন', Icons.save, kBlue, () {
          app.saveGarage(box.text.trim());
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('Save হয়েছে')));
        }),
        const SizedBox(height: 10),
        const Text('RS Auto Scan v0.1 (Demo)\nDhaka, Bangladesh',
            textAlign: TextAlign.center),
      ],
    );
  }
}
