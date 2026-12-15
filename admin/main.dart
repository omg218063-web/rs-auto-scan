// =============================================================
// RS ADMIN - Admin app for RS Auto Scan (v10)
// Opens with the Admin Password. Talks to your Render server.
// Works offline with the last saved data. Online, it syncs.
// =============================================================
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AdminApp());
}

const Color kDark = Color(0xFF0B1426);
const Color kBlue = Color(0xFF1565C0);
const Color kOrange = Color(0xFFF57C00);
const Color kYellow = Color(0xFFFFC107);
const Color kGreen = Color(0xFF2E7D32);
const Color kRed = Color(0xFFC62828);
const int fineTaka = 200;
const String noticeLine =
    '3 দিনের ভিতরে Code ব্যবহার করেন। 3 দিনের ভিতরে ব্যবহার না করলে Code নষ্ট হয়ে যাবে।';

// -------------------------------------------------------------
// STORAGE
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
// SMALL HELPERS
// -------------------------------------------------------------
int numOf(Object? v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);

String two(int v) => v.toString().padLeft(2, '0');

String fmtDate(int ms) {
  if (ms <= 0) return '-';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

String leftText(int ms) {
  if (ms <= 0) return '0';
  final h = ms ~/ 3600000;
  if (h >= 24) return '${h ~/ 24} দিন ${h % 24} ঘণ্টা';
  return '$h ঘণ্টা ${(ms ~/ 60000) % 60} মিনিট';
}

const Map<String, String> statusBn = {
  'issued': 'বাকি আছে (ব্যবহার হয়নি)',
  'used': 'ব্যবহার হইছে',
  'expired': 'মেয়াদ শেষ',
  'revoked': 'বন্ধ',
  'available': 'তৈরি (দেওয়া হয়নি)',
};

const Map<String, Color> statusColor = {
  'issued': Color(0xFFF9A825),
  'used': Color(0xFF2E7D32),
  'expired': Color(0xFF6D4C41),
  'revoked': Color(0xFFC62828),
  'available': Color(0xFF1565C0),
};

// An unused code whose time is over counts as expired, even before sync.
String effStatus(Map<String, dynamic> c) {
  final s = '${c['status']}';
  if (s == 'issued' &&
      numOf(c['expiresAt']) <= DateTime.now().millisecondsSinceEpoch) {
    return 'expired';
  }
  return s;
}

bool fineDue(Map<String, dynamic> c) =>
    effStatus(c) == 'expired' &&
    c['finePaid'] != true &&
    (c['fine'] == null || numOf(c['fine']) > 0);

String customerKey(Map<String, dynamic> c) {
  final phone = '${c['phone'] ?? ''}'.trim();
  if (phone.isNotEmpty) return phone;
  return '${c['issuedTo'] ?? ''}'.trim();
}

Widget box(String text, Color color) => Card(
      color: color,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Text(text, style: const TextStyle(fontSize: 17, height: 1.4)),
      ),
    );

Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Text(text,
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
    );

void say(BuildContext context, String text) => ScaffoldMessenger.of(context)
    .showSnackBar(SnackBar(content: Text(text)));

