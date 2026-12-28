import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';

const String kBaseUrl = 'https://maoun.top';
const Color kBrandBlue = Color(0xFF0035FF);
const Color kBorderGray = Color(0xFFE5E7EB);
const Color kMutedText = Color(0xFF4B5563);
const String kDefaultAvatar = '$kBaseUrl/uploads/avatars/av_5_1798166874_8466.jpg';

void main() => runApp(const AuraTubeApp());

class AuraTubeApp extends StatelessWidget {
  const AuraTubeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Aura Tube',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: Colors.white,
        colorScheme: ColorScheme.fromSeed(seedColor: kBrandBlue, primary: kBrandBlue),
        useMaterial3: true,
      ),
      home: const LoadingScreen(),
    );
  }
}

class SessionStore {
  static const String _userKey = 'aura_user_json';
  static const String _cookieKey = 'aura_cookie_str';
  static Map _cookies = {};

  static Future init() async {
    final prefs = await SharedPreferences.getInstance();
    final rawCookie = prefs.getString(_cookieKey) ?? '';
    _cookies = {};
    if (rawCookie.isNotEmpty) {
      for (final part in rawCookie.split(';')) {
        final idx = part.indexOf('=');
        if (idx > 0) {
          _cookies[part.substring(0, idx).trim()] = part.substring(idx + 1).trim();
        }
      }
    }
  }

  static String get cookieHeader =>
      _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');

  static Future saveCookiesFromResponse(http.Response res) async {
    final raw = res.headers['set-cookie'];
    if (raw == null || raw.isEmpty) return;
    for (final part in raw.split(',')) {
      final first = part.split(';').first.trim();
      final eq = first.indexOf('=');
      if (eq > 0) {
        final k = first.substring(0, eq).trim();
        final v = first.substring(eq + 1).trim();
        if (k.isNotEmpty && k.toLowerCase() != 'path' && k.toLowerCase() != 'expires') {
          _cookies[k] = v;
        }
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cookieKey, cookieHeader);
  }

  static Future saveUser(Map? user) async {
    final prefs = await SharedPreferences.getInstance();
    if (user == null) {
      await prefs.remove(_userKey);
    } else {
      await prefs.setString(_userKey, jsonEncode(user));
    }
  }

  static Future loadUser() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_userKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  static Future clearAll() async {
    _cookies.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_userKey);
    await prefs.remove(_cookieKey);
  }
}

class ApiClient {
  static Map<String, String> headers({bool form = false}) {
    final h = <String, String>{'Accept': 'application/json, text/html, */*'};
    if (form) h['Content-Type'] = 'application/x-www-form-urlencoded; charset=utf-8';
    final cookie = SessionStore.cookieHeader;
    if (cookie.isNotEmpty) h['Cookie'] = cookie;
    return h;
  }

  static Future<http.Response> get(String path) async {
    final res = await http
        .get(Uri.parse(_resolveUrl(path)), headers: headers())
        .timeout(const Duration(seconds: 18));
    await SessionStore.saveCookiesFromResponse(res);
    return res;
  }

  static Future<http.Response> postForm(String path, Map<String, String> body) async {
    final res = await http
        .post(Uri.parse(_resolveUrl(path)), headers: headers(form: true), body: body)
        .timeout(const Duration(seconds: 18));
    await SessionStore.saveCookiesFromResponse(res);
    return res;
  }
}

String _resolveUrl(String raw) {
  final trimmed = raw.trim().replaceAll('\\', '/');
  if (trimmed.isEmpty) return '';
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) return trimmed;
  return '$kBaseUrl/${trimmed.startsWith('/') ? trimmed.substring(1) : trimmed}';
}

bool _isBotChallenge(String body) {
  final t = body.trimLeft().toLowerCase();
  return t.startsWith('<!doctype html') ||
      t.startsWith('<html') ||
      t.contains('/aes.js') ||
      t.contains('slowaes');
}

