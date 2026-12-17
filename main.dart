// =============================================================
// RS AUTO SCAN - Car Diagnostic
// RS AUTO SCAN - Version 12
// =============================================================
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:bluetooth_serial_next/bluetooth_serial_next.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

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

  static Future<void> remove(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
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
  Brand('Ford', Color(0xFF1A237E), ['Ranger', 'Everest', 'EcoSport', 'Focus', 'Fiesta']),
  Brand('Daihatsu', Color(0xFFC62828), ['Mira', 'Move', 'Tanto', 'Terios', 'Rocky', 'Hijet']),
  Brand('EOBD', Color(0xFF2E7D32), ['Any Car (Petrol)', 'Any Car (Hybrid)', 'Any Car (Electric)']),
];

// Guess the fuel type. The mechanic can always change it.
String guessFuel(String brand, String model) {
  if (model.contains('(Hybrid)')) return 'Hybrid';
  if (model.contains('(Electric)')) return 'Electric';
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
  'P0715': 'Input / Turbine Speed সেন্সর সার্কিট সমস্যা - সেন্সর, তার ও কানেক্টর চেক করুন',
  'P0841': 'Transmission Fluid Pressure সেন্সর/সুইচ রিডিং ঠিক নেই - Oil level, সেন্সর, তার চেক করুন',
  'P2757': 'Torque Converter Clutch Pressure Solenoid ঠিকমতো কাজ করছে না / বন্ধ আটকে আছে - Oil, Filter, Solenoid চেক করুন',
  'P2763': 'Torque Converter Clutch Solenoid সার্কিট সিগনাল হাই - তার, কানেক্টর, Solenoid চেক করুন',
  'P0A08': 'DC-DC Converter সমস্যা (Hybrid/EV)',
  'P0A7F': 'Hybrid Battery দুর্বল হয়ে গেছে',
  'P0A80': 'Hybrid Battery খারাপ - Block voltage চেক করে প্যাক রিপেয়ার/বদল করুন',
  'P0A93': 'Inverter Cooling সমস্যা - Inverter Water Pump ও Coolant চেক করুন',
  'P0A94': 'DC-DC Converter পারফরম্যান্স সমস্যা',
  'P0AA6': 'High Voltage ইনসুলেশন লিক - বিপদ! শুধু HV ট্রেনিং পাওয়া লোক হাত দেবেন',
  'P3000': 'HV Battery সিস্টেম ফল্ট (Toyota) - সাব-কোড চেক করুন',
};

// Extra codes and models downloaded from GitHub (data.json).
const String updateUrl =
    'https://raw.githubusercontent.com/omg218063-web/rs-auto-scan/main/data.json';
Map<String, String> extraCodes = {};
Map<String, List<String>> extraModels = {};
String notice = ''; // admin notice (new price etc.), from data.json
List<String> realSales = []; // only real sales, typed by admin

void applyExtra(String text) {
  final j = jsonDecode(text) as Map<String, dynamic>;
  final codes = Map<String, String>.from(j['codes'] ?? {});
  final models = (j['models'] as Map<String, dynamic>? ?? {})
      .map((k, v) => MapEntry(k, List<String>.from(v)));
  extraCodes = codes;
  realSales = List<String>.from(j['sales'] ?? []);
  notice = (j['notice'] ?? '').toString();
  extraModels = models;
  extraPrices = Map<String, String>.from(j['prices'] ?? {});
  extraCarNotes = Map<String, String>.from(j['carNotes'] ?? {});
}

// Works only with internet. Without internet the saved copy is used.
Future<bool> downloadUpdate() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client.getUrl(Uri.parse(updateUrl));
    final response = await request.close();
    if (response.statusCode != 200) return false;
    final text = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 10));
    applyExtra(text);
    await Store.write('extra', text);
    return true;
  } catch (e) {
    debugPrint('Update failed: $e');
    return false;
  } finally {
    client.close();
  }
}

List<String> modelsOf(Brand b) =>
    {...b.models, ...?extraModels[b.name]}.toList();

// Used when a code is not in our list.
String meaningOf(String code) {
  final known = extraCodes[code] ?? dtcBn[code] ?? faultOf(code)?.problem;
  if (known != null) return known;
  String area = 'অজানা সিস্টেম';
  if (code.startsWith('P')) area = 'Engine / Transmission';
  if (code.startsWith('C')) area = 'Chassis';
  if (code.startsWith('B')) area = 'Body';
  if (code.startsWith('U')) area = 'Network / Communication';
  return '$area কোড - এই কোডের অর্থ অ্যাপে নেই। Service manual দেখুন।';
}

// -------------------------------------------------------------
// OBD CONNECTION (demo car and real Bluetooth ELM327)
// -------------------------------------------------------------
class LiveData {
  // null = the car did not give this value
  int? rpm, coolant, speed, intake;
  double? voltage, load, throttle, hvVoltage, hvTemp, batteryLife;
  double? shortTrim, longTrim, timing, maf;
  int? oilTemp;
  int? map;
}

abstract class ObdLink {
  bool get isDemo;
  String get name;
  Future<List<String>> readCodes(); // command 03 (saved codes)
  Future<List<String>> readPending(); // command 07 (new, not yet saved)
  Future<void> clearCodes(); // command 04
  Future<LiveData> readLive();
  Future<List<int>?> readPid(String pid, int count); // one value, 2 sec
  Future<String> rawRead(String command); // read-only test commands
  Future<String> readVin(); // mode 09 PID 02, read only
  Future<void> close();
}

// Fake car for testing without an adapter.
class DemoLink implements ObdLink {
  final String fuel;
  final Random _r = Random();
  bool _cleared = false;
  DemoLink(this.fuel);

  @override
  bool get isDemo => true;
  @override
  String get name => 'Demo';
  @override
  Future<String> readVin() async {
    await Future.delayed(const Duration(milliseconds: 600));
    return 'ZVW40-0015820';
  }

  @override
  Future<List<String>> readCodes() async {
    await Future.delayed(const Duration(seconds: 1));
    if (_cleared) return [];
    if (fuel == 'Hybrid') return ['P0A80', 'P3000'];
    if (fuel == 'Electric') return ['P0AA6', 'P0A94'];
    return ['P0301', 'P0171'];
  }

  @override
  Future<List<String>> readPending() async =>
      _cleared || fuel != 'Petrol' ? [] : ['P0420'];

  @override
  Future<void> clearCodes() async {
    await Future.delayed(const Duration(seconds: 1));
    _cleared = true;
  }

  @override
  Future<LiveData> readLive() async {
    final electric = fuel == 'Electric';
    return LiveData()
      ..rpm = electric ? 0 : 750 + _r.nextInt(120)
      ..coolant = electric ? 35 + _r.nextInt(4) : 86 + _r.nextInt(6)
      ..speed = 0
      ..intake = 34 + _r.nextInt(4)
      ..voltage = 13.8 + _r.nextDouble() * 0.4
      ..load = 18 + _r.nextDouble() * 6
      ..throttle = 12 + _r.nextDouble() * 3
      ..hvVoltage = (electric ? 390 : 201) + _r.nextDouble() * 4
      ..hvTemp = 32 + _r.nextDouble() * 3
      ..batteryLife = 80 + _r.nextDouble()
      ..oilTemp = electric ? null : 88 + _r.nextInt(3)
      ..shortTrim = electric ? null : _r.nextDouble() * 4 - 2
      ..longTrim = electric ? null : 6 + _r.nextDouble()
      ..timing = electric ? null : 10 + _r.nextDouble() * 3
      ..maf = electric ? null : 2.5 + _r.nextDouble()
      ..map = electric ? null : 30 + _r.nextInt(5);
  }

  @override
  Future<String> rawRead(String command) async =>
      'DEMO - আসল reply নেই';

  @override
  Future<List<int>?> readPid(String pid, int count) async {
    const values = {
      '010C': [0x0C, 0x1C],
      '010D': [0],
      '0105': [128],
      '0142': [0x36, 0xB0],
    };
    return values[pid];
  }

  @override
  Future<void> close() async {}
}

// Turns 2 bytes (4 hex letters) into a code like P0301.
String decodeDtc(String hex) {
  final b0 = int.parse(hex.substring(0, 2), radix: 16);
  final b1 = int.parse(hex.substring(2, 4), radix: 16);
  const first = ['P', 'C', 'B', 'U'];
  final letter = first[(b0 >> 6) & 0x03];
  final d1 = (b0 >> 4) & 0x03;
  // d2, d3, d4 can be A to F (example P0A80), so print them as hex.
  String h(int v) => v.toRadixString(16).toUpperCase();
  return '$letter$d1${h(b0 & 0x0F)}${h((b1 >> 4) & 0x0F)}${h(b1 & 0x0F)}';
}

// Joins long CAN replies that come in many lines.
List<String> joinMessages(List<String> lines) {
  final messages = <String>[];
  String long = '';
  int longSize = 0;
  int longNext = 0; // expected line number 0, 1, 2 ...
  bool broken = false; // true if any part is missing
  void finishLong() {
    if (longSize > 0) {
      if (long.length >= longSize) {
        messages.add(long.substring(0, longSize));
      } else {
        broken = true;
      }
    }
    long = '';
    longSize = 0;
    longNext = 0;
  }

  // Replies with a CAN header (7E8, 7E9...). We use ATH0, so this is only
  // a safety net if an adapter still sends headers.
  final parts = <String, String>{};
  final sizes = <String, int>{};
  final next = <String, int>{}; // expected sequence number
  for (final line in lines) {
    if (RegExp(r'^7E[89A-F][0-2][0-9A-F]+$').hasMatch(line)) {
      final id = line.substring(0, 3);
      final type = line[3];
      final low = int.parse(line[4], radix: 16);
      if (type == '0') {
        messages.add(line.substring(5, min(line.length, 5 + low * 2)));
      } else if (type == '1' && line.length > 7) {
        sizes[id] = int.parse(line.substring(4, 7), radix: 16) * 2;
        parts[id] = line.substring(7);
        next[id] = 1;
      } else if (type == '2') {
        if (parts.containsKey(id) && low == next[id]) {
          parts[id] = parts[id]! + line.substring(5);
          next[id] = (low + 1) % 16;
        } else {
          broken = true;
        }
      }
    } else if (RegExp(r'^[0-9A-F]{3}$').hasMatch(line)) {
      finishLong();
      longSize = int.parse(line, radix: 16) * 2;
    } else if (RegExp(r'^[0-9A-F]:[0-9A-F]+$').hasMatch(line)) {
      if (int.parse(line[0], radix: 16) == longNext) {
        long += line.substring(2);
        longNext = (longNext + 1) % 16;
      } else {
        broken = true;
      }
    } else if (RegExp(r'^[0-9A-F]+$').hasMatch(line)) {
      messages.add(line);
    }
  }
  finishLong();
  for (final id in parts.keys) {
    // Never use a reply that is not complete.
    if (parts[id]!.length >= sizes[id]!) {
      messages.add(parts[id]!.substring(0, sizes[id]!));
    } else {
      broken = true;
    }
  }
  // A half reply could hide a code, so stop with an error.
  if (broken || messages.any((m) => m.length.isOdd)) {
    throw Exception('গাড়ির উত্তর অসম্পূর্ণ, আবার scan করুন');
  }
  return messages;
}

// Reads the reply of command 03 / 07. mode is '43' or '47'.
List<String> parseCodes(List<String> lines, String mode, bool isCan) {
  final messages = joinMessages(lines);

  final codes = <String>{};
  bool answered = false;
  for (final m in messages) {
    if (!m.startsWith(mode)) continue;
    answered = true;
    // CAN sends the number of codes first. Older cars do not.
    int start = 2;
    int end = m.length;
    if (isCan && m.length >= 4) {
      start = 4;
      end = min(m.length, 4 + int.parse(m.substring(2, 4), radix: 16) * 4);
    }
    for (int i = start; i + 4 <= end; i += 4) {
      final pair = m.substring(i, i + 4);
      if (pair != '0000') codes.add(decodeDtc(pair));
    }
  }
  if (!answered) throw Exception('গাড়ি থেকে সঠিক উত্তর আসেনি');
  return codes.toList();
}

// Removes a CAN header like 7E806 so the line starts with the reply.
String stripHeader(String line, String reply) {
  if (line.startsWith('7E8') || line.startsWith('7E9')) {
    final i = line.indexOf(reply, 3);
    if (i != -1) return line.substring(i);
  }
  return line;
}

class BluetoothLink implements ObdLink {
  @override
  final String name;
  String address = '';
  bool lost = false; // true when Bluetooth drops
  void Function()? onLost;
  bool _woken = false;
  final Future<void> Function(String) _write;
  final Future<void> Function() _close;
  StreamSubscription<List<int>>? _sub;
  final StringBuffer _buffer = StringBuffer();
  Completer<String>? _waiting;
  Future<void> _queue = Future.value();
  bool _isCan = true;

  BluetoothLink._(this.name, Stream<List<int>> input, this._write, this._close) {
    _sub = input.listen((bytes) {
      _buffer.write(String.fromCharCodes(bytes));
      // ELM327 sends '>' when its answer is complete.
      final text = _buffer.toString();
      if (text.contains('>') && _waiting != null && !_waiting!.isCompleted) {
        _waiting!.complete(text.substring(0, text.indexOf('>')));
      }
    }, onError: (Object e) => _connectionLost(), onDone: _connectionLost);
  }

  void _connectionLost() {
    if (lost) return;
    lost = true;
    if (_waiting != null && !_waiting!.isCompleted) {
      _waiting!.completeError(Exception('Bluetooth কেটে গেছে'));
    }
    onLost?.call();
  }

  static Future<BluetoothLink> connect(String name, String address) async {
    final port = await BluetoothSerial.instance
        .open(address)
        .timeout(const Duration(seconds: 20));
    final link = BluetoothLink._(name, port.input, (text) async {
      await port.writeText(text);
    }, () async {
      await port.close();
    });
    link.address = address;
    try {
      await link._start();
    } catch (e) {
      await link.close();
      rethrow;
    }
    return link;
  }

  // Sends one command and returns the answer lines.
  // Commands wait in a queue, so they never mix.
  Future<List<String>> _send(String command,
      [Duration limit = const Duration(seconds: 15)]) {
    final result = _queue.then((_) async {
      if (lost) throw Exception('Bluetooth কেটে গেছে');
      _buffer.clear();
      _waiting = Completer<String>();
      final reply = _waiting!.future..ignore();
      try {
        await _write('$command\r');
      } catch (e) {
        _connectionLost();
        rethrow;
      }
      // Only a complete answer (ending with '>') is accepted.
      final answer = await reply.timeout(limit);
      return answer
          .toUpperCase()
          .split(RegExp(r'[\r\n]+'))
          .map((l) => l.replaceAll(' ', '').trim())
          .where((l) =>
              l.isNotEmpty && l != command && !l.startsWith('SEARCHING'))
          .toList();
    });
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _start() async {
    await _send('ATZ'); // reset
    for (final c in ['ATE0', 'ATL0', 'ATS0', 'ATH0', 'ATSP0']) {
      await _send(c);
    }
  }

  // Checks that the car (not only the adapter) is answering.
  Future<void> _wakeCar() async {
    final reply = await _send('0100');
    if (!reply.any((l) => stripHeader(l, '41').startsWith('4100'))) {
      throw Exception('গাড়ির ECU উত্তর দিচ্ছে না। Ignition ON আছে কি দেখুন।');
    }
    final p = (await _send('ATDPN')).join().replaceAll('A', '');
    // Protocol 6 to 9 = CAN. "A6" means auto + 6.
    _isCan = p.isEmpty || '6789BC'.contains(p[p.length - 1]);
    _woken = true;
  }

  @override
  bool get isDemo => false;

  @override
  Future<List<String>> readCodes() async {
    await _wakeCar();
    return parseCodes(await _send('03'), '43', _isCan);
  }

  @override
  Future<List<String>> readPending() async {
    final lines = await _send('07');
    if (lines.any((l) => l.contains('NODATA'))) return [];
    return parseCodes(lines, '47', _isCan);
  }

  @override
  Future<void> clearCodes() async {
    await _wakeCar();
    final reply = await _send('04');
    if (!reply.any((l) => l.startsWith('44'))) {
      throw Exception('গাড়ি clear command নেয়নি');
    }
  }

  // Returns the data bytes of one live value, or null.
  Future<List<int>?> _pid(String pid, int count,
      [Duration limit = const Duration(seconds: 15)]) async {
    final start = '41${pid.substring(2)}';
    for (final line in await _send(pid, limit)) {
      final l = stripHeader(line, '41');
      if (l.startsWith(start) && l.length >= 4 + count * 2) {
        return [
          for (int i = 0; i < count; i++)
            int.parse(l.substring(4 + i * 2, 6 + i * 2), radix: 16)
        ];
      }
    }
    return null;
  }

  @override
  Future<LiveData> readLive() async {
    final d = LiveData();
    final rpm = await _pid('010C', 2);
    if (rpm != null) d.rpm = (rpm[0] * 256 + rpm[1]) ~/ 4;
    final cool = await _pid('0105', 1);
    if (cool != null) d.coolant = cool[0] - 40;
    final speed = await _pid('010D', 1);
    if (speed != null) d.speed = speed[0];
    final volt = await _pid('0142', 2);
    if (volt != null) {
      d.voltage = (volt[0] * 256 + volt[1]) / 1000;
    } else {
      // Some cars do not support 0142. Ask the adapter instead.
      final rv = (await _send('ATRV')).join().replaceAll('V', '');
      d.voltage = double.tryParse(rv);
    }
    final load = await _pid('0104', 1);
    if (load != null) d.load = load[0] * 100 / 255;
    final intake = await _pid('010F', 1);
    if (intake != null) d.intake = intake[0] - 40;
    final thr = await _pid('0111', 1);
    if (thr != null) d.throttle = thr[0] * 100 / 255;
    final st = await _pid('0106', 1);
    if (st != null) d.shortTrim = (st[0] - 128) * 100 / 128;
    final lt = await _pid('0107', 1);
    if (lt != null) d.longTrim = (lt[0] - 128) * 100 / 128;
    final tm = await _pid('010E', 1);
    if (tm != null) d.timing = tm[0] / 2 - 64;
    final maf = await _pid('0110', 2);
    if (maf != null) d.maf = (maf[0] * 256 + maf[1]) / 100;
    final map = await _pid('010B', 1);
    if (map != null) d.map = map[0];
    final life = await _pid('015B', 1); // battery life, NOT charge
    if (life != null) d.batteryLife = life[0] * 100 / 255;
    final oil = await _pid('015C', 1); // engine oil temperature
    if (oil != null) d.oilTemp = oil[0] - 40;
    return d;
  }

  // Only these READ requests are allowed. Nothing is written to the car.
  @override
  Future<String> rawRead(String command) async {
    if (!cvtTestCommands.contains(command)) {
      throw Exception('এই command অনুমোদিত না');
    }
    if (command.startsWith('06')) await _wakeCar();
    return (await _send(command)).join(' ');
  }

  @override
  Future<String> readVin() async {
    await _wakeCar();
    final lines = await _send('0902');
    final hex = StringBuffer();
    for (var l in lines) {
      if (RegExp(r'^[0-9A-F]:').hasMatch(l)) {
        l = l.substring(2);
      } else if (RegExp(r'^[0-9A-F]{3}$').hasMatch(l)) {
        continue; // length line
      }
      if (l.startsWith('4902')) l = l.length > 6 ? l.substring(6) : '';
      hex.write(l);
    }
    final h = hex.toString();
    final vin = StringBuffer();
    for (int i = 0; i + 1 < h.length; i += 2) {
      final b = int.tryParse(h.substring(i, i + 2), radix: 16) ?? 0;
      final ch = String.fromCharCode(b);
      if (RegExp(r'[A-Z0-9]').hasMatch(ch)) vin.write(ch);
    }
    var v = vin.toString();
    if (v.length > 17) v = v.substring(v.length - 17);
    if (v.isEmpty) throw Exception('এই গাড়ি VIN দেয় না। হাতে লিখুন।');
    return v;
  }

  @override
  Future<List<int>?> readPid(String pid, int count) async {
    if (!_woken) await _wakeCar(); // first contact can be slow
    return _pid(pid, count, const Duration(seconds: 2));
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    try {
      await _close();
    } catch (e) {
      debugPrint('Close failed: $e');
    }
  }
}

// -------------------------------------------------------------
// APP STATE (selected car, current tab, history)
// -------------------------------------------------------------
class Car {
  final String brand, model, fuel, plate;
  final int year;
  const Car(this.brand, this.model, this.fuel, this.year, [this.plate = '']);
  String get title =>
      '$brand $model $year ($fuel)${plate.isEmpty ? '' : ' - $plate'}';
}

class ScanRecord {
  final String car, date;
  final List<String> codes;
  ScanRecord(this.car, this.date, this.codes);

  Map<String, dynamic> toJson() => {'car': car, 'date': date, 'codes': codes};

  static ScanRecord fromJson(Map<String, dynamic> j) =>
      ScanRecord(j['car'], j['date'], List<String>.from(j['codes']));
}

// Lets us show a message from anywhere.
final GlobalKey<ScaffoldMessengerState> messengerKey =
    GlobalKey<ScaffoldMessengerState>();

class AppState extends ChangeNotifier {
  int tab = 0;
  Car? car;
  ObdLink? link;
  List<ScanRecord> history = [];
  String garage = '';
  String? autoAction; // what to open when the Scan screen shows
  List<String> recentBrands = [];
  List<String> vins = [];

  Future<void> addRecent(String name) async {
    recentBrands.remove(name);
    recentBrands.insert(0, name);
    if (recentBrands.length > 8) recentBrands = recentBrands.sublist(0, 8);
    try {
      await Store.write('recent', jsonEncode(recentBrands));
    } catch (e) {
      debugPrint('Save failed: $e');
    }
  }

  Future<void> addVin(String v) async {
    vins.remove(v);
    vins.insert(0, v);
    if (vins.length > 10) vins = vins.sublist(0, 10);
    try {
      await Store.write('vins', jsonEncode(vins));
    } catch (e) {
      debugPrint('Save failed: $e');
    }
  }

  void openTab(int i) {
    tab = i;
    notifyListeners();
  }

  void selectCar(Car c) {
    car = c;
    // Keep the real adapter if it is connected.
    if (link == null || link!.isDemo) link = DemoLink(c.fuel);
    tab = 1; // go to Scan screen
    notifyListeners();
  }

  void useLink(ObdLink l) {
    link = l;
    if (l is BluetoothLink) {
      l.onLost = () {
        notifyListeners();
        messengerKey.currentState?.showSnackBar(
            const SnackBar(content: Text('Connection Lost!')));
      };
    }
    notifyListeners();
  }

  Future<void> disconnect() async {
    await link?.close();
    link = DemoLink(car?.fuel ?? 'Petrol');
    notifyListeners();
  }

  Future<void> load() async {
    try {
      final extra = await Store.read('extra');
      if (extra != null) applyExtra(extra);
      garage = await Store.read('garage') ?? '';
      final rb = await Store.read('recent');
      if (rb != null) recentBrands = List<String>.from(jsonDecode(rb));
      final vs = await Store.read('vins');
      if (vs != null) vins = List<String>.from(jsonDecode(vs));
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
    if (await downloadUpdate()) notifyListeners();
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
      scaffoldMessengerKey: messengerKey,
      navigatorKey: navKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: kBlue,
        scaffoldBackgroundColor: kDark,
      ),
      home: const GateRoot(),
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showNewNotice(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        // Not const, so the open page refreshes when data changes.
        final pages = <Widget>[
          AutelHome(),
          ScanPage(),
          HistoryPage(),
          ProfilePage()
        ];
        return PopScope(
          canPop: app.tab == 0,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) app.openTab(0);
          },
          child: Scaffold(
            body: SafeArea(child: pages[app.tab]),
            bottomNavigationBar: RsBottomBar(),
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
class AppLogo extends StatefulWidget {
  const AppLogo({super.key});
  @override
  State<AppLogo> createState() => _AppLogoState();
}

class _AppLogoState extends State<AppLogo> with SingleTickerProviderStateMixin {
  late final AnimationController anim =
      AnimationController(vsync: this, duration: const Duration(seconds: 5))
        ..repeat();

  @override
  void dispose() {
    anim.dispose();
    super.dispose();
  }

  Color rainbow(double hue) => HSVColor.fromAHSV(1, hue % 360, .75, 1).toColor();

  // One letter that jumps up and down.
  Widget letter(String text, double t, double shift) {
    return Transform.translate(
      offset: Offset(0, sin(t * pi * 8 + shift) * 7),
      child: Text(text,
          style: TextStyle(
              fontSize: 70,
              height: 1.0,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              color: rainbow(t * 360 + shift * 60),
              shadows: [
                Shadow(color: rainbow(t * 360 + shift * 60), blurRadius: 18)
              ])),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: CustomPaint(
        painter: LogoBackground(),
        child: AnimatedBuilder(
          animation: anim,
          builder: (context, _) {
            final t = anim.value;
            // show = 0 hidden, 1 fully visible. RS leaves and comes back.
            double show = 1;
            if (t < .12) show = t / .12;
            if (t > .9) show = (1 - t) / .1;
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Column(
                children: [
                  Opacity(
                    opacity: show.clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset((1 - show) * -120, 0),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [letter('R', t, 0), letter('S', t, 2)],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Transform.scale(
                    scale: 1 + sin(t * pi * 10) * .06,
                    child: CustomPaint(
                        size: const Size(130, 80), painter: EnginePainter()),
                  ),
                  const SizedBox(height: 10),
                  Text('RS AUTO SCAN',
                      style: TextStyle(
                          fontSize: 25,
                          letterSpacing: 2 + sin(t * pi * 2) * 1.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          shadows: [
                            Shadow(color: rainbow(t * 360), blurRadius: 14)
                          ])),
                  const Text('Car Diagnostic',
                      style: TextStyle(fontSize: 14, color: Colors.white70)),
                ],
              ),
            );
          },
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
    final big = height > 80;
    return Ink(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(b.color, Colors.white, .22)!, b.color],
        ),
        boxShadow: const [
          BoxShadow(color: Colors.black45, blurRadius: 8, offset: Offset(0, 4))
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => ModelPage(b))),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (big)
                const Icon(Icons.directions_car_filled,
                    size: 40, color: Colors.white),
              Text(b.name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: font,
                      fontWeight: FontWeight.bold,
                      color: Colors.white)),
              if (big)
                Text('${modelsOf(b).length} Models',
                    style: const TextStyle(color: Colors.white70)),
            ],
          ),
        ),
      ),
    );
  }

  // Puts cards 2 in a row.
  Widget grid(BuildContext context, List<Brand> list, double h, double font) {
    return Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(builder: (context, box) {
      final cardWidth = (box.maxWidth - 12) / 2;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final b in list)
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 350 + list.indexOf(b) * 90),
              curve: Curves.easeOutBack,
              builder: (context, v, child) =>
                  Transform.scale(scale: v, child: child),
              child: SizedBox(
                  width: cardWidth, child: brandCard(context, b, h, font)),
            ),
        ],
      );
    }));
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
        grid(context, brands.sublist(0, 6), 125, 20),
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
            for (final m in modelsOf(brand))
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
  final plate = TextEditingController();

  @override
  void dispose() {
    plate.dispose();
    super.dispose();
  }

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
              // The newest year comes from the phone date.
              for (int y = DateTime.now().year + 1; y >= 2000; y--)
                chip('$y', year == y, () => setState(() => year = y)),
            ]),
            if (year != null && year! < 2008)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                    '⚠ পুরনো (বিশেষ করে Japan থেকে আসা) গাড়ি OBD2 scan এ উত্তর নাও দিতে পারে।',
                    style: TextStyle(color: kYellow, fontSize: 16)),
              ),
            const SizedBox(height: 20),
            TextField(
              controller: plate,
              decoration: const InputDecoration(
                  labelText: 'গাড়ির Number Plate (ইচ্ছা হলে)',
                  border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            BigButton(
              year == null ? 'আগে সাল বেছে নিন' : 'পরের ধাপ',
              Icons.arrow_forward,
              widget.brand.color,
              year == null
                  ? null
                  : () {
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => VinPage(
                                  widget.brand,
                                  Car(widget.brand.name, widget.model, fuel,
                                      year!, plate.text.trim()))));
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
  String? busy; // text shown while working

  void message(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  Future<void> connect() async {
    await connectAdapter(context, () {
      if (mounted) setState(() => busy = 'Adapter connect হচ্ছে...');
    });
    if (mounted) setState(() => busy = null);
  }

  Future<void> reconnect(BluetoothLink old) async {
    setState(() => busy = 'আবার connect হচ্ছে...');
    try {
      await old.close();
      app.useLink(await BluetoothLink.connect(old.name, old.address));
      if (mounted) message('Connected ✅');
    } catch (e) {
      if (mounted) message('Connect হয়নি: $e');
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  Future<void> scan() async {
    final car = app.car!;
    final link = app.link!;
    setState(() => busy = 'Engine scan হচ্ছে...');
    try {
      final codes = await link.readCodes();
      List<String>? pending; // null = could not read
      try {
        pending = await link.readPending();
      } catch (e) {
        debugPrint('Pending read failed: $e');
      }
      await app.addScan(
          '${car.title}${link.isDemo ? ' [DEMO]' : ''}', codes);
      if (!mounted) return;
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => ScanAnimationPage(car, link, codes, pending)));
    } catch (e) {
      if (mounted) message('Scan হয়নি: $e');
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  void open(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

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
    final link = app.link!;
    final lost = link is BluetoothLink && link.lost;

    // V9: open the page chosen on the VIN / System screen.
    if (app.autoAction != null &&
        (ModalRoute.of(context)?.isCurrent ?? false)) {
      final action = app.autoAction!;
      app.autoAction = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        switch (action) {
          case 'scan':
            scan();
            break;
          case 'abs':
            open(AbsPage(car, link));
            break;
          case 'cvt':
            open(CvtPage(car, link));
            break;
          case 'hybrid':
            open(HybridPage(car, link));
            break;
          case 'live':
            open(LivePage(car, link));
            break;
          case 'mode06':
            open(Mode06Page(link));
            break;
        }
      });
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (link.isDemo) const DemoBanner(),
        Card(
          child: ListTile(
            leading: const Icon(Icons.directions_car, size: 40),
            title: Text(car.title, style: const TextStyle(fontSize: 18)),
          ),
        ),
        Card(
          color: link.isDemo
              ? null
              : lost
                  ? const Color(0xFF8B0000)
                  : const Color(0xFF1B5E20),
          child: ListTile(
            leading: Icon(
                link.isDemo || lost
                    ? Icons.bluetooth_disabled
                    : Icons.bluetooth_connected,
                size: 36),
            title: Text(link.isDemo
                ? 'Adapter connected নেই'
                : lost
                    ? 'Bluetooth Kete Geche - Abar Connect Koro'
                    : 'Connected: ${link.name}'),
            subtitle: Text(link.isDemo
                ? 'PIN: 1234 অথবা 0000'
                : lost
                    ? 'Adapter ও Ignition দেখুন'
                    : 'এখন আসল গাড়ির data আসবে'),
          ),
        ),
        const SizedBox(height: 10),
        if (busy != null)
          Padding(
            padding: const EdgeInsets.all(30),
            child: Column(children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 14),
              Text(busy!, style: const TextStyle(fontSize: 18)),
            ]),
          )
        else ...[
          if (link.isDemo)
            BigButton('Bluetooth Connect করুন', Icons.bluetooth, kBlue,
                connect),
          if (link is BluetoothLink && link.lost)
            BigButton('Reconnect', Icons.refresh, kBlue,
                () => reconnect(link)),
          BigButton('SCAN ENGINE করুন', Icons.search, kOrange, scan),
          if (car.fuel != 'Electric')
            BigButton('Cylinder Mode 06 (Raw)', Icons.local_fire_department,
                const Color(0xFFC62828), () => open(Mode06Page(link))),
          if (car.fuel != 'Electric')
            BigButton('CVT Check', Icons.settings, const Color(0xFFE65100),
                () => open(CvtPage(car, link))),
          BigButton('ABS / Brake Check', Icons.album, const Color(0xFFC62828),
              () => open(AbsPage(car, link))),
          BigButton('Live Data দেখুন', Icons.speed, const Color(0xFF00838F),
              () => open(LivePage(car, link))),
          if (car.fuel != 'Petrol')
            BigButton('Hybrid / EV Battery', Icons.battery_charging_full,
                const Color(0xFF2E7D32), () => open(HybridPage(car, link))),
          if (!link.isDemo)
            BigButton('Disconnect', Icons.link_off, Colors.blueGrey,
                app.disconnect),
          BigButton('Scan করার নিয়ম', Icons.menu_book,
              const Color(0xFF6A1B9A), () => open(const GuidePage())),
        ],
      ],
    );
  }
}

// -------------------------------------------------------------
// STEP 6: result, Bengali meaning, clear code
// -------------------------------------------------------------
// System check list: name and code ranges.
const Map<String, List<List<String>>> systems = {
  'Misfire / Ignition': [['P0300', 'P0320'], ['P0350', 'P0362']],
  'Fuel / Air / Injector': [['P0100', 'P0109'], ['P0171', 'P0175'], ['P0200', 'P0212']],
  'Engine Temperature': [['P0115', 'P0119'], ['P0125', 'P0128']],
  'Air Temp / Throttle / Idle': [['P0110', 'P0114'], ['P0120', 'P0124'], ['P0505', 'P0507']],
  'O2 Sensor': [['P0130', 'P0167']],
  'Cam / Crank / VVT': [['P0010', 'P0029'], ['P0335', 'P0349']],
  'EGR': [['P0400', 'P0409']],
  'Catalytic Converter': [['P0420', 'P0439']],
  'EVAP (তেলের গ্যাস)': [['P0440', 'P0459']],
  'Battery / Charging': [['P0560', 'P0563']],
  'Transmission / Gear': [['P0700', 'P0999'], ['P2700', 'P27FF']],
  'Hybrid / EV System': [['P0A00', 'P0AFF'], ['P3000', 'P3FFF']],
};

bool inRanges(String code, List<List<String>> ranges) => ranges
    .any((r) => code.compareTo(r[0]) >= 0 && code.compareTo(r[1]) <= 0);

// Red = saved code, Yellow = pending code, Green = no code reported.
List<Widget> systemList(String fuel, List<String> saved, List<String> pending) {
  Widget row(String name, List<String> bad, List<String> wait) {
    var icon = const Icon(Icons.check_circle, color: Colors.green, size: 30);
    var text = 'কোনো code নেই';
    if (wait.isNotEmpty) {
      icon = const Icon(Icons.error, color: kYellow, size: 30);
      text = 'Pending: ${wait.join(", ")}';
    }
    if (bad.isNotEmpty) {
      icon = const Icon(Icons.cancel, color: Colors.red, size: 30);
      text = bad.join(', ');
    }
    return Card(
      child: ListTile(leading: icon, title: Text(name), subtitle: Text(text)),
    );
  }

  final rows = <Widget>[];
  systems.forEach((name, ranges) {
    final bad = saved.where((c) => inRanges(c, ranges)).toList();
    final wait = pending.where((c) => inRanges(c, ranges)).toList();
    // Do not show parts the car does not have, unless there is a code.
    final hide = (name == 'Hybrid / EV System' && fuel == 'Petrol') ||
        (fuel == 'Electric' &&
            name != 'Hybrid / EV System' &&
            name != 'Battery / Charging');
    if (!hide || bad.isNotEmpty || wait.isNotEmpty) {
      rows.add(row(name, bad, wait));
    }
  });
  bool other(String c) => !systems.values.any((r) => inRanges(c, r));
  final bad = saved.where(other).toList();
  final wait = pending.where(other).toList();
  if (bad.isNotEmpty || wait.isNotEmpty) {
    rows.add(row('অন্যান্য', bad, wait));
  }
  return rows;
}

class ResultPage extends StatefulWidget {
  final Car car;
  final ObdLink link;
  final List<String> codes;
  final List<String>? pending;
  const ResultPage(this.car, this.link, this.codes, this.pending, {super.key});
  @override
  State<ResultPage> createState() => _ResultPageState();
}

class _ResultPageState extends State<ResultPage> {
  late List<String> codes = widget.codes;
  late List<String>? pending = widget.pending;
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
      List<String>? leftPending;
      try {
        leftPending = await widget.link.readPending();
      } catch (e) {
        debugPrint('Pending read failed: $e');
      }
      if (!mounted) return;
      setState(() {
        codes = left;
        pending = leftPending;
        busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Clear হয়নি: $e')));
    }
  }

  // Report text for WhatsApp / SMS.
  Future<void> copyReport() async {
    final b = StringBuffer('RS AUTO SCAN ${app.garage}\n${widget.car.title}\n');
    if (widget.link.isDemo) b.writeln('DEMO - আসল data না');
    if (codes.isEmpty) b.writeln('কোনো saved code নেই');
    for (final c in codes) {
      b.writeln('$c: ${meaningOf(c)}');
    }
    for (final c in pending ?? <String>[]) {
      b.writeln('Pending $c: ${meaningOf(c)}');
    }
    await Clipboard.setData(ClipboardData(text: b.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Report copy হয়েছে')));
  }

  Widget codeCard(String c, Color color, String tag) {
    return Card(
      color: color,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openDetail(context, c),
        child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$tag - চাপুন, বিস্তারিত দেখুন',
                style: const TextStyle(color: Colors.white70)),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan Result')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            if (widget.link.isDemo) const DemoBanner(),
            Text(widget.car.title, style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 10),
            if (codes.isEmpty)
              const Card(
                color: Color(0xFF1B5E20),
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Engine এ কোনো saved code নেই ✅',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 20)),
                ),
              )
            else
              Text('${codes.length}টা সমস্যা পাওয়া গেছে',
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.bold)),
            for (final c in codes)
              codeCard(c, const Color(0xFF5D1F1F), 'Saved code'),
            for (final c in pending ?? <String>[])
              codeCard(c, const Color(0xFF5A4300),
                  'Pending code (নতুন, এখনো save হয়নি)'),
            if (pending == null) const Text('Pending code পড়া যায়নি'),
            const SizedBox(height: 14),
            const Text('System Check List',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const Text(
                '✅ মানে গাড়ি কোনো code দেয়নি। Part ১০০% ভালো তার guarantee না।'),
            ...systemList(widget.car.fuel, codes, pending ?? <String>[]),
            BigButton('Report Copy করুন', Icons.copy, kBlue, copyReport),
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
  String? error;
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
      if (mounted) {
        setState(() {
          data = d;
          error = null;
        });
      }
    } catch (e) {
      // Do not keep showing old numbers after an error.
      if (mounted) {
        setState(() {
          data = null;
          error = 'Data আসছে না: $e';
        });
      }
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
    if (error != null) return Center(child: Text(error!));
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
              if (link.isDemo) const DemoBanner(),
              valueCard('RPM', show(d.rpm), 'rpm', const Color(0xFF0D47A1)),
              valueCard('Coolant Temp', show(d.coolant), '°C',
                  const Color(0xFFB23C00)),
              valueCard('Speed', show(d.speed), 'km/h', const Color(0xFF1B5E20)),
              valueCard('Battery Voltage', show(d.voltage, 1), 'V',
                  const Color(0xFF4A148C)),
              valueCard('Engine Load', show(d.load), '%',
                  const Color(0xFF37474F)),
              valueCard('Engine Oil Temp', show(d.oilTemp), '°C',
                  const Color(0xFF5D4037)),
              valueCard('Intake Air Temp', show(d.intake), '°C',
                  const Color(0xFF5D4037)),
              valueCard('Throttle', show(d.throttle), '%',
                  const Color(0xFF00695C)),
              valueCard('Short Fuel Trim', show(d.shortTrim, 1), '%',
                  const Color(0xFF283593)),
              valueCard('Long Fuel Trim', show(d.longTrim, 1), '%',
                  const Color(0xFF283593)),
              valueCard('Ignition Timing', show(d.timing, 1), '°',
                  const Color(0xFF6D4C00)),
              valueCard('MAF Air Flow', show(d.maf, 1), 'g/s',
                  const Color(0xFF004D40)),
              valueCard('MAP Pressure', show(d.map), 'kPa',
                  const Color(0xFF004D40)),
            ],
          ),
        ),
      ),
    );
  }
}

// Shows a dash when the car gives no value.
String show(num? v, [int digits = 0]) =>
    v == null ? '—' : v.toStringAsFixed(digits);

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
              if (link.isDemo) const DemoBanner(),
              if (!link.isDemo)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text(
                      'HV Voltage ও Battery Temp এই app পড়তে পারে না। Battery Life সব গাড়ি দেয় না।'),
                ),
              const Card(
                color: Color(0xFF8B0000),
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text(
                      '⚠ High Voltage! কমলা (orange) তারে হাত দেবেন না।',
                      style: TextStyle(fontSize: 17)),
                ),
              ),
              valueCard('HV Battery Voltage', show(d.hvVoltage, 1), 'V',
                  const Color(0xFF4A148C)),
              valueCard('Battery Temp', show(d.hvTemp, 1), '°C',
                  const Color(0xFFB23C00)),
              valueCard('Hybrid Battery Life (015B)', show(d.batteryLife),
                  '%', const Color(0xFF1B5E20)),
              infoBox(
                  'Life 80% মানে battery-র আয়ু ৮০% বাকি। এটা charge ৮০% না।',
                  const Color(0xFF37474F)),
              infoBox('Battery Charge %: Not Supported',
                  const Color(0xFF37474F)),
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
  int unread = 0;

  @override
  void initState() {
    super.initState();
    refreshBell();
  }

  // Shows saved notices at once, then asks the server if online.
  Future<void> refreshBell() async {
    await loadNoticeCache();
    if (mounted) setState(() => unread = unreadCount());
    await fetchNotices();
    if (mounted) setState(() => unread = unreadCount());
  }

  void openPage(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Future<void> openNotices() async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => const NoticeListPage()));
    await loadNoticeCache();
    if (mounted) setState(() => unread = unreadCount());
  }

  Widget accountBox(
      String title, IconData icon, Color color, VoidCallback onTap) {
    return Expanded(
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: SizedBox(
            height: 120,
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 40),
                  const SizedBox(height: 8),
                  Text(title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                ]),
          ),
        ),
      ),
    );
  }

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
        if (unread > 0)
          Card(
            color: const Color(0xFFC62828),
            child: ListTile(
              leading: const Icon(Icons.notifications_active,
                  size: 36, color: Colors.white),
              title: Text('🔔 নতুন নোটিশ ${unread}টা',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold)),
              subtitle: const Text('দেখতে এখানে চাপুন'),
              trailing: const Icon(Icons.chevron_right),
              onTap: openNotices,
            ),
          )
        else if (noticeCache.isNotEmpty)
          TextButton.icon(
              onPressed: openNotices,
              icon: const Icon(Icons.notifications_none),
              label: const Text('আগের Notice দেখুন')),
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
        BigButton('Online Update নিন', Icons.system_update, kOrange, () async {
          final ok = await downloadUpdate();
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(ok ? 'Update হয়েছে' : 'এখন কোনো update পাওয়া যায়নি')));
        }),
        BigButton('Scan করার নিয়ম', Icons.menu_book, const Color(0xFF6A1B9A), () {
          Navigator.push(context,
              MaterialPageRoute(builder: (_) => const GuidePage()));
        }),
        const SizedBox(height: 10),
        Row(children: [
          accountBox('My Activation Status', Icons.verified_user,
              const Color(0xFF2E7D32), () {
            showMessage(
                context,
                licenseCode.isEmpty
                    ? 'Activation এখনো চালু হয়নি'
                    : 'Activation চালু ✅\nCode: ${maskCode(licenseCode)}\nচালু হয়েছে: $licenseDate');
          }),
          const SizedBox(width: 10),
          accountBox('Customer Care', Icons.support_agent, kBlue,
              () => openPage(const CarePage())),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          accountBox('My Scans History', Icons.history,
              const Color(0xFF6A1B9A), () => app.openTab(2)),
          const SizedBox(width: 10),
          accountBox('Demo / Offers', Icons.local_offer,
              const Color(0xFFE65100), () => openPage(const OffersPage())),
        ]),
        const SizedBox(height: 14),
        const Text('RS Auto Scan v12\nv12 - Notice + 3 Step Care\nAutel Style (Diagnostics + Service + ADAS + Shop Manager + Settings + Update)\nDhaka, Bangladesh',
            textAlign: TextAlign.center),
      ],
    );
  }
}

// -------------------------------------------------------------
// GUIDE
// -------------------------------------------------------------
class GuidePage extends StatelessWidget {
  const GuidePage({super.key});

  static const steps = [
    'গাড়ি Park (P) করুন, hand brake দিন।',
    'Driver পাশে steering এর নিচে OBD2 port এ ELM327 লাগান।',
    'Ignition ON করুন। Hybrid হলে READY না করলেও চলে।',
    'Phone Bluetooth setting এ adapter pair করুন (PIN 1234 / 0000)।',
    'App এ Brand, Model, সাল বেছে নিন।',
    'Bluetooth Connect করুন, তারপর SCAN ENGINE চাপুন।',
    'Code লিখে রাখুন বা Report Copy করুন।',
    'আগে সমস্যা মেরামত করুন, তারপর Code মুছুন।',
    'আবার Scan করে নিশ্চিত হোন। শেষে adapter খুলে রাখুন।',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan করার নিয়ম')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          for (int i = 0; i < steps.length; i++)
            Card(
              child: ListTile(
                leading: CircleAvatar(
                    backgroundColor: kOrange, child: Text('${i + 1}')),
                title: Text(steps[i], style: const TextStyle(fontSize: 18)),
              ),
            ),
          const Padding(
            padding: EdgeInsets.all(10),
            child: Text(
                'এই app শুধু Engine/Powertrain OBD2 পড়ে। ABS, Airbag পড়ে না।'),
          ),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// MODE 06 (raw reply only, no meaning)
// -------------------------------------------------------------
class Mode06Page extends StatefulWidget {
  final ObdLink link;
  const Mode06Page(this.link, {super.key});
  @override
  State<Mode06Page> createState() => _Mode06PageState();
}

class _Mode06PageState extends State<Mode06Page> {
  String raw = '';
  String? loading;

  Future<void> read() async {
    setState(() => loading = 'পড়ছি...');
    String text;
    try {
      text = await widget.link.rawRead('06A2');
    } catch (e) {
      text = 'No Response';
    }
    if (!mounted) return;
    setState(() {
      raw = '06A2: $text';
      loading = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mode 06')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          if (widget.link.isDemo) const DemoBanner(),
          infoBox(
              'Model vede alada. Misfire data depends on car model, check with Techstream / HDS',
              const Color(0xFF5A4300)),
          if (loading != null)
            Center(child: Text(loading!, style: const TextStyle(fontSize: 20)))
          else
            BigButton('Mode 06 পড়ুন', Icons.search, kBlue, read),
          const SizedBox(height: 10),
          const Text('Mode 06 Raw:', style: TextStyle(fontSize: 20)),
          SelectableText(raw, style: const TextStyle(fontSize: 17)),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// BLUETOOTH CONNECT
// -------------------------------------------------------------
Future<bool> connectAdapter(BuildContext context, VoidCallback onStart) async {
  final messenger = ScaffoldMessenger.of(context);
  void message(String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));
  try {
    final bt = BluetoothSerial.instance;
    if (!await bt.requestPermissions()) {
      message('Nearby devices permission Allow করুন');
      return false;
    }
    if (!await bt.requestEnable()) return false;
    final devices = await bt.bondedDevices(); // paired devices
    if (!context.mounted) return false;
    if (devices.isEmpty) {
      message('Bluetooth Adapter লাগবে - আগে Phone এর Bluetooth setting এ pair করুন');
      return false;
    }
    final picked = await showModalBottomSheet<List<String>>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const ListTile(
              title: Text('আপনার OBD adapter বেছে নিন'),
              subtitle: Text(
                  'List এ না থাকলে: Bluetooth Adapter লাগবে (WiFi চলবে না)')),
          for (final d in devices)
            ListTile(
              leading: const Icon(Icons.bluetooth, size: 32),
              title: Text('${d.name}', style: const TextStyle(fontSize: 20)),
              subtitle: Text('${d.address}'),
              onTap: () => Navigator.pop(c, ['${d.name}', '${d.address}']),
            ),
        ]),
      ),
    );
    if (picked == null) return false;
    onStart();
    app.useLink(await BluetoothLink.connect(picked[0], picked[1]));
    message('Connected ✅');
    return true;
  } catch (e) {
    message('Connect হয়নি: $e');
    return false;
  }
}

// Shown right after the car is selected.
class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key});
  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController anim =
      AnimationController(vsync: this, duration: const Duration(seconds: 10))
        ..repeat();
  bool busy = false;

  // RS changes color every 2 seconds.
  static const rsColors = [
    Colors.blue,
    Colors.green,
    Colors.red,
    Colors.yellow,
    Colors.purple,
  ];

  @override
  void dispose() {
    app.autoAction = null;
    anim.dispose();
    super.dispose();
  }

  void done() {
    Navigator.popUntil(context, (r) => r.isFirst);
    app.openTab(1);
  }

  Future<void> connect() async {
    final ok = await connectAdapter(context, () {
      if (mounted) setState(() => busy = true);
    });
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) done();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bluetooth Connect')),
      body: Stack(fit: StackFit.expand, children: [
        // Your photo is saved inside the app (see connectBgText at the end).
        Image.memory(connectBg,
            fit: BoxFit.cover,
            alignment: const Alignment(0.25, 0),
            gaplessPlayback: true,
            errorBuilder: (c, e, st) => Container(color: kDark)),
        Container(color: const Color(0x88000000)),
        AnimatedBuilder(
          animation: anim,
          builder: (context, _) =>
              CustomPaint(painter: ElectricPainter(anim.value)),
        ),
        SafeArea(
          child: ListView(padding: const EdgeInsets.all(18), children: [
            Center(
              child: AnimatedBuilder(
                animation: anim,
                builder: (context, _) {
                  final color = rsColors[(anim.value * 5).floor() % 5];
                  return Text('RS',
                      style: TextStyle(
                          fontSize: 90,
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                          color: color,
                          shadows: [Shadow(color: color, blurRadius: 24)]));
                },
              ),
            ),
            Text(app.car?.title ?? '',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20)),
            const SizedBox(height: 90),
            if (busy)
              const Center(child: CircularProgressIndicator())
            else ...[
              BigButton('CONNECT করুন', Icons.bluetooth, kBlue, connect),
              BigButton(
                  'Demo দিয়ে দেখুন', Icons.play_arrow, Colors.blueGrey, done),
            ],
            const SizedBox(height: 14),
            infoBox(
                'ELM327 V1.5 Bluetooth (Classic) লাগবে। WiFi বা BLE adapter চলবে না।\n১. Adapter গাড়িতে লাগান\n২. Ignition ON করুন\n৩. Phone এ pair করুন (1234 / 0000)',
                const Color(0xCC111D33)),
          ]),
        ),
      ]),
    );
  }
}

// Moving blue electric lines.
class ElectricPainter extends CustomPainter {
  final double t;
  ElectricPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = const Color(0x552196F3)
      ..strokeWidth = 2;
    final glow = Paint()..color = const Color(0x6600E5FF);
    final dot = Paint()..color = const Color(0xFFB3F5FF);
    for (int i = 0; i < 6; i++) {
      final y = size.height * (0.1 + i * 0.16);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
      var x = ((t * 4 + i * 0.37) % 1) * size.width;
      if (i.isOdd) x = size.width - x;
      canvas.drawCircle(Offset(x, y), 10, glow);
      canvas.drawCircle(Offset(x, y), 4, dot);
    }
  }

  @override
  bool shouldRepaint(covariant ElectricPainter old) => old.t != t;
}

// -------------------------------------------------------------
// SCAN ANIMATION: checks the codes one by one
// -------------------------------------------------------------
class ScanAnimationPage extends StatefulWidget {
  final Car car;
  final ObdLink link;
  final List<String> codes;
  final List<String>? pending;
  const ScanAnimationPage(this.car, this.link, this.codes, this.pending,
      {super.key});
  @override
  State<ScanAnimationPage> createState() => _ScanAnimationPageState();
}

class _ScanAnimationPageState extends State<ScanAnimationPage> {
  late final List<String> all;
  Timer? timer;
  int done = 0;

  @override
  void initState() {
    super.initState();
    bool fits(String c) {
      final hybridCode = c.startsWith('P0A') || c.startsWith('P3');
      if (widget.car.fuel == 'Petrol') return !hybridCode;
      if (widget.car.fuel == 'Electric') {
        return hybridCode || c.startsWith('P056');
      }
      return true;
    }

    // Codes in the app, plus every code the car reported.
    all = <String>{
      ...{...dtcBn.keys, ...extraCodes.keys}.where(fits),
      ...widget.codes,
      ...?widget.pending,
    }.toList()
      ..sort();

    timer = Timer.periodic(const Duration(milliseconds: 120), (t) {
      setState(() => done++);
      if (done >= all.length) t.cancel();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Widget row(String c) {
    var icon = const Icon(Icons.check_circle, color: Colors.green, size: 30);
    Color? color;
    if (widget.pending?.contains(c) ?? false) {
      icon = const Icon(Icons.error, color: kYellow, size: 30);
      color = const Color(0xFF5A4300);
    }
    if (widget.codes.contains(c)) {
      icon = const Icon(Icons.cancel, color: Colors.red, size: 30);
      color = const Color(0xFF5D1F1F);
    }
    return Card(
      color: color,
      child: ListTile(
        leading: icon,
        title: Text(c,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        subtitle: Text(meaningOf(c)),
        onTap: () => openDetail(context, c),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final finished = done >= all.length;
    final bad = widget.codes.length;
    // While checking: newest on top. After finish: problems on top.
    final shown = all.take(done).toList().reversed.toList();
    if (finished) {
      int rank(String c) => widget.codes.contains(c)
          ? 0
          : (widget.pending?.contains(c) ?? false)
              ? 1
              : 2;
      shown.sort((a, b) => rank(a) != rank(b) ? rank(a) - rank(b) : a.compareTo(b));
    }
    return Scaffold(
      appBar: AppBar(title: Text(finished ? 'Scan শেষ' : 'Scan হচ্ছে...')),
      body: SafeArea(
        child: Column(children: [
          if (widget.link.isDemo)
            const Padding(
                padding: EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: DemoBanner()),
          LinearProgressIndicator(
              value: all.isEmpty ? 1 : done / all.length, minHeight: 14),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Text(
                finished
                    ? 'সমস্যা: $bad টা\n✅ মানে গাড়ি এই code দেয়নি'
                    : 'Check হচ্ছে $done / ${all.length}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 19)),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: shown.length,
              itemBuilder: (context, i) => row(shown[i]),
            ),
          ),
          if (finished)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: BigButton('Report ও Code মুছুন', Icons.assignment, kOrange,
                  () {
                Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ResultPage(widget.car, widget.link,
                            widget.codes, widget.pending)));
              }),
            ),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// CVT CHECK (read + guide only)
// -------------------------------------------------------------
const Set<String> cvtTestCommands = {'2182', '21D9', '2211A0', '06A2', '06A3'};

Widget infoBox(String text, Color color) => Card(
      color: color,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Text(text, style: const TextStyle(fontSize: 17, height: 1.4)),
      ),
    );

Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Text(text,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
    );

Widget stepCard(int number, String text, Color color) => Card(
      child: ListTile(
        leading:
            CircleAvatar(backgroundColor: color, child: Text('$number')),
        title: Text(text, style: const TextStyle(fontSize: 17)),
      ),
    );

void showMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text)));

// Saves a CVT or ABS entry in History.
Future<void> saveEntry(BuildContext context, Car car, ObdLink link,
    String tag, List<String> items) async {
  await app.addScan(
      '${car.title} [$tag]${link.isDemo ? ' [DEMO]' : ''}', items);
  if (context.mounted) showMessage(context, 'History তে save হয়েছে');
}

class CvtPage extends StatefulWidget {
  final Car car;
  final ObdLink link;
  const CvtPage(this.car, this.link, {super.key});
  @override
  State<CvtPage> createState() => _CvtPageState();
}

class _CvtPageState extends State<CvtPage> {
  static const orange = Color(0xFFE65100);
  List<String>? codes; // null = not read yet
  bool busy = false;
  bool demoHot = false;
  String raw = '';

  static const steps = [
    'গাড়ির manual অনুযায়ী সঠিক CVT oil নিন (Toyota: CVT Fluid FE, Honda: HCF-2, Nissan: NS-3 - model ভেদে আলাদা হতে পারে)। ভুল oil দিলে gearbox নষ্ট হতে পারে।',
    'পুরনো oil যতটা বের হলো মেপে রাখুন। Manual এর পদ্ধতিতে oil level ঠিক করুন।',
    'ইঞ্জিন প্রায় ১০ মিনিট গরম করুন (CVT oil আনুমানিক ৫০-৬০°C)।',
    'Hand brake দিয়ে, পা brake এ রেখে: P থেকে D ৫ সেকেন্ড, D থেকে N ৫ সেকেন্ড, ৩ বার।',
    'নিরাপদ রাস্তায় ৪০ km/h এ প্রায় ৫ মিনিট চালান।',
    'Oil leak ও level আবার দেখুন, তারপর নিচের button চাপুন।',
  ];

  Future<void> readCvtCodes() async {
    setState(() => busy = true);
    try {
      List<String> found;
      if (widget.link.isDemo) {
        found = ['P0841', 'P2763'];
      } else {
        final all = <String>{...await widget.link.readCodes()};
        try {
          all.addAll(await widget.link.readPending());
        } catch (e) {
          debugPrint('Pending read failed: $e');
        }
        // Transmission codes start with P07, P08, P09 or P27.
        found = all
            .where((c) => ['P07', 'P08', 'P09', 'P27'].any(c.startsWith))
            .toList();
      }
      if (!mounted) return;
      setState(() => codes = found);
      await saveEntry(context, widget.car, widget.link, 'CVT', found);
    } catch (e) {
      if (mounted) showMessage(context, 'পড়া যায়নি: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> test(String command) async {
    try {
      final reply = await widget.link.rawRead(command);
      if (mounted) setState(() => raw = '$command -> $reply');
    } catch (e) {
      if (mounted) setState(() => raw = '$command -> $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final demo = widget.link.isDemo;
    final temp = demoHot ? 98 : 78;
    return Scaffold(
      appBar: AppBar(title: const Text('CVT Check'), backgroundColor: orange),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          if (demo) const DemoBanner(),
          infoBox(
              '⚠ ELM327 দিয়ে full CVT Calibration করা যাবে না। এর জন্য Toyota Techstream / Honda HDS এর মতো maker এর tool লাগবে। এটা শুধু check ও guide এর জন্য।',
              const Color(0xFF8B0000)),
          heading('CVT Data'),
          if (demo) ...[
            valueCard('CVT Oil Temp', '$temp', '°C',
                temp >= 95 ? Colors.red.shade900 : const Color(0xFF1B5E20)),
            infoBox(
                temp >= 95
                    ? 'STOP! ঠান্ডা করুন'
                    : 'CVT Temp: $temp°C - Normal',
                temp >= 95
                    ? Colors.red.shade900
                    : const Color(0xFF1B5E20)),
            infoBox('Oil 70% খারাপ - Change করুন (Demo উদাহরণ)',
                const Color(0xFF5A4300)),
            SwitchListTile(
              title: const Text('Demo: গরম অবস্থা দেখুন'),
              value: demoHot,
              onChanged: (v) => setState(() => demoHot = v),
            ),
          ] else
            infoBox(
                'নিচের CVT Temp এর formula যাচাই হয়নি। এটা দেখে সিদ্ধান্ত নেবেন না। Oil খারাপের % পড়া যায় না।',
                const Color(0xFF37474F)),
          CvtReader(widget.link, widget.car.brand),
          heading('CVT Code'),
          if (busy)
            const Center(child: CircularProgressIndicator())
          else
            BigButton('CVT Code পড়ুন', Icons.search, orange, readCvtCodes),
          if (codes != null && codes!.isEmpty)
            infoBox(
                'Engine OBD2 তে কোনো transmission code পাওয়া যায়নি। CVT computer এ আলাদা code থাকতে পারে।',
                const Color(0xFF37474F)),
          for (final c in codes ?? <String>[])
            infoBox('❌ $c\n${meaningOf(c)}', const Color(0xFF5D1F1F)),
          heading('CVT Oil Change Guide'),
          infoBox('এটা maker এর official learning / calibration না।',
              const Color(0xFF5A4300)),
          for (int i = 0; i < steps.length; i++)
            stepCard(i + 1, steps[i], orange),
          BigButton('কাজ শেষ - History তে রাখুন', Icons.check, orange,
              () => saveEntry(context, widget.car, widget.link, 'CVT',
                  ['CVT oil change কাজ শেষ'])),
          if (!demo) ...[
            heading('পরীক্ষামূলক: Raw Reply'),
            const Text(
                'শুধু পড়ে। Reply এর screenshot রাখুন, অন্য scanner এর temp এর সাথে মিলিয়ে পরে formula যোগ করা যাবে।'),
            for (final c in cvtTestCommands.where((c) => !c.startsWith('06')))
              BigButton('Test $c', Icons.science, Colors.blueGrey,
                  () => test(c)),
            SelectableText(raw, style: const TextStyle(fontSize: 18)),
          ],
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// ABS / BRAKE CHECK (read + guide only)
// -------------------------------------------------------------
// These meanings are for Toyota / Lexus. Other makers may differ.
const Map<String, String> absBn = {
  'C1201': 'Engine control system এ সমস্যা - আগে Engine code scan করে ঠিক করুন',
  'C1241': 'ABS module এ Battery voltage সমস্যা - Battery, Alternator, terminal, ground চেক করুন (Brake oil এর code না)',
  'C1336': 'Acceleration (G) sensor এর Zero Point Calibration করা হয়নি - Techstream দিয়ে করতে হবে',
  'C1401': 'সামনের ডান (FR) চাকার Speed Sensor সমস্যা - সেন্সর, তার, rotor পরিষ্কার করে চেক করুন',
};

class AbsPage extends StatefulWidget {
  final Car car;
  final ObdLink link;
  const AbsPage(this.car, this.link, {super.key});
  @override
  State<AbsPage> createState() => _AbsPageState();
}

class _AbsPageState extends State<AbsPage> {
  static const red = Color(0xFFC62828);
  final box = TextEditingController();
  final List<String> codes = [];
  bool oilLow = false;
  bool busy = false;
  bool? noCode; // true = Mode 03 gave no C code

  static const epbSteps = [
    'গাড়ি সমান জায়গায় রাখুন, চাকায় wheel chock দিন, jack stand ব্যবহার করুন।',
    'EPB (electric parking brake) থাকলে আগে maker এর পদ্ধতিতে Brake Maintenance Mode চালু করুন (Toyota: Techstream)।',
    'Maintenance Mode ছাড়া caliper piston জোর করে ঠেলবেন না, motor নষ্ট হতে পারে।',
    'Pad বদলান, slide pin পরিষ্কার করুন।',
    'Maker এর tool দিয়ে Maintenance Mode বন্ধ / reset করুন।',
    'চালানোর আগে brake pedal কয়েকবার চাপুন, pedal শক্ত হলে ধীরে test করুন।',
  ];

  @override
  void dispose() {
    box.dispose();
    super.dispose();
  }

  void addCode() {
    final c = box.text.trim().toUpperCase();
    if (!RegExp(r'^C[0-9A-F]{4}$').hasMatch(c)) {
      showMessage(context, 'Code এভাবে লিখুন: C1401');
      return;
    }
    setState(() {
      if (!codes.contains(c)) codes.add(c);
      box.clear();
    });
  }

  Future<void> readAbs() async {
    setState(() => busy = true);
    try {
      final found = (await widget.link.readCodes())
          .where((c) => c.startsWith('C'))
          .toList();
      if (!mounted) return;
      setState(() {
        for (final c in found) {
          if (!codes.contains(c)) codes.add(c);
        }
        noCode = found.isEmpty;
      });
    } catch (e) {
      if (mounted) showMessage(context, 'পড়া যায়নি: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget wheels() {
    // Demo values. Rear left is 0 to show a bad sensor.
    const speed = {'FL (সামনে বাম)': 32, 'FR (সামনে ডান)': 32,
      'RL (পিছনে বাম)': 0, 'RR (পিছনে ডান)': 31};
    final moving = speed.values.where((v) => v > 5).length >= 2;
    return Column(children: [
      for (final w in speed.entries)
        valueCard(
            w.key,
            '${w.value}',
            'km/h',
            moving && w.value == 0
                ? Colors.red.shade900
                : const Color(0xFF1B5E20)),
      for (final w in speed.entries)
        if (moving && w.value == 0)
          infoBox('❌ ${w.key} sensor / তার চেক করুন', Colors.red.shade900),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final demo = widget.link.isDemo;
    return Scaffold(
      appBar:
          AppBar(title: const Text('ABS / Brake Check'), backgroundColor: red),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          if (demo) const DemoBanner(),
          infoBox(
              '⚠ এই app ও ELM327 গাড়ির ABS computer পড়তে পারে না। অন্য scanner বা ABS বাতির blink থেকে পাওয়া code নিচে লিখলে অর্থ দেখাবে।',
              const Color(0xFF8B0000)),
          if (!demo) ...[
            if (busy)
              const Center(child: CircularProgressIndicator())
            else
              BigButton('Mode 03 থেকে C Code পড়ুন', Icons.search, red, readAbs),
            if (noCode == true)
              infoBox('Mode 03 তে কোনো C code নেই। এর মানে ABS ভালো, তা না।',
                  const Color(0xFF5A4300)),
          ],
          heading('ABS Code এর অর্থ (Toyota / Lexus)'),
          TextField(
            controller: box,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
                labelText: 'Code লিখুন, যেমন C1401',
                border: OutlineInputBorder()),
          ),
          BigButton('অর্থ দেখুন', Icons.add, red, addCode),
          if (demo)
            BigButton('Demo Code দেখুন', Icons.play_arrow, Colors.blueGrey, () {
              setState(() {
                codes
                  ..clear()
                  ..addAll(absBn.keys);
              });
            }),
          for (final c in codes)
            InkWell(
              onTap: () => openDetail(context, c),
              child: infoBox(
                  '❌ $c\n${absBn[c] ?? "এই code এর অর্থ app এ নেই। Service manual দেখুন।"}',
                  const Color(0xFF5D1F1F)),
            ),
          if (codes.isNotEmpty)
            BigButton('ABS Code Save করুন', Icons.save, red,
                () => saveEntry(
                    context, widget.car, widget.link, 'ABS', List.of(codes))),
          heading('Wheel Speed'),
          if (demo)
            wheels()
          else
            infoBox(
                'Wheel speed support kore na - Techstream lagbe',
                const Color(0xFF37474F)),
          heading('Brake Oil Check (চোখে দেখে)'),
          SwitchListTile(
            title: const Text('Brake oil MIN দাগের নিচে?',
                style: TextStyle(fontSize: 18)),
            value: oilLow,
            onChanged: (v) => setState(() => oilLow = v),
          ),
          if (oilLow)
            infoBox(
                'Brake Oil Low! Oil ঢালার আগে leak ও brake pad ক্ষয় চেক করুন। গাড়ি চালাবেন না যদি leak থাকে।',
                Colors.red.shade900),
          BigButton('Brake Oil ফল Save করুন', Icons.save, red,
              () => saveEntry(context, widget.car, widget.link, 'Brake',
                  [oilLow ? 'Brake Oil Low' : 'Brake oil level ঠিক'])),
          heading('Brake Pad / EPB Guide'),
          for (int i = 0; i < epbSteps.length; i++)
            stepCard(i + 1, epbSteps[i], red),
        ]),
      ),
    );
  }
}

// Reads CVT screen values one after another.
class CvtReader extends StatefulWidget {
  final ObdLink link;
  final String brand;
  const CvtReader(this.link, this.brand, {super.key});
  @override
  State<CvtReader> createState() => _CvtReaderState();
}

class _CvtReaderState extends State<CvtReader> {
  // label, command, number of bytes, unit
  static const allItems = [
    ['CVT Oil Temp (পরীক্ষামূলক)', '2182', '2', '°C'],
    ['Engine RPM', '010C', '2', 'rpm'],
    ['Vehicle Speed', '010D', '1', 'km/h'],
    ['Engine Coolant', '0105', '1', '°C'],
    ['Battery Voltage', '0142', '2', 'V'],
  ];
  final Map<String, String> values = {};
  int step = 0; // 0 = not reading

  // Demo shows its own temperature card above, so skip it here.
  List<List<String>> get items =>
      widget.link.isDemo ? allItems.sublist(1) : allItems;

  // Toyota formula (A*256+B)/100 - 40. NOT verified on a real car.
  Future<String> cvtTemp() async {
    if (widget.brand == 'Honda') return 'Not Supported - HDS Lagbe';
    if (widget.brand != 'Toyota') return 'Support kore na';
    final reply = await widget.link.rawRead('2182');
    for (final part in reply.split(' ')) {
      final l = stripHeader(part, '61');
      if (l.startsWith('6182') && l.length >= 8) {
        final a = int.parse(l.substring(4, 6), radix: 16);
        final b = int.parse(l.substring(6, 8), radix: 16);
        return ((a * 256 + b) / 100 - 40).toStringAsFixed(0);
      }
    }
    return 'Support kore na';
  }

  @override
  void initState() {
    super.initState();
    read();
  }

  Future<void> read() async {
    for (int i = 0; i < items.length; i++) {
      if (!mounted) return;
      setState(() => step = i + 1);
      final command = items[i][1];
      String text;
      try {
        final b = command == '2182'
            ? null
            : await widget.link.readPid(command, int.parse(items[i][2]));
        if (command == '2182') {
          text = await cvtTemp();
        } else if (b == null) {
          text = 'Not Supported';
        } else if (command == '010C') {
          text = '${(b[0] * 256 + b[1]) ~/ 4}';
        } else if (command == '0105') {
          text = '${b[0] - 40}';
        } else if (command == '0142') {
          text = ((b[0] * 256 + b[1]) / 1000).toStringAsFixed(1);
        } else {
          text = '${b[0]}';
        }
      } catch (e) {
        text = 'No Response';
      }
      if (!mounted) return;
      setState(() => values[command] = text);
      await Future.delayed(const Duration(milliseconds: 300));
    }
    if (mounted) setState(() => step = 0);
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      for (final item in items)
        Card(
          child: ListTile(
            title: Text(item[0]),
            trailing: Text(
                '${values[item[1]] ?? '—'} ${int.tryParse((values[item[1]] ?? '').split('.').first) == null ? '' : item[3]}',
                style: const TextStyle(fontSize: 22)),
          ),
        ),
      if (step > 0)
        Padding(
          padding: const EdgeInsets.all(10),
          child: Text('CVT data পড়ছি... $step/${items.length}',
              style: const TextStyle(fontSize: 18)),
        )
      else
        BigButton('আবার পড়ুন', Icons.refresh, Colors.blueGrey, read),
    ]);
  }
}

// -------------------------------------------------------------
// FAULT CODE DETAILS
// -------------------------------------------------------------
class Fault {
  final String problem, why, cost, risk, note;
  final List<String> fix; // check and change in this order
  const Fault(this.problem, this.why, this.fix, this.cost, this.risk,
      [this.note = '']);
}

const Fault misfire = Fault(
    'ইঞ্জিনের সিলিন্ডারে ঠিকমতো আগুন ধরছে না (Misfire)।',
    'খারাপ Spark Plug, Ignition Coil বা Injector, অথবা কম Compression।',
    ['Spark Plug চেক / বদল', 'Coil অন্য cylinder এ লাগিয়ে test, খারাপ হলে বদল', 'Injector চেক, তারপর Compression test'],
    'কম থেকে মাঝারি',
    'তেল বেশি খাবে, গাড়ি কাঁপবে, Catalytic Converter নষ্ট হতে পারে।');

const Fault coolantSensor = Fault(
    'Coolant Temperature এর সিগনাল ঠিক নেই।',
    'সেন্সর খারাপ, তার ছেঁড়া / শর্ট, অথবা কানেক্টরে জং।',
    ['Coolant level ও তার / কানেক্টর চেক', 'সেন্সরের resistance মাপুন', 'খারাপ হলে সেন্সর বদল'],
    'কম',
    'Fan ভুল সময়ে চলতে পারে, ইঞ্জিন overheat হতে পারে।');

const Map<String, Fault> faults = {
  'P0300': misfire,
  'P0301': misfire,
  'P0302': misfire,
  'P0303': misfire,
  'P0304': misfire,
  'P0115': coolantSensor,
  'P0117': coolantSensor,
  'P0118': coolantSensor,
  'P0128': Fault('ইঞ্জিন সময়মতো গরম হচ্ছে না।', 'Thermostat খোলা আটকে আছে অথবা coolant কম।',
      ['Coolant level চেক', 'সেন্সর reading মেলান', 'Thermostat বদল'], 'কম থেকে মাঝারি', 'তেল বেশি খাবে, ইঞ্জিনের ক্ষয় বাড়বে।'),
  'P0171': Fault('ইঞ্জিনে বাতাস বেশি, তেল কম (Lean)।', 'Air লিক, ময়লা MAF, দুর্বল Fuel Pump।',
      ['Vacuum hose ও intake লিক চেক', 'MAF সেন্সর পরিষ্কার', 'Fuel pressure মাপুন'], 'কম থেকে মাঝারি', 'Pickup কমবে, misfire ও overheat হতে পারে।'),
  'P0172': Fault('ইঞ্জিনে তেল বেশি যাচ্ছে (Rich)।', 'Injector লিক, MAF / O2 সেন্সর ভুল reading।',
      ['Air filter চেক', 'MAF ও O2 reading দেখুন', 'Injector লিক test'], 'কম থেকে মাঝারি', 'তেল খরচ বাড়বে, Catalytic Converter নষ্ট হতে পারে।'),
  'P0420': Fault('Catalytic Converter ঠিকমতো গ্যাস পরিষ্কার করছে না।', 'Converter পুরনো, Exhaust লিক, বা O2 সেন্সর দুর্বল।',
      ['Misfire code থাকলে আগে ঠিক করুন', 'Exhaust লিক ও O2 সেন্সর চেক', 'সব ঠিক থাকলে Converter বদল'], 'বেশি', 'ধোঁয়া / দূষণ বাড়বে, fitness test এ সমস্যা হতে পারে।'),
  'P0335': Fault('Crankshaft সেন্সর সিগনাল নেই বা ভুল।', 'সেন্সর, তার বা sensor ring এর সমস্যা।',
      ['তার ও কানেক্টর চেক', 'সেন্সর চেক / বদল', 'Sensor ring / timing দেখুন'], 'কম থেকে মাঝারি', 'গাড়ি start নাও হতে পারে বা চলতে চলতে বন্ধ হতে পারে।'),
  'P0562': Fault('গাড়ির ভোল্টেজ কম।', 'দুর্বল Battery, Alternator বা ঢিলা terminal / ground।',
      ['Terminal ও ground চেক', 'Battery test', 'Alternator charging voltage মাপুন'], 'কম থেকে মাঝারি', 'গাড়ি start হবে না, অন্য module এ ভুল code আসবে।'),
  'P0A80': Fault('Hybrid Battery প্যাক দুর্বল / খারাপ।', 'পুরনো cell, block voltage সমান না, গরমে ক্ষতি।',
      ['Block voltage ও অন্য sub-code দেখুন', 'Battery cooling fan ও filter, bus bar চেক', 'Module repair অথবা প্যাক বদল (HV expert দিয়ে)'], 'বেশি', 'তেল অনেক বেশি খাবে, গাড়ি limp mode বা বন্ধ হতে পারে।'),
  'P0AA6': Fault('High Voltage ইনসুলেশন লিক। বিপদজনক!', 'HV তার, motor, inverter বা battery তে পানি / insulation নষ্ট।',
      ['গাড়িতে হাত দেবেন না, HV expert ডাকুন', 'Expert দিয়ে insulation test', 'লিক হওয়া part বদল'], 'বেশি', 'Electric shock ও আগুনের ঝুঁকি।'),
  'P0841': Fault('Transmission fluid pressure সেন্সরের reading ঠিক নেই।', 'Oil কম / নষ্ট, সেন্সর বা তার, valve body সমস্যা।',
      ['CVT oil level ও অবস্থা চেক', 'তার ও কানেক্টর চেক', 'সেন্সর / valve body পরীক্ষা'], 'মাঝারি থেকে বেশি', 'Gear slip, gearbox নষ্ট হতে পারে।'),
  'C1241': Fault('ABS module এ voltage সমস্যা (Toyota / Lexus)। Brake oil এর code না।', 'দুর্বল Battery, Alternator বা খারাপ ground।',
      ['Battery ও terminal চেক', 'Charging voltage মাপুন', 'ABS ground ও fuse চেক'], 'কম থেকে মাঝারি', 'ABS কাজ নাও করতে পারে।'),
  'C1401': Fault('সামনের ডান চাকার Speed Sensor সমস্যা (Toyota / Lexus)।', 'সেন্সরে ময়লা, তার ছেঁড়া বা rotor নষ্ট।',
      ['চাকা খুলে তার ও সেন্সর দেখুন', 'সেন্সর ও rotor পরিষ্কার', 'খারাপ হলে সেন্সর বদল'], 'কম থেকে মাঝারি', 'ABS কাজ নাও করতে পারে।'),
};

void openDetail(BuildContext context, String code) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => DetailPage(code)));

class DetailPage extends StatelessWidget {
  final String code;
  const DetailPage(this.code, {super.key});

  @override
  Widget build(BuildContext context) {
    final f = faultOf(code);
    return Scaffold(
      appBar: AppBar(title: Text(code)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          if (f == null) ...[
            infoBox(absBn[code] ?? meaningOf(code), const Color(0xFF37474F)),
            infoBox('এই code এর বিস্তারিত এখনো app এ নেই।',
                const Color(0xFF5A4300)),
            BigButton('Customer Care এ জিজ্ঞাসা করুন', Icons.support_agent, kBlue,
                () {
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => CarePage(question: code)));
            }),
          ] else ...[
            // ===== UPPER BOX: only the problem =====
            problemBox(code, f),
            const SizedBox(height: 6),
            heading('কেন হইছে (সম্ভাব্য কারণ)'),
            infoBox(f.why, const Color(0xFF37474F)),
            heading('না করলে কি হবে'),
            infoBox(f.risk, const Color(0xFF5A4300)),
            const SizedBox(height: 10),
            BigButton('Customer Care এ জিজ্ঞাসা করুন', Icons.support_agent, kBlue,
                () {
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => CarePage(question: code)));
            }),
            const SizedBox(height: 10),
            // ===== LOWER BOX (last): location + what to do + price =====
            solutionBox(code, f),
          ],
        ]),
      ),
    );
  }
}

// Upper separate box: code, problem, car name.
Widget problemBox(String code, Fault f) {
  final car = app.car;
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFF5D1F1F),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: kLocRed, width: 3),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('🔴 সমস্যা',
          style: TextStyle(fontSize: 15, color: Colors.white70)),
      const SizedBox(height: 6),
      Text('$code - ${f.problem}',
          style: const TextStyle(
              fontSize: 22, fontWeight: FontWeight.bold, height: 1.35)),
      if (car != null) ...[
        const SizedBox(height: 8),
        Text('🚗 ${car.title}',
            style: const TextStyle(fontSize: 18, color: Colors.white)),
      ],
      if (f.note.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('⚠ ${f.note}',
            style: const TextStyle(fontSize: 16, color: Color(0xFFFFCDD2))),
      ],
    ]),
  );
}

// Lower separate box (always last): Part, place, number, what to do, price.
Widget solutionBox(String code, Fault f) {
  final ref = codeLoc[code];
  final hasLoc = ref != null && locGroups[ref.group] != null;
  final kids = <Widget>[
    const Text('🛠 Sensor এর জায়গা ও করণীয়',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
    ...locationSection(code, f),
  ];
  if (!hasLoc) {
    kids.add(heading('কি কি চেক / চেঞ্জ করতে হবে'));
    for (int i = 0; i < f.fix.length; i++) {
      kids.add(stepCard(i + 1, f.fix[i], kBlue));
    }
    kids.add(locBox(
        '💰 খরচ আন্দাজ: ${f.cost}\n(দাম গাড়ি ও দোকান ভেদে আলাদা। কেনার আগে ২-৩ দোকানে জিজ্ঞাসা করুন।)',
        kLocYellow,
        Colors.black));
  } else {
    kids.add(heading('কি কি চেক / চেঞ্জ করতে হবে'));
    for (int i = 0; i < f.fix.length; i++) {
      kids.add(stepCard(i + 1, f.fix[i], kBlue));
    }
  }
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: const Color(0xFF16222E),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: kLocOrange, width: 3),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: kids),
  );
}

// Simple picture of the exhaust line. Highlights the Part of the code.
Widget sensorDiagram(String group) {
  const parts = [
    ['ইঞ্জিন', 'engine'],
    ['Sensor 1', 'o2s1'],
    ['Converter', 'cat1'],
    ['Sensor 2', 'o2s2'],
    ['Silencer', 'silencer'],
  ];
  final items = <Widget>[];
  for (int i = 0; i < parts.length; i++) {
    final on = parts[i][1] == group;
    if (i > 0) {
      items.add(const Padding(
          padding: EdgeInsets.symmetric(horizontal: 2),
          child: Text('➜', style: TextStyle(fontSize: 18))));
    }
    items.add(Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: on ? kLocRed : const Color(0xFF37474F),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: on ? kLocYellow : Colors.white24, width: on ? 3 : 1),
      ),
      child: Text(parts[i][0],
          style: TextStyle(
              fontSize: 15, fontWeight: on ? FontWeight.bold : FontWeight.normal)),
    ));
  }
  return Card(
    color: const Color(0xFF1C2833),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('📐 Exhaust এর লাইন (সাধারণ নকশা, লাল = এই code এর Part)',
            style: TextStyle(fontSize: 15)),
        const SizedBox(height: 8),
        Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 6,
            children: items),
      ]),
    ),
  );
}

// -------------------------------------------------------------
// V11 - SENSOR LOCATION (Part, Location, Number, Car, Price)
// -------------------------------------------------------------
const Color kLocRed = Color(0xFFC62828);
const Color kLocGreen = Color(0xFF2E7D32);
const Color kLocDarkGreen = Color(0xFF1B5E20);
const Color kLocBlue = Color(0xFF1565C0);
const Color kLocOrange = Color(0xFFE65100);
const Color kLocYellow = Color(0xFFFFD54F);
const List<Color> kLocColors = [
  kLocRed, kLocGreen, kLocBlue, kLocOrange, kLocYellow,
];

class LocGroup {
  final String part, where, price;
  final List<String> todo;
  final bool unknown; // true = not verified, show red note only
  const LocGroup(this.part, this.where, this.todo, this.price, this.unknown);
}

class LocRef {
  final String group, number;
  const LocRef(this.group, this.number);
}

const Map<String, LocGroup> locGroups = {
  'o2s1': LocGroup('সামনের O2 / A-F Sensor (Sensor 1)',
      'Exhaust Manifold এ, অথবা Manifold এর ঠিক পরে। Catalytic Converter এর আগে, ইঞ্জিনের সবচেয়ে কাছে। Bonnet খুলে ইঞ্জিনের Exhaust এর দিকে দেখুন, অনেক গাড়িতে Heat Shield (লোহার ঢাকনা) এর নিচে থাকে। অনেক Toyota ও Honda তে এটা A/F Sensor।',
      ['ইঞ্জিন পুরো ঠান্ডা করুন, গরম Exhaust এ হাত পুড়ে যায়',
       'Sensor এর Connector খুলে তার পোড়া, ছেঁড়া, তেল বা জং আছে কিনা দেখুন',
       'Exhaust Manifold এ লিক (হাওয়া বের হওয়া) আছে কিনা দেখুন। লিক থাকলে Sensor ভুল reading দেয়',
       'খোলার সময় O2 Sensor Socket ব্যবহার করুন, সাধারণ Spanner এ Bolt গোল হয়ে যেতে পারে',
       'নতুন Sensor এর Part Number পুরনোটার সাথে মিলিয়ে কিনুন'],
      'আনুমানিক ৫,০০০ - ৭,০০০ টাকা। Online এ Bangladesh এর একটা সাইটে Toyota O2 Sensor ৫,০০০ ও ৭,০০০ টাকা দেখা গেছে (এখনকার দাম আলাদা হতে পারে)।', false),
  'o2s2': LocGroup('পিছনের O2 Sensor (Sensor 2)',
      'Catalytic Converter এর পরে, অথবা Converter এর গায়ে লাগানো। গাড়ির নিচে Exhaust Pipe এ। গাড়ি Jack Stand বা Lift এ তুলে নিচ থেকে দেখতে হয়। এটা Converter এর কাজ মাপে।',
      ['গাড়ি নিরাপদে Jack Stand বা Lift এ তুলুন (শুধু Jack এর নিচে ঢুকবেন না)',
       'ইঞ্জিন পুরো ঠান্ডা করুন',
       'Sensor এর Connector ও তার দেখুন (Exhaust এর তাপে তার পোড়ে)',
       'খোলার সময় O2 Sensor Socket ব্যবহার করুন',
       'Exhaust এ লিক থাকলে আগে সেটা ঠিক করুন'],
      'আনুমানিক ৫,০০০ - ৭,০০০ টাকা। Online এ Bangladesh এর একটা সাইটে Toyota O2 Sensor ৫,০০০ ও ৭,০০০ টাকা দেখা গেছে (এখনকার দাম আলাদা হতে পারে)।', false),
  'trim1': LocGroup('MAF Sensor, সামনের O2 / A-F Sensor ও Vacuum Hose (একটা Part না)',
      'এই code একটা Sensor এর নাম না। এই জায়গাগুলো দেখুন: (১) Air Filter Box থেকে Throttle Body পর্যন্ত Air Intake পাইপ ও তার ভেতরের MAF Sensor (২) Intake Manifold ও Vacuum Hose এ হাওয়া ঢোকা (৩) সামনের O2 / A-F Sensor (Bank 1, Sensor 1)।',
      ['Air Intake পাইপের ফাটা বা ঢিলা জোড়া দেখুন',
       'Vacuum Hose ফাটা কিনা দেখুন (Brake Booster এর Hose সহ)',
       'MAF Sensor শুধু MAF Cleaner দিয়ে পরিষ্কার করুন, হাত বা কাপড় দিয়ে ছোঁবেন না',
       'Fuel Pressure ও Fuel Filter পরীক্ষা করুন',
       'সবশেষে O2 / A-F Sensor বদল'],
      '', false),
  'trim2': LocGroup('Bank 2 এর MAF, O2 Sensor ও Vacuum Hose (একটা Part না)',
      'Bank 2 শুধু V6 / V8 ইঞ্জিনে থাকে। এই code একটা Sensor এর নাম না। Bank 2 এর Sensor 1 (সামনেরটা) Exhaust Manifold এ, ১ নম্বর Cylinder এর উল্টো সারিতে। সাথে Air Intake ও Vacuum Hose দেখুন।',
      ['আগে নিশ্চিত হন গাড়িটা V6 / V8 কিনা',
       'Bank 2 এর Exhaust Manifold এ লিক দেখুন',
       'Air Intake ও Vacuum Hose এর লিক দেখুন',
       'Fuel Pressure পরীক্ষা করুন',
       'সবশেষে Bank 2 এর O2 / A-F Sensor বদল'],
      '', false),
  'maf': LocGroup('MAF Sensor (বাতাস মাপার Sensor)',
      'Air Filter Box আর Throttle Body এর মাঝের Air Intake পাইপে, Air Filter Box এর ঠিক পরে। তার লাগানো একটা প্লাস্টিকের Sensor, যার ভেতর দিয়ে বাতাস যায়।',
      ['Air Filter ময়লা হলে বদলান',
       'MAF Sensor খুলে শুধু MAF Cleaner Spray দিয়ে পরিষ্কার করুন, তারপর শুকাতে দিন',
       'Air Intake পাইপে ফাটা বা লিক দেখুন',
       'Connector ও তার দেখুন',
       'পরিষ্কারে ঠিক না হলে Sensor বদল'],
      '', false),
  'iat': LocGroup('Intake Air Temp (IAT) Sensor',
      'অনেক গাড়িতে MAF Sensor এর ভেতরেই থাকে। না থাকলে Air Intake পাইপে বা Air Filter Box এ একটা ছোট আলাদা Sensor।',
      ['MAF Sensor এর Connector ও তার দেখুন (IAT অনেক সময় MAF এর সাথে)',
       'আলাদা Sensor হলে Connector খুলে resistance মাপুন',
       'খারাপ হলে Sensor বদল'],
      '', false),
  'ect': LocGroup('Coolant Temp (ECT) Sensor',
      'Thermostat Housing এর কাছে বা Cylinder Head এ, যেখানে Radiator এর উপরের Hose ইঞ্জিনে ঢুকেছে তার আশেপাশে। Coolant এ ডোবানো ছোট পিতলের Sensor।',
      ['ইঞ্জিন ঠান্ডা হলে তবেই খুলুন (গরম Coolant এ পুড়বেন)',
       'Coolant কম থাকলে আগে ভরুন',
       'Connector ও তার দেখুন',
       'নতুন Sensor লাগিয়ে লিক আছে কিনা দেখুন',
       'Coolant এর Level আবার ঠিক করুন'],
      '', false),
  'therm': LocGroup('Thermostat ও Coolant Temp Sensor',
      'Thermostat থাকে Radiator এর উপরের Hose যেখানে ইঞ্জিনে ঢুকেছে সেই Housing এর ভেতরে। Coolant Temp Sensor ওই Housing বা Cylinder Head এর গায়ে।',
      ['ইঞ্জিন ঠান্ডা করে তারপর খুলুন',
       'নতুন Gasket বা O-ring লাগান',
       'Coolant ভরে ভেতরের হাওয়া বের করুন (Bleed)',
       'Temperature Gauge ঠিকমতো উঠছে কিনা দেখুন'],
      '', false),
  'tps': LocGroup('Throttle Body Sensor / Accelerator Pedal Sensor',
      'Throttle Body তে (Air Filter এর পরে, ইঞ্জিনে বাতাস ঢোকার মুখে)। Electronic Throttle এ Sensor Throttle Body এর ভেতরেই থাকে, আলাদা খোলা যায় না। Pedal Sensor থাকে Accelerator Pedal এর উপরে (Driver এর পায়ের কাছে)।',
      ['Throttle Body পরিষ্কার করুন (Throttle Body Cleaner দিয়ে)। ভেতরের Plate হাত দিয়ে জোর করে ঘুরাবেন না',
       'Throttle Body ও Pedal এর Connector ও তার দেখুন',
       'পরিষ্কারে ঠিক না হলে Throttle Body বা Pedal Sensor বদল',
       'বদলের পর Throttle Learning (Relearn) লাগতে পারে, Scanner ও Manual দেখুন'],
      '', false),
  'fuelrail': LocGroup('Fuel Rail Pressure Sensor',
      'Fuel Rail এর গায়ে (Injector গুলোর উপরে লাগানো Fuel এর লম্বা পাইপ)। সব গাড়িতে এই Sensor নেই। সাধারণ Port Injection পেট্রল ইঞ্জিনে সাধারণত থাকে না, Direct Injection ও Diesel ইঞ্জিনে থাকে।',
      ['Fuel Filter ও Fuel Pump এর চাপ মাপুন',
       'Fuel লিক আছে কিনা দেখুন (আগুনের ঝুঁকি, কাছে আগুন রাখবেন না)',
       'Connector ও তার দেখুন',
       'সব ঠিক থাকলে Sensor বদল'],
      '', false),
  'inj': LocGroup('Fuel Injector',
      'Intake Manifold এ প্রতি Cylinder এর জন্য ১টা, Fuel Rail (Fuel এর লম্বা পাইপ) এর নিচে লাগানো।',
      ['Injector এর Connector ও তার দেখুন',
       'Injector এর resistance মাপুন (অন্য Cylinder এরটার সাথে মিলিয়ে)',
       'ইঞ্জিন চলা অবস্থায় Stethoscope বা লম্বা স্ক্রু ড্রাইভার দিয়ে Injector এর টিক টিক আওয়াজ শুনুন',
       'খারাপ হলে Injector বদল, সাথে নতুন O-ring',
       'খোলার আগে Fuel এর চাপ নামিয়ে নিন'],
      '', false),
  'miss_n': LocGroup('Spark Plug, Ignition Coil ও Injector (ওই Cylinder এর)',
      'Ignition Coil ও Spark Plug ইঞ্জিনের উপরে Valve Cover এর গর্তে সারি বেঁধে থাকে (প্রতি Cylinder এ ১টা Coil, সরাসরি Plug এর মাথায়, Coil-on-Plug গাড়িতে)। Injector থাকে Intake Manifold এ, Fuel Rail এর নিচে।',
      ['ওই Cylinder এর Coil খুলে অন্য Cylinder এ লাগান। Misfire অন্য Cylinder এ চলে গেলে Coil খারাপ',
       'Spark Plug খুলে দেখুন (ক্ষয়, কালো, তেলে ভেজা)',
       'Plug বদলালে সব Plug একসাথে বদলান',
       'Injector এর টিক আওয়াজ ও Fuel Pressure দেখুন',
       'এগুলো ঠিক থাকলে Compression Test করুন'],
      '', false),
  'miss_all': LocGroup('একাধিক Cylinder (Spark Plug, Coil, Fuel, বাতাস)',
      'কোনো একটা Part না। সব Spark Plug ও Coil (Valve Cover এর উপরে), Fuel Pressure, Vacuum লিক ও Compression দেখুন।',
      ['সব Spark Plug ও Coil দেখুন',
       'Vacuum Hose ও Intake এর লিক দেখুন',
       'Fuel Pressure ও Fuel Filter দেখুন',
       'Compression Test করুন',
       'Timing Chain বা Belt ঠিক আছে কিনা দেখুন'],
      '', false),
  'coil': LocGroup('Ignition Coil (Igniter সহ)',
      'Valve Cover এর উপরে, Spark Plug এর মাথায়। ইঞ্জিনের উপরের ঢাকনা (Engine Cover) খুললে সারি বেঁধে দেখা যায়।',
      ['Coil এর Connector খুলে জং বা ময়লা দেখুন',
       'Coil অন্য Cylinder এর সাথে বদল করে দেখুন সমস্যা সাথে যায় কিনা',
       'Coil এর নিচের Spark Plug দেখুন',
       'খারাপ Coil বদল, দরকারে Plug ও'],
      '', false),
  'knock': LocGroup('Knock Sensor',
      'ইঞ্জিন ব্লকের গায়ে, সাধারণত Intake Manifold এর নিচে লুকানো। কিছু গাড়িতে Intake Manifold না খুললে হাত যায় না।',
      ['Connector ও তার দেখুন (তেল বা পানি ঢুকেছে কিনা)',
       'Sensor এর Bolt ঠিকমতো কষা আছে কিনা দেখুন (ঢিলা হলে ভুল সিগনাল)',
       'ইঞ্জিনে Knocking এর আওয়াজ আছে কিনা শুনুন',
       'Sensor বদল'],
      '', false),
  'ckp': LocGroup('Crankshaft Position (CKP) Sensor',
      'ইঞ্জিনের নিচের দিকে, Crankshaft Pulley বা Flywheel এর কাছে, ইঞ্জিন ব্লকের গায়ে। অনেক গাড়িতে গাড়ির নিচ থেকে (Jack Stand বা Lift এ তুলে) হাত যায়, উপর থেকে দেখা যায় না।',
      ['Connector ও তার দেখুন, তেলে ভেজা কিনা',
       'Sensor এর মাথায় লোহার গুঁড়া বা ময়লা পরিষ্কার করুন',
       'Sensor এর resistance মাপুন (Manual এর মানের সাথে)',
       'Sensor বদল, নতুন O-ring সহ',
       'গাড়ি Start না নিলে এটা প্রধান সন্দেহ'],
      '', false),
  'cmp': LocGroup('Camshaft Position (CMP) Sensor',
      'Cylinder Head এর পাশে, Valve Cover বা Timing Cover এর কাছে, Camshaft এর মাথার দিকে।',
      ['Connector ও তার দেখুন',
       'Sensor এর মাথায় ময়লা বা তেল পরিষ্কার করুন',
       'Sensor এর resistance বা সিগনাল মাপুন',
       'Sensor বদল, নতুন O-ring সহ'],
      '', false),
  'vvt': LocGroup('VVT Oil Control Valve (OCV) ও Cam Phaser',
      'OCV থাকে Cylinder Head এর সামনের দিকে, Camshaft এর মাথায়, Timing Cover এর কাছে। একটা ছোট Solenoid, যার ভেতর দিয়ে ইঞ্জিন অয়েল যায়।',
      ['ইঞ্জিন অয়েলের Level ও রং দেখুন',
       'OCV খুলে ভেতরের জাল (Screen) ও Solenoid পরিষ্কার করুন',
       'Connector ও তার দেখুন',
       'অয়েল ও Oil Filter বদলান',
       'ঠিক না হলে OCV বা Cam Phaser পরীক্ষা (Timing Chain ঢিলা হতে পারে)'],
      '', false),
  'vtec': LocGroup('VTEC Solenoid ও Rocker Arm (Honda)',
      'Cylinder Head এর পাশে, Valve Cover এর কাছে। ইঞ্জিন অয়েলের চাপে কাজ করে।',
      ['ইঞ্জিন অয়েলের Level ও অবস্থা দেখুন (কম বা নোংরা হলে আগে বদলান)',
       'Solenoid এর Connector ও তার দেখুন',
       'Solenoid এর জাল (Screen) পরিষ্কার করুন',
       'ঠিক না হলে বিশেষজ্ঞ দিয়ে Valve Cover খুলে Rocker Arm দেখান'],
      '', false),
  'egr': LocGroup('EGR Valve',
      'Intake Manifold এর সাথে লাগানো, Exhaust থেকে আসা ছোট ধাতব পাইপের মুখে।',
      ['EGR Valve খুলে কার্বন পরিষ্কার করুন (Carb Cleaner দিয়ে)',
       'Vacuum Hose বা Connector দেখুন',
       'পরিষ্কারে ঠিক না হলে Valve বদল'],
      '', false),
  'cat1': LocGroup('Catalytic Converter (Bank 1)',
      'Exhaust Pipe এ, ইঞ্জিনের পরেই, গাড়ির নিচে (Manifold এর সাথে বা ঠিক পরে)। Converter এর আগে ও পরে ২টা O2 Sensor থাকে।',
      ['আগে Misfire বা Exhaust লিক থাকলে ঠিক করুন',
       'সামনের ও পিছনের O2 Sensor এর Live Data মেলান (পিছনেরটা প্রায় স্থির থাকার কথা)',
       'Exhaust Pipe এ লিক বা ফাটা দেখুন',
       'Converter ঝাঁকিয়ে ভেতরে ভাঙা টুকরোর শব্দ শুনুন',
       'সব ঠিক থাকলে Converter বদল (দামী, তাড়াহুড়ো করবেন না)'],
      'আন্দাজ নেই (Online এ নির্ভরযোগ্য দাম পাইনি)। Converter অনেক দামী, কেনার আগে ২-৩ দোকানে দাম নিন।', false),
  'cat2': LocGroup('Catalytic Converter (Bank 2)',
      'শুধু V6 / V8 ইঞ্জিনে থাকে। Bank 2 এর Exhaust Pipe এ, ইঞ্জিনের পরেই, গাড়ির নিচে। আগে ও পরে ২টা O2 Sensor।',
      ['আগে Misfire বা Exhaust লিক থাকলে ঠিক করুন',
       'Bank 2 এর সামনের ও পিছনের O2 Sensor এর Live Data মেলান',
       'Exhaust Pipe এ লিক দেখুন',
       'সব ঠিক থাকলে Converter বদল (দামী)'],
      'আন্দাজ নেই (Online এ নির্ভরযোগ্য দাম পাইনি)। কেনার আগে ২-৩ দোকানে দাম নিন।', false),
  'evap_purge': LocGroup('EVAP Purge Valve (VSV)',
      'Engine Bay তে, Intake Manifold বা Throttle Body এর কাছে। Charcoal Canister থেকে আসা ছোট Hose লাগানো ছোট Valve।',
      ['Hose ফাটা বা খুলে গেছে কিনা দেখুন',
       'Connector ও তার দেখুন',
       'Valve এ ফুঁ দিয়ে দেখুন (বন্ধ অবস্থায় হাওয়া যাবে না, ১২ ভোল্ট দিলে খুলবে)',
       'খারাপ হলে Valve বদল'],
      '', false),
  'evap_vent': LocGroup('EVAP Vent Valve ও Charcoal Canister',
      'Fuel Tank এর কাছে, গাড়ির পিছনের নিচের দিকে। Canister এর সাথে লাগানো Valve।',
      ['Canister এর Vent Hose এ ময়লা বা পোকা-মাকড় আটকে আছে কিনা দেখুন',
       'Vent Valve এর Connector ও তার দেখুন',
       'Valve পরীক্ষা করে খারাপ হলে বদল',
       'গাড়ি নিরাপদে তুলে কাজ করুন'],
      '', false),
  'evap_leak': LocGroup('Fuel Cap, Hose ও Charcoal Canister',
      'আগে Fuel Cap (ট্যাংকের মুখ) দেখুন, ক্লিক শব্দ না হওয়া পর্যন্ত ঘুরান। তারপর Fuel Tank থেকে Canister ও Engine Bay এর Hose গুলো।',
      ['Fuel Cap ঠিকমতো ক্লিক করে লাগান। Rubber Seal ফাটা কিনা দেখুন',
       'Cap বদলান (সবচেয়ে সস্তা কাজ, আগে এটা)',
       'Hose ফাটা বা ঢিলা জোড়া দেখুন',
       'Purge ও Vent Valve পরীক্ষা করুন',
       'দোকানে Smoke Test দিয়ে লিক খুঁজুন'],
      '', false),
  'evap_press': LocGroup('EVAP Pressure Sensor',
      'Fuel Tank এর উপরে বা Charcoal Canister এর কাছে (গাড়ি ভেদে আলাদা)।',
      ['Connector ও তার দেখুন',
       'আগে Fuel Cap ও Hose এর লিক দেখুন',
       'ঠিক না হলে Sensor বদল'],
      '', false),
  'fuellevel': LocGroup('Fuel Level Sensor (Fuel Pump এর সাথে)',
      'Fuel Tank এর ভেতরে, Fuel Pump এর সাথে একসাথে। অনেক গাড়িতে পিছনের সিটের নিচে বা Boot এর মেঝের Cover খুললে Pump এর মুখ পাওয়া যায়।',
      ['Meter এ Fuel Gauge ঠিক চলছে কিনা দেখুন',
       'Pump এর Connector ও তার দেখুন',
       'Tank এ তেল কম থাকা অবস্থায় খুলুন, কাছে আগুন রাখবেন না',
       'Sensor বা Fuel Pump Assembly বদল'],
      '', false),
  'fan': LocGroup('Cooling Fan Motor ও Relay',
      'Fan থাকে Radiator এর পিছনে। Relay ও Fuse থাকে Engine Bay এর Fuse Box এ।',
      ['Fan এর Fuse ও Relay দেখুন (অন্য Relay এর সাথে বদল করে test)',
       'Fan এর Connector ও তার দেখুন',
       'ইঞ্জিন বন্ধ ও চাবি খোলা অবস্থায় Fan হাত দিয়ে ঘুরিয়ে দেখুন আটকে আছে কিনা',
       'Fan Motor বদল'],
      '', false),
  'overheat': LocGroup('Cooling System (Radiator, Fan, Thermostat, Coolant)',
      'Radiator গাড়ির সামনে, Fan Radiator এর পিছনে, Thermostat ইঞ্জিনের পাশের Housing এ।',
      ['ইঞ্জিন ঠান্ডা না হলে Radiator Cap খুলবেন না',
       'Coolant এর Level ও লিক দেখুন',
       'Fan চলছে কিনা দেখুন',
       'Thermostat ও Water Pump দেখুন'],
      '', false),
  'rpm': LocGroup('ইঞ্জিন Overspeed (একটা Part না)',
      'গাড়ি Neutral এ বা Gear নামানোর সময় অতিরিক্ত RPM উঠেছিল (চালানোর ভুল বা Transmission সমস্যা)। Crankshaft Sensor ও Transmission দেখুন।',
      ['Code মুছে আবার আসে কিনা দেখুন',
       'Transmission Oil ও Clutch / Gear দেখুন',
       'Crankshaft Sensor এর সিগনাল দেখুন'],
      '', false),
  'turbo': LocGroup('Turbo Boost সিস্টেম (Turbocharger, Boost Solenoid, Hose)',
      'Turbocharger থাকে Exhaust Manifold এর পাশে (ইঞ্জিনের একপাশে)। Boost Solenoid ও Vacuum / Boost Hose ওর কাছে।',
      ['সব Boost Hose ও Clamp ঢিলা বা ফাটা কিনা দেখুন',
       'Air Filter ও Intercooler Pipe দেখুন',
       'Boost Solenoid ও Vacuum Hose দেখুন',
       'Turbo এর আওয়াজ বা ধোঁয়া দেখুন, নিজে Turbo খুলবেন না'],
      '', false),
  'dpf': LocGroup('DPF (Diesel ধোঁয়ার ফিল্টার)',
      'Exhaust এ, Turbo বা Manifold এর পরে, গাড়ির নিচে।',
      ['Diesel গাড়ি কিছুক্ষণ হাইওয়েতে চালিয়ে DPF পরিষ্কার হতে দিন (Regeneration)',
       'আরও Code আছে কিনা দেখুন',
       'দোকানে DPF Cleaning বা Differential Pressure Sensor পরীক্ষা'],
      '', false),
  'hv_batt': LocGroup('Hybrid (HV) Battery Pack',
      'অধিকাংশ Toyota Hybrid এ পিছনের সিটের পিছনে বা নিচে, Luggage এর কাছে। Prius এ পিছনের সিট ও Luggage এর মাঝে। এর সাথে Cooling Fan ও Air Filter থাকে। কমলা রঙের তার হলো High Voltage।',
      ['⚠ কমলা রঙের তার ও Battery তে হাত দেবেন না। High Voltage প্রাণঘাতী',
       'Service Plug খোলা ও Block Voltage মাপা শুধু HV Training পাওয়া লোকের কাজ',
       'Battery Cooling Fan ও Air Filter পরিষ্কার করা নিরাপদ কাজ',
       'Pack বদল অনেক দামী, আগে Reconditioning এর দাম নিন'],
      '', false),
  'hv_inv': LocGroup('Inverter / DC-DC Converter (Hybrid)',
      'Engine Bay তে, ইঞ্জিনের সাথে বা উপরে বড় ধাতুর বাক্স। কমলা রঙের তার Battery থেকে Inverter, Motor ও AC Compressor এ যায়। Inverter এর আলাদা ঠান্ডা করার Radiator, Water Pump ও Coolant আছে।',
      ['⚠ কমলা রঙের তারে হাত দেবেন না',
       'Inverter এর আলাদা Coolant এর Level ও লিক দেখুন',
       'Inverter Water Pump চলছে কিনা শুনুন',
       '১২ ভোল্ট Battery ঠিক আছে কিনা দেখুন',
       'বাকি কাজ HV বিশেষজ্ঞের'],
      '', false),
  'hv_insul': LocGroup('HV তার, Battery, Inverter, Motor ও AC Compressor (যেকোনো একটায় লিক)',
      'পুরো High Voltage সিস্টেমের যেকোনো জায়গায় হতে পারে: কমলা রঙের তার, Battery Pack, Inverter, Motor, AC Compressor।',
      ['⚠ গাড়িতে হাত দেবেন না, HV বিশেষজ্ঞ ডাকুন',
       'বিশেষজ্ঞ Insulation Tester দিয়ে কোনটা লিক করছে বের করবেন',
       'পানি ঢুকেছে বা বন্যায় ভিজেছে কিনা তার ইতিহাস জানান'],
      '', false),
  'trans_gen': LocGroup('Automatic Gearbox / CVT ও তার Computer (TCM)',
      'Gearbox এর ভেতরে Valve Body ও Solenoid, বাইরে Oil Level। TCM গাড়ি ভেদে Gearbox এর কাছে, Engine Bay তে বা Dashboard এর নিচে থাকে।',
      ['Gearbox Oil এর Level, রং ও গন্ধ দেখুন (পোড়া গন্ধ হলে বিপদ)',
       'CVT তে শুধু Maker এর নির্দিষ্ট CVT Fluid ব্যবহার করুন',
       'Gearbox এর অন্য Code আছে কিনা দেখুন',
       'নিজে CVT Calibration বা Reset করবেন না। এই App এ CVT শুধু পড়া ও গাইড'],
      '', false),
  'trans_range': LocGroup('Park / Neutral (Range) Switch',
      'Gearbox এর গায়ে, যেখানে Gear Selector এর Cable বা Lever লাগানো।',
      ['Selector Cable ও Lever ঢিলা কিনা দেখুন',
       'Connector ও তার দেখুন',
       'Switch এর Position ঠিক করে (Adjust) দেখুন',
       'খারাপ হলে Switch বদল'],
      '', false),
  'trans_speed': LocGroup('Transmission Speed Sensor',
      'Gearbox বা CVT এর গায়ে বা ভেতরে। Output Speed Sensor সাধারণত Gearbox এর পিছনের দিকে। Input / Turbine Sensor Gearbox এর ভেতরে বা পাশে। কোনটা বাইরে কোনটা ভেতরে গাড়ি ভেদে আলাদা।',
      ['Gearbox Oil এর Level ও অবস্থা দেখুন',
       'Connector ও তার দেখুন',
       'Sensor এর মাথায় লোহার গুঁড়া পরিষ্কার করুন (বাইরের Sensor হলে)',
       'ভেতরের Sensor হলে Oil Pan নামাতে হয়, বিশেষজ্ঞের কাজ',
       'নিজে CVT Calibration বা Reset করবেন না'],
      '', false),
  'trans_valve': LocGroup('Valve Body এর ভেতরের Solenoid / Sensor',
      'Gearbox বা CVT এর নিচে Oil Pan এর ভেতরে, Valve Body তে। Oil Pan নামিয়ে Oil ও Filter বদলের সময় দেখা যায়।',
      ['প্রথমে Gearbox Oil এর Level, রং ও গন্ধ দেখুন',
       'CVT তে শুধু Maker এর নির্দিষ্ট CVT Fluid ব্যবহার করুন',
       'Connector ও তার দেখুন',
       'Valve Body খোলা বিশেষজ্ঞের কাজ',
       'নিজে CVT Calibration বা Reset করবেন না। এই App এ CVT শুধু পড়া ও গাইড'],
      '', false),
  'abs': LocGroup('ABS Actuator / ABS Computer',
      'Engine Bay তে, Brake Master Cylinder এর কাছে। একটা ধাতুর বাক্স, যাতে অনেকগুলো Brake Pipe লাগানো।',
      ['Battery Terminal ও Ground তার পরিষ্কার করুন',
       'ABS Fuse দেখুন',
       'Charging Voltage মাপুন',
       'ABS বাক্সের Brake Pipe এ নিজে হাত দেবেন না'],
      '', false),
  'gsensor': LocGroup('Acceleration (G) / Yaw Sensor',
      'গাড়ির মাঝখানে, Center Console এর নিচে বা সিটের নিচে (গাড়ি ভেদে আলাদা)।',
      ['গাড়ি সমতল জায়গায় রাখুন',
       'Sensor এর Bolt ও Connector দেখুন',
       'Zero Point Calibration শুধু Scanner এ ও Manual মেনে করুন, এই App এ নেই'],
      '', false),
  'ecm': LocGroup('ECM / PCM (ইঞ্জিন কম্পিউটার)',
      'অনেক গাড়িতে Engine Bay তে Battery বা Air Filter Box এর কাছে। কিছু গাড়িতে Dashboard এর নিচে বা সিটের পাশে। গাড়ি ভেদে আলাদা।',
      ['Battery Voltage ও Ground তার আগে ঠিক করুন',
       'ECM এর Connector এ পানি বা জং দেখুন',
       'Code মুছে আবার আসে কিনা দেখুন',
       'ECM বদল বা Reprogram শুধু বিশেষজ্ঞ দিয়ে (Immobilizer Key Register লাগতে পারে)'],
      '', false),
  'immo': LocGroup('Immobilizer (চাবির Chip, Antenna Ring, Immobilizer Computer)',
      'Antenna Ring থাকে Ignition Key Cylinder বা Start Button এর চারপাশে (Steering এর পাশে)। Immobilizer Computer Dashboard এর নিচে বা ECM এর সাথে।',
      ['অন্য চাবি দিয়ে চেষ্টা করুন',
       'Antenna Ring এর তার ও Connector দেখুন',
       'চাবির Battery ও Chip দেখুন',
       'Key Register বিশেষজ্ঞ দিয়ে করান'],
      '', false),
  'net': LocGroup('Module যোগাযোগ (CAN তার ও Module এর Connector)',
      'CAN তারের জাল OBD Connector (Steering এর নিচে) থেকে গাড়ির সব Computer এ গেছে। কোন Module এর সাথে যোগাযোগ নেই সেটা নিচের নম্বর বক্সে দেখুন।',
      ['Battery Voltage ও Terminal আগে ঠিক করুন (কম Voltage এ এই code অনেক আসে)',
       'ওই Module এর Fuse ও Connector দেখুন',
       'OBD Connector এর পিন ঢিলা কিনা দেখুন',
       'অন্য Module এর code দেখুন',
       'শেষে Module পরীক্ষা (বিশেষজ্ঞ)'],
      '', false),
  'airbag': LocGroup('Airbag Computer (SRS ECU) ও Airbag সিস্টেম',
      'Airbag Computer সাধারণত গাড়ির মাঝখানে, Center Console এর নিচে বা Dashboard এর নিচে। Airbag Module থাকে Steering Wheel এ, Dashboard এ (যাত্রীর সামনে) ও সিটের পাশে।',
      ['⚠ Airbag এ নিজে হাত দেবেন না',
       'Battery খুলে Manual এ লেখা সময় পর্যন্ত অপেক্ষা করুন, তারপর কাজ করুন (না হলে Airbag ফুটে যেতে পারে)',
       'সিটের নিচের Airbag Connector নাড়াচাড়া করবেন না',
       'Airbag এর কাজ শুধু বিশেষজ্ঞ দিয়ে করান'],
      '', false),
  'baro': LocGroup('Barometric (বায়ুচাপ) Sensor',
      'অনেক গাড়িতে ECM এর ভেতরে, কোনো গাড়িতে MAP Sensor বা Intake এর কাছে।',
      ['Intake এ বাধা বা Air Filter বন্ধ কিনা দেখুন',
       'MAP Sensor এর Connector দেখুন',
       'Code মুছে আবার আসে কিনা দেখুন'],
      '', false),
  'starter': LocGroup('Starter Motor ও Start Signal',
      'Starter Motor ইঞ্জিন ও Gearbox এর জোড়ার কাছে। Start সিগনাল আসে Ignition Switch বা Start Button থেকে।',
      ['Battery ও Terminal দেখুন',
       'Starter এর মোটা তার ও Solenoid এর Connector দেখুন',
       'Ignition Switch ও Start সিগনাল তার দেখুন',
       'Starter পরীক্ষা করে খারাপ হলে বদল'],
      '', false),
  'fp_relay': LocGroup('Fuel Pump Relay ও Fuel Pump',
      'Relay থাকে Engine Bay বা Dashboard এর নিচের Fuse Box এ। Fuel Pump থাকে Fuel Tank এর ভেতরে।',
      ['Fuel Pump এর Fuse ও Relay দেখুন (অন্য Relay এর সাথে বদল করে test)',
       'চাবি ON করলে Pump এর গুনগুন আওয়াজ শুনুন',
       'Connector ও তার দেখুন',
       'খারাপ হলে Relay বা Pump বদল'],
      '', false),
  'brake_sw': LocGroup('Brake Light Switch',
      'Brake Pedal এর উপরে, Driver এর পায়ের কাছে Dashboard এর নিচে।',
      ['Brake দিলে পিছনের Brake Light জ্বলে কিনা দেখুন',
       'Switch এর Connector দেখুন',
       'Switch এর Position ঠিক করুন',
       'খারাপ হলে Switch বদল (সস্তা Part)'],
      '', false),
  'loc_unknown': LocGroup('জায়গা যাচাই হয়নি',
      'এই Part এর জায়গা Online এ নির্ভরযোগ্য সোর্সে যাচাই করতে পারিনি। অনুমানে খুঁজে Part কিনবেন না। গাড়ির Service Manual দেখুন।',
      [],
      '', true),
  'unknown': LocGroup('অর্থ যাচাই হয়নি',
      'এটা Maker এর নিজস্ব code। এর অর্থ যাচাই করতে পারিনি, তাই Sensor এর জায়গা বলছি না। অনুমানে Part কিনবেন না। গাড়ির Service Manual দেখুন।',
      [],
      '', true),
};

const Map<String, LocRef> codeLoc = {
  'P0011': LocRef('vvt', 'Bank 1, Intake Camshaft এর VVT (৪ সিলিন্ডারে শুধু Bank 1)।'),
  'P0012': LocRef('vvt', 'Bank 1, Intake Camshaft এর VVT (৪ সিলিন্ডারে শুধু Bank 1)।'),
  'P0137': LocRef('o2s2', 'Bank 1, Sensor 2 = পিছনেরটা (২ নম্বর), Converter এর পরে।\n\nইঞ্জিন ➜ [১ নম্বর Sensor] ➜ Converter ➜ [২ নম্বর Sensor] ➜ Silencer\n\n৪ সিলিন্ডার ইঞ্জিনে শুধু Bank 1 থাকে।'),
  'P0100': LocRef('maf', 'একটাই Sensor, কোনো নম্বর নেই। অনেক গাড়িতে এর ভেতরেই Intake Air Temp (IAT) Sensor থাকে।'),
  'P0101': LocRef('maf', 'একটাই Sensor, কোনো নম্বর নেই। অনেক গাড়িতে এর ভেতরেই Intake Air Temp (IAT) Sensor থাকে।'),
  'P0102': LocRef('maf', 'একটাই Sensor, কোনো নম্বর নেই। অনেক গাড়িতে এর ভেতরেই Intake Air Temp (IAT) Sensor থাকে।'),
  'P0103': LocRef('maf', 'একটাই Sensor, কোনো নম্বর নেই। অনেক গাড়িতে এর ভেতরেই Intake Air Temp (IAT) Sensor থাকে।'),
  'P0110': LocRef('iat', 'একটাই Sensor, কোনো নম্বর নেই।'),
  'P0112': LocRef('iat', 'একটাই Sensor, কোনো নম্বর নেই।'),
  'P0113': LocRef('iat', 'একটাই Sensor, কোনো নম্বর নেই।'),
  'P0115': LocRef('ect', 'একটাই Sensor, কোনো নম্বর নেই।'),
  'P0116': LocRef('therm', 'Thermostat ও Coolant Temp Sensor, দুটোই একই Housing এর কাছে।'),
  'P0117': LocRef('ect', 'একটাই Sensor, কোনো নম্বর নেই।'),
  'P0118': LocRef('ect', 'একটাই Sensor, কোনো নম্বর নেই।'),
  'P0120': LocRef('tps', 'Sensor A = প্রথম Sensor (Throttle বা Pedal)। নিরাপত্তার জন্য ২টা Sensor একসাথে থাকে।'),
  'P0121': LocRef('tps', 'Sensor A = প্রথম Sensor (Throttle বা Pedal)। নিরাপত্তার জন্য ২টা Sensor একসাথে থাকে।'),
  'P0122': LocRef('tps', 'Sensor A = প্রথম Sensor (Throttle বা Pedal)। নিরাপত্তার জন্য ২টা Sensor একসাথে থাকে।'),
  'P0123': LocRef('tps', 'Sensor A = প্রথম Sensor (Throttle বা Pedal)। নিরাপত্তার জন্য ২টা Sensor একসাথে থাকে।'),
  'P0125': LocRef('therm', 'Thermostat ও Coolant Temp Sensor, দুটোই একই Housing এর কাছে।'),
  'P0128': LocRef('therm', 'Thermostat ও Coolant Temp Sensor, দুটোই একই Housing এর কাছে।'),
  'P0130': LocRef('o2s1', 'Bank 1, Sensor 1 = সামনেরটা (১ নম্বর)।\n\nইঞ্জিন ➜ [১ নম্বর Sensor] ➜ Converter ➜ [২ নম্বর Sensor] ➜ Silencer\n\n৪ সিলিন্ডার ইঞ্জিনে শুধু Bank 1 থাকে। V6 / V8 এ Bank 1 = যে সারিতে ১ নম্বর Cylinder আছে।'),
  'P0131': LocRef('o2s1', 'Bank 1, Sensor 1 = সামনেরটা (১ নম্বর)।\n\nইঞ্জিন ➜ [১ নম্বর Sensor] ➜ Converter ➜ [২ নম্বর Sensor] ➜ Silencer\n\n৪ সিলিন্ডার ইঞ্জিনে শুধু Bank 1 থাকে। V6 / V8 এ Bank 1 = যে সারিতে ১ নম্বর Cylinder আছে।'),
  'P0132': LocRef('o2s1', 'Bank 1, Sensor 1 = সামনেরটা (১ নম্বর)।\n\nইঞ্জিন ➜ [১ নম্বর Sensor] ➜ Converter ➜ [২ নম্বর Sensor] ➜ Silencer\n\n৪ সিলিন্ডার ইঞ্জিনে শুধু Bank 1 থাকে। V6 / V8 এ Bank 1 = যে সারিতে ১ নম্বর Cylinder আছে।'),
  'P0133': LocRef('o2s1', 'Bank 1, Sensor 1 = সামনেরটা (১ নম্বর)।\n\nইঞ্জিন ➜ [১ নম্বর Sensor] ➜ Converter ➜ [২ নম্বর Sensor] ➜ Silencer\n\n৪ সিলিন্ডার ইঞ্জিনে শুধু Bank 1 থাকে। V6 / V8 এ Bank 1 = যে সারিতে ১ নম্বর Cylinder আছে।'),
  'P0135': LocRef('o2s1', 'Bank 1, Sensor 1 = সামনেরটা (১ নম্বর)।\n\nইঞ্জিন ➜ [১ নম্বর Sensor] ➜ Converter ➜ [২ নম্বর Sensor] ➜ Silencer\n\n৪ সিলিন্ডার ইঞ্জিনে শুধু Bank 1 থাকে। V6 / V8 এ Bank 1 = যে সারিতে ১ নম্বর Cylinder আছে।'),
  'P0136': LocRef('o2s2', 'Bank 1, Sensor 2 = পিছনেরটা (২ নম্বর), Converter এর পরে।\n\nইঞ্জিন ➜ [১ নম্বর Sensor] ➜ Converter ➜ [২ নম্বর Sensor] ➜ Silencer\n\n৪ সিলিন্ডার ইঞ্জিনে শুধু Bank 1 থাকে।'),
  'P0138': LocRef('o2s2', 'Bank 1, Sensor 2 = পিছনেরটা (২ নম্বর), Converter এর পরে।\n\nইঞ্জিন ➜ [১ নম্বর Sensor] ➜ Converter ➜ [২ নম্বর Sensor] ➜ Silencer\n\n৪ সিলিন্ডার ইঞ্জিনে শুধু Bank 1 থাকে।'),
  'P0140': LocRef('o2s2', 'Bank 1, Sensor 2 = পিছনেরটা (২ নম্বর), Converter এর পরে।\n\nইঞ্জিন ➜ [১ নম্বর Sensor] ➜ Converter ➜ [২ নম্বর Sensor] ➜ Silencer\n\n৪ সিলিন্ডার ইঞ্জিনে শুধু Bank 1 থাকে।'),
  'P0141': LocRef('o2s2', 'Bank 1, Sensor 2 = পিছনেরটা (২ নম্বর), Converter এর পরে।\n\nইঞ্জিন ➜ [১ নম্বর Sensor] ➜ Converter ➜ [২ নম্বর Sensor] ➜ Silencer\n\n৪ সিলিন্ডার ইঞ্জিনে শুধু Bank 1 থাকে।'),
  'P0171': LocRef('trim1', 'Bank 1 = ১ নম্বর Cylinder যে সারিতে আছে সেই সারি। ৪ সিলিন্ডার ইঞ্জিনে একটাই সারি, তাই সবসময় Bank 1।'),
  'P0172': LocRef('trim1', 'Bank 1 = ১ নম্বর Cylinder যে সারিতে আছে সেই সারি। ৪ সিলিন্ডার ইঞ্জিনে একটাই সারি, তাই সবসময় Bank 1।'),
  'P0174': LocRef('trim2', 'Bank 2 = ১ নম্বর Cylinder যে সারিতে নেই সেই সারি। ৪ সিলিন্ডার ইঞ্জিনে Bank 2 থাকেই না।'),
  'P0175': LocRef('trim2', 'Bank 2 = ১ নম্বর Cylinder যে সারিতে নেই সেই সারি। ৪ সিলিন্ডার ইঞ্জিনে Bank 2 থাকেই না।'),
  'P0191': LocRef('fuelrail', 'একটাই Sensor।'),
  'P0192': LocRef('fuelrail', 'একটাই Sensor।'),
  'P0193': LocRef('fuelrail', 'একটাই Sensor।'),
  'P0200': LocRef('inj', 'কোন Cylinder এর Injector, code এ বলা নেই। সব Injector এর Connector দেখুন।'),
  'P0201': LocRef('inj', 'Cylinder 1 এর Injector। ১ নম্বর Cylinder কোনটা তা গাড়ির Manual বা Firing Order এ দেখুন (অনেক সময় Coil বা Plug Wire এ নম্বর লেখা থাকে)।'),
  'P0202': LocRef('inj', 'Cylinder 2 এর Injector। ১ নম্বর Cylinder কোনটা তা গাড়ির Manual বা Firing Order এ দেখুন (অনেক সময় Coil বা Plug Wire এ নম্বর লেখা থাকে)।'),
  'P0203': LocRef('inj', 'Cylinder 3 এর Injector। ১ নম্বর Cylinder কোনটা তা গাড়ির Manual বা Firing Order এ দেখুন (অনেক সময় Coil বা Plug Wire এ নম্বর লেখা থাকে)।'),
  'P0204': LocRef('inj', 'Cylinder 4 এর Injector। ১ নম্বর Cylinder কোনটা তা গাড়ির Manual বা Firing Order এ দেখুন (অনেক সময় Coil বা Plug Wire এ নম্বর লেখা থাকে)।'),
  'P0219': LocRef('rpm', ''),
  'P0220': LocRef('tps', 'Sensor B = দ্বিতীয় Sensor। ECM দুই Sensor এর মান মেলায়।'),
  'P0222': LocRef('tps', 'Sensor B = দ্বিতীয় Sensor। ECM দুই Sensor এর মান মেলায়।'),
  'P0223': LocRef('tps', 'Sensor B = দ্বিতীয় Sensor। ECM দুই Sensor এর মান মেলায়।'),
  'P0299': LocRef('turbo', ''),
  'P0300': LocRef('miss_all', 'সব Cylinder দেখতে হবে।'),
  'P0301': LocRef('miss_n', 'Cylinder 1। ১ নম্বর Cylinder কোনটা তা গাড়ির Manual বা Firing Order এ দেখুন।'),
  'P0302': LocRef('miss_n', 'Cylinder 2। ১ নম্বর Cylinder কোনটা তা গাড়ির Manual বা Firing Order এ দেখুন।'),
  'P0303': LocRef('miss_n', 'Cylinder 3। ১ নম্বর Cylinder কোনটা তা গাড়ির Manual বা Firing Order এ দেখুন।'),
  'P0304': LocRef('miss_n', 'Cylinder 4। ১ নম্বর Cylinder কোনটা তা গাড়ির Manual বা Firing Order এ দেখুন।'),
  'P0305': LocRef('miss_n', 'Cylinder 5। ১ নম্বর Cylinder কোনটা তা গাড়ির Manual বা Firing Order এ দেখুন।'),
  'P0306': LocRef('miss_n', 'Cylinder 6। ১ নম্বর Cylinder কোনটা তা গাড়ির Manual বা Firing Order এ দেখুন।'),
  'P0316': LocRef('miss_all', 'সব Cylinder দেখতে হবে।'),
  'P0325': LocRef('knock', 'Knock Sensor 1 = প্রথমটা।'),
  'P0328': LocRef('knock', 'Knock Sensor 1 = প্রথমটা।'),
  'P0330': LocRef('knock', 'Knock Sensor 2 = দ্বিতীয়টা (অন্য সারিতে বা অন্য পাশে)। ৪ সিলিন্ডারে অনেক সময় ১টাই থাকে।'),
  'P0335': LocRef('ckp', 'Sensor A = একটাই Crankshaft Sensor।'),
  'P0336': LocRef('ckp', 'Sensor A = একটাই Crankshaft Sensor।'),
  'P0340': LocRef('cmp', 'Sensor A = প্রথম Camshaft Sensor (সাধারণত Intake Camshaft এর, Bank 1)।'),
  'P0341': LocRef('cmp', 'Sensor A = প্রথম Camshaft Sensor (সাধারণত Intake Camshaft এর, Bank 1)।'),
  'P0342': LocRef('cmp', 'Sensor A = প্রথম Camshaft Sensor (সাধারণত Intake Camshaft এর, Bank 1)।'),
  'P0351': LocRef('coil', 'Coil A = সাধারণত 1 নম্বর Cylinder এর Coil (গাড়ি ভেদে আলাদা হতে পারে)।'),
  'P0352': LocRef('coil', 'Coil B = সাধারণত 2 নম্বর Cylinder এর Coil (গাড়ি ভেদে আলাদা হতে পারে)।'),
  'P0353': LocRef('coil', 'Coil C = সাধারণত 3 নম্বর Cylinder এর Coil (গাড়ি ভেদে আলাদা হতে পারে)।'),
  'P0354': LocRef('coil', 'Coil D = সাধারণত 4 নম্বর Cylinder এর Coil (গাড়ি ভেদে আলাদা হতে পারে)।'),
  'P0400': LocRef('egr', 'একটাই EGR Valve।'),
  'P0401': LocRef('egr', 'একটাই EGR Valve।'),
  'P0402': LocRef('egr', 'একটাই EGR Valve।'),
  'P0403': LocRef('egr', 'একটাই EGR Valve।'),
  'P0420': LocRef('cat1', 'Bank 1।\n\nইঞ্জিন ➜ [১ নম্বর Sensor] ➜ Converter ➜ [২ নম্বর Sensor] ➜ Silencer\n\nConverter থাকে ১ নম্বর ও ২ নম্বর Sensor এর মাঝখানে।'),
  'P0421': LocRef('cat1', 'Bank 1।\n\nইঞ্জিন ➜ [১ নম্বর Sensor] ➜ Converter ➜ [২ নম্বর Sensor] ➜ Silencer\n\nConverter থাকে ১ নম্বর ও ২ নম্বর Sensor এর মাঝখানে।'),
  'P0430': LocRef('cat2', 'Bank 2 = ১ নম্বর Cylinder এর উল্টো সারি। ৪ সিলিন্ডার গাড়িতে Bank 2 থাকেই না।'),
  'P0431': LocRef('cat2', 'Bank 2 = ১ নম্বর Cylinder এর উল্টো সারি। ৪ সিলিন্ডার গাড়িতে Bank 2 থাকেই না।'),
  'P0440': LocRef('evap_leak', ''),
  'P0441': LocRef('evap_purge', 'একটাই Purge Valve।'),
  'P0442': LocRef('evap_leak', ''),
  'P0443': LocRef('evap_purge', 'একটাই Purge Valve।'),
  'P0446': LocRef('evap_vent', 'একটাই Vent Valve।'),
  'P0450': LocRef('evap_press', 'একটাই Sensor।'),
  'P0451': LocRef('evap_press', 'একটাই Sensor।'),
  'P0455': LocRef('evap_leak', ''),
  'P0456': LocRef('evap_leak', ''),
  'P0460': LocRef('fuellevel', 'একটাই Sensor।'),
  'P0461': LocRef('fuellevel', 'একটাই Sensor।'),
  'P0463': LocRef('fuellevel', 'একটাই Sensor।'),
  'P0480': LocRef('fan', 'Fan ১।'),
  'P0481': LocRef('fan', 'Fan ২ (কিছু গাড়িতে ২টা Fan থাকে)।'),
  'P0496': LocRef('evap_purge', 'একটাই Purge Valve।'),
  'P0497': LocRef('evap_purge', 'একটাই Purge Valve।'),
  'P0A80': LocRef('hv_batt', ''),
  'P0A7F': LocRef('hv_batt', ''),
  'P0A7D': LocRef('hv_batt', ''),
  'P0A94': LocRef('hv_inv', 'একটাই Unit।'),
  'P0A93': LocRef('hv_inv', 'একটাই Unit।'),
  'P0AA6': LocRef('hv_insul', 'কোনটা লিক করছে নিজে বের করা বিপদজনক।'),
  'P0AFA': LocRef('hv_batt', ''),
  'P3000': LocRef('hv_batt', ''),
  'P3011': LocRef('hv_batt', 'Battery Block 1 দুর্বল (Pack এর ভেতরের 1 নম্বর Block)। Block খুলে Voltage মাপা HV বিশেষজ্ঞের কাজ।'),
  'P3012': LocRef('hv_batt', 'Battery Block 2 দুর্বল (Pack এর ভেতরের 2 নম্বর Block)। Block খুলে Voltage মাপা HV বিশেষজ্ঞের কাজ।'),
  'P3013': LocRef('hv_batt', 'Battery Block 3 দুর্বল (Pack এর ভেতরের 3 নম্বর Block)। Block খুলে Voltage মাপা HV বিশেষজ্ঞের কাজ।'),
  'P3014': LocRef('hv_batt', 'Battery Block 4 দুর্বল (Pack এর ভেতরের 4 নম্বর Block)। Block খুলে Voltage মাপা HV বিশেষজ্ঞের কাজ।'),
  'P3015': LocRef('hv_batt', 'Battery Block 5 দুর্বল (Pack এর ভেতরের 5 নম্বর Block)। Block খুলে Voltage মাপা HV বিশেষজ্ঞের কাজ।'),
  'P3016': LocRef('hv_batt', 'Battery Block 6 দুর্বল (Pack এর ভেতরের 6 নম্বর Block)। Block খুলে Voltage মাপা HV বিশেষজ্ঞের কাজ।'),
  'P3023': LocRef('hv_batt', 'Battery Block 13 দুর্বল (Pack এর ভেতরের 13 নম্বর Block)। Block খুলে Voltage মাপা HV বিশেষজ্ঞের কাজ।'),
  'P0700': LocRef('trans_gen', 'এই code একা কিছু বলে না। Transmission এর অন্য code দেখুন।'),
  'P0705': LocRef('trans_range', 'একটাই Switch।'),
  'P0710': LocRef('trans_valve', 'Fluid Temp Sensor।'),
  'P0715': LocRef('trans_speed', 'Input / Turbine Speed Sensor।'),
  'P0720': LocRef('trans_speed', 'Output Speed Sensor।'),
  'P0730': LocRef('trans_gen', ''),
  'P0741': LocRef('trans_gen', ''),
  'P0750': LocRef('trans_valve', 'Shift Solenoid A।'),
  'P0755': LocRef('trans_valve', 'Shift Solenoid B।'),
  'P0760': LocRef('trans_valve', 'Shift Solenoid C।'),
  'P0770': LocRef('trans_valve', 'Shift Solenoid E।'),
  'P0780': LocRef('trans_gen', ''),
  'P0793': LocRef('trans_speed', 'Intermediate Shaft Speed Sensor।'),
  'P0841': LocRef('trans_valve', 'Fluid Pressure Sensor A।'),
  'P0846': LocRef('trans_valve', 'Fluid Pressure Sensor B।'),
  'P17F0': LocRef('unknown', ''),
  'P17F1': LocRef('unknown', ''),
  'P1715': LocRef('trans_speed', 'Input Speed Sensor (Primary Pulley), Nissan CVT।'),
  'P1777': LocRef('trans_valve', 'CVT Step Motor (Nissan)।'),
  'P1778': LocRef('trans_valve', 'CVT Step Motor (Nissan)।'),
  'P1120': LocRef('unknown', ''),
  'P1121': LocRef('unknown', ''),
  'P1125': LocRef('unknown', ''),
  'P1126': LocRef('unknown', ''),
  'P1604': LocRef('unknown', ''),
  'P1605': LocRef('unknown', ''),
  'P1600': LocRef('unknown', ''),
  'P1586': LocRef('unknown', ''),
  'P1560': LocRef('unknown', ''),
  'P0504': LocRef('brake_sw', 'Switch A ও B দুইটা সিগনাল থাকে, দুইটা মেলে না।'),
  'P1148': LocRef('trim1', 'Bank 1 = ১ নম্বর Cylinder যে সারিতে আছে সেই সারি। ৪ সিলিন্ডার ইঞ্জিনে একটাই সারি, তাই সবসময় Bank 1।'),
  'P1168': LocRef('unknown', ''),
  'P1610': LocRef('immo', ''),
  'P1614': LocRef('immo', ''),
  'P1800': LocRef('loc_unknown', ''),
  'P1298': LocRef('loc_unknown', ''),
  'P1457': LocRef('evap_leak', ''),
  'P2422': LocRef('evap_vent', 'একটাই Vent Valve।'),
  'P2610': LocRef('ecm', ''),
  'P2227': LocRef('baro', 'একটাই Sensor।'),
  'C1201': LocRef('abs', ''),
  'C1223': LocRef('abs', ''),
  'C1241': LocRef('abs', ''),
  'U0100': LocRef('net', 'ECM (ইঞ্জিন কম্পিউটার) এর সাথে যোগাযোগ নেই।'),
  'U0129': LocRef('net', 'Brake (ABS) Module এর সাথে যোগাযোগ নেই। এটা Engine Bay তে Master Cylinder এর কাছে।'),
  'P0606': LocRef('ecm', ''),
  'P0600': LocRef('ecm', ''),
  'P0601': LocRef('ecm', ''),
  'P0602': LocRef('ecm', ''),
  'P0603': LocRef('ecm', ''),
  'P0604': LocRef('ecm', ''),
  'P0605': LocRef('ecm', ''),
  'P0607': LocRef('ecm', ''),
  'P0608': LocRef('ecm', ''),
  'P0609': LocRef('ecm', ''),
  'P0610': LocRef('ecm', ''),
  'P1611': LocRef('immo', ''),
  'P1612': LocRef('immo', ''),
  'P1620': LocRef('unknown', ''),
  'P1621': LocRef('unknown', ''),
  'P1622': LocRef('unknown', ''),
  'P1623': LocRef('unknown', ''),
  'B2799': LocRef('immo', ''),
  'B2780': LocRef('unknown', ''),
  'U0101': LocRef('net', 'TCM (Gearbox Computer) এর সাথে যোগাযোগ নেই।'),
  'U0102': LocRef('net', 'Transfer Case (4WD) Module এর সাথে যোগাযোগ নেই।'),
  'U0131': LocRef('net', 'Power Steering Module এর সাথে যোগাযোগ নেই।'),
  'U0140': LocRef('net', 'BCM (Body Computer) এর সাথে যোগাযোগ নেই। সাধারণত Dashboard এর নিচে।'),
  'U0155': LocRef('net', 'Meter (Instrument Cluster) এর সাথে যোগাযোগ নেই। এটা Dashboard এ Steering এর পিছনে।'),
  'U0164': LocRef('net', 'AC (HVAC) Module এর সাথে যোগাযোগ নেই। সাধারণত Dashboard এর মাঝখানে।'),
  'U0401': LocRef('net', 'ECM থেকে ভুল data আসছে।'),
  'U1000': LocRef('net', 'CAN যোগাযোগে সাধারণ সমস্যা।'),
  'P0A1F': LocRef('hv_batt', ''),
  'P0A2F': LocRef('unknown', ''),
  'P0A3F': LocRef('unknown', ''),
  'P0A9E': LocRef('unknown', ''),
  'P0B3A': LocRef('unknown', ''),
  'P3101': LocRef('unknown', ''),
  'P3105': LocRef('unknown', ''),
  'P3106': LocRef('unknown', ''),
  'P1100': LocRef('unknown', ''),
  'P1127': LocRef('unknown', ''),
  'P1128': LocRef('unknown', ''),
  'P1129': LocRef('unknown', ''),
  'P1130': LocRef('unknown', ''),
  'P1133': LocRef('o2s1', 'A/F Sensor, Bank 1, Sensor 1 = সামনেরটা (১ নম্বর)।\n\nইঞ্জিন ➜ [১ নম্বর Sensor] ➜ Converter ➜ [২ নম্বর Sensor] ➜ Silencer'),
  'P1200': LocRef('fp_relay', ''),
  'P1300': LocRef('coil', 'Cylinder ১ এর Igniter (Toyota)।'),
  'P1310': LocRef('coil', 'Cylinder ২ এর Igniter (Toyota)।'),
  'P1335': LocRef('ckp', 'Sensor A। সিগনাল শুধু Cranking (Start দেওয়ার) সময় নেই।'),
  'P1349': LocRef('vvt', 'Bank 1 এর VVT / OCV (Toyota)।'),
  'P1410': LocRef('unknown', ''),
  'P1500': LocRef('starter', ''),
  'P1656': LocRef('vvt', 'Bank 1 এর VVT / OCV (Toyota)।'),
  'P1780': LocRef('trans_range', 'একটাই Switch।'),
  'P1259': LocRef('vtec', ''),
  'P1456': LocRef('evap_leak', ''),
  'P2646': LocRef('vtec', ''),
  'P2647': LocRef('vtec', ''),
  'P1212': LocRef('net', 'TCS (Traction Control) এর যোগাযোগ লাইন।'),
  'P1217': LocRef('overheat', ''),
  'P1574': LocRef('unknown', ''),
  'P0868': LocRef('trans_valve', 'চাপ কম। কারণ Oil কম, Filter বন্ধ বা Pump সমস্যা হতে পারে।'),
  'C1202': LocRef('unknown', ''),
  'C1249': LocRef('unknown', ''),
  'C1336': LocRef('gsensor', ''),
  'B1000': LocRef('airbag', ''),
  'B1100': LocRef('airbag', ''),
  'B1421': LocRef('airbag', ''),
  'B1650': LocRef('airbag', ''),
  'P0046': LocRef('turbo', ''),
  'P0087': LocRef('fuelrail', 'একটাই Sensor। Fuel চাপ কম হলে Fuel Filter ও Pump ও দেখুন।'),
  'P2002': LocRef('dpf', ''),
  'P2135': LocRef('tps', 'Sensor A ও Sensor B এর মান মিলছে না। দুইটার একটা খারাপ বা Connector এ সমস্যা।'),
};

// Cylinders per model. 0 = not sure (check the engine).
const Map<String, int> modelCyl = {
  'Allion': 4, 'Premio': 4, 'Axio': 4, 'Corolla': 4, 'Corolla Cross': 4,
  'Aqua': 4, 'Prius': 4, 'Noah': 4, 'Voxy': 4, 'Esquire': 4, 'C-HR': 4,
  'Fielder': 4, 'Grace/City': 4, 'Civic': 4, 'Vezel': 4, 'Fit Hybrid': 4,
  'CR-V': 4, 'HR-V': 4, 'Insight': 4, 'BR-V': 4, 'X-Trail': 4, 'Sunny': 4,
  'Juke': 4, 'Note e-POWER': 3, 'Dayz': 3, 'March': 3, 'Xpander': 4,
  'Lancer': 4, 'Eclipse Cross': 4,
};

// Admin prices and car notes from data.json (prices, carNotes) win.
Map<String, String> extraPrices = {};
Map<String, String> extraCarNotes = {};

// Checked online (see notes in the reply). Only for sensors that exist on that car.
String? verifiedNote(Car c, String g) {
  if (c.model == 'Noah' && c.year <= 2007) {
    if (g == 'o2s1') {
      return 'Noah (৬০ সিরিজ, ২০০১-০৭): সামনের O2 Sensor Exhaust Manifold এ, Collector এর পাশে। Bonnet খুললে পাওয়া যায়, কিন্তু আগে Manifold এর Heat Shield Cover (৪টা Nut) খুলতে হয়।';
    }
    if (g == 'o2s2') {
      return 'Noah (৬০ সিরিজ): পিছনের O2 Sensor Exhaust System এ, Converter এর কাছে (গাড়ির নিচে)।';
    }
  }
  if (c.model == 'Prius' && c.year >= 2003 && c.year <= 2009) {
    if (g == 'o2s1') {
      return 'Prius (Gen 2, ২০০৩-০৯): A/F Sensor Exhaust Manifold এ, Converter এর সামনে।';
    }
    if (g == 'o2s2') {
      return 'Prius (Gen 2): O2 Sensor Converter এর নিচে, Pipe এর পাশ থেকে বের হওয়া।';
    }
  }
  return null;
}

// Less sure: found for another model of the same maker.
String? softNote(Car c, String g) {
  if (g != 'o2s1' && g != 'o2s2' && g != 'cat1') return null;
  if (c.brand == 'Honda') {
    return 'Honda Fit (২০০৭-০৮) এ যাচাই করা: Sensor 1 Exhaust Manifold এ, 4-1 Collector এর পরে। Sensor 2 Converter এর গায়ে লাগানো। আপনার মডেলে একই রকম হওয়ার সম্ভাবনা, নিজে মিলিয়ে নিন।';
  }
  if (c.model == 'Corolla') {
    return 'Corolla তে (একটা DIY সাইটের তথ্য): Sensor 1 ইঞ্জিনের পিছন-মুখী Exhaust Manifold এ। Sensor 2 Converter এর পরে, নিচে। নিজে মিলিয়ে নিন।';
  }
  return null;
}

Widget locBox(String text, Color bg, [Color fg = Colors.white]) => Card(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: SizedBox(
          width: double.infinity,
          child: Text(text,
              style: TextStyle(fontSize: 17, height: 1.45, color: fg)),
        ),
      ),
    );

Widget locStep(int n, String text, Color color) => Card(
      color: color,
      child: ListTile(
        leading: CircleAvatar(
            backgroundColor: Colors.white,
            foregroundColor: color,
            child: Text('$n')),
        title: Text(text,
            style: TextStyle(
                fontSize: 17,
                color: color == kLocYellow ? Colors.black : Colors.white)),
      ),
    );

List<Widget> carBoxes(Car c, String g) {
  final out = <Widget>[];
  final cyl = modelCyl[c.model] ?? 0;
  final mine = extraCarNotes['${c.model}|$g'] ?? '';
  final ver = verifiedNote(c, g);
  final soft = softNote(c, g);
  const exhaustGroups = {'o2s1', 'o2s2', 'cat1', 'trim1'};
  const bank2Groups = {'trim2', 'cat2'};
  if (mine.isNotEmpty) {
    out.add(locBox('🟢 ${c.model} এ যাচাই করা (Admin):\n$mine', kLocDarkGreen));
  } else if (ver != null) {
    out.add(locBox('🟢 ${c.model} এ যাচাই করা (Online):\n$ver', kLocDarkGreen));
  }
  if (cyl > 0 && bank2Groups.contains(g)) {
    out.add(locBox(
        '⚠ আপনার ${c.model} এ সাধারণত $cyl সিলিন্ডার, তাই Bank 2 থাকার কথা না। এই code সাধারণত আসে না। আবার Scan করে দেখুন, নিশ্চিত হতে গাড়ির ইঞ্জিন কত সিলিন্ডার দেখুন।',
        kLocOrange));
  } else if (cyl > 0 && exhaustGroups.contains(g)) {
    out.add(locBox(
        '🚗 আপনার ${c.model} এ সাধারণত $cyl সিলিন্ডারের ইঞ্জিন, একটাই সারি (Bank 1)। তাই Sensor 1 Manifold এ আর Sensor 2 Converter এর পরে, Bank 2 নেই।',
        kLocYellow,
        Colors.black));
  } else if (cyl == 0 && exhaustGroups.contains(g)) {
    out.add(locBox(
        '🚗 আপনার ${c.model} এ কত সিলিন্ডার নিশ্চিত না। ৪ সিলিন্ডারে শুধু Bank 1। V6 / V8 হলে Bank 1 ও Bank 2 আলাদা সারি।',
        kLocYellow,
        Colors.black));
  }
  if (mine.isEmpty && ver == null) {
    if (soft != null) {
      out.add(locBox('🟡 $soft', kLocYellow, Colors.black));
    }
    out.add(locBox(
        '🔴 ${c.brand} ${c.model} এর ঠিক জায়গা (কোন দিকে, কোন Bolt এর নিচে) Online এ যাচাই করতে পারিনি। উপরের সাধারণ নিয়ম ধরে খুঁজুন। নিশ্চিত না হলে অনুমানে Part কিনবেন না। আপনি গাড়িতে দেখে নিলে Admin কে জানান, App এ যোগ করে দেওয়া হবে।',
        kLocRed));
  }
  return out;
}

List<Widget> locationSection(String code, Fault f) {
  final ref = codeLoc[code];
  final g = ref == null ? null : locGroups[ref.group];
  if (ref == null || g == null) return const [];
  final w = <Widget>[heading('📍 কোন Part, কোথায় আছে')];
  if (g.unknown) {
    w.add(locBox('🔴 ${g.where}', kLocRed));
    return w;
  }
  w.add(locBox('🔧 Part: ${g.part}', kLocBlue));
  w.add(locBox('📍 কোথায় আছে:\n${g.where}', kLocGreen));
  if (ref.number.isNotEmpty) {
    w.add(locBox('🔢 কয় নম্বর:\n${ref.number}', kLocOrange));
  }
  if (ref.group == 'o2s1' || ref.group == 'o2s2' || ref.group == 'cat1') {
    w.add(sensorDiagram(ref.group));
  }
  final c = app.car;
  if (c == null) {
    w.add(locBox(
        '🚗 গাড়ি select করা নেই। গাড়ি select করলে এখানে আপনার গাড়ির হিসাব দেখাবে।',
        kLocYellow,
        Colors.black));
  } else {
    w.addAll(carBoxes(c, ref.group));
  }
  final custom = extraPrices[ref.group] ?? '';
  final price = custom.isNotEmpty
      ? custom
      : (g.price.isNotEmpty ? g.price : 'ঠিক দাম Online এ পাইনি।');
  w.add(locBox(
      '💰 দাম: $price\nখরচ আন্দাজ: ${f.cost}\n(Original / Copy ও দোকান ভেদে দাম আলাদা। কেনার আগে ২-৩ দোকানে জিজ্ঞাসা করুন।)',
      kLocYellow,
      Colors.black));
  if (g.todo.isNotEmpty) {
    w.add(heading('🛠 এই Part এ কি করবেন'));
    for (int i = 0; i < g.todo.length; i++) {
      w.add(locStep(i + 1, g.todo[i], kLocColors[i % kLocColors.length]));
    }
  }
  return w;
}

// Short text for the Customer Care chat.
String locShort(String code) {
  final ref = codeLoc[code];
  final g = ref == null ? null : locGroups[ref.group];
  if (g == null || g.unknown) return '';
  return '${g.part} - ${g.where}';
}

// -------------------------------------------------------------
// CUSTOMER CARE (digital helper first, then admin)
// -------------------------------------------------------------
const String adminPhone = '8801951639460'; // admin WhatsApp number

class CarePage extends StatefulWidget {
  final String question;
  const CarePage({this.question = '', super.key});
  @override
  State<CarePage> createState() => _CarePageState();
}

class _CarePageState extends State<CarePage> {
  late final box = TextEditingController(text: widget.question);
  List<Map<String, dynamic>> chat = [];
  bool thinking = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final text = await Store.read('chat');
      if (text == null || !mounted) return;
      setState(() => chat = List<Map<String, dynamic>>.from(jsonDecode(text)));
    } catch (e) {
      debugPrint('Chat load failed: $e');
    }
  }

  @override
  void dispose() {
    box.dispose();
    super.dispose();
  }

  // Answers from the codes inside the app. null = cannot answer.
  String? helper(String text) {
    final answers = <String>[];
    for (final m
        in RegExp(r'[PCBU][0-9][0-9A-F]{3}').allMatches(text.toUpperCase())) {
      final c = m.group(0)!;
      final f = faultOf(c);
      final simple = extraCodes[c] ?? dtcBn[c] ?? absBn[c];
      if (f != null) {
        final loc = locShort(c);
        answers.add('$c: ${f.problem}\nকারণ: ${f.why}\nকরণীয়: ${f.fix.join(", ")}' +
            (loc.isEmpty ? '' : '\nজায়গা: $loc'));
      } else if (simple != null) {
        answers.add('$c: $simple');
      }
    }
    return answers.isEmpty ? null : answers.join('\n\n');
  }

  Future<void> send() async {
    final text = box.text.trim();
    if (text.isEmpty || thinking) return;
    final reply = helper(text);
    setState(() {
      chat.add({'me': true, 'text': text});
      thinking = true;
      box.clear();
    });
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    final local = reply ?? friendReply(text);
    if (local != null) {
      // STEP 1: answered inside the app (works offline)
      setState(() {
        chat.add({'me': false, 'text': local});
        if (chat.length > 40) chat = chat.sublist(chat.length - 40);
        thinking = false;
      });
      await Store.write('chat', jsonEncode(chat));
      return;
    }
    // STEP 2: second Customer Care (AI, needs Internet)
    setState(() {
      chat.add({
        'me': false,
        'text':
            'এক মিনিট Wait করেন, আমি 2য় Customer Care এর সাথে কথা বলতেছি...'
      });
    });
    final ai = await askAi(text);
    if (!mounted) return;
    setState(() {
      chat.add(ai);
      if (chat.length > 40) chat = chat.sublist(chat.length - 40);
      thinking = false;
    });
    await Store.write('chat', jsonEncode(chat));
  }

  // Asks the server (which asks Gemini). Always returns a chat message.
  Future<Map<String, dynamic>> askAi(String text) async {
    final first = RegExp(r'[PCBU][0-9][0-9A-F]{3}').firstMatch(text.toUpperCase());
    final code = first?.group(0) ?? '';
    var known = '';
    if (code.isNotEmpty) {
      final f = faultOf(code);
      if (f != null) {
        known = '$code: ${f.problem}. কারণ: ${f.why}';
        final loc = locShort(code);
        if (loc.isNotEmpty) known += '. জায়গা: $loc';
      } else {
        known = '$code: ${extraCodes[code] ?? dtcBn[code] ?? absBn[code] ?? ''}';
      }
      if (known.length > 900) known = known.substring(0, 900);
    }
    final carName = app.car?.title ?? '';
    Map<String, dynamic> nobody(String msg) =>
        {'me': false, 'text': msg, 'wa': true, 'q': text};
    if (licenseCode.isEmpty) {
      return nobody('Activation যাচাই করা যায়নি, তাই 2য় Customer Care এ যাওয়া গেল না।\nনিচে Mechanic এর সাথে কথা বলেন।');
    }
    final id = await deviceId();
    final r = await serverCall(
        'POST',
        '/api/ask',
        {
          'code': licenseCode,
          'deviceId': id,
          'question': text.length > 500 ? text.substring(0, 500) : text,
          'car': carName,
          'known': known,
        },
        75);
    if (r == null) {
      return nobody('Internet নাই বা Server পাওয়া যাচ্ছে না। 2য় Customer Care (AI) চালাতে Internet লাগে। Internet ছাড়া শুধু Scan করা যাবে।\nচাইলে নিচে Mechanic এর সাথে কথা বলেন।');
    }
    if (r['ok'] == true && '${r['answer'] ?? ''}'.trim().isNotEmpty) {
      var words = '${r['video'] ?? ''}'.trim();
      if (words.isEmpty) {
        words = '${code.isEmpty ? text : code} $carName fix'.trim();
      }
      if (words.length > 120) words = words.substring(0, 120);
      return {
        'me': false,
        'text':
            '${r['answer']}\n\n⚠ এটা AI এর উত্তর, ভুল হতে পারে। Part কেনার আগে Mechanic এর সাথে মিলিয়ে নিন।',
        'video':
            'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent(words)}',
        'wa': r['confident'] == false,
        'q': text,
      };
    }
    switch ('${r['reason'] ?? ''}') {
      case 'limit':
        return nobody('আজকের জন্য AI প্রশ্নের সীমা শেষ। পরে আবার চেষ্টা করুন, অথবা Mechanic এর সাথে কথা বলুন।');
      case 'ai_busy':
        return nobody('2য় Customer Care এখন ব্যস্ত। একটু পরে চেষ্টা করুন, অথবা Mechanic এর সাথে কথা বলুন।');
      case 'no_license':
        return nobody('Activation যাচাই হয়নি। Admin এর সাথে কথা বলুন।');
      default:
        return nobody('2য় Customer Care এখন কাজ করছে না। Mechanic এর সাথে কথা বলুন।');
    }
  }

  Future<void> toAdmin() async {
    final mine = chat.where((m) => m['me'] == true).toList();
    if (mine.isEmpty) {
      showMessage(context, 'আগে প্রশ্ন লিখুন');
      return;
    }
    await Clipboard.setData(ClipboardData(
        text:
            'RS Auto Scan প্রশ্ন\n${app.garage}\n${app.car?.title ?? ''}\n${mine.last['text']}'));
    if (mounted) {
      showMessage(context,
          'Copy হয়েছে। Admin এর WhatsApp $adminPhone এ Paste করুন, ছবি সাথে দিন।');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(thinking ? 'RS Auto Scan ভাবতেছে...' : 'Customer Care')),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Stack(children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: Opacity(
                      opacity: 0.08,
                      child: Column(mainAxisSize: MainAxisSize.min, children: const [
                        Text('RS',
                            style: TextStyle(
                                fontSize: 160,
                                fontWeight: FontWeight.w900,
                                fontStyle: FontStyle.italic)),
                        Text('RS Auto Scan / RIS',
                            style: TextStyle(
                                fontSize: 22, fontWeight: FontWeight.bold)),
                      ]),
                    ),
                  ),
                ),
              ),
              ListView(padding: const EdgeInsets.all(12), children: [
                infoBox(
                    'Digital Helper: code লিখুন (যেমন P0301), অথবা কথা বলুন। দাম, Scan করার নিয়ম, গাড়ির সমস্যা, গল্প, গান, কবিতা জিজ্ঞাসা করতে পারেন।',
                    const Color(0xFF37474F)),
                for (int i = 0; i < chat.length; i++)
                  Align(
                    alignment: chat[i]['me'] == true
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: chat[i]['me'] == true
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      children: [
                        infoBox(
                            '${chat[i]['text']}',
                            chat[i]['me'] == true
                                ? kBlue
                                : carePalette[i % carePalette.length]),
                        if ('${chat[i]['video'] ?? ''}'.isNotEmpty)
                          BigButton('এই Code এর Video দেখেন', Icons.play_circle,
                              const Color(0xFFC62828),
                              () => openLink(context, '${chat[i]['video']}')),
                        if (chat[i]['wa'] == true)
                          BigButton('Mechanic এর সাথে কথা বলেন', Icons.chat,
                              const Color(0xFF1B8E3E), () {
                            final msg =
                                'RS Auto Scan প্রশ্ন\n${app.garage}\n${app.car?.title ?? ''}\n${chat[i]['q'] ?? ''}';
                            openLink(context,
                                'https://wa.me/$adminPhone?text=${Uri.encodeComponent(msg)}');
                          }),
                      ],
                    ),
                  ),
                if (thinking)
                  infoBox('RS Auto Scan ভাবতেছে...', const Color(0xFF455A64)),
              ]),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Expanded(
                child: TextField(
                    controller: box,
                    decoration: const InputDecoration(
                        hintText: 'প্রশ্ন লিখুন',
                        border: OutlineInputBorder())),
              ),
              IconButton(
                  onPressed: send, icon: const Icon(Icons.send, size: 32)),
            ]),
          ),
          TextButton.icon(
              onPressed: toAdmin,
              icon: const Icon(Icons.forward_to_inbox),
              label: const Text('Admin কে পাঠান')),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// DEMO and OFFERS (real sales only)
// -------------------------------------------------------------
class OffersPage extends StatelessWidget {
  const OffersPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Demo / Offers')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          heading('আমাদের দাম'),
          if (notice.isNotEmpty) infoBox('📢 Notice: $notice', const Color(0xFF8B0000)),
          infoBox('শুধু Software - ২০০০ টাকা (Adapter ছাড়া Scan হবে না)', const Color(0xFF0D47A1)),
          infoBox('Software + Bluetooth Adapter - ৪০০০ টাকা (Software ২০০০ + Adapter ২০০০)', const Color(0xFF1B5E20)),
          infoBox('একবার কিনলেই হবে, মাসে মাসে টাকা না। Bkash / Nagad / Cash সব চলে।', const Color(0xFF37474F)),
          BigButton('Live Demo দেখুন', Icons.play_arrow, kOrange, () {
            app.selectCar(const Car('Toyota', 'Aqua', 'Hybrid', 2018));
            Navigator.popUntil(context, (r) => r.isFirst);
          }),
          if (realSales.isNotEmpty) ...[
            heading('সাম্প্রতিক বিক্রি'),
            for (final sale in realSales)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.check_circle,
                      color: Colors.green, size: 32),
                  title: Text(sale),
                ),
              ),
          ],
        ]),
      ),
    );
  }
}
// -------------------------------------------------------------
// FAULT DETAILS BATCH 1 (generated). Cause, steps, cost and risk come
// from a family, the problem line is written for each code.
// -------------------------------------------------------------
const String w_maf = 'MAF সেন্সরে ময়লা বা সেন্সর খারাপ, তার / কানেক্টরে সমস্যা, অথবা intake এ বাতাস লিক।';
const List<String> x_maf = ['MAF এর কানেক্টর ও তার দেখুন', 'MAF cleaner দিয়ে সেন্সর পরিষ্কার করুন, Air filter দেখুন', 'ঠিক না হলে MAF সেন্সর বদল'];
const String c_maf = 'মাঝারি';
const String r_maf = 'তেল বেশি খাবে, pickup কমবে, গাড়ি ঝাঁকি দিতে পারে।';
const String w_iat = 'Intake Air Temp সেন্সর খারাপ, তার ছেঁড়া বা শর্ট, কানেক্টরে জং।';
const List<String> x_iat = ['কানেক্টর ও তার দেখুন', 'সেন্সরের resistance মাপুন', 'খারাপ হলে সেন্সর বদল'];
const String c_iat = 'কম';
const String r_iat = 'Pickup কমতে পারে, তেল সামান্য বেশি খেতে পারে।';
const String w_ect = 'Coolant Temp সেন্সর খারাপ, তার ছেঁড়া বা শর্ট, কানেক্টরে জং।';
const List<String> x_ect = ['Coolant level ও কানেক্টর দেখুন', 'সেন্সরের resistance মাপুন', 'খারাপ হলে সেন্সর বদল'];
const String c_ect = 'কম';
const String r_ect = 'Fan ভুল সময়ে চলবে, তেল বেশি খাবে, ইঞ্জিন overheat হতে পারে।';
const String w_therm = 'Thermostat খোলা অবস্থায় আটকে আছে, Coolant কম, অথবা সেন্সর ভুল reading দিচ্ছে।';
const List<String> x_therm = ['Coolant level দেখুন', 'Scanner এ Coolant Temp reading মেলান', 'Thermostat বদল'];
const String c_therm = 'কম থেকে মাঝারি';
const String r_therm = 'তেল বেশি খাবে, ইঞ্জিনের ক্ষয় বাড়বে।';
const String w_tps = 'Throttle body তে কার্বন জমা, সেন্সর খারাপ, তার বা কানেক্টর সমস্যা।';
const List<String> x_tps = ['Throttle body পরিষ্কার করুন', 'তার ও কানেক্টর চেক করুন', 'সেন্সর বা Throttle body বদল (অনেক গাড়িতে বদলের পর relearn লাগে)'];
const String c_tps = 'মাঝারি';
const String r_tps = 'Idle ঠিক থাকবে না, পাওয়ার কমে গাড়ি limp mode এ যেতে পারে।';
const String w_o2 = 'O2 সেন্সর পুরনো বা খারাপ, তার পোড়া, Exhaust লিক, অথবা মিক্সচারে সমস্যা।';
const List<String> x_o2 = ['Exhaust লিক ও কানেক্টর দেখুন', 'Lean / Rich code থাকলে আগে সেগুলো ঠিক করুন', 'O2 সেন্সর বদল'];
const String c_o2 = 'মাঝারি';
const String r_o2 = 'তেল খরচ বাড়বে, ধোঁয়া বাড়বে, Catalytic Converter নষ্ট হতে পারে।';
const String w_o2h = 'O2 সেন্সরের হিটার খারাপ, fuse বা তার সমস্যা।';
const List<String> x_o2h = ['Fuse ও কানেক্টর চেক', 'হিটারের resistance মাপুন', 'সেন্সর বদল'];
const String c_o2h = 'মাঝারি';
const String r_o2h = 'তেল খরচ বাড়বে, সেন্সর ঠিকমতো কাজ করবে না।';
const String w_lean = 'বাতাস লিক, MAF ময়লা, Fuel pressure কম বা Injector আটকে আছে।';
const List<String> x_lean = ['Vacuum hose ও intake লিক চেক', 'MAF সেন্সর পরিষ্কার', 'Fuel pressure মাপুন, Injector চেক'];
const String c_lean = 'কম থেকে মাঝারি';
const String r_lean = 'Pickup কমবে, misfire ও overheat হতে পারে।';
const String w_rich = 'Injector লিক, Air filter বন্ধ, MAF বা O2 সেন্সরের ভুল reading।';
const List<String> x_rich = ['Air filter চেক', 'MAF ও O2 reading দেখুন', 'Injector লিক test'];
const String c_rich = 'কম থেকে মাঝারি';
const String r_rich = 'তেল খরচ বাড়বে, Catalytic Converter নষ্ট হতে পারে।';
const String w_frp = 'Fuel filter বন্ধ, Fuel pump দুর্বল, pressure regulator বা সেন্সর খারাপ।';
const List<String> x_frp = ['Fuel filter চেক', 'Fuel pressure মাপুন', 'Pump, regulator বা সেন্সর বদল'];
const String c_frp = 'মাঝারি থেকে বেশি';
const String r_frp = 'গাড়ি start নিতে সমস্যা, চলতে চলতে বন্ধ হতে পারে।';
const String w_inj = 'Injector এর তার বা কানেক্টর সমস্যা, Injector খারাপ, অথবা ECM এর সমস্যা।';
const List<String> x_inj = ['তার ও কানেক্টর চেক', 'Injector এর resistance মাপুন', 'Injector পরিষ্কার বা বদল'];
const String c_inj = 'মাঝারি';
const String r_inj = 'Misfire হবে, তেল বেশি খাবে, গাড়ি start নাও হতে পারে।';
const String w_tcm = 'Transmission এর সেন্সর বা solenoid এর তার, কানেক্টর বা TCM এ সমস্যা।';
const List<String> x_tcm = ['আলাদা transmission code আছে কি দেখুন', 'তার ও কানেক্টর চেক', 'Fluid level ও অবস্থা দেখুন'];
const String c_tcm = 'মাঝারি';
const String r_tcm = 'Gear ঠিকমতো পাল্টাবে না, gearbox এর ক্ষতি হতে পারে।';
const String w_turbo = 'Turbo hose বা intercooler এ বাতাস লিক, wastegate আটকে আছে, বা Turbo নষ্ট।';
const List<String> x_turbo = ['সব boost hose ও clamp লিক চেক', 'Wastegate ও actuator কাজ করছে কি দেখুন', 'Turbo পরীক্ষা বা মেরামত'];
const String c_turbo = 'বেশি';
const String r_turbo = 'পাওয়ার অনেক কমবে, Turbo পুরোপুরি নষ্ট হতে পারে।';
const String w_misf = 'খারাপ Spark Plug, Ignition Coil বা Injector, অথবা কম Compression।';
const List<String> x_misf = ['Spark Plug চেক ও বদল', 'Coil অন্য cylinder এ লাগিয়ে test, খারাপ হলে বদল', 'Injector ও Compression test'];
const String c_misf = 'কম থেকে মাঝারি';
const String r_misf = 'তেল বেশি খাবে, গাড়ি কাঁপবে, Catalytic Converter নষ্ট হতে পারে।';
const String w_knock = 'Knock সেন্সর খারাপ, তার সমস্যা, অথবা সেন্সর ঠিকমতো টাইট নেই।';
const List<String> x_knock = ['তার ও কানেক্টর চেক', 'সেন্সরের bolt টাইট কি না দেখুন', 'সেন্সর বদল'];
const String c_knock = 'কম থেকে মাঝারি';
const String r_knock = 'পাওয়ার কমবে, ইঞ্জিনে knocking এর ক্ষতি হতে পারে।';
const String w_crank = 'Crank / Cam সেন্সর খারাপ, তার সমস্যা, sensor ring বা timing এ সমস্যা।';
const List<String> x_crank = ['তার ও কানেক্টর চেক', 'সেন্সর চেক বা বদল', 'Sensor ring ও timing দেখুন'];
const String c_crank = 'কম থেকে মাঝারি';
const String r_crank = 'গাড়ি start নাও হতে পারে বা চলতে চলতে বন্ধ হতে পারে।';
const String w_coil = 'Ignition Coil খারাপ, তার সমস্যা বা Spark Plug ক্ষয়।';
const List<String> x_coil = ['Coil এর কানেক্টর ও তার চেক', 'Coil অন্য cylinder এ লাগিয়ে test', 'Coil ও Spark Plug বদল'];
const String c_coil = 'কম থেকে মাঝারি';
const String r_coil = 'Misfire হবে, তেল বেশি খাবে, Catalytic Converter নষ্ট হতে পারে।';
const String w_egr = 'EGR Valve এ কার্বন জমা, পাইপ বন্ধ, বা solenoid ও তার খারাপ।';
const List<String> x_egr = ['EGR Valve ও পাইপ পরিষ্কার', 'তার ও কানেক্টর চেক', 'Valve বদল'];
const String c_egr = 'মাঝারি';
const String r_egr = 'ইঞ্জিন কাঁপতে পারে, ধোঁয়া বাড়বে, পাওয়ার কমবে।';
const String w_cat = 'Catalytic Converter পুরনো বা বন্ধ, Exhaust লিক, বা O2 সেন্সর দুর্বল।';
const List<String> x_cat = ['Misfire বা অন্য code থাকলে আগে ঠিক করুন', 'Exhaust লিক ও O2 সেন্সর চেক', 'সব ঠিক থাকলে Converter বদল'];
const String c_cat = 'বেশি';
const String r_cat = 'ধোঁয়া বাড়বে, পাওয়ার কমবে, fitness test এ সমস্যা হতে পারে।';
const String w_evl = 'Fuel cap ঢিলা বা নষ্ট, EVAP hose বা canister এ লিক।';
const List<String> x_evl = ['Fuel cap ঠিকমতো লাগান বা বদল করুন', 'EVAP hose ও কানেক্টর দেখুন', 'Canister, purge বা vent valve চেক'];
const String c_evl = 'কম থেকে মাঝারি';
const String r_evl = 'গাড়ি চলবে কিন্তু Check Engine বাতি জ্বলবে, তেলের গন্ধ ও সামান্য ক্ষতি হতে পারে।';
const String w_evv = 'EVAP এর purge বা vent valve, সেন্সর বা তার খারাপ।';
const List<String> x_evv = ['তার ও কানেক্টর চেক', 'Valve এর resistance ও কাজ test', 'খারাপ হলে valve / সেন্সর বদল'];
const String c_evv = 'কম থেকে মাঝারি';
const String r_evv = 'Check Engine বাতি জ্বলবে, idle ঠিক না থাকতে পারে।';
const String w_fuel = 'Fuel level সেন্সর (tank এর float) খারাপ বা তার সমস্যা।';
const List<String> x_fuel = ['কানেক্টর ও তার চেক', 'Float এর resistance মাপুন', 'সেন্সর বদল'];
const String c_fuel = 'মাঝারি';
const String r_fuel = 'Fuel gauge ভুল দেখাবে, তেল শেষ হয়ে যেতে পারে।';
const String w_fan = 'Fan motor খারাপ, relay বা fuse পোড়া, তার বা কানেক্টর সমস্যা।';
const List<String> x_fan = ['Fuse ও relay চেক', 'Fan এ সরাসরি 12V দিয়ে test', 'Motor বা relay বদল'];
const String c_fan = 'কম থেকে মাঝারি';
const String r_fan = 'ইঞ্জিন overheat হয়ে মারাত্মক ক্ষতি হতে পারে।';
const String w_hv = 'Hybrid Battery এর কোনো অংশ দুর্বল, cooling fan বা filter এ ময়লা, অথবা battery পুরনো।';
const List<String> x_hv = ['HV system এ শুধু প্রশিক্ষিত লোক কাজ করবেন। কমলা তারে হাত দেবেন না', 'Battery cooling fan ও filter পরিষ্কার, অন্য সব code দেখুন', 'Block voltage test, তারপর module বা battery বদল'];
const String c_hv = 'বেশি';
const String r_hv = 'তেল অনেক বেশি খাবে, গাড়ি limp mode এ যাবে বা বন্ধ হয়ে যেতে পারে।';
const String w_hvx = 'Insulation নষ্ট, HV তার, motor, inverter বা battery তে পানি / ক্ষতি।';
const List<String> x_hvx = ['গাড়ি ও কমলা তারে হাত দেবেন না, HV এ প্রশিক্ষিত লোক ডাকুন', 'বিশেষজ্ঞ দিয়ে insulation test', 'যে part লিক করছে সেটা বদল'];
const String c_hvx = 'বেশি';
const String r_hvx = 'Electric shock ও আগুনের ঝুঁকি, তাই গাড়ি চালাবেন না।';
const String w_range = 'Gear selector (range) সেন্সর ঠিকমতো adjust নেই বা খারাপ।';
const List<String> x_range = ['Selector এর তার ও কানেক্টর চেক', 'সেন্সর adjust করুন', 'সেন্সর বদল'];
const String c_range = 'কম থেকে মাঝারি';
const String r_range = 'গাড়ি start নাও হতে পারে, reverse light ঠিকমতো জ্বলবে না।';
const String w_tft = 'Transmission fluid temp সেন্সর খারাপ বা তার সমস্যা।';
const List<String> x_tft = ['Fluid level ও অবস্থা দেখুন', 'তার ও কানেক্টর চেক', 'সেন্সর বদল'];
const String c_tft = 'মাঝারি';
const String r_tft = 'গাড়ি ঠিকমতো gear পাল্টাবে না, gearbox গরম হয়ে নষ্ট হতে পারে।';
const String w_spd = 'Speed সেন্সর খারাপ, তার সমস্যা বা সেন্সরে ময়লা।';
const List<String> x_spd = ['তার ও কানেক্টর চেক', 'সেন্সর পরিষ্কার', 'সেন্সর বদল'];
const String c_spd = 'কম থেকে মাঝারি';
const String r_spd = 'Gear ঠিকমতো পাল্টাবে না, speedometer ভুল দেখাতে পারে।';
const String w_slip = 'Transmission oil কম বা নষ্ট, clutch ক্ষয়, solenoid বা valve body সমস্যা।';
const List<String> x_slip = ['Fluid level ও অবস্থা দেখুন', 'Solenoid ও তার চেক', 'Valve body বা gearbox মেরামত (বিশেষজ্ঞ দিয়ে)'];
const String c_slip = 'বেশি';
const String r_slip = 'Gear slip করবে, gearbox সম্পূর্ণ নষ্ট হতে পারে।';
const String w_tcc = 'Torque Converter clutch বা solenoid সমস্যা, Oil নষ্ট।';
const List<String> x_tcc = ['Fluid অবস্থা দেখুন', 'Solenoid ও তার চেক', 'Torque Converter মেরামত'];
const String c_tcc = 'বেশি';
const String r_tcc = 'গাড়ি কাঁপবে, তেল বেশি খাবে, gearbox গরম হবে।';
const String w_sol = 'Shift solenoid খারাপ, তার বা কানেক্টর সমস্যা, Oil নষ্ট।';
const List<String> x_sol = ['Fluid level ও অবস্থা দেখুন', 'Solenoid এর তার ও কানেক্টর', 'Solenoid বদল'];
const String c_sol = 'মাঝারি থেকে বেশি';
const String r_sol = 'Gear আটকে যেতে পারে বা ঝাঁকি দিয়ে পাল্টাবে, gearbox এর ক্ষতি।';
const String w_prs = 'Transmission fluid pressure সেন্সর খারাপ, Oil কম বা নষ্ট, valve body সমস্যা।';
const List<String> x_prs = ['Fluid level ও অবস্থা চেক', 'তার ও কানেক্টর চেক', 'সেন্সর বা valve body পরীক্ষা'];
const String c_prs = 'মাঝারি থেকে বেশি';
const String r_prs = 'Gear slip করতে পারে, gearbox নষ্ট হতে পারে।';
const String w_maker = 'Maker এর নিজস্ব code, কারণ মডেল ভেদে আলাদা।';
const List<String> x_maker = ['Scanner এ freeze frame ও বিস্তারিত দেখুন', 'সংশ্লিষ্ট সেন্সর, তার ও কানেক্টর চেক', 'Service manual অনুযায়ী পরীক্ষা'];
const String c_maker = 'নিশ্চিত নয়';
const String r_maker = 'কারণ জানা না গেলে ক্ষতির মাত্রা বলা যায় না, দ্রুত পরীক্ষা করান।';
const String w_P0504 = 'Brake সুইচ বা তার খারাপ, সুইচ ঠিকমতো adjust নেই।';
const List<String> x_P0504 = ['Brake light জ্বলছে কি দেখুন', 'সুইচের কানেক্টর ও তার চেক', 'সুইচ বদল'];
const String c_P0504 = 'কম';
const String r_P0504 = 'Cruise control ও কিছু ক্ষেত্রে গাড়ি start এ সমস্যা হতে পারে।';
const String w_abs12 = 'ইঞ্জিন কম্পিউটারে কোনো code আছে, অথবা ABS এর সাথে যোগাযোগে সমস্যা।';
const List<String> x_abs12 = ['আগে Engine code scan করে ঠিক করুন', 'ABS এর fuse ও কানেক্টর চেক', 'Techstream দিয়ে ABS code দেখুন'];
const String c_abs12 = 'নিশ্চিত নয়';
const String r_abs12 = 'ABS / VSC বাতি জ্বলবে, পিচ্ছিল রাস্তায় brake কম নিয়ন্ত্রণে থাকবে।';
const String w_abs23 = 'ABS control সিস্টেমে সমস্যা (সেন্সর, তার বা ABS unit)।';
const List<String> x_abs23 = ['ABS এর অন্য code আছে কি দেখুন', 'চার চাকার সেন্সর ও তার চেক', 'ABS unit মেরামত বা বদল'];
const String c_abs23 = 'মাঝারি থেকে বেশি';
const String r_abs23 = 'ABS কাজ নাও করতে পারে।';
const String w_abs41 = 'দুর্বল Battery, Alternator বা খারাপ ground (Toyota / Lexus), Brake oil এর code না।';
const List<String> x_abs41 = ['Battery ও terminal চেক', 'Charging voltage মাপুন', 'ABS ground ও fuse চেক'];
const String c_abs41 = 'কম থেকে মাঝারি';
const String r_abs41 = 'ABS কাজ নাও করতে পারে।';
const String w_net = 'কম্পিউটারের তার বা কানেক্টর সমস্যা, Battery ভোল্টেজ কম, বা module খারাপ।';
const List<String> x_net = ['Battery ভোল্টেজ ও fuse চেক', 'CAN তার ও কানেক্টর দেখুন', 'Module পরীক্ষা'];
const String c_net = 'নিশ্চিত নয়';
const String r_net = 'একাধিক বাতি জ্বলবে, গাড়ি start নাও হতে পারে।';

const String w_vvt = 'ইঞ্জিন অয়েল কম বা নোংরা, VVT (OCV) solenoid বা তেলের ছাঁকনি বন্ধ, cam phaser এ সমস্যা, অথবা timing chain ঢিলা।';
const List<String> x_vvt = ['ইঞ্জিন অয়েলের level ও অবস্থা দেখুন, দরকারে অয়েল ও filter বদল', 'OCV solenoid ও তার / কানেক্টর চেক, solenoid খুলে পরিষ্কার', 'সমস্যা থাকলে timing chain ও cam phaser পরীক্ষা করান'];
const String c_vvt = 'কম থেকে বেশি (অয়েল বদলালে কম, timing chain হলে বেশি)';
const String r_vvt = 'ইঞ্জিন কাঁপবে, পাওয়ার ও মাইলেজ কমবে। অবহেলা করলে ইঞ্জিনের বড় ক্ষতি হতে পারে।';

const Map<String, Fault> faultsB1 = {
  'P0011': Fault('Intake Camshaft এর timing (Bank 1) বেশি এগিয়ে গেছে বা ঠিক নেই (VVT)।', w_vvt, x_vvt, c_vvt, r_vvt),
  'P0012': Fault('Intake Camshaft এর timing (Bank 1) পিছিয়ে গেছে (VVT)।', w_vvt, x_vvt, c_vvt, r_vvt),
  'P0137': Fault('O2 সেন্সর (Bank 1, Sensor 2) এর ভোল্টেজ কম।', w_o2, x_o2, c_o2, r_o2),
  'P0100': Fault('MAF (বাতাস মাপার) সেন্সরের সার্কিটে সমস্যা।', w_maf, x_maf, c_maf, r_maf),
  'P0101': Fault('MAF সেন্সরের reading ঠিক নেই (range / performance)।', w_maf, x_maf, c_maf, r_maf),
  'P0102': Fault('MAF সেন্সরের সিগনাল খুব কম।', w_maf, x_maf, c_maf, r_maf),
  'P0103': Fault('MAF সেন্সরের সিগনাল খুব বেশি।', w_maf, x_maf, c_maf, r_maf),
  'P0110': Fault('Intake Air Temp সেন্সর সার্কিটে সমস্যা।', w_iat, x_iat, c_iat, r_iat),
  'P0112': Fault('Intake Air Temp সেন্সরের সিগনাল কম।', w_iat, x_iat, c_iat, r_iat),
  'P0113': Fault('Intake Air Temp সেন্সরের সিগনাল বেশি।', w_iat, x_iat, c_iat, r_iat),
  'P0115': Fault('Coolant Temp সেন্সর সার্কিটে সমস্যা।', w_ect, x_ect, c_ect, r_ect),
  'P0116': Fault('Coolant Temp সেন্সরের reading ঠিক নেই (range / performance)।', w_therm, x_therm, c_therm, r_therm),
  'P0117': Fault('Coolant Temp সেন্সরের সিগনাল কম।', w_ect, x_ect, c_ect, r_ect),
  'P0118': Fault('Coolant Temp সেন্সরের সিগনাল বেশি।', w_ect, x_ect, c_ect, r_ect),
  'P0120': Fault('Throttle / Pedal সেন্সর A সার্কিটে সমস্যা।', w_tps, x_tps, c_tps, r_tps),
  'P0121': Fault('Throttle সেন্সর A এর reading ঠিক নেই।', w_tps, x_tps, c_tps, r_tps),
  'P0122': Fault('Throttle সেন্সর A এর সিগনাল কম।', w_tps, x_tps, c_tps, r_tps),
  'P0123': Fault('Throttle সেন্সর A এর সিগনাল বেশি।', w_tps, x_tps, c_tps, r_tps),
  'P0125': Fault('ইঞ্জিন closed-loop এর জন্য যথেষ্ট গরম হচ্ছে না।', w_therm, x_therm, c_therm, r_therm),
  'P0128': Fault('ইঞ্জিন সময়মতো গরম হচ্ছে না (Thermostat)।', w_therm, x_therm, c_therm, r_therm),
  'P0130': Fault('O2 সেন্সর (Bank 1, Sensor 1) সার্কিটে সমস্যা।', w_o2, x_o2, c_o2, r_o2),
  'P0131': Fault('O2 সেন্সর (Bank 1, Sensor 1) এর ভোল্টেজ কম।', w_o2, x_o2, c_o2, r_o2),
  'P0132': Fault('O2 সেন্সর (Bank 1, Sensor 1) এর ভোল্টেজ বেশি।', w_o2, x_o2, c_o2, r_o2),
  'P0133': Fault('O2 সেন্সর (Bank 1, Sensor 1) ধীরে সাড়া দিচ্ছে।', w_o2, x_o2, c_o2, r_o2),
  'P0135': Fault('O2 সেন্সর (Bank 1, Sensor 1) হিটার সার্কিটে সমস্যা।', w_o2h, x_o2h, c_o2h, r_o2h),
  'P0136': Fault('O2 সেন্সর (Bank 1, Sensor 2) সার্কিটে সমস্যা।', w_o2, x_o2, c_o2, r_o2),
  'P0138': Fault('O2 সেন্সর (Bank 1, Sensor 2) এর ভোল্টেজ বেশি।', w_o2, x_o2, c_o2, r_o2),
  'P0140': Fault('O2 সেন্সর (Bank 1, Sensor 2) কোনো সিগনাল দিচ্ছে না।', w_o2, x_o2, c_o2, r_o2),
  'P0141': Fault('O2 সেন্সর (Bank 1, Sensor 2) হিটার সার্কিটে সমস্যা।', w_o2h, x_o2h, c_o2h, r_o2h),
  'P0171': Fault('মিক্সচার Lean (Bank 1): বাতাস বেশি, তেল কম।', w_lean, x_lean, c_lean, r_lean),
  'P0172': Fault('মিক্সচার Rich (Bank 1): তেল বেশি, বাতাস কম।', w_rich, x_rich, c_rich, r_rich),
  'P0174': Fault('মিক্সচার Lean (Bank 2): বাতাস বেশি, তেল কম।', w_lean, x_lean, c_lean, r_lean),
  'P0175': Fault('মিক্সচার Rich (Bank 2): তেল বেশি, বাতাস কম।', w_rich, x_rich, c_rich, r_rich),
  'P0191': Fault('Fuel rail pressure সেন্সরের reading ঠিক নেই।', w_frp, x_frp, c_frp, r_frp),
  'P0192': Fault('Fuel rail pressure সেন্সরের সিগনাল কম।', w_frp, x_frp, c_frp, r_frp),
  'P0193': Fault('Fuel rail pressure সেন্সরের সিগনাল বেশি।', w_frp, x_frp, c_frp, r_frp),
  'P0200': Fault('Injector সার্কিটে সমস্যা।', w_inj, x_inj, c_inj, r_inj),
  'P0201': Fault('Cylinder 1 এর Injector সার্কিটে সমস্যা।', w_inj, x_inj, c_inj, r_inj),
  'P0202': Fault('Cylinder 2 এর Injector সার্কিটে সমস্যা।', w_inj, x_inj, c_inj, r_inj),
  'P0203': Fault('Cylinder 3 এর Injector সার্কিটে সমস্যা।', w_inj, x_inj, c_inj, r_inj),
  'P0204': Fault('Cylinder 4 এর Injector সার্কিটে সমস্যা।', w_inj, x_inj, c_inj, r_inj),
  'P0219': Fault('ইঞ্জিন অতিরিক্ত RPM এ চলেছে (overspeed)।', w_tcm, x_tcm, c_tcm, r_tcm),
  'P0220': Fault('Throttle / Pedal সুইচ B সার্কিটে সমস্যা।', w_tps, x_tps, c_tps, r_tps),
  'P0222': Fault('Throttle সেন্সর B এর সিগনাল কম।', w_tps, x_tps, c_tps, r_tps),
  'P0223': Fault('Throttle সেন্সর B এর সিগনাল বেশি।', w_tps, x_tps, c_tps, r_tps),
  'P0299': Fault('Turbo এ বুস্ট চাপ কম (underboost)।', w_turbo, x_turbo, c_turbo, r_turbo),
  'P0300': Fault('অনেক cylinder এ random মিসফায়ার।', w_misf, x_misf, c_misf, r_misf),
  'P0301': Fault('Cylinder 1 এ মিসফায়ার।', w_misf, x_misf, c_misf, r_misf),
  'P0302': Fault('Cylinder 2 এ মিসফায়ার।', w_misf, x_misf, c_misf, r_misf),
  'P0303': Fault('Cylinder 3 এ মিসফায়ার।', w_misf, x_misf, c_misf, r_misf),
  'P0304': Fault('Cylinder 4 এ মিসফায়ার।', w_misf, x_misf, c_misf, r_misf),
  'P0305': Fault('Cylinder 5 এ মিসফায়ার।', w_misf, x_misf, c_misf, r_misf),
  'P0306': Fault('Cylinder 6 এ মিসফায়ার।', w_misf, x_misf, c_misf, r_misf),
  'P0316': Fault('ইঞ্জিন start এর শুরুতে (প্রথম ১০০০ ঘূর্ণনে) মিসফায়ার।', w_misf, x_misf, c_misf, r_misf),
  'P0325': Fault('Knock সেন্সর ১ এর সার্কিটে সমস্যা।', w_knock, x_knock, c_knock, r_knock),
  'P0328': Fault('Knock সেন্সর ১ এর সিগনাল বেশি।', w_knock, x_knock, c_knock, r_knock),
  'P0330': Fault('Knock সেন্সর ২ এর সার্কিটে সমস্যা।', w_knock, x_knock, c_knock, r_knock),
  'P0335': Fault('Crankshaft সেন্সর A সার্কিটে সমস্যা।', w_crank, x_crank, c_crank, r_crank),
  'P0336': Fault('Crankshaft সেন্সর A এর reading ঠিক নেই।', w_crank, x_crank, c_crank, r_crank),
  'P0340': Fault('Camshaft সেন্সর A সার্কিটে সমস্যা।', w_crank, x_crank, c_crank, r_crank),
  'P0341': Fault('Camshaft সেন্সর A এর reading ঠিক নেই।', w_crank, x_crank, c_crank, r_crank),
  'P0342': Fault('Camshaft সেন্সর A এর সিগনাল কম।', w_crank, x_crank, c_crank, r_crank),
  'P0351': Fault('Ignition Coil A এর primary / secondary সার্কিটে সমস্যা।', w_coil, x_coil, c_coil, r_coil),
  'P0352': Fault('Ignition Coil B এর primary / secondary সার্কিটে সমস্যা।', w_coil, x_coil, c_coil, r_coil),
  'P0353': Fault('Ignition Coil C এর primary / secondary সার্কিটে সমস্যা।', w_coil, x_coil, c_coil, r_coil),
  'P0354': Fault('Ignition Coil D এর primary / secondary সার্কিটে সমস্যা।', w_coil, x_coil, c_coil, r_coil),
  'P0400': Fault('EGR flow এ সমস্যা।', w_egr, x_egr, c_egr, r_egr),
  'P0401': Fault('EGR flow কম।', w_egr, x_egr, c_egr, r_egr),
  'P0402': Fault('EGR flow বেশি।', w_egr, x_egr, c_egr, r_egr),
  'P0403': Fault('EGR সার্কিটে সমস্যা।', w_egr, x_egr, c_egr, r_egr),
  'P0420': Fault('Catalytic Converter (Bank 1) দক্ষতা কম।', w_cat, x_cat, c_cat, r_cat),
  'P0421': Fault('Catalytic Converter (Bank 1) warm-up এ দক্ষতা কম।', w_cat, x_cat, c_cat, r_cat),
  'P0430': Fault('Catalytic Converter (Bank 2) দক্ষতা কম।', w_cat, x_cat, c_cat, r_cat),
  'P0431': Fault('Catalytic Converter (Bank 2) warm-up এ দক্ষতা কম।', w_cat, x_cat, c_cat, r_cat),
  'P0440': Fault('EVAP সিস্টেমে সমস্যা।', w_evl, x_evl, c_evl, r_evl),
  'P0441': Fault('EVAP purge flow ঠিক নেই।', w_evv, x_evv, c_evv, r_evv),
  'P0442': Fault('EVAP সিস্টেমে ছোট লিক।', w_evl, x_evl, c_evl, r_evl),
  'P0443': Fault('EVAP purge control valve সার্কিটে সমস্যা।', w_evv, x_evv, c_evv, r_evv),
  'P0446': Fault('EVAP vent control সার্কিটে সমস্যা।', w_evv, x_evv, c_evv, r_evv),
  'P0450': Fault('EVAP pressure সেন্সরে সমস্যা।', w_evv, x_evv, c_evv, r_evv),
  'P0451': Fault('EVAP pressure সেন্সরের reading ঠিক নেই।', w_evv, x_evv, c_evv, r_evv),
  'P0455': Fault('EVAP সিস্টেমে বড় লিক (Fuel cap খোলা হতে পারে)।', w_evl, x_evl, c_evl, r_evl),
  'P0456': Fault('EVAP সিস্টেমে খুব ছোট লিক।', w_evl, x_evl, c_evl, r_evl),
  'P0460': Fault('Fuel level সেন্সর সার্কিটে সমস্যা।', w_fuel, x_fuel, c_fuel, r_fuel),
  'P0461': Fault('Fuel level সেন্সরের reading ঠিক নেই।', w_fuel, x_fuel, c_fuel, r_fuel),
  'P0463': Fault('Fuel level সেন্সরের সিগনাল বেশি।', w_fuel, x_fuel, c_fuel, r_fuel),
  'P0480': Fault('Cooling fan ১ এর control সার্কিটে সমস্যা।', w_fan, x_fan, c_fan, r_fan),
  'P0481': Fault('Cooling fan ২ এর control সার্কিটে সমস্যা।', w_fan, x_fan, c_fan, r_fan),
  'P0496': Fault('EVAP purge flow বেশি।', w_evv, x_evv, c_evv, r_evv),
  'P0497': Fault('EVAP purge flow কম।', w_evv, x_evv, c_evv, r_evv),
  'P0A80': Fault('Hybrid Battery প্যাক বদলানোর মতো দুর্বল (Replace Hybrid Battery Pack)।', w_hv, x_hv, c_hv, r_hv),
  'P0A7F': Fault('Hybrid Battery প্যাক ক্ষয় হয়ে গেছে (deterioration)।', w_hv, x_hv, c_hv, r_hv),
  'P0A7D': Fault('Hybrid Battery প্যাকের charge কম।', w_hv, x_hv, c_hv, r_hv),
  'P0A94': Fault('DC/DC Converter ঠিকমতো কাজ করছে না (performance)।', w_hv, x_hv, c_hv, r_hv),
  'P0A93': Fault('Inverter cooling সিস্টেমে সমস্যা (performance)।', w_hv, x_hv, c_hv, r_hv),
  'P0AA6': Fault('High Voltage (HV) ইনসুলেশন লিক। বিপদজনক!', w_hvx, x_hvx, c_hvx, r_hvx),
  'P0AFA': Fault('Hybrid Battery সিস্টেমের ভোল্টেজ কম।', w_hv, x_hv, c_hv, r_hv),
  'P3000': Fault('HV Battery সিস্টেমে ফল্ট (Toyota)।', w_hv, x_hv, c_hv, r_hv, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P3011': Fault('Hybrid Battery এর block 1 দুর্বল হয়ে গেছে (Toyota)।', w_hv, x_hv, c_hv, r_hv, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P3012': Fault('Hybrid Battery এর block 2 দুর্বল হয়ে গেছে (Toyota)।', w_hv, x_hv, c_hv, r_hv, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P3013': Fault('Hybrid Battery এর block 3 দুর্বল হয়ে গেছে (Toyota)।', w_hv, x_hv, c_hv, r_hv, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P3014': Fault('Hybrid Battery এর block 4 দুর্বল হয়ে গেছে (Toyota)।', w_hv, x_hv, c_hv, r_hv, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P3015': Fault('Hybrid Battery এর block 5 দুর্বল হয়ে গেছে (Toyota)।', w_hv, x_hv, c_hv, r_hv, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P3016': Fault('Hybrid Battery এর block 6 দুর্বল হয়ে গেছে (Toyota)।', w_hv, x_hv, c_hv, r_hv, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P3023': Fault('Hybrid Battery এর block 13 দুর্বল হয়ে গেছে (Toyota)।', w_hv, x_hv, c_hv, r_hv, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P0700': Fault('Transmission control সিস্টেম (TCM) অন্য কোনো code এর কারণে MIL চালু করেছে।', w_tcm, x_tcm, c_tcm, r_tcm),
  'P0705': Fault('Transmission range (P R N D) সেন্সর সার্কিটে সমস্যা।', w_range, x_range, c_range, r_range),
  'P0710': Fault('Transmission fluid temp সেন্সর সার্কিটে সমস্যা।', w_tft, x_tft, c_tft, r_tft),
  'P0715': Fault('Input / Turbine speed সেন্সর সার্কিটে সমস্যা।', w_spd, x_spd, c_spd, r_spd),
  'P0720': Fault('Output speed সেন্সর সার্কিটে সমস্যা।', w_spd, x_spd, c_spd, r_spd),
  'P0730': Fault('Gear ratio ভুল (gear slip হচ্ছে)।', w_slip, x_slip, c_slip, r_slip),
  'P0741': Fault('Torque Converter clutch ঠিকমতো লাগছে না (বন্ধ আটকে আছে)।', w_tcc, x_tcc, c_tcc, r_tcc),
  'P0750': Fault('Shift solenoid A এ সমস্যা।', w_sol, x_sol, c_sol, r_sol),
  'P0755': Fault('Shift solenoid B এ সমস্যা।', w_sol, x_sol, c_sol, r_sol),
  'P0760': Fault('Shift solenoid C এ সমস্যা।', w_sol, x_sol, c_sol, r_sol),
  'P0770': Fault('Shift solenoid E এ সমস্যা।', w_sol, x_sol, c_sol, r_sol),
  'P0780': Fault('Gear পাল্টানোর সময় সমস্যা (shift malfunction)।', w_slip, x_slip, c_slip, r_slip),
  'P0793': Fault('Intermediate shaft speed সেন্সর সার্কিটে সমস্যা।', w_spd, x_spd, c_spd, r_spd),
  'P0841': Fault('Transmission fluid pressure সেন্সর A এর reading ঠিক নেই।', w_prs, x_prs, c_prs, r_prs),
  'P0846': Fault('Transmission fluid pressure সেন্সর B এর reading ঠিক নেই।', w_prs, x_prs, c_prs, r_prs),
  'P17F0': Fault('Nissan এর নিজস্ব code (P17F0)। এই code এর অর্থ আমি যাচাই করতে পারিনি। নিচের ধাপ সাধারণ পরামর্শ, নিশ্চিত হওয়ার আগে part কিনবেন না।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P17F1': Fault('Nissan এর নিজস্ব code (P17F1)। এই code এর অর্থ আমি যাচাই করতে পারিনি। নিচের ধাপ সাধারণ পরামর্শ, নিশ্চিত হওয়ার আগে part কিনবেন না।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1715': Fault('Input speed সেন্সর (primary pulley) সার্কিটে সমস্যা (Nissan CVT)।', w_spd, x_spd, c_spd, r_spd, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1777': Fault('CVT step motor সার্কিটে সমস্যা (Nissan)।', w_slip, x_slip, c_slip, r_slip, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1778': Fault('CVT step motor এর কাজে সমস্যা (Nissan)।', w_slip, x_slip, c_slip, r_slip, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1120': Fault('Toyota এর নিজস্ব code (P1120)। এই code এর অর্থ আমি যাচাই করতে পারিনি। নিচের ধাপ সাধারণ পরামর্শ, নিশ্চিত হওয়ার আগে part কিনবেন না।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1121': Fault('Toyota এর নিজস্ব code (P1121)। এই code এর অর্থ আমি যাচাই করতে পারিনি। নিচের ধাপ সাধারণ পরামর্শ, নিশ্চিত হওয়ার আগে part কিনবেন না।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1125': Fault('Toyota এর নিজস্ব code (P1125)। এই code এর অর্থ আমি যাচাই করতে পারিনি। নিচের ধাপ সাধারণ পরামর্শ, নিশ্চিত হওয়ার আগে part কিনবেন না।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1126': Fault('Toyota এর নিজস্ব code (P1126)। এই code এর অর্থ আমি যাচাই করতে পারিনি। নিচের ধাপ সাধারণ পরামর্শ, নিশ্চিত হওয়ার আগে part কিনবেন না।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1604': Fault('Toyota এর নিজস্ব code (P1604)। এই code এর অর্থ আমি যাচাই করতে পারিনি। নিচের ধাপ সাধারণ পরামর্শ, নিশ্চিত হওয়ার আগে part কিনবেন না।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1605': Fault('Toyota এর নিজস্ব code (P1605)। এই code এর অর্থ আমি যাচাই করতে পারিনি। নিচের ধাপ সাধারণ পরামর্শ, নিশ্চিত হওয়ার আগে part কিনবেন না।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1600': Fault('Toyota এর নিজস্ব code (P1600)। এই code এর অর্থ আমি যাচাই করতে পারিনি। নিচের ধাপ সাধারণ পরামর্শ, নিশ্চিত হওয়ার আগে part কিনবেন না।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1586': Fault('Toyota এর নিজস্ব code (P1586)। এই code এর অর্থ আমি যাচাই করতে পারিনি। নিচের ধাপ সাধারণ পরামর্শ, নিশ্চিত হওয়ার আগে part কিনবেন না।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1560': Fault('Toyota এর নিজস্ব code (P1560)। এই code এর অর্থ আমি যাচাই করতে পারিনি। নিচের ধাপ সাধারণ পরামর্শ, নিশ্চিত হওয়ার আগে part কিনবেন না।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P0504': Fault('Brake সুইচ A / B এর সিগনাল মিলছে না।', w_P0504, x_P0504, c_P0504, r_P0504),
  'P1148': Fault('Closed loop control এ সমস্যা (Nissan)।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1168': Fault('Nissan এর নিজস্ব code (P1168)। এই code এর অর্থ আমি যাচাই করতে পারিনি। নিচের ধাপ সাধারণ পরামর্শ, নিশ্চিত হওয়ার আগে part কিনবেন না।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1610': Fault('Nissan এর চুরি-প্রতিরোধ সিস্টেম (NATS) এ সমস্যা।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1614': Fault('Nissan চাবির immobilizer / NATS এ সমস্যা।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1800': Fault('VIAS control solenoid valve সার্কিটে সমস্যা (Nissan)।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1298': Fault('ELD (Electrical Load Detector) সার্কিটে ভোল্টেজ বেশি (Honda)।', w_maker, x_maker, c_maker, r_maker, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1457': Fault('EVAP canister সিস্টেমে লিক (Honda)।', w_evl, x_evl, c_evl, r_evl, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P2422': Fault('EVAP canister vent valve বন্ধ হয়ে আটকে আছে।', w_evv, x_evv, c_evv, r_evv),
  'P2610': Fault('ECM এর ভেতরের engine-off timer এ সমস্যা।', w_maker, x_maker, c_maker, r_maker),
  'P2227': Fault('Barometric pressure (বায়ুচাপ) সেন্সরের reading ঠিক নেই।', w_tps, x_tps, c_tps, r_tps),
  'C1201': Fault('ABS সিস্টেমে engine control সংক্রান্ত সমস্যা (Toyota)।', w_abs12, x_abs12, c_abs12, r_abs12, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'C1223': Fault('ABS control সিস্টেমে সমস্যা (Toyota)।', w_abs23, x_abs23, c_abs23, r_abs23, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'C1241': Fault('ABS module এ Battery voltage কম (Toyota / Lexus)।', w_abs41, x_abs41, c_abs41, r_abs41),
  'U0100': Fault('ECM / PCM এর সাথে যোগাযোগ বিচ্ছিন্ন।', w_net, x_net, c_net, r_net),
  'U0129': Fault('Brake system control module এর সাথে যোগাযোগ বিচ্ছিন্ন।', w_net, x_net, c_net, r_net),
};

Fault? faultOf(String code) =>
    faultsB1[code] ?? faultsB2[code] ?? faults[code];

// -------------------------------------------------------------
// FAULT DETAILS BATCH 2 (generated)
// -------------------------------------------------------------
const String w_ecm = 'ECM (ইঞ্জিন কম্পিউটার) এর ভেতরের চিপ বা memory সমস্যা, Battery ভোল্টেজের ওঠানামা, পানি ঢোকা বা ভুল programming।';
const List<String> x_ecm = ['Battery ভোল্টেজ, fuse ও ground চেক করুন', 'Code মুছে আবার আসে কি দেখুন', 'ECM মেরামত বা বদল ও programming (বিশেষজ্ঞ দিয়ে)'];
const String c_ecm = 'বেশি';
const String r_ecm = 'গাড়ি start নাও হতে পারে বা হঠাৎ বন্ধ হতে পারে।';
const String w_imm = 'চাবির chip বা immobilizer antenna খারাপ, চাবি ECM এ register করা নেই, বা তার সমস্যা।';
const List<String> x_imm = ['অন্য চাবি দিয়ে চেষ্টা করুন', 'Antenna ring এর তার ও কানেক্টর চেক', 'চাবি আবার register বা ECM / immobilizer মেরামত (বিশেষজ্ঞ দিয়ে)'];
const String c_imm = 'মাঝারি থেকে বেশি';
const String r_imm = 'গাড়ি start হবে না।';
const String w_netm = 'ওই module এর power, ground বা fuse সমস্যা, CAN তার ছেঁড়া, অথবা module নিজেই খারাপ।';
const List<String> x_netm = ['Battery ভোল্টেজ, ওই module এর fuse ও ground চেক', 'CAN তার ও কানেক্টর দেখুন', 'Module পরীক্ষা, দরকারে মেরামত বা বদল'];
const String c_netm = 'নিশ্চিত নয়';
const String r_netm = 'ওই অংশ কাজ করবে না, একাধিক বাতি জ্বলতে পারে।';
const String w_hvm = 'Hybrid এর মোটর, সেন্সর, cooling বা battery control এর সমস্যা।';
const List<String> x_hvm = ['HV system এ শুধু প্রশিক্ষিত লোক কাজ করবেন। কমলা তারে হাত দেবেন না', 'Techstream দিয়ে সংশ্লিষ্ট data ও অন্য code দেখুন', 'সেন্সর, cooling বা সংশ্লিষ্ট part পরীক্ষা ও বদল'];
const String c_hvm = 'বেশি';
const String r_hvm = 'Hybrid system বন্ধ বা limp mode এ যেতে পারে।';
const String w_afr = 'A/F (Air-Fuel) সেন্সর পুরনো বা খারাপ, Exhaust লিক, তার সমস্যা।';
const List<String> x_afr = ['Exhaust লিক ও কানেক্টর চেক', 'অন্য Lean / Rich code আগে ঠিক করুন', 'A/F সেন্সর বদল'];
const String c_afr = 'মাঝারি';
const String r_afr = 'তেল খরচ বাড়বে, Catalytic Converter নষ্ট হতে পারে।';
const String w_fpr = 'Fuel pump relay বা fuse পোড়া, Fuel pump খারাপ, বা তার সমস্যা।';
const List<String> x_fpr = ['Fuel pump এর fuse ও relay চেক', 'Pump এ ভোল্টেজ আছে কি মাপুন', 'Pump বা relay বদল'];
const String c_fpr = 'মাঝারি';
const String r_fpr = 'গাড়ি start হবে না বা চলতে চলতে বন্ধ হতে পারে।';
const String w_igt = 'Igniter বা Ignition Coil খারাপ, তার সমস্যা, বা সিগনাল আসছে না।';
const List<String> x_igt = ['তার ও কানেক্টর চেক', 'Coil / igniter অন্য cylinder এ লাগিয়ে test', 'খারাপ part বদল'];
const String c_igt = 'কম থেকে মাঝারি';
const String r_igt = 'Misfire হবে, গাড়ি start নাও হতে পারে।';
const String w_vvtm = 'ইঞ্জিন অয়েল কম বা নোংরা, OCV solenoid বা তেলের ছাঁকনি বন্ধ, cam phaser এ সমস্যা, অথবা timing chain ঢিলা।';
const List<String> x_vvtm = ['ইঞ্জিন অয়েলের level ও অবস্থা দেখুন', 'OCV solenoid ও তার চেক, solenoid পরিষ্কার', 'সমস্যা থাকলে timing chain ও cam phaser পরীক্ষা করান'];
const String c_vvtm = 'কম থেকে বেশি';
const String r_vvtm = 'ইঞ্জিন কাঁপবে, পাওয়ার ও মাইলেজ কমবে।';
const String w_strt = 'Starter সিগনাল বা সুইচ, তার বা Battery সমস্যা।';
const List<String> x_strt = ['Battery ও terminal চেক', 'Starter সুইচ ও তার চেক', 'Starter motor বা সুইচ বদল'];
const String c_strt = 'কম থেকে মাঝারি';
const String r_strt = 'গাড়ি start নিতে সমস্যা হবে।';
const String w_pnp = 'Park / Neutral সুইচ খারাপ বা adjust নেই, তার সমস্যা।';
const List<String> x_pnp = ['Selector এর তার ও কানেক্টর চেক', 'সুইচ adjust করুন', 'সুইচ বদল'];
const String c_pnp = 'কম থেকে মাঝারি';
const String r_pnp = 'গাড়ি start নাও হতে পারে বা ভুল gear দেখাবে।';
const String w_vtec = 'ইঞ্জিন অয়েল কম বা নোংরা, VTEC solenoid বা oil pressure switch খারাপ, rocker arm এ সমস্যা।';
const List<String> x_vtec = ['ইঞ্জিন অয়েলের level ও অবস্থা দেখুন, দরকারে বদল', 'VTEC solenoid ও pressure switch চেক', 'Rocker arm / valve train পরীক্ষা'];
const String c_vtec = 'মাঝারি থেকে বেশি';
const String r_vtec = 'পাওয়ার কমবে, ইঞ্জিনের ক্ষতি হতে পারে।';
const String w_oh = 'Coolant কম, Radiator বা Fan সমস্যা, Thermostat বা water pump খারাপ।';
const List<String> x_oh = ['Coolant level ও লিক দেখুন', 'Fan ও Thermostat কাজ করছে কি দেখুন', 'Radiator ও water pump পরীক্ষা'];
const String c_oh = 'মাঝারি';
const String r_oh = 'ইঞ্জিন overheat হয়ে মারাত্মক ক্ষতি (head gasket) হতে পারে।';
const String w_tfp = 'Transmission oil কম, pump দুর্বল, filter বন্ধ বা pressure সেন্সর সমস্যা।';
const List<String> x_tfp = ['Fluid level ও অবস্থা দেখুন', 'Pressure সেন্সর ও তার চেক', 'Valve body বা pump মেরামত'];
const String c_tfp = 'বেশি';
const String r_tfp = 'Gear slip করবে, gearbox নষ্ট হতে পারে।';
const String w_gsen = 'Acceleration (G) সেন্সর এর zero point calibration করা হয়নি বা সেন্সর খারাপ।';
const List<String> x_gsen = ['গাড়ি সমান জায়গায় রাখুন', 'Techstream দিয়ে zero point calibration করুন', 'সেন্সর বদল'];
const String c_gsen = 'কম থেকে মাঝারি';
const String r_gsen = 'VSC / ABS বাতি জ্বলবে, নিয়ন্ত্রণ সহায়তা কমবে।';
const String w_airbag = 'Airbag (SRS) সিস্টেমে সমস্যা। Airbag কাজ না করতে পারে।';
const List<String> x_airbag = ['Airbag এর তার বা কানেক্টরে নিজে হাত দেবেন না, এগুলো হঠাৎ ফেটে যেতে পারে', 'SRS বিশেষজ্ঞ বা scanner দিয়ে code পরীক্ষা', 'খারাপ part বদল (বিশেষজ্ঞ দিয়ে)'];
const String c_airbag = 'মাঝারি থেকে বেশি';
const String r_airbag = 'দুর্ঘটনায় Airbag না খুলতে পারে, যা প্রাণঘাতী হতে পারে।';
const String w_btsol = 'Boost control solenoid, vacuum hose বা তার সমস্যা।';
const List<String> x_btsol = ['Vacuum hose ও কানেক্টর চেক', 'Solenoid কাজ test', 'Solenoid বদল'];
const String c_btsol = 'মাঝারি';
const String r_btsol = 'Turbo ঠিকমতো boost দেবে না, পাওয়ার কমবে।';
const String w_hvfp = 'Fuel pump দুর্বল, Fuel filter বন্ধ, pressure regulator বা সেন্সর খারাপ।';
const List<String> x_hvfp = ['Fuel filter চেক', 'Fuel pressure মাপুন', 'Pump বা regulator বদল'];
const String c_hvfp = 'মাঝারি থেকে বেশি';
const String r_hvfp = 'গাড়ি start নিতে সমস্যা, চলতে চলতে বন্ধ হতে পারে।';
const String w_dpf = 'DPF (ধোঁয়ার ফিল্টার) বন্ধ বা দক্ষতা কম।';
const List<String> x_dpf = ['Regeneration চালান', 'Differential pressure সেন্সর চেক', 'DPF পরিষ্কার বা বদল'];
const String c_dpf = 'বেশি';
const String r_dpf = 'পাওয়ার কমবে, ইঞ্জিনের ক্ষতি হতে পারে।';
const String w_ped = 'Accelerator pedal বা Throttle সেন্সর A / B এর সিগনাল মিলছে না।';
const List<String> x_ped = ['তার ও কানেক্টর চেক', 'Pedal ও throttle সেন্সর reading মেলান', 'সেন্সর বদল'];
const String c_ped = 'মাঝারি';
const String r_ped = 'Pedal চাপলে গাড়ি সাড়া নাও দিতে পারে, limp mode এ যাবে।';

const Map<String, Fault> faultsB2 = {
  'P0606': Fault('ECM (ইঞ্জিন কম্পিউটার) এর processor এ সমস্যা।', w_ecm, x_ecm, c_ecm, r_ecm),
  'P0600': Fault('ECM এর serial communication link এ সমস্যা।', w_ecm, x_ecm, c_ecm, r_ecm),
  'P0601': Fault('ECM এর memory checksum এ ভুল।', w_ecm, x_ecm, c_ecm, r_ecm),
  'P0602': Fault('ECM এর programming এ ভুল।', w_ecm, x_ecm, c_ecm, r_ecm),
  'P0603': Fault('ECM এর KAM memory এ ভুল।', w_ecm, x_ecm, c_ecm, r_ecm),
  'P0604': Fault('ECM এর RAM memory এ ভুল।', w_ecm, x_ecm, c_ecm, r_ecm),
  'P0605': Fault('ECM এর ROM memory এ ভুল।', w_ecm, x_ecm, c_ecm, r_ecm),
  'P0607': Fault('ECM এর performance এ সমস্যা।', w_ecm, x_ecm, c_ecm, r_ecm),
  'P0608': Fault('ECM এর Vehicle Speed output A এ সমস্যা।', w_ecm, x_ecm, c_ecm, r_ecm),
  'P0609': Fault('ECM এর Vehicle Speed output B এ সমস্যা।', w_ecm, x_ecm, c_ecm, r_ecm),
  'P0610': Fault('ECM এর vehicle options এ ভুল।', w_ecm, x_ecm, c_ecm, r_ecm),
  'P1611': Fault('Immobilizer এ ID discrimination সমস্যা (Nissan)।', w_imm, x_imm, c_imm, r_imm, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1612': Fault('ECM ও Immobilizer এর যোগাযোগে সমস্যা (Nissan)।', w_imm, x_imm, c_imm, r_imm, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1620': Fault('Nissan / Toyota এর নিজস্ব code (P1620)।', w_maker, x_maker, c_maker, r_maker, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P1621': Fault('Nissan / Toyota এর নিজস্ব code (P1621)।', w_maker, x_maker, c_maker, r_maker, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P1622': Fault('Nissan / Toyota এর নিজস্ব code (P1622)।', w_maker, x_maker, c_maker, r_maker, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P1623': Fault('Nissan / Toyota এর নিজস্ব code (P1623)।', w_maker, x_maker, c_maker, r_maker, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'B2799': Fault('Engine Immobilizer সিস্টেমে সমস্যা (Toyota)।', w_imm, x_imm, c_imm, r_imm, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'B2780': Fault('Toyota এর নিজস্ব code (B2780)।', w_maker, x_maker, c_maker, r_maker, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'U0101': Fault('TCM (Transmission কম্পিউটার) এর সাথে যোগাযোগ বিচ্ছিন্ন।', w_netm, x_netm, c_netm, r_netm),
  'U0102': Fault('Transfer case control module এর সাথে যোগাযোগ বিচ্ছিন্ন।', w_netm, x_netm, c_netm, r_netm),
  'U0131': Fault('Power steering control module এর সাথে যোগাযোগ বিচ্ছিন্ন।', w_netm, x_netm, c_netm, r_netm),
  'U0140': Fault('Body control module (BCM) এর সাথে যোগাযোগ বিচ্ছিন্ন।', w_netm, x_netm, c_netm, r_netm),
  'U0155': Fault('Instrument cluster (meter) এর সাথে যোগাযোগ বিচ্ছিন্ন।', w_netm, x_netm, c_netm, r_netm),
  'U0164': Fault('AC (HVAC) control module এর সাথে যোগাযোগ বিচ্ছিন্ন।', w_netm, x_netm, c_netm, r_netm),
  'U0401': Fault('ECM থেকে ভুল data আসছে।', w_netm, x_netm, c_netm, r_netm),
  'U1000': Fault('CAN যোগাযোগে সমস্যা (maker ভেদে আলাদা)।', w_netm, x_netm, c_netm, r_netm, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P0A1F': Fault('Battery Energy Control Module (BECM) এ সমস্যা।', w_hvm, x_hvm, c_hvm, r_hvm, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P0A2F': Fault('Hybrid এর নিজস্ব code (P0A2F)।', w_hvm, x_hvm, c_hvm, r_hvm, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P0A3F': Fault('Hybrid এর নিজস্ব code (P0A3F)।', w_hvm, x_hvm, c_hvm, r_hvm, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P0A9E': Fault('Hybrid এর নিজস্ব code (P0A9E)।', w_hvm, x_hvm, c_hvm, r_hvm, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P0B3A': Fault('Hybrid এর নিজস্ব code (P0B3A)।', w_hvm, x_hvm, c_hvm, r_hvm, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P3101': Fault('Toyota Hybrid এর নিজস্ব code (P3101)।', w_hvm, x_hvm, c_hvm, r_hvm, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P3105': Fault('Toyota Hybrid এর নিজস্ব code (P3105)।', w_hvm, x_hvm, c_hvm, r_hvm, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P3106': Fault('Toyota Hybrid এর নিজস্ব code (P3106)।', w_hvm, x_hvm, c_hvm, r_hvm, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P1100': Fault('Toyota এর নিজস্ব code (P1100)।', w_maker, x_maker, c_maker, r_maker, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P1127': Fault('Toyota এর নিজস্ব code (P1127)।', w_maker, x_maker, c_maker, r_maker, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P1128': Fault('Toyota এর নিজস্ব code (P1128)।', w_maker, x_maker, c_maker, r_maker, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P1129': Fault('Toyota এর নিজস্ব code (P1129)।', w_maker, x_maker, c_maker, r_maker, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P1130': Fault('Toyota এর নিজস্ব code (P1130)।', w_maker, x_maker, c_maker, r_maker, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P1133': Fault('A/F সেন্সর (Bank 1) ধীরে সাড়া দিচ্ছে (Toyota)।', w_afr, x_afr, c_afr, r_afr, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1200': Fault('Fuel pump relay সার্কিটে সমস্যা (Toyota)।', w_fpr, x_fpr, c_fpr, r_fpr, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1300': Fault('Igniter সার্কিটে সমস্যা, cylinder ১ (Toyota)।', w_igt, x_igt, c_igt, r_igt, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1310': Fault('Igniter সার্কিটে সমস্যা, cylinder ২ (Toyota)।', w_igt, x_igt, c_igt, r_igt, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1335': Fault('Crankshaft সেন্সরের সিগনাল cranking এর সময় নেই (Toyota)।', w_crank, x_crank, c_crank, r_crank, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1349': Fault('VVT সিস্টেমে সমস্যা, Bank 1 (Toyota)।', w_vvtm, x_vvtm, c_vvtm, r_vvtm, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1410': Fault('Toyota এর নিজস্ব code (P1410)।', w_maker, x_maker, c_maker, r_maker, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P1500': Fault('Starter সিগনাল সার্কিটে সমস্যা (Toyota)।', w_strt, x_strt, c_strt, r_strt, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1656': Fault('OCV (VVT oil control valve) সার্কিটে সমস্যা, Bank 1 (Toyota)।', w_vvtm, x_vvtm, c_vvtm, r_vvtm, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1780': Fault('Park / Neutral সুইচে সমস্যা (Toyota)।', w_pnp, x_pnp, c_pnp, r_pnp, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1259': Fault('VTEC সিস্টেমে সমস্যা (Honda)।', w_vtec, x_vtec, c_vtec, r_vtec, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1456': Fault('EVAP সিস্টেমে লিক, fuel tank অংশ (Honda)।', w_evl, x_evl, c_evl, r_evl, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P2646': Fault('Rocker arm actuator (VTEC) বন্ধ অবস্থায় আটকে আছে বা কাজ করছে না।', w_vtec, x_vtec, c_vtec, r_vtec),
  'P2647': Fault('Rocker arm actuator (VTEC) চালু অবস্থায় আটকে আছে।', w_vtec, x_vtec, c_vtec, r_vtec),
  'P1212': Fault('TCS (Traction Control) এর যোগাযোগ লাইনে সমস্যা (Nissan)।', w_netm, x_netm, c_netm, r_netm, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1217': Fault('ইঞ্জিন অতিরিক্ত গরম হয়ে গেছে (Nissan)।', w_oh, x_oh, c_oh, r_oh, 'এটা maker এর নিজস্ব code। অর্থ মডেল ভেদে আলাদা হতে পারে, Techstream / HDS / service manual দিয়ে নিশ্চিত করুন।'),
  'P1574': Fault('Nissan এর নিজস্ব code (P1574)।', w_maker, x_maker, c_maker, r_maker, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P0868': Fault('Transmission fluid pressure কম।', w_tfp, x_tfp, c_tfp, r_tfp),
  'C1202': Fault('Toyota এর নিজস্ব code (C1202)।', w_maker, x_maker, c_maker, r_maker, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'C1249': Fault('Toyota এর নিজস্ব code (C1249)।', w_maker, x_maker, c_maker, r_maker, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'C1336': Fault('Acceleration (G) সেন্সরের zero point calibration করা হয়নি (Toyota)।', w_gsen, x_gsen, c_gsen, r_gsen),
  'B1000': Fault('Airbag ECU তে সমস্যা (Toyota)।', w_airbag, x_airbag, c_airbag, r_airbag, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'B1100': Fault('Airbag সিস্টেমে সমস্যা (Toyota)।', w_airbag, x_airbag, c_airbag, r_airbag, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'B1421': Fault('Airbag সিস্টেমে সমস্যা (Toyota)।', w_airbag, x_airbag, c_airbag, r_airbag, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'B1650': Fault('Airbag সিস্টেমে সমস্যা (Toyota)।', w_airbag, x_airbag, c_airbag, r_airbag, 'অর্থ যাচাই করতে পারিনি, Part কিনবেন না'),
  'P0046': Fault('Turbo boost control solenoid সার্কিটে সমস্যা (range / performance)।', w_btsol, x_btsol, c_btsol, r_btsol),
  'P0087': Fault('Fuel rail / সিস্টেমের pressure অনেক কম।', w_hvfp, x_hvfp, c_hvfp, r_hvfp),
  'P2002': Fault('DPF (ধোঁয়ার ফিল্টার) এর দক্ষতা কম।', w_dpf, x_dpf, c_dpf, r_dpf),
  'P2135': Fault('Throttle / Pedal সেন্সর A ও B এর ভোল্টেজ মিলছে না।', w_ped, x_ped, c_ped, r_ped),
};


// -------------------------------------------------------------
// CUSTOMER CARE: friendly answers without a code
// -------------------------------------------------------------
// Fill these in. If empty, the helper sends the customer to the admin.
const String shopAddress = '';
const String shopHours = '';
const String adapterText = '';
const String warrantyText = '';
const String homeServiceText = '';

const String priceText =
    'আসসালামু আলাইকুম!\n'
    'শুধু Software - 2000 টাকা (শুধু Software দিয়ে গাড়ি Scan হবে না, Bluetooth Adapter লাগবে)\n'
    'Software + Bluetooth Adapter একসাথে - 4000 টাকা (Software 2000 + Adapter 2000)\n'
    'একবার কিনলেই হবে, মাসে মাসে টাকা না। আপডেট হওয়ার আগ পর্যন্ত এই দাম থাকবে। আপডেট আসলে Admin সবাইকে Notice পাঠাই দিবে, Notice এ নতুন দাম লেখা থাকবে।\n'
    'Bkash / Nagad / Cash - সব চলে।\n'
    'আপনি কোনটা নিবেন? শুধু Software, নাকি Adapter সহ?';

String askAdmin(String what, String text) => text.isNotEmpty
    ? text
    : '$what এটা Admin বলতে পারবে। WhatsApp: $adminPhone';

String? friendReply(String raw) {
  final t = raw.toLowerCase();
  bool has(List<String> words) => words.any((w) => t.contains(w));
  bool word(List<String> words) =>
      words.any((w) => RegExp('\\b$w\\b').hasMatch(t));

  if (has(['সালাম', 'আসসালামু', 'assalam', 'salam'])) {
    return 'ওয়ালাইকুম আসসালাম ভাই! কেমন আছেন? কী সাহায্য লাগবে? Code লিখলে তার মানে বলে দেব।';
  }
  if (has(['কেমন আছ', 'kemon ach', 'how are you'])) {
    return 'আলহামদুলিল্লাহ ভালো আছি ভাই। আপনি কেমন আছেন? গাড়ির কী সমস্যা?';
  }
  if (has(['আল্লাহ', 'allah', 'আলহামদুলিল্লাহ', 'ইনশাআল্লাহ'])) {
    return 'আল্লাহ ভরসা ভাই। আর কিছু জানতে চাইলে বলুন।';
  }
  if (has(['ধন্যবাদ', 'থ্যাংক', 'thanks', 'thank you', 'shukriya'])) {
    return 'ধন্যবাদ ভাই! আরও কিছু লাগলে জিজ্ঞাসা করবেন।';
  }
  if (has(['তুমি কে', 'আপনি কে', 'tumi ke', 'who are you'])) {
    return 'আমি RS Auto Scan এর Digital Helper, মানুষ না। গাড়ির code এর মানে, কারণ আর কী করতে হবে বলতে পারি। বাকিটা Admin দেখবে।';
  }
  if (word(['hi', 'hello', 'hey']) || has(['হাই', 'হ্যালো', 'হেলো'])) {
    return 'হ্যালো ভাই! বলুন, কী জানতে চান? Code লিখলে মানে বলে দেব।';
  }
  if (has(['কতদিন', 'কত দিন']) && has(['অফার', 'offer'])) {
    return 'আপডেট আসা পর্যন্ত এই দাম থাকবে। আপডেট আসলে Admin সবাইকে Notice পাঠাবে, তাতে নতুন দাম লেখা থাকবে।';
  }
  if (has(['দাম', 'price', 'টাকা', 'taka', 'rate', 'রেট', 'অফার', 'offer', 'কিনব', 'কিনতে'])) {
    return priceText;
  }
  if (has(['কতক্ষণ', 'kotokkhon', 'কত সময়'])) {
    return 'Scan এ সাধারণত কয়েক মিনিট লাগে। মেরামতে কত সময় লাগবে তা সমস্যার উপর নির্ভর করে, Admin জানাবে।';
  }
  if (has(['কোথায়', 'ঠিকানা', 'location', 'address']) && has(['দোকান', 'shop', 'garage', 'গ্যারেজ', 'ঠিকানা', 'address'])) {
    return askAdmin('দোকানের ঠিকানা', shopAddress);
  }
  if (has(['কয়টা পর্যন্ত', 'খোলা', 'বন্ধ থাকে', 'open', 'সময়সূচি'])) {
    return askAdmin('দোকান কয়টা পর্যন্ত খোলা', shopHours);
  }
  if (has(['adapter', 'অ্যাডাপ্টার', 'এডাপ্টার', 'elm'])) {
    return askAdmin(
        'Adapter লাগবে ELM327 Bluetooth (Classic), WiFi বা BLE না। কোথায় পাবেন,',
        adapterText);
  }
  if (has(['warranty', 'ওয়ারেন্টি', 'গ্যারান্টি'])) {
    return askAdmin('Warranty নিয়ে', warrantyText);
  }
  if (has(['home service', 'হোম সার্ভিস', 'বাসায়', 'বাড়িতে এসে'])) {
    return askAdmin('Home Service আছে কি না', homeServiceText);
  }
  if (has(['scan করব', 'স্ক্যান করব', 'কিভাবে scan', 'কিভাবে স্ক্যান', 'scan korbo', 'কীভাবে scan'])) {
    return 'Scan করার নিয়ম:\n১. গাড়ি Park করুন, Ignition ON করুন\n২. Adapter OBD port এ লাগান\n৩. Phone এ Bluetooth pair করুন (1234 / 0000)\n৪. App এ গাড়ি বেছে CONNECT চাপুন\n৫. SCAN ENGINE চাপুন';
  }
  if (has(['start হয় না', 'স্টার্ট হয় না', 'start hoy na', 'স্টার্ট নেয় না', 'start নেয় না'])) {
    return 'আগে দেখুন:\n১. Battery ও terminal ঠিক আছে কি (ভোল্টেজ ১২V এর কাছাকাছি)\n২. Starter এ আওয়াজ হচ্ছে কি\n৩. Fuel pump এর fuse ও relay\n৪. Dashboard এ চাবির (immobilizer) বাতি জ্বলছে কি\nতারপর Scan করে code লিখুন।';
  }
  if (has(['তেল বেশি', 'tel beshi', 'মাইলেজ'])) {
    return 'তেল বেশি খেলে দেখুন:\n১. Air filter ও Spark Plug\n২. Tyre এর বাতাস\n৩. O2 / MAF সেন্সরের code আছে কি\nScan করে code লিখলে আরও ভালো বলতে পারব।';
  }
  if (has(['ac', 'এসি']) && has(['ঠান্ডা', 'thanda', 'cool'])) {
    return 'AC ঠান্ডা না হলে দেখুন:\n১. Gas কম কি\n২. Compressor clutch চলছে কি\n৩. AC এর fuse ও relay\n৪. Condenser fan ও Cabin filter\nএই app AC এর code পড়ে না।';
  }
  if (has(['check engine', 'চেক ইঞ্জিন', 'engine বাতি', 'ইঞ্জিন বাতি'])) {
    return 'Check Engine বাতি জ্বললে Scan করে code দেখুন। বাতি দপদপ (blink) করলে গাড়ি চালাবেন না, বড় misfire হতে পারে।';
  }
  if (has(['গাড়ি গরম', 'গরম হয়', 'overheat', 'গরম হয়ে'])) {
    return 'গাড়ি থামিয়ে ইঞ্জিন বন্ধ করুন। গরম থাকলে radiator cap খুলবেন না। ঠান্ডা হলে coolant level ও fan দেখুন। এভাবে চালিয়ে গেলে ইঞ্জিন নষ্ট হতে পারে।';
  }
  if (has(['ব্রেক', 'brake', 'break'])) {
    return 'Brake নরম লাগলে বা কম ধরলে গাড়ি চালাবেন না। Brake oil level, লিক ও pad দেখান। এটা নিরাপত্তার ব্যাপার, দ্রুত মেকানিককে দেখান।';
  }
  if (has(['গল্প', 'golpo', 'story'])) {
    return 'একটা ছোট গল্প শুনুন:\nএক গ্রামে রহিম নামে এক মিস্ত্রি ছিল। সে কখনো আন্দাজে Part বদলাত না। আগে Scan করত, Code পড়ত, তারপর কাজ ধরত। একদিন এক সাহেবের গাড়ি এল, সবাই বলল Engine নষ্ট। রহিম Scan করে দেখল শুধু একটা Sensor খারাপ। ২০০ টাকার Sensor বদলে গাড়ি ঠিক। সাহেব খুশি হয়ে রহিমকেই নিজের গাড়ির মিস্ত্রি বানালেন।\nশিক্ষা: আগে দেখো, তারপর বদলাও।';
  }
  if (has(['গান', 'gaan', 'song', 'গাইতে'])) {
    return 'আমার নিজের বানানো ছোট গান:\nচাকা ঘোরে ঘুরঘুর, ইঞ্জিন গায় গান,\nScan করলে Code মেলে, সমস্যা সমাধান।\nআন্দাজে নয় ভাই, আগে দেখো পরীক্ষা,\nঠিক Part ঠিক কাজ, এটাই শিক্ষা।';
  }
  if (has(['কবিতা', 'kobita', 'poem'])) {
    return 'ছোট কবিতা:\nভোরের আলোয় গ্যারেজ খোলে, হাতে নিয়ে যন্ত্র,\nসব গাড়িকে সারিয়ে তোলে, এটাই মিস্ত্রির মন্ত্র।\nধৈর্য ধরে Code পড়ো, তাড়াহুড়ো নয়,\nঠিক কাজের পুরস্কার, কাস্টমারের জয়।';
  }
  return null;
}

// -------------------------------------------------------------
// V9: AUTEL-STYLE SCREENS
// Home (app icons), RS Scan menu, company list, 3 options, VIN,
// system selection, service, ADAS, bottom bar.
// -------------------------------------------------------------
void go(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));

void soon(BuildContext context, String name) {
  showDialog(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(name),
      content: const Text(
          'এই App টা পরের version এ আসবে। এখন এই version এ গাড়ি Scan এর কাজ চলে।'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c), child: const Text('ঠিক আছে')),
      ],
    ),
  );
}

// Tools that need a selected car.
bool needCar(BuildContext context) {
  if (app.car == null || app.link == null) {
    showMessage(context, 'আগে Diagnostics থেকে গাড়ি বেছে নিন');
    return false;
  }
  return true;
}

const List<Color> carePalette = [
  Color(0xFF1B5E20),
  Color(0xFF4A148C),
  Color(0xFF006064),
  Color(0xFF8D3C00),
  Color(0xFF880E4F),
];

const BoxDecoration blueBackground = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF0D47A1), Color(0xFF1976D2), Color(0xFF0D47A1)],
  ),
);

// Press animation: the button grows a little, then comes back.
class Pop extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  const Pop({required this.child, required this.onTap, super.key});
  @override
  State<Pop> createState() => _PopState();
}

class _PopState extends State<Pop> {
  double scale = 1;
  bool pressed = false;

  Future<void> tap() async {
    if (pressed) return;
    pressed = true;
    setState(() => scale = 1.18);
    await Future.delayed(const Duration(milliseconds: 130));
    if (!mounted) return;
    setState(() => scale = 1);
    await Future.delayed(const Duration(milliseconds: 110));
    pressed = false;
    if (mounted) widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: tap,
      child: AnimatedScale(
        scale: scale,
        duration: const Duration(milliseconds: 120),
        child: widget.child,
      ),
    );
  }
}

// -------------------------------------------------------------
// BOTTOM BLACK BAR: Back, Home, Recent, Camera, VCI, Car, Person
// -------------------------------------------------------------
class RsBottomBar extends StatelessWidget {
  RsBottomBar({super.key});

  Widget item(IconData icon, Color color, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(height: 52, child: Icon(icon, color: color, size: 28)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final link = app.link;
    final on = link != null &&
        !link.isDemo &&
        !(link is BluetoothLink && link.lost);
    return Container(
      color: Colors.black,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 52,
          child: Row(children: [
            item(Icons.arrow_back_ios_new, Colors.white, () {
              if (app.tab != 0) app.openTab(0);
            }),
            item(Icons.circle_outlined, Colors.white, () => app.openTab(0)),
            item(Icons.crop_square, Colors.white, () => app.openTab(2)),
            item(Icons.photo_camera, Colors.white70,
                () => soon(context, 'Camera')),
            item(on ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                on ? Colors.greenAccent : Colors.redAccent, () async {
              if (on) {
                showMessage(context, 'VCI Connected: ${app.link!.name}');
              } else {
                await connectAdapter(context, () {});
              }
            }),
            item(Icons.directions_car,
                app.car == null ? Colors.white54 : kYellow, () => app.openTab(1)),
            item(Icons.person, Colors.white, () => app.openTab(3)),
          ]),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// PART 1: HOME SCREEN (small apps on blue background)
// -------------------------------------------------------------
class AppIcon {
  final String name, bn;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool featured;
  AppIcon(this.name, this.bn, this.icon, this.color, this.onTap,
      [this.featured = false]);
}

class AutelHome extends StatelessWidget {
  const AutelHome({super.key});

  Widget tile(AppIcon a) {
    return Pop(
      onTap: a.onTap,
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: a.color,
              borderRadius: BorderRadius.circular(16),
              border: a.featured ? Border.all(color: Colors.white, width: 2) : null,
              boxShadow: [
                BoxShadow(
                    color: a.featured ? Colors.orangeAccent : Colors.black38,
                    blurRadius: a.featured ? 16 : 6,
                    offset: const Offset(0, 3)),
              ],
            ),
            child: Icon(a.icon, color: Colors.white, size: 32),
          ),
          const SizedBox(height: 5),
          Text(a.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.white)),
          Text(a.bn,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: Colors.white70)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final apps = <AppIcon>[
      // Top line
      AppIcon('Personal Center', 'আমার Account', Icons.account_circle,
          const Color(0xFF00897B), () => app.openTab(3)),
      AppIcon('System Settings', 'Settings', Icons.settings,
          const Color(0xFF546E7A), () => go(context, const SettingsPage())),
      AppIcon('Email', 'Email', Icons.email, const Color(0xFFE53935),
          () => soon(context, 'Email')),
      AppIcon('Play Store', 'Play Store', Icons.shop, const Color(0xFF43A047),
          () => soon(context, 'Play Store')),
      AppIcon('Gallery', 'ছবি', Icons.photo_library, const Color(0xFF8E24AA),
          () => soon(context, 'Gallery')),
      AppIcon('Calculator', 'হিসাব', Icons.calculate, const Color(0xFFFB8C00),
          () => go(context, const CalculatorPage())),
      // Middle line
      AppIcon('RS Scan', 'গাড়ি Scan', Icons.directions_car_filled,
          const Color(0xFFD32F2F), () => go(context, const RsScanMenu()), true),
      AppIcon('RS Mall', 'দাম ও Offer', Icons.shopping_bag,
          const Color(0xFFEC407A), () => go(context, const OffersPage())),
      AppIcon('Calendar', 'ক্যালেন্ডার', Icons.calendar_month,
          const Color(0xFF1E88E5), () => go(context, const CalendarPage())),
      AppIcon('Browser', 'Browser', Icons.language, const Color(0xFF00ACC1),
          () => soon(context, 'Browser')),
      AppIcon('Downloads', 'Downloads', Icons.download,
          const Color(0xFF3949AB), () => soon(context, 'Downloads')),
      AppIcon('File Explorer', 'File', Icons.folder, const Color(0xFFFFB300),
          () => soon(context, 'File Explorer')),
      // Bottom line
      AppIcon('Sound Recorder', 'Record', Icons.mic, const Color(0xFFD81B60),
          () => soon(context, 'Sound Recorder')),
      AppIcon('Music', 'Music', Icons.music_note, const Color(0xFF5E35B1),
          () => soon(context, 'Music')),
      AppIcon('Clock', 'ঘড়ি', Icons.access_time, const Color(0xFF6D4C41),
          () => go(context, const ClockPage())),
      AppIcon('Search', 'Code খুঁজুন', Icons.search, const Color(0xFF039BE5),
          () => go(context, const CodeSearchPage())),
      AppIcon('RS Tools', 'Tools', Icons.build, const Color(0xFFF4511E),
          () => go(context, const ToolsPage())),
      AppIcon('Quick Support', 'সাহায্য', Icons.support_agent,
          const Color(0xFF00796B), () => go(context, const CarePage())),
      AppIcon('Camera', 'Camera', Icons.photo_camera, const Color(0xFF455A64),
          () => soon(context, 'Camera')),
      AppIcon('RS Viewer', 'পুরান Scan', Icons.visibility,
          const Color(0xFF7CB342), () => app.openTab(2)),
      AppIcon('RS Scope', 'Scope', Icons.show_chart, const Color(0xFF283593),
          () => soon(context, 'RS Scope')),
    ];

    final link = app.link;
    final on = link != null && !link.isDemo;

    return Container(
      decoration: blueBackground,
      child: Material(
        type: MaterialType.transparency,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
          children: [
            Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShaderMask(
                        shaderCallback: (r) => const LinearGradient(colors: [
                          Colors.redAccent,
                          Colors.orangeAccent,
                          Colors.yellow,
                          Colors.greenAccent,
                          Colors.cyanAccent,
                          Colors.purpleAccent,
                        ]).createShader(r),
                        child: const Text('RS Auto Scan',
                            style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                                color: Colors.white)),
                      ),
                      Text(app.garage.isEmpty ? 'গাড়ির Scanner' : app.garage,
                          style: const TextStyle(
                              fontSize: 14, color: Colors.white70)),
                    ]),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                    color: Colors.black38,
                    borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(on ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                      size: 18,
                      color: on ? Colors.greenAccent : Colors.redAccent),
                  const SizedBox(width: 6),
                  Text(on ? 'VCI Connected' : 'VCI নেই',
                      style: const TextStyle(fontSize: 13)),
                ]),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Pop(
                  onTap: () => wifiInfo(context),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                        color: Colors.black38,
                        borderRadius: BorderRadius.circular(20)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: const [
                      Icon(Icons.wifi, size: 18, color: Colors.white70),
                      SizedBox(width: 6),
                      Text('WiFi Connect', style: TextStyle(fontSize: 13)),
                    ]),
                  ),
                ),
              ),
            ),
            if (app.car != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('গাড়ি: ${app.car!.title}',
                    style: const TextStyle(fontSize: 14, color: kYellow)),
              ),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 4,
              childAspectRatio: 0.66,
              children: [
                for (int i = 0; i < apps.length; i++)
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: Duration(milliseconds: 300 + i * 40),
                    curve: Curves.easeOutBack,
                    builder: (context, v, child) =>
                        Transform.scale(scale: v, child: child),
                    child: tile(apps[i]),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// PART 2: RS SCAN MAIN MENU (6 big apps)
// -------------------------------------------------------------
class RsScanMenu extends StatelessWidget {
  const RsScanMenu({super.key});

  Widget tile(BuildContext context, String name, String bn, IconData icon,
      Color color, Widget page,
      [Color iconColor = Colors.white]) {
    return Pop(
      onTap: () => go(context, page),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 96,
          height: 96,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color.lerp(color, Colors.white, .3)!, color],
            ),
            borderRadius: BorderRadius.circular(26),
            boxShadow: const [
              BoxShadow(
                  color: Colors.black45, blurRadius: 10, offset: Offset(0, 5))
            ],
          ),
          child: Icon(icon, size: 52, color: iconColor),
        ),
        const SizedBox(height: 8),
        Text(name,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white)),
        Text(bn,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Colors.white70)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('RS Scan'),
          backgroundColor: const Color(0xFF0B3A82)),
      body: Container(
        decoration: blueBackground,
        child: SafeArea(
          child: GridView.count(
            crossAxisCount: 3,
            padding: const EdgeInsets.all(14),
            mainAxisSpacing: 24,
            crossAxisSpacing: 6,
            childAspectRatio: 0.72,
            children: [
              tile(context, 'Diagnostics', 'গাড়ি Scan', Icons.directions_car_filled,
                  const Color(0xFFD32F2F), const CompanyListPage()),
              tile(context, 'Service', 'Oil / Brake Reset', Icons.build,
                  const Color(0xFFF57C00), const ServicePage()),
              tile(context, 'ADAS', 'Camera / Sensor', Icons.sensors,
                  const Color(0xFF1976D2), const AdasPage()),
              tile(context, 'Shop Manager', 'Customer ও History',
                  Icons.assignment, const Color(0xFFFFC107),
                  const ShopManagerPage(), Colors.black87),
              tile(context, 'Settings', 'ভাষা, Wifi, Update', Icons.settings,
                  Colors.white, const SettingsPage(), Colors.blueGrey),
              tile(context, 'Update', 'নতুন খবর', Icons.system_update_alt,
                  const Color(0xFF2E7D32), const UpdatePage()),
            ],
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// PART 3: COMPANY LIST (round logos, tabs, search)
// -------------------------------------------------------------
const List<String> companyOrder = [
  'EOBD', 'Toyota', 'Nissan', 'Honda', 'Mitsubishi', 'Hyundai', 'BMW',
  'Mazda', 'Ford', 'Lexus', 'Kia', 'Suzuki', 'Daihatsu', 'Mercedes',
  'BYD Electric', 'MG Electric',
];

const Map<String, List<String>> regionOf = {
  'America': ['Ford'],
  'Europe': ['BMW', 'Mercedes'],
  'Asia': [
    'Toyota', 'Nissan', 'Honda', 'Mitsubishi', 'Hyundai', 'Mazda', 'Lexus',
    'Kia', 'Suzuki', 'Daihatsu',
  ],
  'China': ['BYD Electric', 'MG Electric'],
};

List<Brand> brandsByNames(List<String> names) => [
      for (final n in names)
        for (final b in brands)
          if (b.name == n) b,
    ];

class CompanyListPage extends StatefulWidget {
  const CompanyListPage({super.key});
  @override
  State<CompanyListPage> createState() => _CompanyListPageState();
}

class _CompanyListPageState extends State<CompanyListPage> {
  static const tabs = ['All', 'History', 'America', 'Europe', 'Asia', 'China'];
  int tab = 0;
  String q = '';

  List<Brand> shown() {
    List<Brand> list;
    if (tab == 0) {
      list = brandsByNames(companyOrder);
    } else if (tab == 1) {
      list = brandsByNames(app.recentBrands);
    } else {
      list = brandsByNames(regionOf[tabs[tab]] ?? []);
    }
    final s = q.trim().toLowerCase();
    if (s.isNotEmpty) {
      list = list.where((b) => b.name.toLowerCase().contains(s)).toList();
    }
    return list;
  }

  Widget logo(Brand b) {
    return Container(
      width: 78,
      height: 78,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
            colors: [Color.lerp(b.color, Colors.white, .35)!, b.color]),
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [
          BoxShadow(color: Colors.black45, blurRadius: 8, offset: Offset(0, 4))
        ],
      ),
      child: Center(
        child: Text(b.name == 'EOBD' ? 'OBD' : b.name.substring(0, 1),
            style: TextStyle(
                fontSize: b.name == 'EOBD' ? 24 : 32,
                fontWeight: FontWeight.w900,
                color: Colors.white)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = shown();
    return Scaffold(
      appBar: AppBar(
          title: const Text('Diagnostics - গাড়ির কোম্পানি'),
          backgroundColor: const Color(0xFF0B3A82)),
      body: Container(
        decoration: blueBackground,
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: TextField(
                style: const TextStyle(color: Colors.black),
                onChanged: (v) => setState(() => q = v),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  hintText: 'Search',
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                      borderSide: BorderSide.none),
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(children: [
                for (int i = 0; i < tabs.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(tabs[i],
                          style: const TextStyle(fontSize: 16)),
                      selected: tab == i,
                      selectedColor: kOrange,
                      onSelected: (_) => setState(() => tab = i),
                    ),
                  ),
              ]),
            ),
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Text(
                          tab == 1
                              ? 'এখনো কোনো গাড়ি বাছা হয়নি'
                              : 'কিছু পাওয়া যায়নি',
                          style: const TextStyle(fontSize: 18)))
                  : GridView.count(
                      crossAxisCount: 3,
                      padding: const EdgeInsets.all(14),
                      mainAxisSpacing: 18,
                      crossAxisSpacing: 6,
                      childAspectRatio: 0.8,
                      children: [
                        for (final b in list)
                          Pop(
                            onTap: () {
                              app.addRecent(b.name);
                              go(context, ModeSelectPage(b));
                            },
                            child: Column(children: [
                              logo(b),
                              const SizedBox(height: 6),
                              Text(b.name,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white)),
                              if (b.name == 'EOBD')
                                const Text('সব গাড়ির জন্য',
                                    style: TextStyle(
                                        fontSize: 11, color: Colors.white70)),
                            ]),
                          ),
                      ],
                    ),
            ),
          ]),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// PART 4: HOW TO SCAN (3 options)
// -------------------------------------------------------------
class ModeSelectPage extends StatelessWidget {
  final Brand brand;
  const ModeSelectPage(this.brand, {super.key});

  Widget option(BuildContext context, String title, String bn, IconData icon,
      Color color, Widget page) {
    return Pop(
      onTap: () => go(context, page),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
              colors: [Color.lerp(color, Colors.white, .25)!, color]),
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [
            BoxShadow(color: Colors.black45, blurRadius: 8, offset: Offset(0, 4))
          ],
        ),
        child: Row(children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
                color: Colors.white24, shape: BoxShape.circle),
            child: Icon(icon, size: 36, color: Colors.white),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(bn,
                      style: const TextStyle(fontSize: 15, height: 1.3)),
                ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(brand.name), backgroundColor: brand.color),
      body: Container(
        decoration: blueBackground,
        child: SafeArea(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            option(
                context,
                'Automatic Selection',
                'Auto - গাড়ি নিজে নিজে চিনবে। Adapter দিয়ে VIN পড়বে।',
                Icons.auto_awesome,
                const Color(0xFFD32F2F),
                VinPage(brand, null)),
            option(
                context,
                'Manual Selection',
                'হাতে মডেল বাছবেন। যেমন Allion / Axio / Aqua।',
                Icons.touch_app,
                const Color(0xFFF57C00),
                ModelPage(brand)),
            option(
                context,
                'System Selection',
                'শুধু একটা System বাছবেন। Engine / ABS / Airbag / Hybrid।',
                Icons.account_tree,
                const Color(0xFF1565C0),
                SystemSelectPage(brand)),
          ]),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// PART 5: VIN / CHASSIS NUMBER
// -------------------------------------------------------------
class VinPage extends StatefulWidget {
  final Brand brand;
  final Car? car; // null = Automatic Selection
  const VinPage(this.brand, this.car, {super.key});
  @override
  State<VinPage> createState() => _VinPageState();
}

class _VinPageState extends State<VinPage> {
  final vin = TextEditingController();
  final yearBox = TextEditingController();
  late String fuel = guessFuel(widget.brand.name, '');
  bool busy = false;

  @override
  void dispose() {
    vin.dispose();
    yearBox.dispose();
    super.dispose();
  }

  Future<void> read() async {
    setState(() => busy = true);
    try {
      if (app.link == null || app.link!.isDemo) {
        await connectAdapter(context, () {});
        if (!mounted) return;
      }
      final link = app.link;
      if (link == null || link.isDemo) {
        showMessage(context,
            'Adapter connect হয়নি। আগে Bluetooth connect করুন, অথবা VIN হাতে লিখুন।');
        return;
      }
      final v = await link.readVin();
      if (!mounted) return;
      setState(() => vin.text = v);
      showMessage(context, 'VIN পাওয়া গেছে ✅');
    } catch (e) {
      if (mounted) showMessage(context, 'VIN পড়া যায়নি: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> ok() async {
    final text = vin.text.trim().toUpperCase();
    Car base;
    if (widget.car != null) {
      base = widget.car!;
    } else {
      var y = int.tryParse(yearBox.text.trim()) ?? DateTime.now().year;
      if (y < 2000 || y > DateTime.now().year + 1) y = DateTime.now().year;
      base = Car(widget.brand.name, 'Auto', fuel, y);
    }
    final plate = [base.plate, text].where((s) => s.isNotEmpty).join(' / ');
    final car = Car(base.brand, base.model, base.fuel, base.year, plate);
    if (text.isNotEmpty) await app.addVin(text);
    if (!mounted) return;
    app.autoAction = 'scan';
    app.selectCar(car);
    final nav = Navigator.of(context);
    if (app.link!.isDemo) {
      nav.push(MaterialPageRoute(builder: (_) => const ConnectPage()));
    } else {
      nav.popUntil((r) => r.isFirst);
      app.openTab(1);
    }
  }

  Widget bigKey(String text, IconData icon, Color color, VoidCallback onTap) {
    return Expanded(
      child: SizedBox(
        height: 60,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16))),
          onPressed: onTap,
          icon: Icon(icon),
          label: Text(text,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('VIN / Chassis Number'),
          backgroundColor: widget.brand.color),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text(widget.car?.title ?? '${widget.brand.name} - Auto',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, color: Colors.white70)),
          const SizedBox(height: 10),
          const Text('VIN লিখুন অথবা Read চাপুন',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          TextField(
            controller: vin,
            textCapitalization: TextCapitalization.characters,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, letterSpacing: 2),
            decoration: const InputDecoration(
                hintText: 'ZVW40-0015820', border: OutlineInputBorder()),
          ),
          if (widget.car == null) ...[
            heading('Fuel Type'),
            Wrap(spacing: 10, children: [
              for (final f in ['Petrol', 'Hybrid', 'Electric'])
                ChoiceChip(
                  label: Text(f, style: const TextStyle(fontSize: 17)),
                  selected: fuel == f,
                  selectedColor: widget.brand.color,
                  onSelected: (_) => setState(() => fuel = f),
                ),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: yearBox,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'সাল (ইচ্ছা হলে, যেমন 2018)',
                  border: OutlineInputBorder()),
            ),
          ],
          heading('আগের VIN'),
          if (app.vins.isEmpty)
            const Text('এখনো কোনো VIN নেই',
                style: TextStyle(fontSize: 16, color: Colors.white70)),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final v in app.vins)
              ActionChip(
                label: Text(v, style: const TextStyle(fontSize: 16)),
                onPressed: () => setState(() => vin.text = v),
              ),
          ]),
          const SizedBox(height: 20),
          if (busy)
            const Center(child: CircularProgressIndicator())
          else
            Row(children: [
              bigKey('Read', Icons.download, kBlue, read),
              const SizedBox(width: 8),
              bigKey('OK', Icons.check, const Color(0xFF2E7D32), ok),
              const SizedBox(width: 8),
              bigKey('ESC', Icons.close, Colors.red.shade700, () {
                app.autoAction = null;
                Navigator.pop(context);
              }),
            ]),
          const SizedBox(height: 12),
          infoBox(
              'Read: Adapter দিয়ে গাড়ি থেকে VIN পড়ে। সব গাড়ি VIN দেয় না, তখন হাতে লিখুন।\nOK: Scan শুরু হবে। VIN না থাকলেও OK চাপা যায়।\nESC: ফিরে যাবে।',
              const Color(0xFF263859)),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// SYSTEM SELECTION (Engine / ABS / Airbag / Hybrid ...)
// -------------------------------------------------------------
class SystemSelectPage extends StatefulWidget {
  final Brand brand;
  const SystemSelectPage(this.brand, {super.key});
  @override
  State<SystemSelectPage> createState() => _SystemSelectPageState();
}

class _SystemSelectPageState extends State<SystemSelectPage> {
  late String fuel = guessFuel(widget.brand.name, '');

  void pick(String action) {
    final car =
        Car(widget.brand.name, 'System Scan', fuel, DateTime.now().year);
    app.autoAction = action;
    app.selectCar(car);
    final nav = Navigator.of(context);
    if (app.link!.isDemo) {
      nav.push(MaterialPageRoute(builder: (_) => const ConnectPage()));
    } else {
      nav.popUntil((r) => r.isFirst);
      app.openTab(1);
    }
  }

  Widget row(String title, String bn, IconData icon, Color color,
      VoidCallback onTap) {
    return Pop(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Icon(icon, size: 34, color: Colors.white),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 19, fontWeight: FontWeight.bold)),
                  Text(bn, style: const TextStyle(fontSize: 14)),
                ]),
          ),
          const Icon(Icons.chevron_right),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text('${widget.brand.name} - System'),
          backgroundColor: widget.brand.color),
      body: Container(
        decoration: blueBackground,
        child: SafeArea(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            const Text('Fuel Type', style: TextStyle(fontSize: 18)),
            const SizedBox(height: 8),
            Wrap(spacing: 10, children: [
              for (final f in ['Petrol', 'Hybrid', 'Electric'])
                ChoiceChip(
                  label: Text(f, style: const TextStyle(fontSize: 17)),
                  selected: fuel == f,
                  selectedColor: kOrange,
                  onSelected: (_) => setState(() => fuel = f),
                ),
            ]),
            const SizedBox(height: 10),
            row('Engine', 'ইঞ্জিন Code পড়া ও Clear', Icons.settings,
                const Color(0xFFD32F2F), () => pick('scan')),
            if (fuel != 'Petrol')
              row('Hybrid / EV Battery', 'Battery ও HV এর অবস্থা',
                  Icons.battery_charging_full, const Color(0xFF2E7D32),
                  () => pick('hybrid')),
            row('ABS / Brake', 'শুধু পড়া ও গাইড', Icons.album,
                const Color(0xFFC62828), () => pick('abs')),
            if (fuel != 'Electric')
              row('CVT / Transmission', 'শুধু পড়া ও গাইড', Icons.settings_applications,
                  const Color(0xFFE65100), () => pick('cvt')),
            row('Airbag (SRS)', 'কি করবেন, কি করবেন না',
                Icons.health_and_safety, const Color(0xFF6A1B9A),
                () => go(context, const AirbagPage())),
            row('Live Data', 'RPM, তাপ, Voltage সরাসরি', Icons.speed,
                const Color(0xFF00838F), () => pick('live')),
            if (fuel != 'Electric')
              row('Cylinder Mode 06 (Raw)', 'Misfire এর কাঁচা data',
                  Icons.local_fire_department, const Color(0xFF8D6E63),
                  () => pick('mode06')),
          ]),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// AIRBAG (information only, this app cannot read the airbag module)
// -------------------------------------------------------------
class AirbagPage extends StatelessWidget {
  const AirbagPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Airbag (SRS)')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          infoBox(
              'এই App Airbag module পড়তে পারে না। সাধারণ OBD Scan শুধু Engine এর code পড়ে। Airbag এর code পড়তে আলাদা Airbag scanner লাগে।',
              const Color(0xFF5A4300)),
          heading('নিরাপত্তা (খুব জরুরি)'),
          infoBox(
              '১. Airbag এর হলুদ তার বা connector এ হাত দেবেন না।\n২. Airbag connector এ Multimeter বা test light লাগাবেন না।\n৩. Battery খুলে গাড়ির Manual অনুযায়ী কিছুক্ষণ অপেক্ষা করে তারপর কাজ করুন।\n৪. Airbag সবসময় ঠিকমতো না ফাটলে বিপদ হতে পারে, তাই আন্দাজে কাজ করবেন না।',
              const Color(0xFF8B0000)),
          heading('Airbag বাতি জ্বললে আগে দেখুন'),
          stepCard(1, 'Battery ভোল্টেজ ঠিক আছে কি', kBlue),
          stepCard(2, 'সিটের নিচের connector ঢিলা কি (সিটে হাত দেওয়ার আগে Battery খুলুন)', kBlue),
          stepCard(3, 'Seat belt buckle ঠিকমতো লাগছে কি', kBlue),
          stepCard(4, 'সমস্যা না মিটলে Airbag scanner আছে এমন দোকানে পাঠান', kBlue),
          BigButton('Code খুঁজুন (যেমন B1000)', Icons.search,
              const Color(0xFF039BE5),
              () => go(context, const CodeSearchPage())),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// SERVICE (advice only, nothing is written to the car)
// -------------------------------------------------------------
class ServicePage extends StatefulWidget {
  const ServicePage({super.key});
  @override
  State<ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends State<ServicePage> {
  static const items = [
    'Engine oil',
    'Oil filter',
    'Air filter',
    'Cabin (AC) filter',
    'Spark plug',
    'Brake oil',
    'Coolant',
    'Transmission / CVT oil',
    'Tyre এর বাতাস',
    'Battery ও terminal',
  ];
  final done = <String>{};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('Service'),
          backgroundColor: const Color(0xFFF57C00)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          infoBox(
              'নিরাপত্তার জন্য এই App গাড়ির ECU তে কিছু লেখে না। তাই Reset এখানে হয় না, শুধু নিয়ম আর Checklist আছে।',
              const Color(0xFF5A4300)),
          heading('Oil Service Light Reset'),
          infoBox(
              'এই App দিয়ে Reset হয় না। অনেক গাড়িতে Dashboard এর Trip বাটন আর Ignition দিয়ে Reset হয়, কিন্তু নিয়ম মডেল ভেদে আলাদা। আপনার গাড়ির Manual দেখে করুন।',
              const Color(0xFF37474F)),
          heading('Brake Pad / EPB'),
          infoBox(
              'Electronic Parking Brake (EPB) এর Pad বদলাতে Scanner এর Service mode লাগে। ভুল করলে Brake এর ক্ষতি হতে পারে, তাই এই App এ নেই।',
              const Color(0xFF37474F)),
          heading('Service Checklist'),
          const Text('কাজ শেষ হলে টিক দিন (এটা সেভ হয় না)',
              style: TextStyle(fontSize: 15, color: Colors.white70)),
          for (final s in items)
            CheckboxListTile(
              value: done.contains(s),
              title: Text(s, style: const TextStyle(fontSize: 18)),
              onChanged: (v) => setState(() {
                if (v == true) {
                  done.add(s);
                } else {
                  done.remove(s);
                }
              }),
            ),
          BigButton('Scan করে Code দেখুন', Icons.search, kBlue,
              () => go(context, const CompanyListPage())),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// ADAS (information only)
// -------------------------------------------------------------
class AdasPage extends StatelessWidget {
  const AdasPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('ADAS'),
          backgroundColor: const Color(0xFF1976D2)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          heading('ADAS কি'),
          infoBox(
              'গাড়ির সামনের Camera আর Radar sensor, যেগুলো Lane keep, Auto brake, Cruise control এর মতো কাজে সাহায্য করে।',
              const Color(0xFF263859)),
          heading('Calibration কখন লাগে'),
          infoBox(
              '• Windscreen বদলালে\n• Camera বা Radar খুললে\n• Bumper এ Accident হলে\n• Wheel alignment করার পর\n• Suspension এর কাজ করলে',
              const Color(0xFF263859)),
          heading('এই App এ Calibration হয় না'),
          infoBox(
              'Calibration এ বিশেষ Target board, সমতল জায়গা আর Factory scanner লাগে। ভুল Calibration নিরাপত্তার ঝুঁকি তৈরি করে। তাই এই version এ শুধু তথ্য আর Checklist আছে।',
              const Color(0xFF8B0000)),
          heading('আগে এগুলো দেখুন'),
          stepCard(1, 'Tyre এর বাতাস ঠিক আছে কি', kBlue),
          stepCard(2, 'Wheel alignment ঠিক আছে কি', kBlue),
          stepCard(3, 'Windscreen ও Camera lens পরিষ্কার কি', kBlue),
          stepCard(4, 'Battery ভোল্টেজ ভালো কি', kBlue),
          stepCard(5, 'সব ঠিক থাকলেও বাতি জ্বললে ADAS scanner আছে এমন দোকানে পাঠান', kBlue),
          BigButton('Code খুঁজুন (C / U code)', Icons.search,
              const Color(0xFF039BE5),
              () => go(context, const CodeSearchPage())),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// V9: SHOP MANAGER (customers are saved only on this phone)
// -------------------------------------------------------------
String dateText(DateTime n) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(n.day)}/${two(n.month)}/${n.year}';
}

Future<List<Map<String, dynamic>>> loadCustomers() async {
  try {
    final text = await Store.read('customers');
    if (text == null) return [];
    return (jsonDecode(text) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  } catch (e) {
    debugPrint('Customers load failed: $e');
    return [];
  }
}

Future<void> saveCustomers(List<Map<String, dynamic>> list) async {
  try {
    await Store.write('customers', jsonEncode(list));
  } catch (e) {
    debugPrint('Customers save failed: $e');
  }
}

class ShopManagerPage extends StatelessWidget {
  const ShopManagerPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('Shop Manager'),
          backgroundColor: const Color(0xFFFFA000)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          infoBox(
              'কাস্টমারের নাম, ফোন, গাড়ি আর আগের কাজ এখানে থাকবে। সব তথ্য শুধু আপনার phone এ save হয়। App মুছে ফেললে তথ্যও চলে যাবে।',
              const Color(0xFF263859)),
          BigButton('নতুন কাস্টমার', Icons.person_add, kBlue,
              () => go(context, const AddCustomerPage())),
          BigButton('পুরান কাস্টমার', Icons.people, kOrange,
              () => go(context, const CustomerListPage())),
          BigButton('Customer Care Chat', Icons.support_agent,
              const Color(0xFF2E7D32), () => go(context, const CarePage())),
          BigButton('শেষ ২০টা Scan', Icons.history, const Color(0xFF6A1B9A),
              () {
            Navigator.popUntil(context, (r) => r.isFirst);
            app.openTab(2);
          }),
        ]),
      ),
    );
  }
}

class AddCustomerPage extends StatefulWidget {
  const AddCustomerPage({super.key});
  @override
  State<AddCustomerPage> createState() => _AddCustomerPageState();
}

class _AddCustomerPageState extends State<AddCustomerPage> {
  final nameBox = TextEditingController();
  final phoneBox = TextEditingController();
  late final carBox = TextEditingController(text: app.car?.title ?? '');
  final vinBox = TextEditingController();
  final problemBox = TextEditingController();
  final codeBox = TextEditingController();
  final costBox = TextEditingController();

  @override
  void dispose() {
    nameBox.dispose();
    phoneBox.dispose();
    carBox.dispose();
    vinBox.dispose();
    problemBox.dispose();
    codeBox.dispose();
    costBox.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final name = nameBox.text.trim();
    if (name.isEmpty) {
      showMessage(context, 'আগে কাস্টমারের নাম লিখুন');
      return;
    }
    final list = await loadCustomers();
    list.insert(0, {
      'name': name,
      'phone': phoneBox.text.trim(),
      'car': carBox.text.trim(),
      'vin': vinBox.text.trim(),
      'visits': [
        {
          'date': dateText(DateTime.now()),
          'problem': problemBox.text.trim(),
          'codes': codeBox.text.trim(),
          'cost': costBox.text.trim(),
        }
      ],
    });
    await saveCustomers(list);
    if (!mounted) return;
    showMessage(context, 'Save হয়েছে ✅');
    Navigator.pop(context);
  }

  Widget field(String label, TextEditingController c,
      [TextInputType type = TextInputType.text]) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        keyboardType: type,
        style: const TextStyle(fontSize: 18),
        decoration:
            InputDecoration(labelText: label, border: const OutlineInputBorder()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('নতুন কাস্টমার')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          field('নাম', nameBox),
          field('ফোন', phoneBox, TextInputType.phone),
          field('গাড়ির মডেল', carBox),
          field('VIN / Chassis', vinBox),
          field('সমস্যা কি', problemBox),
          field('Code (থাকলে)', codeBox),
          TextButton.icon(
            onPressed: () => setState(() => codeBox.text = app.history.isEmpty
                ? ''
                : app.history.first.codes.join(', ')),
            icon: const Icon(Icons.download),
            label: const Text('শেষ Scan এর Code বসান'),
          ),
          field('কত টাকা নিছেন', costBox, TextInputType.number),
          BigButton('Save করুন', Icons.save, kBlue, save),
        ]),
      ),
    );
  }
}

class CustomerListPage extends StatefulWidget {
  const CustomerListPage({super.key});
  @override
  State<CustomerListPage> createState() => _CustomerListPageState();
}

class _CustomerListPageState extends State<CustomerListPage> {
  List<Map<String, dynamic>> list = [];
  bool loaded = false;
  String q = '';

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    final l = await loadCustomers();
    if (!mounted) return;
    setState(() {
      list = l;
      loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = q.trim().toLowerCase();
    final shown = [
      for (int i = 0; i < list.length; i++)
        if (s.isEmpty ||
            '${list[i]['name']} ${list[i]['phone']} ${list[i]['car']} ${list[i]['vin']}'
                .toLowerCase()
                .contains(s))
          i
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('পুরান কাস্টমার')),
      body: SafeArea(
        child: !loaded
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(14), children: [
                TextField(
                  onChanged: (v) => setState(() => q = v),
                  decoration: const InputDecoration(
                      hintText: 'নাম, ফোন বা গাড়ি দিয়ে খুঁজুন',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                if (shown.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(30),
                    child: Center(
                        child: Text('কোনো কাস্টমার নেই',
                            style: TextStyle(fontSize: 18))),
                  ),
                for (final i in shown)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.person, size: 36),
                      title: Text('${list[i]['name']}',
                          style: const TextStyle(fontSize: 19)),
                      subtitle: Text(
                          '${list[i]['car']}\n${list[i]['phone']}',
                          style: const TextStyle(fontSize: 15)),
                      isThreeLine: true,
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => CustomerDetailPage(i)));
                        reload();
                      },
                    ),
                  ),
              ]),
      ),
    );
  }
}

class CustomerDetailPage extends StatefulWidget {
  final int index;
  const CustomerDetailPage(this.index, {super.key});
  @override
  State<CustomerDetailPage> createState() => _CustomerDetailPageState();
}

class _CustomerDetailPageState extends State<CustomerDetailPage> {
  List<Map<String, dynamic>> list = [];
  Map<String, dynamic>? c;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    final l = await loadCustomers();
    if (!mounted) return;
    setState(() {
      list = l;
      c = widget.index < l.length ? l[widget.index] : null;
    });
  }

  List<Map<String, dynamic>> visits() => [
        for (final v in (c?['visits'] as List? ?? []))
          Map<String, dynamic>.from(v as Map)
      ];

  int total() {
    var sum = 0;
    for (final v in visits()) {
      sum += int.tryParse(
              '${v['cost']}'.replaceAll(RegExp(r'[^0-9]'), '')) ??
          0;
    }
    return sum;
  }

  Future<void> addVisit() async {
    final p = TextEditingController();
    final code = TextEditingController();
    final t = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('নতুন Visit'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: p,
                decoration: const InputDecoration(labelText: 'সমস্যা')),
            TextField(
                controller: code,
                decoration: const InputDecoration(labelText: 'Code (থাকলে)')),
            TextField(
                controller: t,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'কত টাকা নিছেন')),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('বাদ')),
          TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Save')),
        ],
      ),
    );
    if (ok != true || c == null) return;
    final v = visits();
    v.insert(0, {
      'date': dateText(DateTime.now()),
      'problem': p.text.trim(),
      'codes': code.text.trim(),
      'cost': t.text.trim(),
    });
    c!['visits'] = v;
    list[widget.index] = c!;
    await saveCustomers(list);
    if (mounted) setState(() {});
  }

  Future<void> remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('কাস্টমার মুছবেন?'),
        content: const Text('এই কাস্টমারের সব তথ্য মুছে যাবে।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('না')),
          TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('হ্যাঁ, মুছুন')),
        ],
      ),
    );
    if (ok != true) return;
    if (widget.index < list.length) list.removeAt(widget.index);
    await saveCustomers(list);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cust = c;
    if (cust == null) {
      return Scaffold(
          appBar: AppBar(title: const Text('কাস্টমার')),
          body: const Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(title: Text('${cust['name']}')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          infoBox(
              'ফোন: ${cust['phone']}\nগাড়ি: ${cust['car']}\nVIN: ${cust['vin']}',
              const Color(0xFF263859)),
          infoBox('মোট নিছেন: ${total()} টাকা', const Color(0xFF1B5E20)),
          heading('আগের কাজ'),
          for (final v in visits())
            Card(
              child: ListTile(
                leading: const Icon(Icons.build_circle, size: 34),
                title: Text('${v['date']}',
                    style: const TextStyle(fontSize: 17)),
                subtitle: Text(
                    'সমস্যা: ${v['problem']}\nCode: ${v['codes']}\nটাকা: ${v['cost']}',
                    style: const TextStyle(fontSize: 15)),
                isThreeLine: true,
              ),
            ),
          BigButton('নতুন Visit যোগ করুন', Icons.add, kBlue, addVisit),
          BigButton('কাস্টমার মুছুন', Icons.delete, Colors.red.shade700, remove),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// V9: SETTINGS and UPDATE
// -------------------------------------------------------------
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final garageBox = TextEditingController(text: app.garage);
  bool busy = false;

  @override
  void dispose() {
    garageBox.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final link = app.link;
    final on = link != null && !link.isDemo;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.language, size: 34),
              title: const Text('ভাষা: বাংলা ✓',
                  style: TextStyle(fontSize: 18)),
              subtitle: const Text('English পরের version এ আসবে'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.wifi, size: 34),
              title: const Text('Wifi / Internet',
                  style: TextStyle(fontSize: 18)),
              subtitle: const Text(
                  'Update নিতে Phone এর WiFi বা Mobile data চালু থাকলেই হবে। Scan করতে Internet লাগে না।'),
            ),
          ),
          Card(
            child: ListTile(
              leading: Icon(
                  on ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                  size: 34,
                  color: on ? Colors.greenAccent : Colors.redAccent),
              title: Text(on ? 'Adapter: ${link?.name}' : 'Adapter connected নেই',
                  style: const TextStyle(fontSize: 18)),
              subtitle: Text(on ? 'Connected' : 'PIN: 1234 অথবা 0000'),
            ),
          ),
          if (busy)
            const Center(child: CircularProgressIndicator())
          else if (on)
            BigButton('Adapter Disconnect', Icons.link_off, Colors.blueGrey,
                () async {
              await app.disconnect();
              if (mounted) setState(() {});
            })
          else
            BigButton('Bluetooth Connect করুন', Icons.bluetooth, kBlue,
                () async {
              setState(() => busy = true);
              await connectAdapter(context, () {});
              if (mounted) setState(() => busy = false);
            }),
          const SizedBox(height: 10),
          TextField(
            controller: garageBox,
            style: const TextStyle(fontSize: 20),
            decoration: const InputDecoration(
                labelText: 'Garage এর নাম', border: OutlineInputBorder()),
          ),
          BigButton('Save করুন', Icons.save, kBlue, () {
            app.saveGarage(garageBox.text.trim());
            showMessage(context, 'Save হয়েছে');
          }),
          BigButton('Update', Icons.system_update_alt, const Color(0xFF2E7D32),
              () => go(context, const UpdatePage())),
          BigButton('Scan করার নিয়ম', Icons.menu_book,
              const Color(0xFF6A1B9A), () => go(context, const GuidePage())),
          const SizedBox(height: 10),
          const Text('RS Auto Scan v12\nv12 - Notice + 3 Step Care', textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}

class UpdatePage extends StatefulWidget {
  const UpdatePage({super.key});
  @override
  State<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends State<UpdatePage> {
  bool busy = false;

  Future<void> update() async {
    setState(() => busy = true);
    final ok = await downloadUpdate();
    await fetchNotices();
    if (!mounted) return;
    setState(() => busy = false);
    showMessage(context, ok ? 'Update হয়েছে ✅' : 'এখন কোনো update পাওয়া যায়নি');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('Update'),
          backgroundColor: const Color(0xFF2E7D32)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          infoBox('RS Auto Scan v12 - Notice + 3 Step Care', const Color(0xFF263859)),
          heading('Admin এর Notice'),
          for (final n in serverNotices)
            infoBox('📢 $n', const Color(0xFF8B0000)),
          infoBox(
              notice.isEmpty
                  ? 'এখন কোনো নতুন Notice নেই। Update আসলে Admin এখানে জানিয়ে দেবে।'
                  : '📢 $notice',
              notice.isEmpty ? const Color(0xFF37474F) : const Color(0xFF8B0000)),
          infoBox(
              'App এ আছে: ${knownCodes().length} টা code এর বিস্তারিত।\nOnline থেকে এসেছে: ${extraCodes.length} টা বাড়তি code।',
              const Color(0xFF37474F)),
          BigButton('সব Notice দেখুন', Icons.campaign, const Color(0xFFC62828),
              () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const NoticeListPage()))),
          if (busy)
            const Center(child: CircularProgressIndicator())
          else
            BigButton('Update নিন', Icons.system_update_alt,
                const Color(0xFF2E7D32), update),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// V9: SMALL TOOLS (Calculator, Clock, Calendar, Code search, RS Tools)
// -------------------------------------------------------------
class CalculatorPage extends StatefulWidget {
  const CalculatorPage({super.key});
  @override
  State<CalculatorPage> createState() => _CalculatorPageState();
}

class _CalculatorPageState extends State<CalculatorPage> {
  String shown = '0';
  double? first;
  String? op;
  bool fresh = true;

  double apply(double a, String o, double b) {
    if (o == '+') return a + b;
    if (o == '-') return a - b;
    if (o == '×') return a * b;
    return b == 0 ? double.nan : a / b;
  }

  String fmt(double v) {
    if (v.isNaN || v.isInfinite) return 'Error';
    var s = v.toStringAsFixed(4);
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    return s;
  }

  void press(String k) {
    setState(() {
      if (RegExp(r'^[0-9.]$').hasMatch(k)) {
        if (fresh) {
          shown = k == '.' ? '0.' : k;
          fresh = false;
        } else if (!(k == '.' && shown.contains('.'))) {
          shown += k;
        }
      } else if (k == 'C') {
        shown = '0';
        first = null;
        op = null;
        fresh = true;
      } else {
        final cur = double.tryParse(shown) ?? 0;
        if (first != null && op != null && !fresh) {
          first = apply(first!, op!, cur);
          shown = fmt(first!);
        } else {
          first = cur;
        }
        fresh = true;
        if (k == '=') {
          op = null;
          first = null;
        } else {
          op = k;
        }
      }
    });
  }

  Widget key(String k) {
    final isOp = '÷×-+='.contains(k);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: SizedBox(
          height: 70,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: isOp
                    ? kOrange
                    : k == 'C'
                        ? Colors.red.shade700
                        : const Color(0xFF263859),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16))),
            onPressed: () => press(k),
            child: Text(k,
                style:
                    const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const rows = [
      ['7', '8', '9', '÷'],
      ['4', '5', '6', '×'],
      ['1', '2', '3', '-'],
      ['0', '.', 'C', '+'],
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Calculator')),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Container(
              alignment: Alignment.bottomRight,
              padding: const EdgeInsets.all(20),
              child: Text(shown,
                  maxLines: 1,
                  style: const TextStyle(
                      fontSize: 56, fontWeight: FontWeight.bold)),
            ),
          ),
          for (final r in rows) Row(children: [for (final k in r) key(k)]),
          Row(children: [key('=')]),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }
}

class ClockPage extends StatefulWidget {
  const ClockPage({super.key});
  @override
  State<ClockPage> createState() => _ClockPageState();
}

class _ClockPageState extends State<ClockPage> {
  Timer? timer;
  DateTime now = DateTime.now();

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => now = DateTime.now());
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String two(int v) => v.toString().padLeft(2, '0');
    return Scaffold(
      appBar: AppBar(title: const Text('Clock')),
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
              style:
                  const TextStyle(fontSize: 60, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Text(dateText(now), style: const TextStyle(fontSize: 26)),
        ]),
      ),
    );
  }
}

class CalendarPage extends StatelessWidget {
  const CalendarPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Calendar')),
      body: SafeArea(
        child: SingleChildScrollView(
          child: CalendarDatePicker(
            initialDate: DateTime.now(),
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
            onDateChanged: (_) {},
          ),
        ),
      ),
    );
  }
}

// All codes that have details inside the app.
List<String> knownCodes() =>
    {...faultsB1.keys, ...faultsB2.keys, ...faults.keys}.toList()..sort();

class CodeSearchPage extends StatefulWidget {
  const CodeSearchPage({super.key});
  @override
  State<CodeSearchPage> createState() => _CodeSearchPageState();
}

class _CodeSearchPageState extends State<CodeSearchPage> {
  final box = TextEditingController();
  String q = '';

  @override
  void dispose() {
    box.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = knownCodes();
    final list = q.isEmpty ? <String>[] : all.where((c) => c.contains(q)).take(40).toList();
    final valid = RegExp(r'^[PCBU][0-9][0-9A-F]{3}$').hasMatch(q);
    return Scaffold(
      appBar: AppBar(title: const Text('Code খুঁজুন')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          TextField(
            controller: box,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(fontSize: 22),
            onChanged: (v) => setState(() => q = v.trim().toUpperCase()),
            decoration: const InputDecoration(
                hintText: 'যেমন P0301',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          Text('App এ ${all.length} টা code এর বিস্তারিত আছে',
              style: const TextStyle(fontSize: 14, color: Colors.white70)),
          if (valid && !list.contains(q))
            Card(
              child: ListTile(
                leading: const Icon(Icons.search, size: 32),
                title: Text(q, style: const TextStyle(fontSize: 20)),
                subtitle: const Text('এই code এর অর্থ দেখুন'),
                onTap: () => openDetail(context, q),
              ),
            ),
          for (final c in list)
            Card(
              child: ListTile(
                title: Text(c, style: const TextStyle(fontSize: 20)),
                subtitle: Text(faultOf(c)?.problem ?? '',
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                onTap: () => openDetail(context, c),
              ),
            ),
        ]),
      ),
    );
  }
}

class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('RS Tools'),
          backgroundColor: const Color(0xFFF4511E)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          BigButton('Code খুঁজুন', Icons.search, const Color(0xFF039BE5),
              () => go(context, const CodeSearchPage())),
          BigButton('Scan করার নিয়ম', Icons.menu_book,
              const Color(0xFF6A1B9A), () => go(context, const GuidePage())),
          BigButton('Live Data', Icons.speed, const Color(0xFF00838F), () {
            if (needCar(context)) {
              go(context, LivePage(app.car!, app.link!));
            }
          }),
          BigButton('Hybrid / EV Battery', Icons.battery_charging_full,
              const Color(0xFF2E7D32), () {
            if (needCar(context)) {
              go(context, HybridPage(app.car!, app.link!));
            }
          }),
          BigButton('CVT Check', Icons.settings, const Color(0xFFE65100), () {
            if (needCar(context)) {
              go(context, CvtPage(app.car!, app.link!));
            }
          }),
          BigButton('ABS / Brake Check', Icons.album, const Color(0xFFC62828),
              () {
            if (needCar(context)) {
              go(context, AbsPage(app.car!, app.link!));
            }
          }),
          BigButton('Cylinder Mode 06 (Raw)', Icons.local_fire_department,
              const Color(0xFF8D6E63), () {
            if (needCar(context)) {
              go(context, Mode06Page(app.link!));
            }
          }),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// V10: ACTIVATION CODE (the app stays locked until a code is used)
// The server (Render) checks the code. 1 code = 1 phone.
// -------------------------------------------------------------
// After you put the server on Render, write its address here, for example:
// const String serverUrl = 'https://rs-auto-scan.onrender.com';
const String serverUrl = 'https://rs-auto-scan.onrender.com';

String licenseCode = ''; // saved after a successful Unlock
String licenseDate = '';
List<String> serverNotices = [];

final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();

String maskCode(String code) =>
    code.length > 8 ? '${code.substring(0, 8)}****' : code;

Future<String> deviceId() async {
  var id = await Store.read('deviceId');
  if (id == null || id.length < 8) {
    final r = Random.secure();
    id = List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
    await Store.write('deviceId', id);
  }
  return id;
}

// Returns null when the server cannot be reached.
Future<Map<String, dynamic>?> serverCall(String method, String path,
    [Map<String, dynamic>? body, int seconds = 20]) async {
  if (serverUrl.isEmpty) return null;
  final client = HttpClient()
    ..connectionTimeout = Duration(seconds: seconds);
  try {
    final uri = Uri.parse('$serverUrl$path');
    final req =
        method == 'POST' ? await client.postUrl(uri) : await client.getUrl(uri);
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
    }
    final res = await req.close().timeout(Duration(seconds: seconds));
    final text = await res
        .transform(utf8.decoder)
        .join()
        .timeout(Duration(seconds: seconds));
    return jsonDecode(text) as Map<String, dynamic>;
  } catch (e) {
    debugPrint('Server call failed: $e');
    return null;
  } finally {
    client.close();
  }
}

// -------------------------------------------------------------
// V12 - NOTICES (saved on the phone, so old ones show offline)
// -------------------------------------------------------------
List<Map<String, dynamic>> noticeCache = [];
Set<String> readNoticeIds = {};

Future<void> loadNoticeCache() async {
  try {
    final t = await Store.read('noticeCache');
    if (t != null) {
      noticeCache = [
        for (final n in jsonDecode(t) as List)
          Map<String, dynamic>.from(n as Map)
      ];
    }
    final r = await Store.read('readNotices');
    if (r != null) {
      readNoticeIds = {for (final x in jsonDecode(r) as List) '$x'};
    }
    serverNotices = [for (final n in noticeCache) noticeText(n)];
  } catch (e) {
    debugPrint('Notice cache load failed: $e');
  }
}

String noticeText(Map<String, dynamic> n) {
  final t = '${n['text'] ?? ''}'.trim();
  return t.isEmpty ? '📷 ছবির Notice' : t;
}

int unreadCount() =>
    noticeCache.where((n) => !readNoticeIds.contains('${n['id']}')).length;

Future<void> markAllRead() async {
  for (final n in noticeCache) {
    readNoticeIds.add('${n['id']}');
  }
  // keep only ids that still exist, so the list never grows forever
  final live = {for (final n in noticeCache) '${n['id']}'};
  readNoticeIds = readNoticeIds.intersection(live);
  await Store.write('readNotices', jsonEncode(readNoticeIds.toList()));
}

// Latest notices for this phone (null = no internet / server problem).
Future<List<Map<String, dynamic>>?> fetchNotices() async {
  final id = await deviceId();
  final r = await serverCall(
      'POST', '/api/notices', {'code': licenseCode, 'deviceId': id});
  if (r == null || r['notices'] is! List) return null;
  final out = [
    for (final n in r['notices'] as List) Map<String, dynamic>.from(n as Map)
  ];
  noticeCache = out;
  serverNotices = [for (final n in out) noticeText(n)];
  await Store.write('noticeCache', jsonEncode(out));
  final live = {for (final n in out) '${n['id']}'};
  readNoticeIds = readNoticeIds.intersection(live);
  await Store.write('readNotices', jsonEncode(readNoticeIds.toList()));
  return out;
}

Future<void> showNewNotice(BuildContext context) async {
  await loadNoticeCache();
  final list = await fetchNotices();
  if (list == null || list.isEmpty) return;
  final fresh =
      list.where((n) => !readNoticeIds.contains('${n['id']}')).toList();
  if (fresh.isEmpty) return;
  final latest = fresh.first;
  final seen = await Store.read('seenNotice');
  if (seen == '${latest['id']}') return;
  if (!context.mounted) return;
  final open = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('📢 নতুন নোটিশ'),
      content: Text(
          '${noticeText(latest)}${(latest['img'] == true) ? '\n\n(ছবি আছে, দেখুন চাপুন)' : ''}'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('পরে')),
        TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('দেখুন')),
      ],
    ),
  );
  await Store.write('seenNotice', '${latest['id']}');
  if (open == true && context.mounted) {
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => const NoticeListPage()));
  }
}

// Picture of a notice. Saved in a folder, so it shows offline next time.
Future<File?> noticeImageFile(String id, {bool download = true}) async {
  try {
    final safe = id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    if (safe.isEmpty) return null;
    final dir = Directory('${Directory.systemTemp.path}/rsnotice');
    if (!await dir.exists()) await dir.create(recursive: true);
    final file = File('${dir.path}/$safe.img');
    if (await file.exists() && await file.length() > 0) return file;
    if (!download || serverUrl.isEmpty) return null;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.getUrl(Uri.parse('$serverUrl/api/notice/img/$safe'));
      final res = await req.close().timeout(const Duration(seconds: 40));
      if (res.statusCode != 200) return null;
      final bytes = <int>[];
      await for (final part in res.timeout(const Duration(seconds: 40))) {
        bytes.addAll(part);
        if (bytes.length > 1500000) return null;
      }
      if (bytes.isEmpty) return null;
      await file.writeAsBytes(bytes);
      return file;
    } finally {
      client.close();
    }
  } catch (e) {
    debugPrint('Notice image failed: $e');
    return null;
  }
}

class NoticeImage extends StatefulWidget {
  final String id;
  const NoticeImage(this.id, {super.key});
  @override
  State<NoticeImage> createState() => _NoticeImageState();
}

class _NoticeImageState extends State<NoticeImage> {
  File? file;
  bool done = false;

  @override
  void initState() {
    super.initState();
    noticeImageFile(widget.id).then((f) {
      if (mounted) setState(() {
        file = f;
        done = true;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!done) {
      return const Padding(
          padding: EdgeInsets.all(18),
          child: Center(child: CircularProgressIndicator()));
    }
    if (file == null) {
      return infoBox('📷 ছবিটা এখন আনা গেল না। Internet চালু করে আবার খুলুন।',
          const Color(0xFF455A64));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.file(file!,
          fit: BoxFit.contain,
          errorBuilder: (c, e, st) =>
              infoBox('📷 ছবি খোলা গেল না', const Color(0xFF455A64))),
    );
  }
}

class NoticeListPage extends StatefulWidget {
  const NoticeListPage({super.key});
  @override
  State<NoticeListPage> createState() => _NoticeListPageState();
}

class _NoticeListPageState extends State<NoticeListPage> {
  Set<String> wasNew = {};
  bool loading = true;
  bool offline = false;

  @override
  void initState() {
    super.initState();
    start();
  }

  Future<void> start() async {
    await loadNoticeCache();
    wasNew = {
      for (final n in noticeCache)
        if (!readNoticeIds.contains('${n['id']}')) '${n['id']}'
    };
    await markAllRead();
    if (mounted) setState(() {});
    final fresh = await fetchNotices();
    if (fresh != null) {
      for (final n in fresh) {
        if (!readNoticeIds.contains('${n['id']}')) wasNew.add('${n['id']}');
      }
      await markAllRead();
    }
    if (mounted) {
      setState(() {
        loading = false;
        offline = fresh == null;
      });
    }
  }

  String when(dynamic at) {
    final ms = at is num ? at.toInt() : int.tryParse('$at') ?? 0;
    if (ms <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.day}/${d.month}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('নোটিশ'), backgroundColor: const Color(0xFFC62828)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          if (offline)
            infoBox('Internet নাই। আগের Notice গুলো দেখাচ্ছে। Online হলে নতুন Notice আসবে।',
                const Color(0xFF5A4300)),
          if (loading && noticeCache.isEmpty)
            const Center(child: CircularProgressIndicator()),
          if (!loading && noticeCache.isEmpty)
            infoBox('এখন কোনো Notice নেই।', const Color(0xFF37474F)),
          for (final n in noticeCache) ...[
            Card(
              color: const Color(0xFF263859),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        if (wasNew.contains('${n['id']}'))
                          Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                                color: const Color(0xFFC62828),
                                borderRadius: BorderRadius.circular(8)),
                            child: const Text('নতুন',
                                style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        Expanded(
                            child: Text(
                                '${n['personal'] == true ? 'শুধু আপনার জন্য • ' : 'সবার জন্য • '}${when(n['at'])}',
                                style: const TextStyle(
                                    fontSize: 14, color: Colors.white70))),
                      ]),
                      const SizedBox(height: 8),
                      if ('${n['text'] ?? ''}'.trim().isNotEmpty)
                        Text('${n['text']}',
                            style: const TextStyle(fontSize: 18, height: 1.4)),
                      if (n['img'] == true) ...[
                        const SizedBox(height: 10),
                        NoticeImage('${n['id']}'),
                      ],
                    ]),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

// Opens a web link (YouTube, WhatsApp). If it cannot open, copies it.
Future<void> openLink(BuildContext context, String url) async {
  try {
    final ok =
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (ok) return;
  } catch (e) {
    debugPrint('Open link failed: $e');
  }
  await Clipboard.setData(ClipboardData(text: url));
  if (context.mounted) {
    showMessage(context, 'Link খোলা যায়নি। Copy হয়েছে, Browser এ Paste করুন।');
  }
}

void wifiInfo(BuildContext context) {
  showDialog(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('WiFi Connect'),
      content: const Text(
          'এই App এখন শুধু Bluetooth (ELM327 Classic) Adapter চালায়। WiFi Adapter পরের version এ আসবে।'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c), child: const Text('ঠিক আছে')),
      ],
    ),
  );
}

// Decides: Unlock screen or the app.
class GateRoot extends StatefulWidget {
  const GateRoot({super.key});
  @override
  State<GateRoot> createState() => _GateRootState();
}

class _GateRootState extends State<GateRoot> with WidgetsBindingObserver {
  bool loading = true;
  bool unlocked = false;
  String message = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && unlocked) recheck();
  }

  Future<void> start() async {
    try {
      licenseCode = await Store.read('license') ?? '';
      licenseDate = await Store.read('licenseAt') ?? '';
    } catch (e) {
      debugPrint('License read failed: $e');
    }
    if (!mounted) return;
    setState(() {
      unlocked = licenseCode.isNotEmpty;
      loading = false;
    });
    if (unlocked) recheck();
  }

  // If the admin closed this code, this phone locks too (when online).
  Future<void> recheck() async {
    if (licenseCode.isEmpty) return;
    final r = await serverCall('POST', '/api/check',
        {'code': licenseCode, 'deviceId': await deviceId()}, 25);
    if (r == null || r['revoked'] != true || !mounted) return;
    await Store.remove('license');
    await Store.remove('licenseAt');
    licenseCode = '';
    licenseDate = '';
    navKey.currentState?.popUntil((route) => route.isFirst);
    if (!mounted) return;
    setState(() {
      unlocked = false;
      message = 'এই Code বন্ধ করা হয়েছে। Admin কে ফোন করেন।';
    });
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (unlocked) return const MainShell();
    return UnlockPage(
      message: message,
      onUnlocked: () => setState(() {
        unlocked = true;
        message = '';
      }),
    );
  }
}

class UnlockPage extends StatefulWidget {
  final String message;
  final VoidCallback onUnlocked;
  const UnlockPage({this.message = '', required this.onUnlocked, super.key});
  @override
  State<UnlockPage> createState() => _UnlockPageState();
}

class _UnlockPageState extends State<UnlockPage> {
  final box = TextEditingController();
  bool busy = false;
  late String error = widget.message;
  int fails = 0;
  DateTime? lockUntil;
  Timer? ticker;

  @override
  void initState() {
    super.initState();
    loadLock();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (lockUntil != null && !lockUntil!.isAfter(DateTime.now())) {
        lockUntil = null;
        fails = 0;
        Store.write('fails', '0');
        Store.remove('lockUntil');
        error = '';
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    ticker?.cancel();
    box.dispose();
    super.dispose();
  }

  Future<void> loadLock() async {
    try {
      fails = int.tryParse(await Store.read('fails') ?? '0') ?? 0;
      final ms = int.tryParse(await Store.read('lockUntil') ?? '');
      if (ms != null) {
        final t = DateTime.fromMillisecondsSinceEpoch(ms);
        if (t.isAfter(DateTime.now())) lockUntil = t;
      }
    } catch (e) {
      debugPrint('Lock read failed: $e');
    }
    if (mounted) setState(() {});
  }

  Future<void> lockFor(Duration d) async {
    lockUntil = DateTime.now().add(d);
    fails = 0;
    await Store.write('lockUntil', '${lockUntil!.millisecondsSinceEpoch}');
    await Store.write('fails', '0');
  }

  static const lockText =
      'ভুল Code, 10 মিনিট পর আবার চেষ্টা করেন, Admin কে ফোন করেন';

  Future<void> unlock() async {
    if (lockUntil != null) return;
    final code = box.text.trim();
    if (code.isEmpty) {
      setState(() => error = 'আগে Code লিখুন');
      return;
    }
    if (serverUrl.isEmpty) {
      setState(() => error = 'Server ঠিক করা হয়নি। Admin কে জানান।');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    final id = await deviceId();
    final r =
        await serverCall('POST', '/api/activate', {'code': code, 'deviceId': id}, 70);
    if (!mounted) return;
    if (r == null) {
      setState(() {
        busy = false;
        error =
            'Internet নেই বা Server পাওয়া যায়নি। Internet চালু করে আবার চেষ্টা করুন।';
      });
      return;
    }
    if (r['ok'] == true) {
      final now = DateTime.now();
      licenseCode = '${r['code'] ?? code.toUpperCase()}';
      licenseDate = dateText(now);
      await Store.write('license', licenseCode);
      await Store.write('licenseAt', licenseDate);
      await Store.write('fails', '0');
      await Store.remove('lockUntil');
      widget.onUnlocked();
      return;
    }
    final reason = '${r['reason']}';
    var text = 'Code ঠিক হয়নি। আবার চেষ্টা করুন।';
    if (reason == 'expired') {
      text = 'Code এর মেয়াদ শেষ। আবার কিনতে হবে। Admin কে ফোন করেন।';
    } else if (reason == 'revoked') {
      text = 'এই Code বন্ধ করা হয়েছে। Admin কে ফোন করেন।';
    } else if (reason == 'locked') {
      final secs = (r['waitSeconds'] as num?)?.toInt() ?? 600;
      await lockFor(Duration(seconds: secs));
      text = lockText;
    } else if (reason == 'wrong' || reason == 'used') {
      fails += 1;
      await Store.write('fails', '$fails');
      if (fails >= 3) {
        await lockFor(const Duration(minutes: 10));
        text = lockText;
      } else if (reason == 'used') {
        text = 'এই Code আগে ব্যবহার হইছে। Admin কে ফোন করেন। ($fails/3)';
      } else {
        text = 'ভুল Code। আবার চেষ্টা করুন। ($fails/3)';
      }
    }
    setState(() {
      busy = false;
      error = text;
    });
  }

  @override
  Widget build(BuildContext context) {
    final locked = lockUntil != null;
    var left = '';
    if (locked) {
      final s = lockUntil!.difference(DateTime.now()).inSeconds.clamp(0, 99999);
      left =
          '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
    }
    return Scaffold(
      body: Container(
        decoration: blueBackground,
        child: SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            const AppLogo(),
            const SizedBox(height: 6),
            const Text('RS Auto Scan',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    shadows: [Shadow(color: Colors.black54, blurRadius: 10)])),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                  color: const Color(0x33000000),
                  borderRadius: BorderRadius.circular(20)),
              child: Column(children: const [
                Text('আসসালামু আলাইকুম!',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                SizedBox(height: 6),
                Text('কেমন আছেন আপনি?',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 19)),
                SizedBox(height: 6),
                Text('RS Auto Scan এ আপনাকে স্বাগতম! ❤️',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
              ]),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: const Color(0xFF0B3A82),
                  border: Border.all(color: kYellow, width: 2),
                  borderRadius: BorderRadius.circular(20)),
              child: Column(children: const [
                Text('Apps এর দাম - 2000 টাকা মাত্র',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold, color: kYellow)),
                SizedBox(height: 6),
                Text('Apps + Bluetooth এর দাম - 4000 টাকা মাত্র',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold, color: kYellow)),
                SizedBox(height: 8),
                Text('একবার কিনলেই হবে, মাসে মাসে টাকা না।',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 17)),
              ]),
            ),
            const SizedBox(height: 16),
            const Text('নিচে আপনার Activation Code টা লিখুন',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: Colors.white70)),
            const SizedBox(height: 8),
            TextField(
              controller: box,
              enabled: !locked && !busy,
              textCapitalization: TextCapitalization.characters,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 26, letterSpacing: 2),
              decoration: const InputDecoration(
                  filled: true,
                  fillColor: Color(0x33000000),
                  hintText: 'Code লিখুন',
                  border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            if (busy)
              Column(children: const [
                CircularProgressIndicator(),
                SizedBox(height: 10),
                Text('Server এ দেখা হচ্ছে... প্রথমবার ১ মিনিট লাগতে পারে।',
                    textAlign: TextAlign.center),
              ])
            else
              SizedBox(
                height: 78,
                child: BigButton('Unlock', Icons.lock_open,
                    locked ? Colors.grey : const Color(0xFF2E7D32),
                    locked ? null : unlock),
              ),
            if (locked)
              infoBox('$lockText\nবাকি: $left', const Color(0xFF8B0000))
            else if (error.isNotEmpty)
              infoBox(error, const Color(0xFF8B0000)),
            const SizedBox(height: 10),
            const Text(
                '3 দিনের ভিতরে Code ব্যবহার করেন।\n3 দিনের ভিতরে ব্যবহার না করলে Code নষ্ট হয়ে যাবে।\nআবার Code নিতে হইলে 200 টাকা জরিমানা দিতে হবে।\nCode না থাকলে Admin কে ফোন করেন।',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.white70, height: 1.5)),
            const SizedBox(height: 4),
            const Text('Admin WhatsApp: $adminPhone',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.white70)),
            const SizedBox(height: 22),
            const Text('RS Auto Scan - গাড়ির ডাক্তার',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.white54)),
          ]),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// CONNECT SCREEN PHOTO (JPEG, saved as text)
// -------------------------------------------------------------
final connectBg = base64Decode(connectBgText.replaceAll(RegExp(r'\s'), ''));

const String connectBgText = '''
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
2c5U/SqW01200UXKLtAyjGaqSs3uk9tUlxHqUOw+MqDI+oore6HpGuw99CU3t0liIz9a84srqSzk3R4IPxKwyDR7T54J5A+nTtp1
5/CDmN/pXUw5faR0y3fp97fscjP03spa8e339f3KesdldQ00s6p38A+2g5HzFACMGvSrftJNZstvr1vszws6DKtTtR7O6XrcRuLJ
0SVud8Z4PzFLydJGW+PZ+gzH104Usy29V9/foeZ0lFtW0G+0pz7REWj8JF5B/pQvFc6eOUHUkdOGSORaou0NrqWuoKDErqWuqEEr
qWkqEOpa6uqEOrqWuoijqcKQCnCiRTHp1onpv/KY/nQxOtE9N/5TH/eFa8HmRnzeUP8AaAYhi+VBYT7w+dG+0f7mL5UDg+MfOtef
+sZ8f9M1fbf/AJisfp+VeeP1r0Ptr/zHZfT8q89kHNK6zlffcnQu8ZHSU6kxXOZ0BKTFOrqosbXU7FdVUSxuKs2/Sq9WbfpRR5Bl
wT04U2lFOQtla+6rUMPxVNe/ZqKH4qW/OGvKF7H41r1/tR/0BtvkteQWPxrXr3aj/oBbf3Vrp4//AB/E4/U+f79UeR3XxGqT1duf
iNUm60Gbk24+CM0wipDTayMehh4Gaj71DUj/AAmqVKnLSNirLW5D412EPjVbBpcUGv3BafeWO5VujVKlr6k1Xt+JVoj3mOlaMUYS
3aE5JSjsjV9nZ9CtNOX22JO/HUkcmiE3a7SbZSLa1LY8lrCbyfGopv3Zrc+oqOyOf+UjOdyb3NZP29mORb2yIPDJoXc9sNVnPEwj
H9kVmDSZNZH1mQ1x6LCuwVn1e+nJ726lb/WxVRpmY5Ykn1Oaq7jXbjSnnlLlmiOKMeETmQ00uai3V2aW8jYekfuqQn9nUGamb9zU
i7spoh3U4GoqkVSfClpsNoXNdmnCNj4VItux6mjSkwG0iGuq0LZfE1IsMQ9aNYpMF5EiiKesbt0U1eAjXoopwkA6AUxYl3YDyvsi
qlrK32asJYSHqQKk78+FIZmPjToxxrkW55GKNPT7b0RsrW3S3kBOeKGd4x8atW7kQtzWnBLHGeyEZVNx3ZWaOJHOFBqTvUA4UCq7
sdxota6MwcvqMiQxKm8oJBvYYzgDw+tIUnb0obpvkpRs80gjhQu56KoyatW2laldkCG1fk4y/uD8cVLJrTQSvFpkZto8bUOwBsf3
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
acp7oNVC/dye43Ncjgsd/OaVSsPRvfYtQKGy0h4qV5YG4XOaqp75IzhaaRsb3eRTU29ytNsvQN7uKJWN13WI5D7oOVPl/hQqA7lB
xVit0fFCmApOErRqGXu8Oh90jINV7u+xCQTzihFlqb2pMUoMkB8PFflRFha3Me+NiQfIZxXPy9NTtHUxdTqjRk7+QyXBbwqunWjO
tpZwWwjg96YuNx8h5UKiTgZ8amlx2EyduxVBJAFPc5OB0HSnthF46mkRMnJqwRUXFPbgU5VpjtVkI2NR8k4FOILGpETFCWIseOtd
NIEXA+I09mCLk1Cq7jvbrVkIguOvU1MBhaaeZPlT84ODVJELehadJqeuQ20YO1eXYfZHia9u0qzS2tY4oxtSNQFHpWO/R7pJtbAX
Uqftrk7+fBfAfzrezOI4fdHXyrDmya3XZHV6bF7OF92UdSuMIVU5NDBp6SrGzvhzzmprgjfycsxqlquoraWkkh5ESZ69T0A++lY0
20kaJtRi5PsYftuAvbC7eJsh9jPjwYqM/jQq1uUhmYyLu3DFNvZ2lmeWV98shLMx8TVLvCRk9RXYjkcGnE8vJLLb7MLPdiRBEFwA
etVRctiQAfCahifMqHwNOiALT/OlzzzbtsWscYoZ3zuSoXrXU12aIe7gtXUWqT7jVF9h12oWX9ixMWeBVZ5G35xjFIVlQ7mzVhZI
pAoYc55rPRfHvGyyBdp3EsRzmnJMAAMck9a64jSSVu7Hu9M1ZsrHa6PMMqeMUFIBuKjuVtxeUsScZopBcImNo2geFOfSJFRivAA3
CqKzLAfh3NUi2uBUqyKkHBPK0W6GI486Um8WIs8W9SPCksL1ZVeNfdcpwCPGqUHaCe3l2ypkDgqa1wnLsIWJvhCm9PdMkoIcHg1B
7UfOiN/NbalatNZxjeq5dfEVnt5rfi6mVDIY4vsEPaj50vtR86Hb67fTvzMvUP2KCPtR8672o+dDt9dvqfmZepPYoIe0t50ntTed
Ud9JvqfmJepPZIv+0nzrvaW86o767dU/MS9SeyRf9qbzrvaW86obq7dU/MS9SeyRf9pbzrvaT51Q3Uu+r/MS9SeyRe9pPnXe0t51
R3126p+Yl6leyRd9obzrvaD51S3Uu6p+Yl6k9mi77Q3nXe0HzqkGrWdm+xOoaysc87pY2kg3LJKMs481XqR68Cp7eXqT2aAHft50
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
jhCoMAck/kgq6Yn0xJmkXa1tpskg5B951IH4uKY3UWD3MLakrJgAY8yasNgsaq25YtgED6VaJ97PpXNNZq+xhSSW9tZEDJNAu5T4
gEg/71H5f1D2etUNypnuETcIdoOAPHHgPU/dWQ7P3s1nemS3AMzW0qoGGQWC7h/u0ITWJZUuPaMPLPku7dWzT1kUYpC3Bt2XO0na
a91raS3d2Zb3YlPiPPzNGexGim81VJmRHe22EOsgIAc7RkeYz/xisRFGrzKATtHJr1HsPbx2kFmZSVVna+mI4/ZxA7Afmcn7qDG3
J6mXNJKkXOy80dv+k26kuWtLaDvbi0Vt43XLtISoIzyR54HGKyHb2GbTbybTYAkFhFN30EaJt3788nzI5X6Vn21GefWpb92/bmYz
Bh4Hdu/OtV+kFGvNPtr8s0jCViXY592T3wPkDkCqq4tovukBey+vtp8j210vf6dce7PA3I543Aef51q5uxVvO1h+opUSKRmY3G4k
lSM9PHpXmcKsZQFIB8zWv7FdqG0u/jt7pt1oz85PwHpkVeKaa0yKnFrdBDVtLn0i2ZLhkczsFVkPgvvHj57ayrEBJGkOFJ+/xx+F
bTt3cRvqXdwSrLHDEMMp4Jfn8tv31in1Gex2dz3ZLgl1kjVwR4cEGjyOKlfYqKdUWezqpPr1u8ue6tj7RKSOip734kAfWtPDqSzT
hNN09pZ5STk9fU+f5Vk07RNFFKsOm2UTzEd4yIwDAdBtzjGefu8qqXGt6lcrse6dI+myL3Fx8lxV4+pWNOt2DLE5Ho192i1yT9jq
erR6fBCm0AMM8DwAO4mgUna609jFraWdxKCQ8j3M/MjDxbHJ+WQBWHY85qaNioz6VX5iTdLZE9kkt9wtc9p75yVt0t7QYI/YQgNj
+8cn8aHG5nu33XU0kx/7Ri351TJ5qSNguaQpuUrkxrikth54puaYWzSZqai6JlPNENPP7dRihSsR0q1bSSlgAzEeVb+jyKORCssL
iz1zS0J02EnPw1ku1ZxdNkcCn6SLl7de5imJA+wW/lQrWba+e6cyF1/vvn8K9HKDipSW99jznS9OsfUtuQAmPvHmoSauPbbfiYk+
NNCKvgPqK81lhLVuejU1WxVGfI0u0nwNWGPoKTNZ3FBaiFYmz5VehgDIP2gz5VAASeAauw28jKOCKfgSvixWSTopTwBXPNQhAD0z
RKS2Cv8AtG+6ujSNfDPzoZQTkWpuiCOPK+6tOitWY88UTi2BeAPupjMoOCBT/ZqkxOttsZDZDqMtjyFaHS4XMB2RYx6UHi3lNyht
gOMjoK0+iXESWzGSVV+ddbpEoRbSOb105KG24N1GKTGWQjHjis9IryS56eWa1muXsEtswgkDtnadtZfYd2W4HXB8aT1716UN6BvR
clREVK9RzT0O0Z2808Id2WcU0lCTkmuM40zqp2NLnHwirFnbmWQZA5qEKCwHX51o9Fs5JI5pYoe8FvGZWXzAoscNUtypOkPkhj09
4IZlKl9rFehIP8qPaFBYzwX4lt8/50kEJVjkZ3eP0FC+3jSXV3pOojaouLOMnjAyvBq7oP8AzT3zyYIvRKWP9lWNbYq9qMzfco6/
p4gu5o4XMsSOVDEc5HWs8xdDg+FHrS4EguEnbczsWznxNCb/AGCbAAFXpp2i7tURJI/GVyD64pyydQVA+tRhTgdOfWmEc9M07S0r
FWrLYZT1A++ngrxgmqajjgHPzqZMjHNHFEZKSd3Ck1NGz54QLUKvg9enpUyTCtuJJCJsJWAkMq4wDnxNerWSTGyhzOAdg6c15RYz
J3q8+PhXotpe24tI+7mYHaBhuMfU1k/EouWmhEJKM22ZbtTbD9Yys77mJzuz1rNPCvlR3X5A95IwZSCfBs0DcZ6mt/Tp+ySYMHe5
H3SE/wCFO7hD7pPB4NN+TgUksoSNnYjCgk/Sqnp7mlWYq4Q280kbfEjFarks1WJZd8xln5MjEn50veQeBrxsqt0dtXW5FDEWOWpx
XdNx0BqZ3CRbgeD0qKzdGnKOcbhgHyNUlvRYW0Fi19dAfwr+FHu7fz/CgXZ2Fo7+438e7jn51pRIgGMA16Dov6Kv3nNz+cr93Jjx
+6opYXeJ18GUj8KukhlwCR8qjCc8ljWyr2EXRhA3OD1HFcDhqlvIDFcSKAQVcj8agVveFeTkqdM7C3Vk2cCkPAJJwDTmwEzioQT8
R+lUWE7UbXgmHwggH0o/sBOAwFZK1uDC/vcxuPeH861Xd7lBGeeetdr8NepSXwMPVKmibuQftj76XuMcbs/WmCEjzHzp4jYDhq7a
ivQwN+8geEL9qo+7J4DGrMiyHgDI9KrvuC5K8dOKx5opPgbBsTZ5sa6o+D4V1YmPL0aDOOc/OtFoMOLqFiT1BwBk0BWJA3vEj5Vp
ezq4vIDCC5Dcj/GutPw4WcjqOKZutRcNpjgxyn3fFCK8s1QlpmwuCD4nFet6gZJNPcFByvQtXluqRbJ2yQDmsH4a1UkDkjWVfABM
rj08+tIoYD4uPuqSYtn5+ZqMDOOTmtM9pbG2KtbkybSAMn6mrEUaZG6TPyFVVTxwanQy/ZTj5U/G33FzSLivAo4yfXFNlkVgVVTn
1qJROce4B865xKePvpxn0xvkp6pYJqFttbCyL8Dnw9PlWRlhuLG42sHjdfI4yPQ1txGwOWRvvrp7aK5iMU8SuvkfD5Vg6ro1nepb
SNuDO8K08oxg1K/C7BeSt/DvbcD6c1Ysu0Oo2E63No6LIoIz3YB5GD0xV287NHlrWYAH7Mn9aBXdvPZyYnCgnxDA5+6uNlh1OBeK
0v0N+OeHL5asvp2jmDZaIjz2SsM/eTU69oIJG/bwyY9QjfkFrPNhjkcHyptZ/wA71C/3Dvy+J/7TULqulvy8af68TA/gzUSnvtDu
bSMM8bGOPaFWUoRyTj3kAPXzrC11Nj+I5VzTBfSwfBr/AGTTJ1VoZZV3Z4Dxv+T5/CrmlWctlO7218yo6EN3sEgBHXGQD/xkeNYS
prYSNJiOYREfaL7aZHrtUlUNwZdNt5tjR3dpJDcH2W9iMbDOxpcbT/D72M4qxpmjatqTsLaBbgL1KbWwevhUenSw26bp7ye4kI+2
xKj5Cr8Wsrbvut5Qjc9FA6jBrqwwJx1ydP0swzyTT0xV++iBrTWLR9q20yNnwVgaWLV9chbAurxMeAlfj8asRa9JFOswkJZTnG9g
D9ARU6domduRIST171j+eab7BN7OwFOdboOjtPqAa3nXU7tIpeJEDhjGfEYPUeNEL7XJY4lki1+O6H2lltQSB58rQ7T7i0uof85i
mZjyTujI+4pUGopplqN6o7eYaKM/lij9jjctLjx7l/Bj9vJy0qbv5lDVe1c4utk9tp06hRtLWaHj6YqTQe0kjXcgsrDSo7tkxGRD
tLc5K8nGSBx60K1K/wBEuoYYzDLBJGTudYAQw8B8fhQ8W+iycjUzER4vA/8ALNYMqgpNKq9Dq49elXya3Udf1nUoCl9ezM4ch7X9
0rr6Yxk+n51Hc6roj6NFb+x3FjeRHaXjbexXr9rpyTwCKBiXMJVO01s6rjakwk5+9KsLdW8kYhvbrSp1HG5Lgoy/LI/Dis03jWyd
DYqfdF9v1dd6Xal7udEgd1EksBIdjzzgnnGB9KJtedlhcQSrchdkaqyezOA7AYJOMeNCNIiSw1TvbO/hvrdVLyW8LCRnGDgFRnPP
jjiq0J0vVrxYVtpLS6kbavce8hb1Q9PofpQqTrZlv3hy91yweQpFrM8EZwRFBZbQR1H2ufrQOO80y35S/wBRY9PdiRfzY1NrPZW5
slinkurZMqFAeQLuwOCM84OKCR6NcEf8psf/APaT+tC3MtUbK217S49Ngs4bO77yVt/tAmRJDyRgkL0yKr3Grht9uNKubiNMMzSX
krAcZ8MedQw9mbyJ9NZrmwUouZAb2MHliRxnyI++h15oeoPLIkl9ZKoY5QXiAA/LdR/7dgb3D+pXixSWfdaRYh1tY3XcrNtyM9C2
D161QFxqKRNJa21hEXbBVIIgfnyKvy6edQ0AytcwNJDGLeQC4jOCQMMG3Y6qfdPgTis0vZm4+1eWg+dzH/8AlRSe1FIPaXc6/Pcv
E1w6gQyMBFIqYIU4+HHjioryK7n0S0e6v2hmEkqMt1Iw3c5HX+fnQuDs/wBxcq819ZtEPjUXcYLL4j4qKavbX1tZvp6zwztcMXcy
MmY1JBUctycePl0qoukWwBb3V3Y38EzoW7twwDcoxHI5HBFG7jU7KXSJY109YZZHEzy94TgnI2qD0GKtv2dEOj2L6deZ1PaWlt4d
mGyftEvjgeQrO60kkUYhl7lJ2ILqsqkADOOhOOvT0oNTSbYVLgJFT+qvYN6yPIi3FvsGS2c5Q+vU/PPnQmJIxIonkaNDnLBckfSi
eidw1hcW97cq0EC97HPGrZgY+AOOQx8PMZ86sa9qelXaDDyTzLEiibuNrlxjcWORuB56jPrVe9llAW1of3eown0dGQ/lippey2o6
jZC6sBDcCNirRpKpYdOfr9/FCUa3YjbHK7Z8WA/ACjiW1/p/sN1pxt4p7ourlWLNFjBO/JIHBB+tRboHhg++srmLS7C1SGQtIzyM
ApJGMIM/VWqfXba4sezesXFxBJCLiaK2jLLjK5LH8IxRFe0d9e9pBGou72wiAh22+VMhHDPheDkkn7qznbTuLF10K0uO/MMjTXUg
8ZDwq/6q9fVmoMsksb94WOLcjMwgB+T+NTlyVB8M1Wg2jDNj61YYgk48aw9jSELG4aB4rlRk28iyY8wDyPuyKo6rANO1a4twqtGj
5jb+JDyp+4ipLSTEgB+FutX7y0XULCJ3fZLZAQyNjOYif2bfTlf9mipyWxXBW0W0bVdQgt0ATvGwWPRVHLMfQAE/SvQNRdbHsPqe
oxjZ7XiztAeqxDg/gPzoFpVhJpWnEBVa91BvZ7cKc/s8jcwP9o4HyBq/+le5WzsNK0SI+7bx5bHicYz9+T9aavBBtgPxOjzy3ZDc
qB0xg+tbacm90OGxPJn00yJ6vGx/kKwtmpa5WtpA4t7bs1ds2FS4mgf5Fgf/ANagxO07CnyVey1tFpuk3Wu3yBkUbYVYfEc8D6sA
PkGrRWdha23Z6C01BI2urpmvL2R0BMakZOPIhfxNCtUmMmrCK4jWKw0+QiOLGFkdeAcfwjj8fM1LqU8nc7ZifaLoLLMD1SPqi/Nj
hj6BfOmKKigbsB6nKZJOFCGRt2wH4c9F+gwPpQC+k7y6bByF90fSid1PhpJW52DA+ZoJWfI+wyKOrq4CuxS6DOzUufdqNcZ5qfcM
YAo4gyIACT0p4XA5FORST0qVoTjk4q1EpyIcJ40oEfrT+5HiaURgeFWkVYsax55olZvbKwLKc+YHNUEjYnhavWlozsOqnPWup0Um
pqkZs1Vuzf6HqsK2QiMhAA6FSKB69PC0zMJVOTVzStPfugWlCjHQc1V1OwQuT8R9eleg0pNuPLPO4o4odQ2mZW4dWbCkGolgkeis
luqHCqKjMRB4Ned6iL1Oz0OOSa2Ka2WPjapFhjXjaTUwyM+NOBIHWstIaMUKp4GPpVlJQF6j7qYi7urcU9oI8cc07Ha4Fzp8jXVH
5LDNRC0UuPf69cCnmPBOBSANnrio93uiLZbE4iWNQAy/OqrkmTAxUwUHOTXLbMWzH4+tGrfALSRYghnMBKDAAz1qo3fmTDhzzk0c
0uF445MnquOlUwZopyEcqGOMA9RXXWO4RdsxKTUpIpSIw4Kt18aZtfIJUAelaWDTr+Z03rDHG6Fw0wUAqPxqgsKLMySkPhvsdD9a
XmwqUtmMx5KQHKtn3s5+dICM45FH/Zg0YaKJY8tsycmhM9sY5WEp5U4OK52fp3j3NWPIpDLVFaQAkEfOtLpV/wDq7V4QhBUJhx55
8D9KC2EKPcRqm47iBir2qWstpqz74WVg3HyocS0qy5u9jQ9rEWTsxp7xYxbzvED/AGTyKGymS37IBgRl5COD5gf41fnnF32NmR9q
7ZU25PVvH8DQ3XYxHYW1nC+7Z7zgeZFaqq2IW9IGWLhrhMqTnrgVNrsIW66bAcEA9asadB3EQcgBvWma4zM8TuRgrxVxh4dy2ytH
Z5K5BORkYqrLAyyEAEYPia0NpJG3s5KcbcdOtB9ThMV/KmNpDdK6OaEdGyOdhzSlk0sp8r9rPypd8gzgmngYHLCuB3HHJ8qxJUbh
oZyBk1JEctz1pwUcZ4qVFQnrzWvGrEyLtmvvqVHHpW0t5p/ZUBX3cdW/wrGWhCuMc+laa3lk9mA2sVx6UzqY2kYcnIH1cn2hjkE+
maDM7Z60X1NCXzjGfOhMgwecU5bY0NxcEJds027Mk1lMi8syEDFOIBNdgr0rDklaaNkVRkTakruVh59aj/ZRnJO8+Q6VZvrl5bhg
9tHCc8gDDEetQBIwMgYP9rpXl5pKVI68W2rZG7ySnJ4HgKjwynPlVzIxwFz6GmkZBwhJ8sUFFhzs3fLJK6S/vFTg+YzWhXuyM5FZ
bQbN0na5cbV2lR6mjwbHnXe6OcliSkc/Ok57F0d3jj86euOmPxqkr/P5VMjcZ5roQkZpIC9oLQpcC4Qe7Jw3o3+IoFJDzlTjzzWu
1WeKPT5e/AYMMKo6k+FYp0eQbgxOeorhfiGOMMtx77nQ6aTcKfYmTEp2bx7v41J7Mx5PSqqwY5DEGrEXtCc95hR51z0aR6w78RkH
JOAa10MJRVUfZGKz2kSrcaogbGEG4DzI/wCPwrTqxJHHFeg/CsS0Ofqc7rJu1EkCnGKQq3p9alRMjnFSbMDwrt2c1soShuhzn51W
aPIonKh8MflVYxkHOfurNmhe47HIpCIZ5YV1XO7A/wBHn1NdWBwNOoesZH+NaTsxI0V9EpUsSc+6M0AQMT1rU9l/duYwwA58K259
sLOX1HY2WozSexSbYJM7euAB+deY6ormZi/ukmvUtTdRZPuIAx1JAry3U5l798sOp5zWH8M77Eyv/UQHlQYJ6/OoQWz7uPkKllnG
ThiflVWafAwBgHzNbskVZpjKy5HnHvAnHrnFWVliTktj0JoGbhzwGOceFNXvSc7wPnVRypbJElBy5ZoDeQgY5PyqtLf4PuoePGhw
IA5mA+VOwvhJTdbfAhYknuTPezHowX6VWmuJgNzz8eQ4psziJCxfPkPOgV3dSO55/wAKxdT1Pslvya8OHW9izd3dxJlVYgHyPJoS
0RLEknPiTTu/kHRjzXe0SnA3cD0rhZsqyu5NnUx43jVIiMZ8+KYRjxqV53bg4+6oyc+ArLLT2HK+4ldXU4KTzVKLlwENrqneHaud
p++oiMUUsbjyUmmSQzPH0J+VXkZpFyeKGVLGxBFa8OZrwsXOCe6L4O3JLjj1q1bPlhhhVOMKQM+PnRSxgjkYeB9DXb6KLlPYxZWo
x3D9i0giGGbBHhVTVZJAhBJ+tafTdAnkt1aMyEEdcDFUNd0OeCAuykepFdNZscpuKe5wcebG8pgpiSxyRUOWB4Jq5dwiFyGYZ8qq
NJGo61wuqg4zepno4O1sMOT1pGJZ95JLddx5NI838I++ojM3hxXMm4ockyUFhJ3gYhwc7gcEHzozadpdQtZBI/s1zIvR7mBZGH+t
1/Gs8XJ6mkJNK11wFpvk1V72xn1AqdR0+xuCoCqdjpgDoPdYCqLa5aE86LbD+7NKPzY0Cruap5ZMtQRsrbtmsWmNYtpUbxnGx2nJ
ePBzhSQcCq9z2htLiR5XtbuOR23NtuEI+4x1mhgAUjNTPazrkDRG+DWxdqLKPSpLHu75Q8wk37o26DGNu0D69aptrVkx5muwPW2h
P86zWa7ND7efqF7OPoaldU01iMzzfWwi/k1FNZ7Q6brEdo095de0Qxd3LKbRcycnHAbjAOPpWCPhTlJz1o11EwXiRt7PX7Cy16DU
YNSuRsVRIps87xtCsPj6ECoZLns5Ldu5vbtYWYkItnlgM8DJfyrId4wbGa4ysPKp7aRPZo1t5rujm2S3tYr1IFO4xqqLvboCWJOc
D08T50POsWX2NOlfy724/kqigIlx1UGnCYYzsH30HtZPuFoQeTXZUG23sLOIEgklWc8fNqhPa7WmhkgS5SGGUkukMCIGzjrgeg+6
hQuQFI2c445quKFzk+5ail2CUur6nOjLJqN0+Og75sfdmqX2lcnhuprgcYceHWnAA5TPDcrQchDlwjkY68ipGJIBwfmah5Khvtp4
VMrb04IwatEORtp/Gi1lcurLNGiyMqlJImPEqHqp+f4HFBc7WxVi2mMT7k4/46VcXRTR672TtYO0HaaHWIyBa2sQEUI6REDaq+hH
OfXmsH233632ru5YZoxGjFFUtyAKdoWpXmmXhv8ASJ+7kYYngblJR5MP5jmo5Ro90+68V7Sdj7/fRmRM+jrzj5in7SVMXuuAFFZm
O9S2h2yTrliwfO7j4QPPrW/7EGOXQ5RNCkrLM6pvGdhZVyR61QsE7NWdiwS5017nfkTCGaZwMdAu0DOat2/aT2KSYaLZjvptrNdX
UYGJBkF1jBIBIx1PUZxzUhUHa3I25Du0WnwaXfw3t4okuJUDw2TfaYHG9/JOAcfaPHnWY1G5kXcZZDJcSsWd26sx8TVjUbopNJc3
U7XF3Kdzu7bmY+Z/pWfmuGlYyNksfh/rQzlv7y4rYrXsuSIlOQOT86rBSamEZzwpNOEb/wAJpFWxl0QiNqeIvM1KFbOOfuqxHaOw
yQQPXirUSrKixqPDNSgeS1dSzUdSKspbxgdMmjUQWwYsTk8CpltZW65oiE29BilZfA0WkqymliPtMKmS0jFP4HwgGu5OAEbnpRJI
piiPZjaR91TRHB95wB6VCEYcnaB6mpo/ZwQTJg+lb+mtSTM2bymisLuBYB+0zgc4Gaq6jexEkDp5mmWzWqpwSSfTrVS9EJOQld+T
0x1Lk4sMUfa3uVpHDHAYH5Uzuw2eOnXmo9m4nauBSiFscY++uDmlqfB2capCtEB0YffTQpz1++pkjxwcceJqWPavGQM0jRY26K2x
88D7qkEcxXgAfOrSQzMS0Z3+meaa0U2Su1t1PjhdWKc1dFMxyA4KginKCWx3Yb5Vcjs7hjgEg+QNSi2likH8Q86BYnyFqRVksbgI
JGikVD4laSGJwMgn5mtakaewRNNl+hKihD28Uj7jkHcfteHhWn2CT2F67LmiWlrMii5u3jVm2t3Ue44+tD5LOOK8OJOAeCa2HZbT
tOe1Mk14sLpKCVb+H0rP6zGi6hIID3g3kKR4jNbYTTen0oz1u2FNMggkRu+cgLCQMGs7IkKXRBYAButaPT7W5t5YmvImWCXo5GeO
lAtQtit6yjlc8ZpieqTrcGqFkmi9kKIQMODmh2uALqMmxVYMAwOfMVfvtPa2gLTHYWRWQY6g1T1swrdxsmWBhTwxzjmkdWk4jcL3
VHdnmQalAX4AcE/StZrDW2oyx7294+IrG6cw71jGgBCMcdfCp4kumlRuVXzzXPxvSuLNElbL94sts02ngblLq44ohax2s2m3YMZE
0bBtx8B5VXGItSkaabvIwAoc887c0NkaRzdd3JJtYcAdDTboGrOvJsnbETjzqtqJZoYRkcA8k1VVWX4u8PPjU9zEXSMKMnyzimY3
qAlsi/b7u5tSCPv4Nd2igK6q5YYZgGIz5ipAVTTLVOjo548qZ2gdpbtHGQGjXP3V08l6N/RnIxt+2Xz/AHBOAPOuDE/CKTAH2hSb
WJwMn5Vzbo6w8M23k8U9ACeTnFRrG5PSpO7fP+NPxyFyRftCFYGtJBNvgAEg6dM1lrZZARnj50cgYCHDDJH9mtk1qijBlW5BfuC/
LeFCJNuTzV2/k3N9o+QxQxy2fhxzVZJaY0Owx2FLHoppNx+1TQWHQkUi280wfukZtqkkgZAA865s5G2KEm7E9otQT9YWGnyT21x7
yFHXJHToTnwrO3dpc2Ny1te2rQzpw0cqFGFfTGgWTabp0VvM+4IiqOSQoCgfSvn/ALZarNrnaOW8dnffIyxqOdsYOFAHlj+defyP
VJyOnHZJGdIhJ5VlPkDU3eLIuzeUHnSlV6MORUHdbieec0ARodAeV4HjZy8UZAViOnpRfA8ao6LsGmrtOfeO4jwPl92KvrtyMZH1
rt4Nsa3MGTzMUL4inLuPSnDb/FinB0HO7NakxLAfaCOTMLMcR4Iz4ZoDGzRud5j2+h61oO000y2kaxE9y5Ikx4+VZ2FAwwVzgZwF
zgVxes/rM3YPITvL3i/5vsDDrnrVWUTN+8Y09ooz8Kgn0pMPGPcIUeOQayMeRIZIpA0ZIPhitxo941xYRySDEnRs+YrJW9zgkOIz
xjKjkVrNOji9ij7mTePFiMZPjXZ/CLWR09qMPWVpVoOQupXoKm3xeVUoYcjGQPmcVKEC/a+6u+0rOMzplQjoOfWqjxqGyBjHiKln
D8bWB+dUZGIYhmPyzQZNojsRPjPRjXVXBPHvH766sLka6JEumz0UfjR7QHMl0veb2XPAQ4P4Vn4FyRgYFafs/tWdMKxbPRRmtk3/
AKLs53Ur0RqL62PsLgW2Mr9ogn785rzXUo3EjKFAHPSvVLx5TZMDGq8c736V5vrDBp2AIznqBmsn4fJu0xSTU1RnWB3dOKgdcnJ5
+tXpUZs+FVzHjx+6jy1ZvhdEQVemTU0MKFuhNIIif8auW0LZGfrR4Y6nwDkk4ockUYHwH/ZrniABJQgYzkiiMeFIUnk1Fq0nc2R8
245rXJpIwxyOU0l3Mlfyl5DgcDpQ9wOh+ZohKxeTmMccmoDCshAKkZOTjyrzPUPVJs9Bi2VFIhSOnvHp6CkcIowAaIexxlmKuQPD
NV5LUlvdYVikaEUSo8M0m01aNpKPI0wwSA8qaVpDshVMsAxwKIKijSpyMZBX86qup3j3NuKnZgLdl25z41u6aUcalfo/2F5G3RUE
rO6qfOp5owVcgfD1qJVy4OPGpiD3bDPxdaVCXhercuXKop0qnmpu6FcIM9DSYxaYbkiaORBAM9c44q1aXgjkXavPqapCE7CBjrUs
Nu24ZGa6/T5cimtKM84wadno+ndqLlbNI45Y42VccR5z9aEa9rV3eQssl3JIM5IzgfdQqBJVh9xRgDoTmq97HIclw2PUV33DHBOa
jucjH0+OOS0DLiYsTuA+eKqlganlRsnrUOz0ry/UzlKbs7cKS2I6SpdvpS7KwNDLIaTNTGOmmP1FDTLsjzTgDTu7Phindy/lUSZL
I8+tIaf3L56VxiOKlMloirvGl2N5U5QRQ0WOKHjinDApHzgU0E5o+AORjH3jXZp7Jk9RTSlA0w00N609fUVwWubOatbFPcdlQOVp
VZMfDUZU+NcAcVdslDzIM8CuBGOvHgfKoj1rgSOlC2XRY3End9odR50oKqdw5Q/garZNLuNSyUW2GRkYGPKmo9QLIV+XlTi4bxxV
2Si5BO8EgaNyKKw6vG2BcwiQ/wAS8Gs9vI8aQuPX6USm48FONms/W1gq8QPnyLVQutbZsrAgjHpyaCqrufcR2qZLSduu1BRe0k+A
dKQksxY7pCSx8KWKck4C1bh02Ie87l6uRwxxjCKo9aiiyNoqxJK/KocVajhb7VSl2AGCKaW6+/RpAihAPEU4Aef3VGCvixNL15Ga
sg8ohHA5pREcjBH3VGGK+NIZXJ4bFXsUTFCvVqaJFU5PIqIFj45ruftYz8qsola5xwi4FRPMzYBFLlOhPPyrjtxwKLcohLZPOasQ
bFPTPzpoCeK1PGF4BWtfTrxXYnK9ghbyRBQNhGfHwpJ3h+yoxTrSKSTiIFj5YqaewkK7piqL6mu9Jv2ZylFawdvjx0x9KjIyfdwa
vJawoCS27IPTzpEhUH3XK89AK4+SLvc6MOCubOcEbwUBGffOOKZ3JDEZLf3RRi8jktmRTsc7Bjxqul469UX6UMscYuglJtWNt17t
w5VeOm7mr15dMBuKJlgCcLio0b2mRTsFGNV00x2FvOzBVYEZwfurdjemFepmyNa1YCj1No1292u38679YB+REuT9ajaNOSzbj4DG
KTMaD4eetZZSku49JMINqVx3CqiAALgcVTizKQHPJPhUntai2faMuR1qrDO3fo7Lu97Jz1NDKe63CS2Nz2Z0OGVWa+BKtbu64Y+6
R0OBWZmkuVuUijVXPQALzWs7IX++QREFcW7p55zzWPu3K3pKg5U+NOjOVtN+n9xem2a5JLgm2jlRdgAByfDyxQq8szJE9wsYCRPt
JHPB6V1nfvOYE6MvX1rRaJF7Za6jaOoLSxFl8gRyKZ7T2S1i5wvYC9syEs9P/ZgbrVOo+dZXXpo53gkCBMQKpCrjJAxW47eQkafp
nucezKM1ir+EiIBQCVPJHPgKGPjwX98lwWl0UNIdUvRhcgqQR58VZnvD3gWMAY4qjCWjuFPr0qzDA2WkYAjPAzWC2tkaqXJZbeYY
yV90uCx+lMxJb3LK25VYeVTXUxSyWMgZLA5xUmsszx28wQglAOPHFMKKrwhhwTnzqpcAmQBT09alinJAyuOKrtPmUhgfup2JpyQu
adBTbixgPJ9481PrMYZLUnK5iHJqtvXuIlHlmrmvPizsT/2VdfJtFfM4itZo/FgkRIvOAfnS8k4AGPSoe+UcZ/ClEwPJBrlOSs7K
RLjHlUijJ681AHB5/lUyuo65puOasGUS3CvmAc+tEYUiEeG3H0zQqKRMjJaiKSR7OGxx0IrfepbGLLBkM7Rr0GD40PkKEnmrd2VP
2uKGkmSRUjRmdjgKoySfSlZ5UqG4ojWKCRSwYpuG4A8keOK9J7ESarcO113KRadKe6hty21Yov4go+JicDJ9T5UK7M9ibi6X2vWI
praFSwCOoUrhch23dV8MffxWr1ztNYaXpw/Vs0KR3cDvaXqIskBlXHuELzk1wOq6iD8Mdzp4ccuWHbye2t7dVupY4++zGm+ULvYj
4QSeprwjWToOmtdRW9rqmnalbsv+aXe2VJP7JYYIGDnrzV+/1bXO2Dzaba2L3KTGOUxEd4beQDDFHOO7U+Roxpv6PrGfVvZu0usv
c6m0XfPaQMWKoMAb5CM+Q8PSubdmvgA2vYyDU9Gt5pb4xXsq71frGAeVU+OMePNZzVOy2t6VOsEllNIzthGiQureoYcGvZdX0J7V
O80/LQKMd2OqAfmKzdx2r/US7JJe9c/DbKcsT/Ks8ckoz0ZEaJY4yjqgwLN2dvOz+h6St3xJcCV5o852PlcA+u2qvoMffUL6rf61
qst/qUjKxQpHCjYSNeu3Hj5/OpN4867vSUoHLzXqHYAPlXDGR0+tMLDPxUmfPFbExAl5BFcWckch2gjO7+E+dbn9D1kkPZ68uSI2
kluSrOvOVVRgZ8uTWe0DS11R53lW5NvbhS/s0e9yxPugA8eByT0Ar0zsbotpoWjG1guXljllacGRRuXdjglSRxiub1c051XCNWGP
hsbc6dpOp49v0O0mD8BjGN33isP297E6Dpug3OpWLS2UseNkZcukjE8KAeQevjXqxiBw4UA+GcV5x+lTTNY1m6020sLGaayiDSSN
Ey5LngADPUAfjWCCaXidmmTTfhVHioAkXjitfoydzptuhySV3ffzQmfRJGsrm/tYZEgtZTHMhPv8fEdp5GPGtTDb+zyLAcjYAB8s
Aj8MV2fwhJ5JP0Rh621BEyoxFOCkdV/GrSxe7kjNL3Iz8Jrva0cTUD7nhOlDpH5zg0auYT3ZO00HmXnkc0GV3DY0YWRbz1C9a6ml
eeK6uY5bm6ghHGA3A+oFHtEDd+hUe9njPGaERnJ8cetG9GCi4UnO3NdHJtjZz83Brbw3D2Tb1jPHTceawGoQ5d/eUegr0C4ZRZnG
CCOABWG1Ijvm4AOeaxdC+UKS8QENqN3L59AKVbbLAAAn50WsILeWGVppBuHCjOPrVtLSCMnjIx161rem9x7yVsCrexVmAOAT40ct
9GiMTvnhRniqtoI++yxUBea2bvZR9np50QMxjIBbzIpPUZpY6Ue4iSc3uzyy4k2Xxx0zV3UFEkUfwn3c80BupFWdi2Sd3masPduU
Qg9FxhmyTT55FumPhi3iyOW3Qk+6pLHAwKhkslyTtI8BStdSE8DgfWkjnbvMsw58MVxM0otnUgmRyWQC4V6qm0f+IUSk3Eck+maR
Ygw95yfTFYWrNCBhtpAcDB+tJ3UqclTRhIYgBuGT5mlKH7PT0qaC7AjFieVP3U8orRHKj7qMiJmILAYPiaV44whG1c/Kmxi0mA3Z
nhBFuG5cfKnm2iZfd3UXMMZ+wDUMluMZ2EDyBpdUECnsueGA+dMFs4GARRU2m4AhWAPiaQ2TD4Tk1STTIwYIHAPFW7bMZGVH1qx7
LIvBznyp6W8vAB+ldPpW4yTMuXguwXXuYGMVWuplYHI58CeasRWbEe+2B5AdaZPa7cncPTIrvSyPRZzoxjr2Ak2CScVXYDwFFXt/
e+FT9KY0KgfAK85nduzpwWwLwPLNJjP2KJ+z7sbIx99ONjn7JFYZbj0qBYUY5WmlE8TRM6ePEN8813sSg9D91BQQKKp4U8lavPZK
T0b7q4WqeIP3VEmQooy55pxKnotXRaIc4B+6lFkuOh+6rplA7ap8KURqavNaYHwn6CmeynPwN91VRZWaBCuc1EYABxir3s8mMBDS
C0m/hqNEQP7ts9K7uiRypomLGbyxThp0pOCGzVaWXYLWNQeQw+lSpDGx+L76KJph8V++pRp+CPXyFWosqwSbZT0YU5bM44waMLZQ
D4jzUvs8S/CCw9KLSVYBayb+CmNZHwTmtGRGiEhOfUVWAJPJAqnFFoBDT5D9k079WSeJxRt4Q2CXxjwpdgA4PI86HQgrAq6X/FJj
5Cpl0qLHvSNRNQ4b92CKRzk4KhavQirZQGnW69Rk+pqeOziUcIgPyq3DbhzjHNX4bWGIBpeT5UUYWU5A5LN34WPNTLp0w52gUZiW
WUhYVVFP8RxRWx0Ka8sZLkXMRVJO7IJPJxnypyxIByMeLJ1cYX7qhmg25Ybh6CtZeaRPaAtNEQn8Y5H30IntmYnaaksdEUgHg+Ga
URsfE/dU1xBKkmdxwfCm7GPU5pNB2IIh9aXYw+0MeVKIznkGpFt8kFmUfM0ajYNkWzJyRTu78hmrq6dNJEXXaFXknIqL2XGB3oyf
AA8Ufs36A6kQdz6mmmI9QaJtZd3CrBJXz4k4FdFZzPysYX8KP2TK1AzuZQeBkeZ4p6RM3xKBR2DTlbJuDgDrtwTXPFYQScFpFHgT
ijWKuQdQHW2iA5LM3y4xRC1tGbHdxLwM5YVZN9aoAIrccedSQalM5CqMAeArTiUIvkVO2i7Y2s4IyQOPA9RUt3bOY/eCsajjnlBL
OwBPj0q0I3vAEWQc855wK6TelW2ZNLcgLJZjYQGw3XrkCoIrMmdV3A5PUVpU0yyjjcTXJ3YGPAGqtoIrbW1SKSILu91m5HSsM9Ld
mlWkVr61/aZZZM7eoHHFB3kiUEohJBx73jW27STyS2SkiNSp2koc5FYyeHCFVkyGcH5UMne5cSxp12RcohjAXeMnHrWo7b6ubxEj
ViYYmOMrjqKyNpC0V8Me8Q3DeB9a0WsWtzLp63UsZEUje6RwKfjSlUpcq6M+XaSrgzKKJEBVhk54PHSq7kEDnoPCr0cO3HGRng0z
2XDkFM89ay5DVErL+7IVjyOcVLHC7IMEnnyq4tsTCwWPA86QQujAF+PKlUEEuzs8llfCQvg4xyOgNVb+JpLl3Vxjcc8daltEjaXb
IWwD1BxS6ihi4iznPXOeK0akoDMePU2xLFJFkRlT3vPpWt7P3b2etBZY85G04PHPrWP02RnYBixbPU0YiimXVhHna74OT402NZMb
ixeaLVSRP2svrie0tUdU2xgqpB8jWUBeUzqzgdD1rXa3A5tjbygHu33KQMdetZXIt7psBCWBXDDNOhpWJUZYgqVVVwd6n60QikEt
uiAdDyfOqNwgLEAA/TpU9lI0alW48q5z8xqXBDeuTKqg8Z86JXo36ZGCeQgIofPve4BUZq9cK3cLnHwYIqR7kfYEZ2L1x86bEWaT
BZWHhmlk7voQfpzUkSRIRwST+FOwLxIXk4LbYDjaQVGOlX9VxJaWYweExzVSOMSZY9fOrlx70MQPRVwK7WV3Czj1eWK9AR7OgPOM
/fXd0M9c1cK+Y++kKDH+FcOT3OylsVe6p4jPpUhA6UqqpPORUi9yNCJG2RzV+OOR9qIrSOeAqjJP0qumB40/U9J7VQC11DTLGd7d
ot8ctv7zoT9rA5Bx0+da31McGLUxXsnklSCkHZPX78jutPeND9qchB9x5/CtBYfoylBjkv8AVpICDllsgVY+m884+QrO/wCVesab
pcbydp7pbjo0N1ZISD8yM0Kn/ST2gcbRrRA847WMfmK4/UdZmzLS6SNmPBCG6PQe3qavpNnpdx2ejm9nsSzSmNi21QOjgn3lPOc9
MV5Ckg9rEl8+2Hvt0scRx7pbLYx5jPTFavRP0p31ozRam41GFgQRMFRvvAwR6EVgpPaNSuCLC1lkYnhIULYGeBxWC/U09j6b02PT
rLTIl0iGGO0dA8QiACsCMg58c+Zr5/0ntJrmkdsb+9Sza61C5Z47iGVGJJLZ8ORggYre/o+OvWPZ5tP1e2e2SF82zTnB2Hqu3rwf
TxrUpaPMxczyEnrsXbn6nmmRhaTAb3MfDF247R49uu4tCtG6xwL+2YffkfUisH2h/V+l63PBpBkcRju2uZX3PIftNn1ORx4D1r3m
LTou5eNw+HUqT3hzj5jGKHR9juz1ud0Ok2u4eLx94f8A1ZqpQt0XGVHi2hrdajdpa2MDzuxztQZx5k+VXDgnyr2+CKCxQYWOC3Tl
sAIgHyGBXh9wyLdzKhDIJGCsPEZODW7pnVpmfKuGceuc/jSFxXD3uik/SnG2ypYjAAySTWtMQE9I7y8ifTzsawLie4SS4FujkAqo
aTqASQMDrXslhp8VrpdtaskMUaRKgt05jTjoM9R6nrWE/R9pmlSqsyXEF3Ij5uElsGcKcZVVduAR1OBzXp4kVh7kisT4cVy8+TVO
1wbMcajTBt7cC0tSqohnxiCHvBEZXxwgJ868Z7Ua1c6zfR2AspJL8yDu98Wy5tZQxDRhlwHHA5I4rTdvu0lvcwTWqJBcKjGFrK6h
aKe3l52zI3iP8POq/ZXTX0bsVqna24XdfyW7+yluSoPG/J8SfwHrSveHwJaaPfaHpsEOoxRiVyzMyNvDEnJBPifOqWqzJda5LNHG
EI2KyAYAYKAcenSi0/bW0vuz2n2NjF+sdcu0SP2Z0OI5AMF3PlkE8dazOnl2tk7yUSzlmaaTPxMWJJrd+FR9l1Td+Zf5M/XS19P8
AyP3fGRTB3gPD8U5VfZ/SkUSjxFehPPpEVwJTGSSKB3DMsh+HHlR+4Ld2fl5Vn7kNvPgKqb/ANM1YFuQFvlXVyn0HzxXVzG9zeEY
Wy3QfOi9hNJHKNhA+YoTGqq3XHzopp+1pVyA3PQc101vDcwZuDRXNyTZczsxwQFAArF36SNJ8bEmtfO0K2+TDgjwxQeFYpdWgV1G
0yCk4KjF0hGN72DjB7PFtA+EAMfXxpntiBGUdTwKJa1Nb+1usUeRnOB0oQR3jgLEF+QpynaRqUE1bJ7eYjLZ3DHhWlbVVk7OPbd2
oJXHveHrQ7R9KlltLiSOPJjXJOcY/rVV7yVbV4GGFByB6+dDkUcj+Alx1S2AEunHeWDhseQ/rTXs1jhB2FvUnNFormNyqPj1bFOu
XMsKwpcDukLEAjA560jKk1sbYbcgNVQfaIx4AYqLagfOeau9wzE5AOemTVZ7Vg/ugE+lcrIma4jQoJ4BalyufHNcysDgsSB58VFh
s+lZ2qGpk+8Z4B486VS5PUffVck46sc+AFcA4B5x8zVWWXhwOWBPkBTgVK+8lD1fHgfnThMQeBmjUwXEuEpztpCdxwFPFV1uOTwA
ad3x3AljzU1Eom2cda73RwSPrTVlPTAHrTzhzlzmiSspsXMZGfD0p0fdn7Iz8q7bxhBUiZXBIxnxIrfh2ZnnuWI1Zl9yM/QUyS1d
hllx8zUiTlc5bNJJc4H4102047sypNPYrG1VDnj5VE1tuOSRn5VO0v8AFgU0TCNTnBB8cZrm5VB7GmDZAYQgOecelV2ZduSpGT4i
rbXnBUgkVAZRvyI1BznnmudOK7GmLZXWWNjtUjNPEAPLyKCKSViysOFycnAAqBkbj3iaTwMLIjjUZ3/dXERgZwag/aADqasZkYgs
M8eNQg+HA3bY6m2s6nC4NLGQqjOPlU4cbPdHypiQLBrRvu+ID603aQcYzVshnb3io5pVAzgOD8qHSXZTZc48KXYw6ZPyFXmjGeRz
48U3AXqD58UWhlWVAj4+En+VPVT0558M1ZDpjqP51E0kfHuA/WppoljNk24YQ/Pwru6lx73ujzpO/Kk4OPlUbMHPJzmqogkiLn97
k+Q5qJlcE4bANSiPPwmpCu1Tux0qabJZQcBzhpG4pVjjGMNk/OrCQqTkc/SnNCQm4gbQetDpfJdkPdJ5jJrhGpJ5xUiKck5OPlXM
4Hhg1VFikhVroYwTkIPniuhVpm6AD1FXIrdt2Ogz4VaVlPYu6TYveXSQxoWdjgKBTtXtW02/mtyA0kZwW/pWt7ORpo95aGTBN4nx
4zjPhQf9IEDR6yzrnbKobr9K01SoVdsAaUWkupg7YxC5X544rTWN4un9iXLH9o9ySM+JwBWP087JXyCCR1zWg7o3NvpdmDw8zSMD
5VUHsWwnqt+8GmW0DH9pJh5RjjGOB+JoLcWyS25uLcED7S+VXrq4TUJZ0wMoxCH0FUrS4wDGw4BwfWmPcFbAaaPOQT6UN7qQyhSx
GTjmtBqMOwgoeDyMULaIC4RyPHyrPKO4xMT2Bif3gbBxgVMto6j3SFx4+NXbaSNL9DtBUtg/WprqBVuWjYAFTjrWiONVYtyd0D+4
MRBMm7PXFWI4JDIEQ7scjNXrq3hTutmTlQTu8KmZNs8PckYkAXI8KasdMDVsXL/TpItBsriTK78jBGDQm8tETTRKjkyb8bfIUb1e
WRNPFrdTENC3CseR9KFS3dulhtVCz7s7s0cltuDEDDvnGBupr2sg5chfnV19RdgY0VIxjGAvP31UM7O21wGwepHNZnpGqzo4YQPe
csfSjWh2Avbh0iAQKuSSaDAkEDbnA8K0vZK6SO4l71SMpjOM0eOVPYCa2H6tYJZ2kLl0YNnG2httfrFJnaefInitD2ju4f1ZadyI
2KFsgrn76x8tx3jA7ETn7C4rRKbrcCCC51FnhKq2ARzkULlZTdowbkHNLETg+6SPvqKSImYbeKRbaHNUzVO6XOlkELuJHNANQtQJ
QyeIycVZgjn9jOJSOegqvJDPkZbdgUxuxaVD7AMJVycjrit72ghc9lLMts28cBMEcVibFZBMm9QMjivQtdEX+Sdqu7nC8E8niim6
eP4iJxtt/fKPN9irIMDxpHALtxjmpZcCYYAxuqCU5mYggDJwKrLyOiTbMQjHQ0sgAC4qPf7gX3jTnPAwfwpVhjYQTMQq5J9KsajA
8UaOzYzVWPcsow5HNEtYDm1hZvHjmlzm00jodNBPHJvsQ6VGjMX4JHFWpJpI9YAIC7T4jkU7s9Aj2c7FPeXo3gKS9MY1I4YnB8fG
n9NO5OIPV46wRl6ly/Zy/eNKTnwrM3CAXgwATnxrSXAVogQPCs1fbmnLHnmtktsZx4ckF0zAkqo69QKpHvcktnpRF0JhGQeTVcqF
4IJHjWOe7NCK6MQRkGpp5WIHPGOnnSoq+9tRqRmC4wmD4ZoEEyiY90mSSB5dKuQxhRwTn8qVXUHLAE5zwKuI8ZXlTz5jitOFJMVO
6LNnFE8B3gZA60yVkUAA5HrU8CoIuKqXSLu92ujkf+mzn4sbWVtkZaPzFIZFqArSBW8q40mdNIn7xMfDTZHXHug1EQQKVWUDpVWW
MNzs6qauW3bzV9E2iO/3wj4YZ134HkPHH1qEMCPD7qtzdlZ7ru5kiSVJVDA+WRSeqqWOmMwWpbBy1/Sxpt7GI9Y09HB6lcEf7LD+
dEou0v6ProBpLS1Rj/HYr/IGs1B+j5nG6aOCMeozVpexOkxfvpFJHkoFc5Y59jW3Huad9R7ExrGUfSVV1DrtgTp6+7wfQ81DP267
NWKd1b3PeeUdtEcfyFB00Ts7b7f2ELEDHJ6+tLN+pLYboooUIH2Vo9E/cVcPeRT9tb28OdK0B2JPxzyYX7gM0+HWu3En7q10yEeq
sfzNMsryGVXWzU7UPljrV6C9cPhhgU6MNt2Lk1eyIZLzt9Iwxc2Kcf6OIAfjmoZP8u5Bh9WjQf2AB+VaKO7QxEk8gZ6VQ/X1q/wk
/dSpYo3uxkZutkZyXs12g1CZP1hqryjcMgvkUGMUcU7oUztYru88HrW9OtQpDJIqklFJ/CvOjcysSd3WtGCMYXpE5pOVWEUWPHBA
rVdleyKa1H7VqiE6afhQNjv8H0+z+dYi1sNT1czwaZE01wsTPtVgDgeWfHmptFtdf0pxHPcato6KQCIonC+pI6GmZsrrShcIK7Z7
1Y2FpYWi22n28dtAnSOIbRVXXtHTWNGurCRtvfIQsg6o3VTkc8HFeM6t2y1zTL1oLbtTNcxL9t7dAfxFUJu3WpXIxca7qDD+GNxG
P/SBWFRfqaLCfajs52l06OK41qQ3cUSCJblJN+1fAEkAjr1OfLNafsRrttq2ht2U1hvjhaGB+hdMfCfJh4eeKwtp2t1k281jaNdX
FvcoY3jbdOSD1wDnn5Vd0bsv2ivNVs7uS0OmwxSo/eTna2FIPC/ET9KKlVFW+TbdnOx8PZtr2e3m9v1Jo3SKVlEaxjBwOvBJxk0K
n7ML2f7P2zyyd9dSS4mlHCj3eFUeXB5PWtre6lp+noXurpLdOWUO3vN9OpNYrWe1tvraexWMLGGNg7Sv1J6DHhWvpZKPUwS5EZ4t
4ZPsVhJ7nutxSrID1Gfpmo4Yi6jIFWEtkHJJ+leidI4aRFKwKHaBk+lCJ4lZzuIWjzRoE8+PGhNyEBbOD6UEmnFmjFswd3AH+krq
nDxEn3SPDkV1c91ZtR0cZ3e9g59aM6ftVhxjFCoducYyfOilnw48R61vxu4GLOtgvcEmLgZ48TQGWYw3AfGGB4xR5wDFjJJrOX/u
yEgmph4Zlw7uh8imW5BH2hmkjfbcbNvI86saGTNdIGXdtzVa4UrqJO0D3uMeFHe9I1rnSzf6DEo0G6cR8uMdfSsHqILyt3eByR86
1dndyw9nXVG69RWQaR5L1UyOXzWTDFxlNvuyY938Cl3LCQLuPTnFQOrADbk8c5rUXCLFfk7BnYcHHpQqRFFsSFpeWNqzXBgULID1
x60vAfLEtUrEnoBUBJBPIFc6RpRIkm1gQAMHyzSH3icr1PXOKYFfg7s5ppzu5PFLbCQrjByBt+RpqIC4w+SfA10hTOME+tPt8m5Q
BPHjND3LHNbs/GSfTNR+ysoOEJ+VFpEwCW4+QrkCiPIzjzzTdKAsDCJ/AbaUIVcADLH1onxuODkjoMVGtvNkuMLjpjrQ6S7KJDdQ
tKBL4jFTASpLncetT96Ap3jP0oopFNkUQbj+VTfaGX61Y0/uJrhVZdynwon+r7RpAANpzXTwQTjZjyzp0C9u1cgZJqCVD1zjFaSX
SIljLK4OOlC7vT2jTcSCM9K1S0yjsJhkTYDcknqc+tQkSbefwNFWtWZcFgOfCozalckLn+9XNyY3ZsjIoIhzg9BT0Rckg81dS3df
iQZxxTDbMW+HA+VZpQoamRFVzz5eVKqJgj8h1qQWzZ4U12wRnBBzQOLCsaO642jBPnTjtBxxSBhnilkaMdTgDnmqouxw2Dx5+VWO
69z3Rk/Kh8d174CoMedWmujk4YZo4pMFtleUkfDGPpSRNJn7QPlTu9Zj1B+lWYACV8M0cMalIFyaRG+9g5cnI61SKt9hzz1rQtAv
cvvHA6mh6woSQsYwBk81qzdPVUKhksFd04OR1rljKn3iSaMosHiDz4CmSRoDkRj54rN7Ab7QHCLknGfkKUR7vAA0QhgRh7wAArnj
jBwSwx0olh2srXuUdpU8DBpH73IDZIqeRHPMeePHFMt45mmGSevOans90iaiJGJOAPwpZgc4OcmrslsY52V2HHlTtQtEWGKYZww5
+dFPC1F+4qM1aBqgEV2R0C5Pyp6bQpynPzpo3n4QKwM0FiEvs3BR91THKRmRjtLcCltY3baAetSalG4YRgAhBj60xLawWzR6Rcw3
WlxW7P8AtYjmNvI1Z7ZQLd6La3nHeL7r/OstpsvcSqucVr7uaO87OGJRklTyP4hzT1c4inszz62Ud8RuzWhWYWkXfEZ7mAgHxy1C
dOt2mvghUDJohrwMNnsUZMj5+goIqothvdgO2uT35ZSVyeSTRLSLSS7uyuThjy1DrK0eeZQB1NbfT4obCyLSEKfPzqY4t7sqToqd
pLO3hsLYw4BjGxvWshcbTHkngGtRqV8L6OeKMYRBvHHWs3KgML5FTJzsSJWMu7u3U4xRi6kzcF2ySwB/Ch2n2wuSUUgYBbmiNxEH
uFXIGABT8UJPHqFyktVCapcd5NEirtwijiolaRbxRhtqEeNEv1eZ9XiRG3DAyPkKqXMDQ3ThyQd3SmyxtNtgKaew2/D3UjSHI3Hx
bNVWt0QFd5JFOcEuTzmkIb1rNNpuxseCNIcvnIp4iUMckE03awOQaVdwYkECgVFkgjUv0PFE9KJSRgOARQtZOMGrllNsPh9RTcbW
oGSdE2tMfZowDwCaDxEE4Ukiil/MrxAN+AqpBsJwq/LiiyPcvFG3RbtnIjOFHTxqN3RpCD7uKUO27A4qnKW787jmh4iMyc0F48rC
dp4ri2wjIXBHUVUVtsPXANQzEl+GbAHjR6hNBdLiMTRnacYx0rZ69es3Ze1XuSBgdSD0Fee2TMJUOc89DWw1u5mbQ7dCo2gcc05w
1OD95mySadGQnmIYYQDmo3kLSEkiopywY4Priogx+0OaTlfiZpjwWS+edw+lI0hz1zxVdQC3U0/gcg/hSgi1bsxkUkZGaL6xcI9l
AqZ3DqTQOJhkckedWJjvReSfpQSxqUk/Q24crjjlFdwhpNwI4JFORnyNKxLXGeu7zFUrYlRwKtI5YjK4rXgSjKxWebljUX2CLZ7u
s/fgd4QcY9KNszGMAUEvVy7ZzWvIvCc2HI2OJWQANUMkDAn3jXRhhnDYp4TPViTWNjkyEwjHDNn0qFoz5n61dO5eAPrTTv8A4BQU
grIoUYNkAfSrSE7veUfWmDO4Z49KeOW6mtOPZi5EoOE44qrOzbuMfdVkthfCqrtz8Ix86055eGhWNb2RcnqDSbvU/dTmck8YHypA
xwcsa5jZpQm0HzpSoxyB91IW4wOaQE+tUQUEAe6B91FLDVru2EaRyHYOAPKho9KfGPfBqSipKmRScXZvZUuriEf5wvI/iqkdCllb
LSrk+tC4r2QKM549c079ZSK4IbaPU1TxBKYYXRLa2QyXTg4BwPCvP5yzTbRkjOK166kby6topzlAWz9RTJtBjkhaS3YF924fKs84
DYyCek6KlppYB+NhuY+tZJb+7m1F44BwCcL6Vt1upYIQjjd7vNZezFvDrkjD3d6ng+BzVNUWiaK/uIfdngb5igTMq3r8kIWJFam7
u444zhQT60BlkgmkPeAZNJm72GxVbkskscdjNz9g1mTMFONtaHU4EtrNChJWXwNCMJ/DWjFGkIyu2Nse0d1ocklxYusbsu1yyg+7
nOORR3T/ANLt0gC3CRMPWMj8jQq10tdTWaJFXeihgCOvNQ/5Lbmw9pz5gVmzwblyNxOo8G0j/Shot0B7dYRufEqyt+DD+dXYu3fY
7GfZhEf/AAsZ/KsHD2MDn/kvH9o4opbdh7JcNOI1A8AM/nSlCfYa3HujZx/pE7MLE+y6dAgyFERBb5AVQ1Lt3DK3daDp8t1K3SSR
Ci/d1NU7TSOz9kCNkLOfA4JqaHVrM3sUFpFud2CghcYpqxTfeheqC7FCLsi95dvf63O1xcyncy54HoB5CrOs2ltp2jwxW8KoXkGS
BycA1qZB+wkYNyFOPurEapcvd2lrvPIJP5V0emilmjSM2Vt42QQuB4EYq0krY90k5qlCgAGD9asKGzwR91dxo5TolkdmU5BGR1qh
Jwen4VakZsGqc7MCQDzS57RG4xuR4op/CuqHvJAMA/WurC2aUNT41o3Z/Evzrq6tOLysydRwH5AO56DpWU1Pq3zrq6pg7mLB5yz2
Q/5yk/uNUN7/AM411dRw87+CNf8A5DUIB/k90+yayMP/ADnH/erq6k4+JfELD3Deof8AL4v7poJcEiFhnxrq6l5PIjTAEeNV/wDS
NXV1cyRrRJ5VFJ1rq6gYSHL0qSA/53H866uoe5YTnPummD/kq11dThZLaAbX48Kk/wBHJ8q6uq0Rg2TxqIfCK6uoSwhpQHti8Ubk
+IfOurq63S/0zBn85PP+4NDb1j7IOT1rq6nf7WIx8g5TzTL0nb18K6urBPg6ERbAkquSTzVuT95XV1K7BdxkpO//AFaqfZNdXUuQ
SImAz0pJQNh4rq6lBkcIG3oOtSso25wK6uoo8APkjHC8VbjA3w8eIrq6nYuQZB+cD2V+B0rMEneea6urbn7CMXcfD8Yqwn7xvlXV
1Z48DXyRqTuUZqYqN44HSurqYvKU+RkhqOM/txXV1R+ZArgl1H/lp+lWNS/5jiP9qurqvJxMkf8AaAVqWGurq5BtCel83cefOq+o
M3tb8nr511dTl5QHyRWpJuOSa2Oic6RcZ8Cfyrq6mYQZGd0w/wDxh/7tW+0H/Jbb5Gurqr/aydyvoX75aJayT3Z58K6uooeQqXIL
svim/wC5NDX/AHUldXUqXCCRHopPtVXp/wDnRPmK6urdi/oL4mef9X5B6x/58H93+VDdRJ9qm58a6up0+4mPmB05O8UpJ/Curq50
uTWuCNvjFI3Q11dQoIQdKtWnw11dTMfIMuB0/MfNNsv3ldXVeTgZh8yJ3H7aqkn7w/Ourqr/AGovJ5mXEGYRUU3xmurqYJZLZfGP
nWr1D/mmP+7XV1a48RMeXzGOm6tVYcnnmurqx5vMzXDgevxiufrXV1LCJEFEG/cLXV1Rj8Pc5OHOPKpYeW5rq6tOIHNwEV/d0Ivf
Gurq1z8phjyVEAxSk4JxxXV1Y2NR0hOF5pCTsFdXUK5LGH4hU8Hxn5V1dWjF5kBLgWXpVM9a6uq84MB6gYpWHSurqxjis/x1MnWu
rqpEYo605etdXUaBZbUnC805+tdXUTILak+2R81pLQkRjBxzXV1Z5joBFAC0hI5/wrITAfrpuBXV1KkMXJV1hmEmATj50HiJ73r4
11dWZcjmHtb/AOabSgbdK6urbHgyz5C/ZskagcHHuGt1YgEcjNdXUufmGQ8ol3xnHFZLV5H74je2PLNdXVRYKh/eMfHafyoh2SAO
tqSMkIcfdXV1WuUCzQ20jmCfLseW6msxKf2EHyP511dWzpv60ROX+mySLwqwOldXV2WcpjWqpcj3T8q6upeTyjsfJSeurq6uazWj
/9k=
''';
// END OF FILE - TOTAL LINES: 9072