class BigButton extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  const BigButton(this.text, this.icon, this.color, this.onTap, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SizedBox(
        width: double.infinity,
        height: 62,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16))),
          onPressed: onTap,
          icon: Icon(icon, size: 26),
          label: Text(text,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// ADMIN STATE (server talk, saved copy, waiting jobs)
// -------------------------------------------------------------
class Resp {
  final int status;
  final Map<String, dynamic> body;
  Resp(this.status, this.body);
}

class AdminState extends ChangeNotifier {
  String server = '';
  String key = '';
  List<Map<String, dynamic>> codes = [];
  List<Map<String, dynamic>> notices = [];
  // Jobs waiting for Internet: revoke, fine, notice.
  List<Map<String, dynamic>> queue = [];
  int lastSync = 0;
  bool online = false;
  bool syncing = false;
  String error = '';

  List<Map<String, dynamic>> listOf(Object? v) {
    if (v is! List) return [];
    return [for (final e in v) Map<String, dynamic>.from(e as Map)];
  }

  List<Map<String, dynamic>> decodeList(String? text) {
    if (text == null) return [];
    try {
      return listOf(jsonDecode(text));
    } catch (e) {
      return [];
    }
  }

  Future<void> load() async {
    try {
      server = await Store.read('server') ?? '';
      key = await Store.read('key') ?? '';
      codes = decodeList(await Store.read('codes'));
      notices = decodeList(await Store.read('notices'));
      queue = decodeList(await Store.read('queue'));
      lastSync = int.tryParse(await Store.read('lastSync') ?? '0') ?? 0;
    } catch (e) {
      debugPrint('Load failed: $e');
    }
  }

  Future<void> saveAll() async {
    try {
      await Store.write('codes', jsonEncode(codes));
      await Store.write('notices', jsonEncode(notices));
      await Store.write('queue', jsonEncode(queue));
      await Store.write('lastSync', '$lastSync');
    } catch (e) {
      debugPrint('Save failed: $e');
    }
  }

  Future<void> saveQueue() async {
    try {
      await Store.write('queue', jsonEncode(queue));
    } catch (e) {
      debugPrint('Save failed: $e');
    }
  }

  // null = the server could not be reached.
  Future<Resp?> request(String method, String path,
      [Map<String, dynamic>? body,
      int seconds = 25,
      String? srv,
      String? pass]) async {
    final base = srv ?? server;
    final secret = pass ?? key;
    final client = HttpClient()..connectionTimeout = Duration(seconds: seconds);
    try {
      final uri = Uri.parse('$base$path');
      final req = method == 'POST'
          ? await client.postUrl(uri)
          : await client.getUrl(uri);
      req.headers.set('x-admin-key', secret);
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body));
      }
      final res = await req.close().timeout(Duration(seconds: seconds));
      final text = await res
          .transform(utf8.decoder)
          .join()
          .timeout(Duration(seconds: seconds));
      var map = <String, dynamic>{};
      try {
        map = Map<String, dynamic>.from(jsonDecode(text) as Map);
      } catch (e) {
        debugPrint('Not json: $e');
      }
      return Resp(res.statusCode, map);
    } catch (e) {
      debugPrint('Request failed: $e');
      return null;
    } finally {
      client.close();
    }
  }

  // First time: check server address and password online.
  Future<String?> connect(String srv, String pass) async {
    final r = await request('GET', '/api/admin/codes', null, 70, srv, pass);
    if (r == null) {
      return 'Internet বা Server পাওয়া যায়নি। Server ঘুমিয়ে থাকলে ১ মিনিট পর আবার চেষ্টা করুন।';
    }
    if (r.status == 401) return 'Admin Password ভুল';
    if (r.status == 429) return 'অনেকবার ভুল হয়েছে। 10 মিনিট পর চেষ্টা করুন।';
    if (r.status != 200) return 'Server ঠিকমতো চলছে না (${r.status})';
    server = srv;
    key = pass;
    await Store.write('server', srv);
    await Store.write('key', pass);
    codes = listOf(r.body['codes']);
    online = true;
    lastSync = DateTime.now().millisecondsSinceEpoch;
    await saveAll();
    notifyListeners();
    return null;
  }

  Future<void> reset() async {
    for (final k in [
      'server', 'key', 'codes', 'notices', 'queue', 'lastSync',
      'afails', 'alock'
    ]) {
      await Store.remove(k);
    }
    server = '';
    key = '';
    codes = [];
    notices = [];
    queue = [];
    lastSync = 0;
    online = false;
    notifyListeners();
  }

  // Sends waiting jobs, then downloads the newest list.
  Future<void> sync({int seconds = 25}) async {
    if (syncing || server.isEmpty) return;
    syncing = true;
    error = '';
    notifyListeners();
    try {
      while (queue.isNotEmpty) {
        final q = queue.first;
        Resp? r;
        if (q['type'] == 'revoke') {
          r = await request('POST', '/api/admin/revoke', {'code': q['code']}, seconds);
        } else if (q['type'] == 'fine') {
          r = await request('POST', '/api/admin/fine/paid', {'code': q['code']}, seconds);
        } else if (q['type'] == 'notice') {
          r = await request('POST', '/api/admin/notice', {'text': q['text']}, seconds);
        } else {
          queue.removeAt(0);
          continue;
        }
        if (r == null) {
          online = false;
          return;
        }
        if (r.status == 401) {
          error = 'Admin Password ভুল। Server বা Password বদলে গেছে।';
          online = false;
          return;
        }
        if (r.status == 429) {
          error = 'অনেকবার ভুল হয়েছে। 10 মিনিট পর চেষ্টা করুন।';
          return;
        }
        queue.removeAt(0);
        await saveQueue();
      }
      final c = await request('GET', '/api/admin/codes', null, seconds);
      if (c == null) {
        online = false;
        return;
      }
      if (c.status == 401) {
        error = 'Admin Password ভুল। Server বা Password বদলে গেছে।';
        online = false;
        return;
      }
      if (c.status != 200) {
        error = 'Server ঠিকমতো চলছে না (${c.status})';
        return;
      }
      codes = listOf(c.body['codes']);
      final n = await request('GET', '/api/admin/notices', null, seconds);
      if (n != null && n.status == 200) notices = listOf(n.body['notices']);
      online = true;
      lastSync = DateTime.now().millisecondsSinceEpoch;
      await saveAll();
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  // The list with waiting jobs already applied (so the screen is honest offline).
  List<Map<String, dynamic>> get view {
    final revoke = <String>{
      for (final q in queue)
        if (q['type'] == 'revoke') '${q['code']}'
    };
    final fine = <String>{
      for (final q in queue)
        if (q['type'] == 'fine') '${q['code']}'
    };
    return [
      for (final c in codes)
        () {
          final m = Map<String, dynamic>.from(c);
          final s = effStatus(m);
          if (revoke.contains('${m['code']}') && (s == 'issued' || s == 'used')) {
            m['status'] = 'revoked';
            m['pending'] = true;
          }
          if (fine.contains('${m['code']}')) {
            m['finePaid'] = true;
            m['pending'] = true;
          }
          return m;
        }()
    ];
  }

  Future<void> queueJob(Map<String, dynamic> job) async {
    queue.add(job);
    await saveQueue();
    notifyListeners();
    await sync();
  }

  Future<void> revoke(String code) =>
      queueJob({'type': 'revoke', 'code': code});

  Future<void> fineDone(String code) =>
      queueJob({'type': 'fine', 'code': code});

  Future<void> sendNotice(String text) =>
      queueJob({'type': 'notice', 'text': text});

  Future<void> deleteNotice(String id) async {
    final r = await request('POST', '/api/admin/notice/delete', {'id': id});
    if (r == null) throw 'Internet নেই। Notice মুছতে Internet লাগে।';
    await sync();
  }

  // Making a code needs the server. The customer cannot unlock a code
  // the server does not know, so this never works offline.
  Future<String> issue(String name, String phone, int taka) async {
    final r = await request('POST', '/api/admin/issue',
        {'name': name, 'phone': phone, 'taka': taka}, 70);
    if (r == null) {
      throw 'Internet নেই। Code বানাতে Internet লাগে, না হলে Customer Unlock করতে পারবে না।';
    }
    if (r.status == 401) throw 'Admin Password ভুল';
    if (r.status != 200 || r.body['ok'] != true) {
      throw 'Server এ সমস্যা হয়েছে, একটু পরে আবার চেষ্টা করুন';
    }
    final code = '${(r.body['code'] as Map)['code']}';
    await sync();
    return code;
  }
}

final AdminState admin = AdminState();

// -------------------------------------------------------------
// APP ROOT
// -------------------------------------------------------------
class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RS Admin',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: kBlue,
        scaffoldBackgroundColor: kDark,
      ),
      home: const Boot(),
    );
  }
}