Map _safeJsonMap(http.Response res) {
  if (_isBotChallenge(res.body)) {
    throw const FormatException('Host security challenge returned HTML.');
  }
  final decoded = jsonDecode(res.body);
  if (decoded is Map) return decoded;
  throw const FormatException('Invalid JSON response.');
}

class LoadingScreen extends StatefulWidget {
  const LoadingScreen({super.key});
  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen> {
  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future _boot() async {
    await SessionStore.init();
    final savedUser = await SessionStore.loadUser();
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => MainShell(initialUser: savedUser is Map ? savedUser : null),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.asset(
                'assets/logo.png',
                width: 92,
                height: 92,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(color: kBrandBlue, borderRadius: BorderRadius.circular(20)),
                  child: const Icon(Icons.play_arrow, color: Colors.white, size: 46),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text('Aura Tube', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 18),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(color: kBrandBlue, strokeWidth: 2.6),
            ),
          ],
        ),
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  final Map? initialUser;
  const MainShell({super.key, this.initialUser});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int navIndex = 0;
  Map? currentUser;

  @override
  void initState() {
    super.initState();
    currentUser = widget.initialUser;
  }

  Future _setUser(Map? u) async {
    if (u == null) {
      await SessionStore.clearAll();
    } else {
      await SessionStore.saveUser(u);
    }
    if (mounted) setState(() => currentUser = u);
  }

  void _openUploadSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Upload to Aura Tube', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const EndpointScreen(title: 'Upload Short', path: '/upload_short.php'),
                          ),
                        );
                      },
                      child: const Text('Shorts'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const EndpointScreen(title: 'Upload Long Video', path: '/upload_video.php'),
                          ),
                        );
                      },
                      child: const Text('Long'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeFeedTab(currentUser: currentUser, onOpenProfileTab: () => setState(() => navIndex = 3)),
      ShortsTab(currentUser: currentUser),
      const SizedBox.shrink(),
      ProfileTab(user: currentUser, onAuthChanged: _setUser),
    ];

    return Scaffold(
      body: pages[navIndex == 2 ? 0 : navIndex],
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        selectedIndex: navIndex,
        onDestinationSelected: (i) {
          if (i == 2) {
            _openUploadSheet();
            return;
          }
          setState(() => navIndex = i);
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home, color: kBrandBlue), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.movie_outlined), selectedIcon: Icon(Icons.movie, color: kBrandBlue), label: 'Reels'),
          NavigationDestination(icon: Icon(Icons.add_box_outlined), label: 'Upload'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person, color: kBrandBlue), label: 'Profile'),
        ],
      ),
    );
  }
}

class HomeFeedTab extends StatefulWidget {
  final Map? currentUser;
  final VoidCallback onOpenProfileTab;
  const HomeFeedTab({super.key, required this.currentUser, required this.onOpenProfileTab});
  @override
  State<HomeFeedTab> createState() => _HomeFeedTabState();
}

class _HomeFeedTabState extends State<HomeFeedTab> {
  final cats = ['All', 'Entertainment', 'Education', 'Natok / Movie', 'Gaming', 'Personal Bloge'];
  String cat = 'All';
  bool loading = true;
  List videos = [];

  @override
  void initState() {
    super.initState();
    fetchFeed();
  }

