// =============================================================
// RS AUTO SCAN - Car Diagnostic
// RS AUTO SCAN - Version 6
// =============================================================
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:bluetooth_serial_next/bluetooth_serial_next.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
List<String> realSales = []; // only real sales, typed by admin

void applyExtra(String text) {
  final j = jsonDecode(text) as Map<String, dynamic>;
  final codes = Map<String, String>.from(j['codes'] ?? {});
  final models = (j['models'] as Map<String, dynamic>? ?? {})
      .map((k, v) => MapEntry(k, List<String>.from(v)));
  extraCodes = codes;
  realSales = List<String>.from(j['sales'] ?? []);
  extraModels = models;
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
  final known = extraCodes[code] ?? dtcBn[code];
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
                  icon: Icon(Icons.person), label: 'My Account'),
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
                      app.selectCar(Car(widget.brand.name, widget.model, fuel,
                          year!, plate.text.trim()));
                      if (app.link!.isDemo) {
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const ConnectPage()));
                      } else {
                        Navigator.popUntil(context, (r) => r.isFirst);
                      }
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

  void openPage(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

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
            showMessage(context, 'Activation এখনো চালু হয়নি');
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
        const Text('RS Auto Scan v6\nDhaka, Bangladesh',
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
    anim.dispose();
    super.dispose();
  }

  void done() {
    app.openTab(1);
    Navigator.popUntil(context, (r) => r.isFirst);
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
        // Your photo. If it is not added yet, a dark color is shown.
        Image.asset('assets/connect_bg.jpg',
            fit: BoxFit.cover,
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
  final String problem, why, cost, risk;
  final List<String> fix; // check and change in this order
  const Fault(this.problem, this.why, this.fix, this.cost, this.risk);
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
    final f = faults[code];
    return Scaffold(
      appBar: AppBar(title: Text(code)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          if (f == null) ...[
            infoBox(absBn[code] ?? meaningOf(code), const Color(0xFF37474F)),
            infoBox('এই code এর বিস্তারিত এখনো app এ নেই।',
                const Color(0xFF5A4300)),
          ] else ...[
            heading('সমস্যা কি'),
            infoBox(f.problem, const Color(0xFF5D1F1F)),
            heading('কেন হইছে (সম্ভাব্য কারণ)'),
            infoBox(f.why, const Color(0xFF37474F)),
            heading('কি কি চেক / চেঞ্জ করতে হবে'),
            for (int i = 0; i < f.fix.length; i++)
              stepCard(i + 1, f.fix[i], kBlue),
            heading('খরচ কেমন'),
            infoBox('${f.cost} (আন্দাজ, দাম গাড়ি ও দোকান ভেদে আলাদা)',
                const Color(0xFF37474F)),
            heading('না করলে কি হবে'),
            infoBox(f.risk, const Color(0xFF5A4300)),
          ],
          BigButton('Customer Care এ জিজ্ঞাসা করুন', Icons.support_agent, kBlue,
              () {
            Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => CarePage(question: code)));
          }),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// CUSTOMER CARE (digital helper first, then admin)
// -------------------------------------------------------------
const String adminPhone = '8801951639460'; // put the admin WhatsApp number here

class CarePage extends StatefulWidget {
  final String question;
  const CarePage({this.question = '', super.key});
  @override
  State<CarePage> createState() => _CarePageState();
}

class _CarePageState extends State<CarePage> {
  late final box = TextEditingController(text: widget.question);
  List<Map<String, dynamic>> chat = [];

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
      final f = faults[c];
      final simple = extraCodes[c] ?? dtcBn[c] ?? absBn[c];
      if (f != null) {
        answers.add('$c: ${f.problem}\nকারণ: ${f.why}\nকরণীয়: ${f.fix.join(", ")}');
      } else if (simple != null) {
        answers.add('$c: $simple');
      }
    }
    return answers.isEmpty ? null : answers.join('\n\n');
  }

  Future<void> send() async {
    final text = box.text.trim();
    if (text.isEmpty) return;
    final reply = helper(text);
    setState(() {
      chat.add({'me': true, 'text': text});
      chat.add({
        'me': false,
        'text': reply ??
            'এটার উত্তর আমার জানা নেই। নিচের "Admin কে পাঠান" চাপুন।'
      });
      if (chat.length > 40) chat = chat.sublist(chat.length - 40);
      box.clear();
    });
    await Store.write('chat', jsonEncode(chat));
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
      appBar: AppBar(title: const Text('Customer Care')),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.all(12), children: [
              infoBox('Digital Helper: code লিখুন, যেমন P0301',
                  const Color(0xFF37474F)),
              for (final m in chat)
                Align(
                  alignment: m['me'] == true
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: infoBox('${m['text']}',
                      m['me'] == true ? kBlue : const Color(0xFF263859)),
                ),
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
          infoBox('App + Adapter - ৪০০০ টাকা', const Color(0xFF1B5E20)),
          infoBox('শুধু App - ২০০০ টাকা', const Color(0xFF0D47A1)),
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
// END OF FILE - TOTAL LINES: 3111