class Boot extends StatefulWidget {
  const Boot({super.key});
  @override
  State<Boot> createState() => _BootState();
}

class _BootState extends State<Boot> {
  int stage = 0; // 0 loading, 1 setup, 2 password, 3 home

  @override
  void initState() {
    super.initState();
    init();
  }

  Future<void> init() async {
    await admin.load();
    if (!mounted) return;
    setState(() => stage = admin.key.isEmpty ? 1 : 2);
  }

  @override
  Widget build(BuildContext context) {
    if (stage == 1) {
      return SetupPage(onDone: () => setState(() => stage = 3));
    }
    if (stage == 2) {
      return LoginPage(
        onOk: () => setState(() => stage = 3),
        onReset: () async {
          await admin.reset();
          if (mounted) setState(() => stage = 1);
        },
      );
    }
    if (stage == 3) return const HomePage();
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

// -------------------------------------------------------------
// FIRST TIME SETUP
// -------------------------------------------------------------
class SetupPage extends StatefulWidget {
  final VoidCallback onDone;
  const SetupPage({required this.onDone, super.key});
  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  final serverBox = TextEditingController();
  final passBox = TextEditingController();
  bool busy = false;
  String error = '';

  @override
  void dispose() {
    serverBox.dispose();
    passBox.dispose();
    super.dispose();
  }

  Future<void> connect() async {
    var srv = serverBox.text.trim();
    final pass = passBox.text.trim();
    if (srv.isEmpty || pass.isEmpty) {
      setState(() => error = 'Server Link আর Admin Password দুইটাই লিখুন');
      return;
    }
    if (!RegExp(r'^[\x20-\x7E]+$').hasMatch(pass)) {
      setState(() => error = 'Password এ শুধু ইংরেজি অক্ষর, সংখ্যা ও চিহ্ন চলবে');
      return;
    }
    while (srv.endsWith('/')) {
      srv = srv.substring(0, srv.length - 1);
    }
    if (!srv.startsWith('http')) srv = 'https://$srv';
    setState(() {
      busy = true;
      error = '';
    });
    final err = await admin.connect(srv, pass);
    if (!mounted) return;
    if (err == null) {
      widget.onDone();
    } else {
      setState(() {
        busy = false;
        error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          const SizedBox(height: 20),
          const Text('RS Admin',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          const Text('প্রথমবার সেট করুন',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 18)),
          const SizedBox(height: 20),
          TextField(
            controller: serverBox,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
                labelText: 'Server Link (যেমন https://rs-xxxx.onrender.com)',
                border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: passBox,
            obscureText: true,
            decoration: const InputDecoration(
                labelText: 'Admin Password (Render এর ADMIN_KEY)',
                border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          if (busy)
            Column(children: const [
              CircularProgressIndicator(),
              SizedBox(height: 10),
              Text('Server এ দেখা হচ্ছে... প্রথমবার ১ মিনিট লাগতে পারে।',
                  textAlign: TextAlign.center),
            ])
          else
            BigButton('Connect', Icons.link, kGreen, connect),
          if (error.isNotEmpty) box(error, const Color(0xFF8B0000)),
          box('এই Password একবারই লিখতে হবে। এরপর শুধু Password দিয়ে App খুলবেন।',
              const Color(0xFF263859)),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// PASSWORD SCREEN (works offline)
// -------------------------------------------------------------
class LoginPage extends StatefulWidget {
  final VoidCallback onOk;
  final VoidCallback onReset;
  const LoginPage({required this.onOk, required this.onReset, super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final passBox = TextEditingController();
  String error = '';
  int fails = 0;
  int lockUntil = 0;

  @override
  void initState() {
    super.initState();
    loadLock();
  }

  @override
  void dispose() {
    passBox.dispose();
    super.dispose();
  }

  Future<void> loadLock() async {
    fails = int.tryParse(await Store.read('afails') ?? '0') ?? 0;
    lockUntil = int.tryParse(await Store.read('alock') ?? '0') ?? 0;
    if (mounted) setState(() {});
  }

  Future<void> open() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (lockUntil > now) {
      setState(() => error =
          'অনেকবার ভুল। ${((lockUntil - now) / 60000).ceil()} মিনিট পর চেষ্টা করুন।');
      return;
    }
    if (passBox.text.trim() == admin.key) {
      await Store.write('afails', '0');
      await Store.remove('alock');
      widget.onOk();
      return;
    }
    fails += 1;
    var text = 'Password ভুল ($fails/5)';
    if (fails >= 5) {
      fails = 0;
      lockUntil = now + 5 * 60000;
      await Store.write('alock', '$lockUntil');
      text = 'অনেকবার ভুল। 5 মিনিট পর চেষ্টা করুন।';
    }
    await Store.write('afails', '$fails');
    if (mounted) setState(() => error = text);
  }

  Future<void> confirmReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Server / Password বদলাবেন?'),
        content: const Text(
            'এই ফোনের সব saved তথ্য মুছে আবার সেট করতে হবে। Server এর Code মুছবে না।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('না')),
          TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('হ্যাঁ')),
        ],
      ),
    );
    if (ok == true) widget.onReset();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          const SizedBox(height: 40),
          const Icon(Icons.admin_panel_settings, size: 90, color: kYellow),
          const Text('RS Admin',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 38, fontWeight: FontWeight.w900)),
          const SizedBox(height: 20),
          TextField(
            controller: passBox,
            obscureText: true,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22),
            decoration: const InputDecoration(
                hintText: 'Admin Password', border: OutlineInputBorder()),
            onSubmitted: (_) => open(),
          ),
          BigButton('খুলুন', Icons.lock_open, kGreen, open),
          if (error.isNotEmpty) box(error, const Color(0xFF8B0000)),
          TextButton(
              onPressed: confirmReset,
              child: const Text('Server / Password বদলান')),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// HOME
// -------------------------------------------------------------
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  Timer? timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    admin.sync(seconds: 70);
    timer = Timer.periodic(const Duration(minutes: 2), (_) => admin.sync());
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) admin.sync();
  }

  void open(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Widget tile(String title, String sub, IconData icon, Color color,
      VoidCallback onTap, [int badge = 0]) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Stack(children: [
          Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 44, color: Colors.white),
              const SizedBox(height: 6),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              Text(sub,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: Colors.white70)),
            ]),
          ),
          if (badge > 0)
            Positioned(
              right: 10,
              top: 10,
              child: CircleAvatar(
                  radius: 14,
                  backgroundColor: Colors.white,
                  child: Text('$badge',
                      style: const TextStyle(
                          color: Colors.black, fontWeight: FontWeight.bold))),
            ),
        ]),
      ),
    );
  }

  Future<void> confirmReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Server / Password বদলাবেন?'),
        content: const Text(
            'এই ফোনের saved তথ্য মুছে আবার সেট করতে হবে। Server এর Code মুছবে না।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('না')),
          TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('হ্যাঁ')),
        ],
      ),
    );
    if (ok != true) return;
    await admin.reset();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const Boot()), (r) => false);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: admin,
      builder: (context, _) {
        final list = admin.view;
        final count = <String, int>{};
        for (final c in list) {
          final s = effStatus(c);
          count[s] = (count[s] ?? 0) + 1;
        }
        final dueCount = list.where(fineDue).length;
        return Scaffold(
          appBar: AppBar(
            title: const Text('RS Admin'),
            actions: [
              IconButton(
                  onPressed: admin.syncing ? null : () => admin.sync(seconds: 70),
                  icon: const Icon(Icons.sync)),
              IconButton(
                  onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const Boot()),
                      (r) => false),
                  icon: const Icon(Icons.lock)),
            ],
          ),
          body: SafeArea(
            child: ListView(padding: const EdgeInsets.all(14), children: [
              Card(
                color: admin.online ? const Color(0xFF1B5E20) : const Color(0xFF5A4300),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Icon(admin.online ? Icons.cloud_done : Icons.cloud_off),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                                admin.online
                                    ? 'Online - Server এর সাথে মিলানো আছে'
                                    : 'Offline - শেষ Sync: ${fmtDate(admin.lastSync)}',
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.bold)),
                          ),
                        ]),
                        if (admin.queue.isNotEmpty)
                          Text(
                              '${admin.queue.length} টা কাজ Internet এর অপেক্ষায় আছে',
                              style: const TextStyle(fontSize: 15)),
                        if (admin.error.isNotEmpty)
                          Text(admin.error,
                              style: const TextStyle(
                                  fontSize: 15, color: Colors.redAccent)),
                        if (admin.syncing)
                          const Padding(
                              padding: EdgeInsets.only(top: 8),
                              child: LinearProgressIndicator()),
                      ]),
                ),
              ),
              box(
                  'বাকি আছে: ${count['issued'] ?? 0}   ব্যবহার হইছে: ${count['used'] ?? 0}\nমেয়াদ শেষ: ${count['expired'] ?? 0}   বন্ধ: ${count['revoked'] ?? 0}',
                  const Color(0xFF263859)),
              const SizedBox(height: 4),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.15,
                children: [
                  tile('নতুন Code', 'Code বানান', Icons.add_circle, kGreen,
                      () => open(const NewCodePage())),
                  tile('Code List', 'কাকে দিলাম, বন্ধ করুন', Icons.list_alt, kBlue,
                      () => open(const CodeListPage())),
                  tile('Notice', 'সবার কাছে পাঠান', Icons.campaign, kOrange,
                      () => open(const NoticePage())),
                  tile('জরিমানা', '$fineTaka টাকা বাকি', Icons.money_off, kRed,
                      () => open(const FinePage()), dueCount),
                  tile('Customer List', 'কয়জন, কত টাকা', Icons.people,
                      const Color(0xFF6A1B9A), () => open(const CustomersPage())),
                  tile('Server', 'Link / Password', Icons.settings,
                      Colors.blueGrey, confirmReset),
                ],
              ),
            ]),
          ),
        );
      },
    );
  }
}