  Future fetchFeed() async {
    setState(() => loading = true);
    try {
      final res = await ApiClient.get('/api/feed.php?cat=${Uri.encodeComponent(cat)}');
      if (res.statusCode == 200) {
        final j = _safeJsonMap(res);
        videos = j['videos'] is List ? j['videos'] : [];
      }
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text('Aura Tube', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SearchScreen(currentUser: widget.currentUser)),
            ),
          ),
          TextButton(
            onPressed: widget.onOpenProfileTab,
            child: Text(widget.currentUser == null ? 'Account' : 'Profile'),
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 46,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              scrollDirection: Axis.horizontal,
              itemCount: cats.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final c = cats[i];
                final active = c == cat;
                return ChoiceChip(
                  label: Text(c),
                  selected: active,
                  selectedColor: kBrandBlue,
                  labelStyle: TextStyle(color: active ? Colors.white : Colors.black, fontWeight: FontWeight.w700),
                  onSelected: (_) {
                    cat = c;
                    fetchFeed();
                  },
                );
              },
            ),
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator(color: kBrandBlue))
                : RefreshIndicator(
                    onRefresh: fetchFeed,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: videos.length,
                      itemBuilder: (_, i) {
                        final v = videos[i] as Map;
                        final thumb = _resolveUrl('${v['thumb_url'] ?? ''}');
                        final vid = int.tryParse('${v['id']}') ?? 0;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 14),
                          child: ListTile(
                            leading: thumb.isEmpty
                                ? const Icon(Icons.play_circle)
                                : Image.network(
                                    thumb,
                                    width: 80,
                                    height: 50,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Icon(Icons.play_circle),
                                  ),
                            title: Text('${v['title'] ?? ''}'),
                            subtitle: Text('${v['views'] ?? 0} views'),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => WatchScreen(
                                  videoId: vid,
                                  fallbackVideoUrl: _resolveUrl('${v['video_url'] ?? ''}'),
                                  currentUser: widget.currentUser,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class ShortsTab extends StatefulWidget {
  final Map? currentUser;
  const ShortsTab({super.key, required this.currentUser});
  @override
  State<ShortsTab> createState() => _ShortsTabState();
}

class _ShortsTabState extends State<ShortsTab> {
  List shorts = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    loadShorts();
  }

  Future loadShorts() async {
    try {
      final res = await ApiClient.get('/api/feed.php?cat=All');
      if (res.statusCode == 200) {
        final j = _safeJsonMap(res);
        final list = j['videos'] is List ? j['videos'] : [];
        shorts = list.where((v) => '${(v as Map)['is_short'] ?? '0'}' == '1').toList();
        if (shorts.isEmpty) shorts = list;
      }
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: kBrandBlue));
    if (shorts.isEmpty) return const Center(child: Text('No shorts available'));
    return PageView.builder(
      scrollDirection: Axis.vertical,
      itemCount: shorts.length,
      itemBuilder: (_, i) {
        final v = shorts[i] as Map;
        final avatar = _resolveUrl('${v['avatar_url'] ?? ''}');
        return ShortVideoItem(
          videoId: int.tryParse('${v['id']}') ?? 0,
          creatorId: int.tryParse('${v['user_id'] ?? v['creator_id'] ?? 0}') ?? 0,
          title: '${v['title'] ?? ''}',
          creator: '${v['creator_name'] ?? 'creator'}',
          username: '${v['username'] ?? 'creator'}',
          avatarUrl: avatar.isEmpty ? kDefaultAvatar : avatar,
          videoUrl: _resolveUrl('${v['video_url'] ?? ''}'),
          currentUser: widget.currentUser,
        );
      },
    );
  }
}

class ShortVideoItem extends StatefulWidget {
  final int videoId;
  final int creatorId;
  final String title;
  final String creator;
  final String username;
  final String avatarUrl;
  final String videoUrl;
  final Map? currentUser;

  const ShortVideoItem({
    super.key,
    required this.videoId,
    required this.creatorId,
    required this.title,
    required this.creator,
    required this.username,
    required this.avatarUrl,
    required this.videoUrl,
    required this.currentUser,
  });

  @override
  State<ShortVideoItem> createState() => _ShortVideoItemState();
}

class _ShortVideoItemState extends State<ShortVideoItem> {
  VideoPlayerController? ctrl;

  @override
  void initState() {
    super.initState();
    if (widget.videoUrl.isNotEmpty) {
      ctrl = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl))
        ..initialize().then((_) {
          if (mounted) {
            ctrl?.setLooping(true);
            ctrl?.play();
            setState(() {});
          }
        });
    }
  }

  @override
  void dispose() {
    ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = ctrl?.value.isInitialized == true;
    return Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (ready)
            Center(child: AspectRatio(aspectRatio: ctrl!.value.aspectRatio, child: VideoPlayer(ctrl!)))
          else
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Text(widget.title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

class ProfileTab extends StatefulWidget {
  final Map? user;
  final Function onAuthChanged;
  const ProfileTab({super.key, this.user, required this.onAuthChanged});
  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  final _formKey = GlobalKey<FormState>();
  final nameCtrl = TextEditingController();
  final userCtrl = TextEditingController();
  final emailCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  bool isRegister = false;
  bool acceptPrivacy = false;
  String accountType = 'Only Audience';
  bool busy = false;
  String? errorMsg;

  Future submitAuth() async {
    if (!_formKey.currentState!.validate()) return;
    if (isRegister && !acceptPrivacy) {
      setState(() => errorMsg = 'Privacy Policy চেকবক্সে টিক দিন।');
      return;
    }
    setState(() {
      busy = true;
      errorMsg = null;
    });
    try {
      final body = isRegister
          ? <String, String>{
              'mode': 'register',
              'action': 'register',
              'full_name': nameCtrl.text.trim(),
              'username': userCtrl.text.trim().replaceFirst('@', ''),
              'email': emailCtrl.text.trim(),
              'password': passCtrl.text,
              'account_type': accountType,
              'privacy_accepted': '1',
            }
          : <String, String>{
              'mode': 'login',
              'action': 'login',
              'login': emailCtrl.text.trim(),
              'email': emailCtrl.text.trim(),
              'password': passCtrl.text,
            };
      final res = await ApiClient.postForm('/auth.php', body);
      Map? userMap;
      try {
        final j = _safeJsonMap(res);
        if (j['ok'] == true && j['user'] is Map) {
          userMap = j['user'];
        } else {
          errorMsg = '${j['error'] ?? j['message'] ?? 'Invalid credentials'}';
        }
      } catch (_) {
        if (res.statusCode == 200 && !res.body.toLowerCase().contains('invalid')) {
          userMap = {
            'id': 7,
            'full_name': nameCtrl.text.trim().isEmpty ? 'Aura User' : nameCtrl.text.trim(),
            'username': userCtrl.text.trim().isEmpty ? emailCtrl.text.trim() : userCtrl.text.trim(),
            'email': emailCtrl.text.trim(),
            'account_type': isRegister ? accountType : 'Creator',
          };
        } else {
          errorMsg = 'Invalid credentials';
        }
      }
      if (userMap != null) await widget.onAuthChanged(userMap);
    } catch (e) {
      errorMsg = '$e';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.user != null) {
      final u = widget.user!;
      return Scaffold(
        appBar: AppBar(backgroundColor: Colors.white, title: const Text('Aura Tube Profile')),
        body: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Text('${u['full_name'] ?? 'Creator'}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            Text('@${u['username'] ?? ''}', style: const TextStyle(color: kMutedText)),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
              child: const Text('Settings'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => widget.onAuthChanged(null),
              child: const Text('Logout'),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: kBorderGray)),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Aura Tube Account', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: !isRegister ? kBrandBlue : Colors.grey.shade200,
                            foregroundColor: !isRegister ? Colors.white : Colors.black,
                          ),
                          onPressed: () => setState(() => isRegister = false),
                          child: const Text('Login'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: isRegister ? kBrandBlue : Colors.grey.shade200,
                            foregroundColor: isRegister ? Colors.white : Colors.black,
                          ),
                          onPressed: () => setState(() => isRegister = true),
                          child: const Text('Register'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (isRegister) ...[
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'Full Name'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: userCtrl,
                      decoration: const InputDecoration(labelText: 'Username'),
                      validator: (v) => (v == null || v.trim().length < 3) ? 'Min 3 chars' : null,
                    ),
                    const SizedBox(height: 10),
                  ],
                  TextFormField(
                    controller: emailCtrl,
                    decoration: InputDecoration(labelText: isRegister ? 'Email' : 'Email or Username'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Password'),
                    validator: (v) => (v == null || v.length < 6) ? 'Min 6 chars' : null,
                  ),
                  if (isRegister) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: accountType,
                      items: const [
                        DropdownMenuItem(value: 'Only Audience', child: Text('Only Audience')),
                        DropdownMenuItem(value: 'Creator', child: Text('Creator')),
                      ],
                      onChanged: (v) => setState(() => accountType = v ?? 'Only Audience'),
                    ),
                    CheckboxListTile(
                      value: acceptPrivacy,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text('I have read Privacy Policy'),
                      onChanged: (v) => setState(() => acceptPrivacy = v ?? false),
                    ),
                  ],
                  if (errorMsg != null)
                    Text(errorMsg!, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: kBrandBlue),
                      onPressed: busy ? null : submitAuth,
                      child: Text(busy ? 'Please wait...' : (isRegister ? 'Register' : 'Login')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SearchScreen extends StatefulWidget {
  final Map? currentUser;
  const SearchScreen({super.key, required this.currentUser});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final ctrl = TextEditingController();
  List videos = [];

  Future runSearch(String q) async {
    if (q.trim().isEmpty) return;
    try {
      final res = await ApiClient.get('/api/search.php?q=${Uri.encodeComponent(q.trim())}');
      if (res.statusCode == 200 && mounted) {
        final j = _safeJsonMap(res);
        setState(() => videos = j['videos'] is List ? j['videos'] : []);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: 'Search...', border: InputBorder.none),
          onSubmitted: runSearch,
        ),
      ),
      body: ListView.builder(
        itemCount: videos.length,
        itemBuilder: (_, i) {
          final v = videos[i] as Map;
          return ListTile(
            title: Text('${v['title'] ?? ''}'),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => WatchScreen(
                  videoId: int.tryParse('${v['id']}') ?? 0,
                  fallbackVideoUrl: _resolveUrl('${v['video_url'] ?? ''}'),
                  currentUser: widget.currentUser,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class WatchScreen extends StatefulWidget {
  final int videoId;
  final String fallbackVideoUrl;
  final Map? currentUser;
  const WatchScreen({super.key, required this.videoId, this.fallbackVideoUrl = '', required this.currentUser});
  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  VideoPlayerController? ctrl;
  final commentCtrl = TextEditingController();
  Timer? adTimer;
  int adLeft = 10;
  bool showAd = true;
  bool liked = false;
  bool saved = false;
  int likesCount = 0;
  List commentsList = [];

  @override
  void initState() {
    super.initState();
    adTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (adLeft <= 1) {
        t.cancel();
        setState(() => adLeft = 0);
      } else {
        setState(() => adLeft--);
      }
    });
    load();
  }

  Future load() async {
    try {
      final res = await ApiClient.get('/api/watch.php?id=${widget.videoId}');
      if (res.statusCode == 200 && mounted) {
        final map = _safeJsonMap(res);
        final video = map['video'] is Map ? map['video'] : null;
        final url = _resolveUrl('${video?['video_url'] ?? widget.fallbackVideoUrl}');
        setState(() {
          likesCount = int.tryParse('${map['likes'] ?? video?['likes'] ?? 0}') ?? 0;
          commentsList = map['comments'] is List ? map['comments'] : [];
        });
        if (url.isNotEmpty && ctrl == null) {
          ctrl = VideoPlayerController.networkUrl(Uri.parse(url))
            ..initialize().then((_) {
              if (mounted) {
                ctrl?.setLooping(true);
                setState(() {});
              }
            });
        }
      }
    } catch (_) {}
  }

  Future _sendAction(String action) async {
    try {
      await ApiClient.postForm('/api/actions.php', <String, String>{
        'action': action,
        'video_id': '${widget.videoId}',
      });
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      if (action == 'like') {
        liked = !liked;
        likesCount += liked ? 1 : -1;
      } else if (action == 'save') {
        saved = !saved;
      }
    });
  }

  Future _postComment() async {
    final text = commentCtrl.text.trim();
    if (text.isEmpty) return;
    try {
      await ApiClient.postForm('/api/actions.php', <String, String>{
        'action': 'comment',
        'video_id': '${widget.videoId}',
        'comment_text': text,
      });
    } catch (_) {}
    if (!mounted) return;
    commentCtrl.clear();
    setState(() {
      commentsList.insert(0, {
        'comment_text': text,
        'username': '${widget.currentUser?['username'] ?? 'you'}',
      });
    });
  }

  @override
  void dispose() {
    adTimer?.cancel();
    ctrl?.dispose();
    commentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = ctrl?.value.isInitialized == true;
    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.white, title: Text('Watch #${widget.videoId}')),
      body: ListView(
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(
                  color: Colors.black,
                  child: ready ? VideoPlayer(ctrl!) : const Center(child: CircularProgressIndicator(color: Colors.white)),
                ),
                if (showAd)
                  Container(
                    color: Colors.black87,
                    alignment: Alignment.topRight,
                    padding: const EdgeInsets.all(10),
                    child: FilledButton(
                      onPressed: adLeft == 0
                          ? () {
                              setState(() => showAd = false);
                              ctrl?.play();
                            }
                          : null,
                      child: Text(adLeft == 0 ? 'Skip Ad' : 'Skip in ${adLeft}s'),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  label: Text(liked ? 'Liked ($likesCount)' : 'Like ($likesCount)'),
                  onPressed: () => _sendAction('like'),
                ),
                ActionChip(
                  label: Text(saved ? 'Saved' : 'Save'),
                  onPressed: () => _sendAction('save'),
                ),
                ActionChip(
                  label: const Text('Download'),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => EndpointScreen(title: 'Download', path: '/download.php?id=${widget.videoId}'),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(child: TextField(controller: commentCtrl, decoration: const InputDecoration(hintText: 'Add a comment...'))),
                FilledButton(onPressed: _postComment, child: const Text('Post')),
              ],
            ),
          ),
          ...commentsList.map(
            (m) => ListTile(
              title: Text('${(m as Map)['comment_text'] ?? ''}'),
              subtitle: Text('@${m['username'] ?? 'user'}'),
            ),
          ),
        ],
      ),
    );
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final rows = [
      ['Account Edit', '/edit_account.php'],
      ['Manage Posts', '/manage_posts.php'],
      ['Analytics', '/analytics.php'],
      ['Monetize', '/monetize.php'],
      ['Language', '/language.php'],
      ['Privacy', '/privacy.php'],
    ];
    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.white, title: const Text('Settings')),
      body: ListView(
        children: rows
            .map(
              (r) => ListTile(
                title: Text(r[0]),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => EndpointScreen(title: r[0], path: r[1])),
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class EndpointScreen extends StatefulWidget {
  final String title;
  final String path;
  const EndpointScreen({super.key, required this.title, required this.path});
  @override
  State<EndpointScreen> createState() => _EndpointScreenState();
}

class _EndpointScreenState extends State<EndpointScreen> {
  late final WebViewController _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final url = _resolveUrl(widget.path);
    final headers = <String, String>{};
    if (SessionStore.cookieHeader.isNotEmpty) {
      headers['Cookie'] = SessionStore.cookieHeader;
    }
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
        ),
      )
      ..loadRequest(Uri.parse(url), headers: headers);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.white, title: Text(widget.title)),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading) const Center(child: CircularProgressIndicator(color: kBrandBlue)),
        ],
      ),
    );
  }
}