// -------------------------------------------------------------
// a) NEW CODE
// -------------------------------------------------------------
class NewCodePage extends StatefulWidget {
  const NewCodePage({super.key});
  @override
  State<NewCodePage> createState() => _NewCodePageState();
}

class _NewCodePageState extends State<NewCodePage> {
  final nameBox = TextEditingController();
  final phoneBox = TextEditingController();
  int taka = 2000;
  bool busy = false;
  String error = '';
  String made = '';

  @override
  void dispose() {
    nameBox.dispose();
    phoneBox.dispose();
    super.dispose();
  }

  Future<void> create() async {
    final name = nameBox.text.trim();
    if (name.isEmpty) {
      setState(() => error = 'কাস্টমারের নাম লিখুন');
      return;
    }
    setState(() {
      busy = true;
      error = '';
      made = '';
    });
    try {
      final code = await admin.issue(name, phoneBox.text.trim(), taka);
      if (!mounted) return;
      setState(() {
        made = code;
        nameBox.clear();
        phoneBox.clear();
      });
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> copy() async {
    await Clipboard.setData(ClipboardData(
        text: 'RS Auto Scan Activation Code: $made\n$noticeLine'));
    if (mounted) say(context, 'Copy হয়েছে ✅ এখন WhatsApp এ Paste করুন');
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: admin,
      builder: (context, _) {
        final ready = admin.view.where((c) => '${c['status']}' == 'available');
        return Scaffold(
          appBar: AppBar(title: const Text('নতুন Code')),
          body: SafeArea(
            child: ListView(padding: const EdgeInsets.all(14), children: [
              box(noticeLine, const Color(0xFF5A4300)),
              Text(
                  ready.isEmpty
                      ? 'পরের Code তৈরি হবে Code বানালে'
                      : 'পরের কাস্টমারের Code তৈরি আছে',
                  style: const TextStyle(fontSize: 15, color: Colors.white70)),
              const SizedBox(height: 10),
              TextField(
                controller: nameBox,
                decoration: const InputDecoration(
                    labelText: 'কাস্টমারের নাম', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneBox,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                    labelText: 'ফোন', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 10, children: [
                for (final t in [2000, 4000])
                  ChoiceChip(
                    label: Text('$t টাকা', style: const TextStyle(fontSize: 18)),
                    selected: taka == t,
                    selectedColor: kGreen,
                    onSelected: (_) => setState(() => taka = t),
                  ),
              ]),
              const SizedBox(height: 10),
              if (busy)
                Column(children: const [
                  CircularProgressIndicator(),
                  SizedBox(height: 8),
                  Text('Server এ Code বানানো হচ্ছে... ১ মিনিট লাগতে পারে।'),
                ])
              else
                BigButton('Code বানান (3 দিন শুরু)', Icons.add_circle, kGreen,
                    create),
              if (error.isNotEmpty) box(error, const Color(0xFF8B0000)),
              if (made.isNotEmpty) ...[
                heading('এই Code কাস্টমারকে দিন'),
                Card(
                  color: const Color(0xFF1B5E20),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: SelectableText(made,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2)),
                  ),
                ),
                BigButton('Message Copy করুন', Icons.copy, kBlue, copy),
              ],
            ]),
          ),
        );
      },
    );
  }
}

// -------------------------------------------------------------
// b) + c) CODE LIST and REVOKE
// -------------------------------------------------------------
class CodeListPage extends StatefulWidget {
  const CodeListPage({super.key});
  @override
  State<CodeListPage> createState() => _CodeListPageState();
}

class _CodeListPageState extends State<CodeListPage> {
  String filter = 'all';
  String q = '';

  static const filters = {
    'all': 'সব',
    'issued': 'বাকি আছে',
    'used': 'ব্যবহার হইছে',
    'expired': 'মেয়াদ শেষ',
    'revoked': 'বন্ধ',
  };

  Future<void> confirmRevoke(String code) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('$code বন্ধ করবেন?'),
        content: const Text(
            'এই Code আর কাজ করবে না। Customer এর ফোনেও বন্ধ হবে (ফোনে Internet থাকলে)। Internet না থাকলে Internet আসলে পাঠানো হবে।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('না')),
          TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('হ্যাঁ, বন্ধ করুন')),
        ],
      ),
    );
    if (ok == true) {
      await admin.revoke(code);
      if (mounted) {
        say(context, admin.online ? 'বন্ধ করা হয়েছে' : 'Internet আসলে বন্ধ হবে');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: admin,
      builder: (context, _) {
        final s = q.trim().toLowerCase();
        final list = [
          for (final c in admin.view)
            if ('${c['status']}' != 'available' &&
                (filter == 'all' || effStatus(c) == filter) &&
                (s.isEmpty ||
                    '${c['code']} ${c['issuedTo']} ${c['phone']}'
                        .toLowerCase()
                        .contains(s)))
              c
        ];
        return Scaffold(
          appBar: AppBar(title: const Text('Code List')),
          body: SafeArea(
            child: ListView(padding: const EdgeInsets.all(14), children: [
              TextField(
                onChanged: (v) => setState(() => q = v),
                decoration: const InputDecoration(
                    hintText: 'নাম, ফোন বা Code দিয়ে খুঁজুন',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final e in filters.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(e.value, style: const TextStyle(fontSize: 16)),
                        selected: filter == e.key,
                        selectedColor: kBlue,
                        onSelected: (_) => setState(() => filter = e.key),
                      ),
                    ),
                ]),
              ),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(30),
                  child: Center(
                      child: Text('কোনো Code নেই', style: TextStyle(fontSize: 18))),
                ),
              for (final c in list) codeCard(c),
            ]),
          ),
        );
      },
    );
  }

  Widget codeCard(Map<String, dynamic> c) {
    final st = effStatus(c);
    final now = DateTime.now().millisecondsSinceEpoch;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: SelectableText('${c['code']}',
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.bold)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                  color: statusColor[st] ?? Colors.grey,
                  borderRadius: BorderRadius.circular(20)),
              child: Text(
                  c['pending'] == true
                      ? '${statusBn[st] ?? st} (অপেক্ষায়)'
                      : (statusBn[st] ?? st),
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: st == 'issued' ? Colors.black : Colors.white)),
            ),
          ]),
          const SizedBox(height: 6),
          Text('কাকে: ${c['issuedTo'] ?? '-'}   ফোন: ${c['phone'] ?? '-'}',
              style: const TextStyle(fontSize: 16)),
          Text('টাকা: ${numOf(c['taka'])}   দেওয়া: ${fmtDate(numOf(c['issuedAt']))}',
              style: const TextStyle(fontSize: 15, color: Colors.white70)),
          if (st == 'issued')
            Text('মেয়াদ বাকি: ${leftText(numOf(c['expiresAt']) - now)}',
                style: const TextStyle(fontSize: 15, color: kYellow)),
          if (st == 'used')
            Text('ব্যবহার: ${fmtDate(numOf(c['usedAt']))}',
                style: const TextStyle(fontSize: 15, color: Colors.white70)),
          if (st == 'revoked' && c['revokedAt'] != null)
            Text('বন্ধ: ${fmtDate(numOf(c['revokedAt']))}',
                style: const TextStyle(fontSize: 15, color: Colors.white70)),
          if (st == 'expired')
            Text(
                c['finePaid'] == true
                    ? 'জরিমানা: পাওয়া গেছে'
                    : 'জরিমানা বাকি: $fineTaka টাকা',
                style: const TextStyle(fontSize: 15, color: kYellow)),
          if (st == 'issued' || st == 'used')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                    backgroundColor: kRed, foregroundColor: Colors.white),
                onPressed: () => confirmRevoke('${c['code']}'),
                icon: const Icon(Icons.block),
                label: const Text('Code বন্ধ করুন'),
              ),
            ),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------
// d) NOTICE
// -------------------------------------------------------------
class NoticePage extends StatefulWidget {
  const NoticePage({super.key});
  @override
  State<NoticePage> createState() => _NoticePageState();
}

class _NoticePageState extends State<NoticePage> {
  final box0 = TextEditingController();

  @override
  void dispose() {
    box0.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final text = box0.text.trim();
    if (text.isEmpty) {
      say(context, 'আগে Notice লিখুন');
      return;
    }
    box0.clear();
    await admin.sendNotice(text);
    if (mounted) {
      say(context,
          admin.online ? 'সবার কাছে পাঠানো হয়েছে ✅' : 'Internet আসলে পাঠানো হবে');
    }
  }

  Future<void> remove(String id) async {
    try {
      await admin.deleteNotice(id);
    } catch (e) {
      if (mounted) say(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: admin,
      builder: (context, _) {
        final waiting = [
          for (final q in admin.queue)
            if (q['type'] == 'notice') '${q['text']}'
        ];
        return Scaffold(
          appBar: AppBar(title: const Text('Notice')),
          body: SafeArea(
            child: ListView(padding: const EdgeInsets.all(14), children: [
              TextField(
                controller: box0,
                maxLines: 4,
                maxLength: 500,
                decoration: const InputDecoration(
                    hintText: 'Notice লিখুন (নতুন দাম, Update ইত্যাদি)',
                    border: OutlineInputBorder()),
              ),
              BigButton('সবার কাছে পাঠান', Icons.send, kOrange, send),
              box('সবার App এ Pop-up আসবে (যাদের ফোনে Internet আছে ও App খুলবে)।',
                  const Color(0xFF263859)),
              if (waiting.isNotEmpty) heading('পাঠানো বাকি'),
              for (final w in waiting) box('⏳ $w', const Color(0xFF5A4300)),
              heading('আগের Notice'),
              if (admin.notices.isEmpty)
                const Text('এখনো কোনো Notice নেই',
                    style: TextStyle(fontSize: 16, color: Colors.white70)),
              for (final n in admin.notices)
                Card(
                  child: ListTile(
                    title: Text('${n['text']}'),
                    subtitle: Text(fmtDate(numOf(n['at']))),
                    trailing: IconButton(
                        onPressed: () => remove('${n['id']}'),
                        icon: const Icon(Icons.delete)),
                  ),
                ),
            ]),
          ),
        );
      },
    );
  }
}

// -------------------------------------------------------------
// e) FINES
// -------------------------------------------------------------
class FinePage extends StatelessWidget {
  const FinePage({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: admin,
      builder: (context, _) {
        final all = admin.view;
        final due = all.where(fineDue).toList();
        final paid = all
            .where((c) => effStatus(c) == 'expired' && c['finePaid'] == true)
            .length;
        return Scaffold(
          appBar: AppBar(title: const Text('জরিমানা')),
          body: SafeArea(
            child: ListView(padding: const EdgeInsets.all(14), children: [
              box(
                  'বাকি: ${due.length} জন = ${due.length * fineTaka} টাকা\nপাওয়া গেছে: $paid জন = ${paid * fineTaka} টাকা',
                  const Color(0xFF263859)),
              box('3 দিনের ভিতরে Code ব্যবহার না করলে আবার Code নিতে $fineTaka টাকা জরিমানা দিতে হয়।',
                  const Color(0xFF5A4300)),
              if (due.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(30),
                  child: Center(
                      child: Text('কারো জরিমানা বাকি নেই',
                          style: TextStyle(fontSize: 18))),
                ),
              for (final c in due)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${c['issuedTo'] ?? '-'}',
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.bold)),
                          Text('ফোন: ${c['phone'] ?? '-'}',
                              style: const TextStyle(fontSize: 16)),
                          Text(
                              'Code: ${c['code']}   মেয়াদ শেষ: ${fmtDate(numOf(c['expiresAt']))}',
                              style: const TextStyle(
                                  fontSize: 14, color: Colors.white70)),
                          const SizedBox(height: 8),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                                backgroundColor: kGreen,
                                foregroundColor: Colors.white),
                            onPressed: () async {
                              await admin.fineDone('${c['code']}');
                              if (context.mounted) {
                                say(
                                    context,
                                    admin.online
                                        ? 'জরিমানা পাওয়া গেছে ✅'
                                        : 'Internet আসলে Server এ যাবে');
                              }
                            },
                            icon: const Icon(Icons.check),
                            label: const Text('$fineTaka টাকা পেয়েছি'),
                          ),
                        ]),
                  ),
                ),
            ]),
          ),
        );
      },
    );
  }
}

// -------------------------------------------------------------
// f) CUSTOMERS and MONEY
// -------------------------------------------------------------
class CustomersPage extends StatelessWidget {
  const CustomersPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: admin,
      builder: (context, _) {
        final sold = [
          for (final c in admin.view)
            if ('${c['status']}' != 'available') c
        ];
        final groups = <String, List<Map<String, dynamic>>>{};
        for (final c in sold) {
          groups.putIfAbsent(customerKey(c), () => []).add(c);
        }
        var total = 0;
        var revokedMoney = 0;
        for (final c in sold) {
          total += numOf(c['taka']);
          if ('${c['status']}' == 'revoked') revokedMoney += numOf(c['taka']);
        }
        final due = sold.where(fineDue).length;
        final paid = sold
            .where((c) => effStatus(c) == 'expired' && c['finePaid'] == true)
            .length;
        final keys = groups.keys.toList()
          ..sort((a, b) {
            int last(String k) => groups[k]!
                .map((c) => numOf(c['issuedAt']))
                .fold(0, (m, v) => v > m ? v : m);
            return last(b).compareTo(last(a));
          });
        return Scaffold(
          appBar: AppBar(title: const Text('Customer List')),
          body: SafeArea(
            child: ListView(padding: const EdgeInsets.all(14), children: [
              box(
                  'কয়জন কিনছে: ${groups.length} জন\nমোট Code দিছি: ${sold.length} টা\nমোট টাকা: $total টাকা',
                  const Color(0xFF1B5E20)),
              box(
                  'জরিমানা পাওয়া: ${paid * fineTaka} টাকা\nজরিমানা বাকি: ${due * fineTaka} টাকা',
                  const Color(0xFF263859)),
              if (revokedMoney > 0)
                box('মোট টাকার মধ্যে বন্ধ করা Code এর টাকা: $revokedMoney টাকা',
                    const Color(0xFF5A4300)),
              const Text('টাকা = Code দেওয়ার সময় আপনি যা লিখেছিলেন তার যোগফল।',
                  style: TextStyle(fontSize: 13, color: Colors.white70)),
              if (keys.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(30),
                  child: Center(
                      child: Text('এখনো কোনো কাস্টমার নেই',
                          style: TextStyle(fontSize: 18))),
                ),
              for (final k in keys) customerCard(groups[k]!),
            ]),
          ),
        );
      },
    );
  }

  Widget customerCard(List<Map<String, dynamic>> list) {
    final first = list.first;
    var money = 0;
    for (final c in list) {
      money += numOf(c['taka']);
    }
    final due = list.where(fineDue).length;
    return Card(
      child: ListTile(
        leading: const Icon(Icons.person, size: 38),
        title: Text('${first['issuedTo'] ?? '-'}',
            style: const TextStyle(fontSize: 19)),
        subtitle: Text(
            'ফোন: ${first['phone'] ?? '-'}\nCode: ${list.length} টা   টাকা: $money${due > 0 ? '\nজরিমানা বাকি: ${due * fineTaka} টাকা' : ''}',
            style: const TextStyle(fontSize: 15)),
        isThreeLine: true,
      ),
    );
  }
}
// END OF FILE - TOTAL LINES: 1447
