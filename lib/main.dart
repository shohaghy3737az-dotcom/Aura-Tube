      - name: Write clean lib/main.dart
        run: |
          mkdir -p lib
          cat <<'DART' > lib/main.dart
          import 'dart:async';
          import 'dart:convert';
          import 'package:flutter/material.dart';
          import 'package:flutter/services.dart';
          import 'package:http/http.dart' as http;
          import 'package:shared_preferences/shared_preferences.dart';
          import 'package:video_player/video_player.dart';
          import 'package:webview_flutter/webview_flutter.dart';

          const String kBaseUrl = 'https://maoun.top';
          const Color kBrandBlue = Color(0xFF0035FF);
          const Color kBannerDarkBlue = Color(0xFF0A1F63);
          const Color kBorderGray = Color(0xFFE5E7EB);
          const Color kMutedText = Color(0xFF4B5563);
          const Color kDangerRed = Color(0xFFDC2626);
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
                  fontFamily: 'Roboto',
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
                  final lk = k.toLowerCase();
                  if (k.isNotEmpty && lk != 'path' && lk != 'expires' && lk != 'max-age' && lk != 'samesite') {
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
              await Future.delayed(const Duration(milliseconds: 700));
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
              return const Scaffold(
                backgroundColor: Colors.white,
                body: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 44,
                        height: 44,
                        child: CircularProgressIndicator(color: kBrandBlue, strokeWidth: 3.5),
                      ),
                      SizedBox(height: 12),
                      Text(
                        'Aura Tube',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: Color(0xFF374151)),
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
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Upload to Aura Tube', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(side: const BorderSide(color: kBorderGray)),
                                onPressed: () {
                                  Navigator.pop(context);
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (_) => const EndpointScreen(title: 'Upload Short', path: '/upload_short.php')),
                                  );
                                },
                                child: const Text('Shorts', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w700)),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(side: const BorderSide(color: kBorderGray)),
                                onPressed: () {
                                  Navigator.pop(context);
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (_) => const EndpointScreen(title: 'Upload Long Video', path: '/upload_video.php')),
                                  );
                                },
                                child: const Text('Long', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w700)),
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
                HomeFeedTab(
                  currentUser: currentUser,
                  onOpenProfileTab: () => setState(() => navIndex = 3),
                  onOpenReelsTab: () => setState(() => navIndex = 1),
                ),
                ShortsTab(currentUser: currentUser, onBackHome: () => setState(() => navIndex = 0)),
                const SizedBox.shrink(),
                ProfileTab(user: currentUser, onAuthChanged: _setUser),
              ];

              return Scaffold(
                body: pages[navIndex == 2 ? 0 : navIndex],
                bottomNavigationBar: Container(
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: kBorderGray))),
                  child: NavigationBar(
                    height: 62,
                    backgroundColor: Colors.white,
                    surfaceTintColor: Colors.white,
                    indicatorColor: Colors.transparent,
                    selectedIndex: navIndex,
                    labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                    onDestinationSelected: (i) {
                      if (i == 2) {
                        _openUploadSheet();
                        return;
                      }
                      setState(() => navIndex = i);
                    },
                    destinations: const [
                      NavigationDestination(icon: Icon(Icons.home_outlined, size: 22), selectedIcon: Icon(Icons.home, size: 22, color: kBrandBlue), label: 'Home'),
                      NavigationDestination(icon: Icon(Icons.movie_outlined, size: 22), selectedIcon: Icon(Icons.movie, size: 22, color: kBrandBlue), label: 'Reels'),
                      NavigationDestination(icon: Icon(Icons.add_box_outlined, size: 24), label: 'Upload'),
                      NavigationDestination(icon: Icon(Icons.person_outline, size: 22), selectedIcon: Icon(Icons.person, size: 22, color: kBrandBlue), label: 'Profile'),
                    ],
                  ),
                ),
              );
            }
          }

          class HomeFeedTab extends StatefulWidget {
            final Map? currentUser;
            final VoidCallback onOpenProfileTab;
            final VoidCallback onOpenReelsTab;

            const HomeFeedTab({
              super.key,
              required this.currentUser,
              required this.onOpenProfileTab,
              required this.onOpenReelsTab,
            });

            @override
            State<HomeFeedTab> createState() => _HomeFeedTabState();
          }

          class _HomeFeedTabState extends State<HomeFeedTab> {
            final cats = ['All', 'Entertainment', 'Education', 'Natok / Movie', 'Gaming', 'Personal Bloge'];
            String cat = 'All';
            bool loading = true;
            List videos = [];
            List shorts = [];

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
                  final all = j['videos'] is List ? j['videos'] : [];
                  shorts = all.where((v) => '${(v as Map)['is_short'] ?? '0'}' == '1').toList();
                  videos = all.where((v) => '${(v as Map)['is_short'] ?? '0'}' != '1').toList();
                  if (videos.isEmpty) videos = all;
                }
              } catch (_) {}
              if (mounted) setState(() => loading = false);
            }

            @override
            Widget build(BuildContext context) {
              return Scaffold(
                appBar: AppBar(
                  backgroundColor: Colors.white,
                  surfaceTintColor: Colors.white,
                  elevation: 0,
                  titleSpacing: 12,
                  title: Row(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(color: kBrandBlue, borderRadius: BorderRadius.circular(6)),
                        child: const Icon(Icons.play_arrow, color: Colors.white, size: 16),
                      ),
                      const SizedBox(width: 7),
                      const Text('Aura Tube', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.black)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => SearchScreen(currentUser: widget.currentUser)),
                          ),
                          child: Container(
                            height: 36,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF3F4F6),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: kBorderGray),
                            ),
                            alignment: Alignment.centerLeft,
                            child: const Text('ভিডিও খুঁজুন...', style: TextStyle(fontSize: 12.5, color: kMutedText)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: kBorderGray),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          minimumSize: Size.zero,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                        ),
                        onPressed: widget.onOpenProfileTab,
                        child: const Text('Profile', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.black)),
                      ),
                    ],
                  ),
                ),
                body: Column(
                  children: [
                    Container(
                      height: 46,
                      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kBorderGray))),
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        scrollDirection: Axis.horizontal,
                        itemCount: cats.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final c = cats[i];
                          final active = c == cat;
                          return InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () {
                              cat = c;
                              fetchFeed();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: active ? kBrandBlue : Colors.white,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: active ? kBrandBlue : kBorderGray),
                              ),
                              child: Text(
                                c,
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: active ? Colors.white : Colors.black),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    Expanded(
                      child: loading
                          ? const Center(child: CircularProgressIndicator(color: kBrandBlue))
                          : RefreshIndicator(
                              color: kBrandBlue,
                              onRefresh: fetchFeed,
                              child: ListView.builder(
                                padding: const EdgeInsets.only(bottom: 16),
                                itemCount: videos.length + (shorts.isNotEmpty ? 1 : 0),
                                itemBuilder: (_, i) {
                                  if (shorts.isNotEmpty && i == 1) {
                                    return _buildSuggestedShorts();
                                  }
                                  final idx = (shorts.isNotEmpty && i > 1) ? i - 1 : i;
                                  final v = videos[idx] as Map;
                                  final thumb = _resolveUrl('${v['thumb_url'] ?? ''}');
                                  final videoUrl = _resolveUrl('${v['video_url'] ?? ''}');
                                  final vid = int.tryParse('${v['id']}') ?? 0;
                                  final creatorId = int.tryParse('${v['user_id'] ?? v['creator_id'] ?? 0}') ?? 0;
                                  final avatar = _resolveUrl('${v['avatar_url'] ?? ''}');
                                  final username = '${v['username'] ?? v['creator_name'] ?? 'creator'}';

                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      InkWell(
                                        onTap: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => WatchScreen(videoId: vid, fallbackVideoUrl: videoUrl, currentUser: widget.currentUser),
                                          ),
                                        ),
                                        child: Stack(
                                          children: [
                                            AspectRatio(
                                              aspectRatio: 16 / 9,
                                              child: thumb.isEmpty
                                                  ? Container(color: Colors.black12)
                                                  : Image.network(thumb, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: Colors.black)),
                                            ),
                                            Positioned(
                                              right: 10,
                                              bottom: 8,
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(4)),
                                                child: Text('${v['duration'] ?? '02:05'}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            InkWell(
                                              onTap: creatorId > 0
                                                  ? () => Navigator.push(
                                                        context,
                                                        MaterialPageRoute(
                                                          builder: (_) => ChannelProfileScreen(
                                                            userId: creatorId,
                                                            initialName: '${v['creator_name'] ?? username}',
                                                            initialUsername: username,
                                                            initialAvatar: avatar,
                                                            currentUser: widget.currentUser,
                                                          ),
                                                        ),
                                                      )
                                                  : null,
                                              child: CircleAvatar(radius: 18, backgroundImage: NetworkImage(avatar.isNotEmpty ? avatar : kDefaultAvatar)),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text('${v['title'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Colors.black)),
                                                  const SizedBox(height: 2),
                                                  Text('${v['creator_name'] ?? username} • ${v['views'] ?? 0} views', style: const TextStyle(fontSize: 12, color: kMutedText)),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                    ),
                  ],
                ),
              );
            }

            Widget _buildSuggestedShorts() {
              return Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 0, 14),
                decoration: const BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: kBorderGray))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: const Color(0xFFFF6B00), borderRadius: BorderRadius.circular(6)),
                          child: const Text('Shorts', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 8),
                        const Text('Suggested Shorts', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 230,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: shorts.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (_, idx) {
                          final s = shorts[idx] as Map;
                          final thumb = _resolveUrl('${s['thumb_url'] ?? ''}');
                          return InkWell(
                            onTap: widget.onOpenReelsTab,
                            child: SizedBox(
                              width: 138,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: thumb.isEmpty
                                          ? Container(color: Colors.black12)
                                          : Image.network(thumb, width: 138, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: Colors.black)),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text('${s['title'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                                  Text('${s['views'] ?? 0} views', style: const TextStyle(fontSize: 11.5, color: kMutedText)),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            }
          }

          class ShortsTab extends StatefulWidget {
            final Map? currentUser;
            final VoidCallback onBackHome;
            const ShortsTab({super.key, required this.currentUser, required this.onBackHome});
            @override
            State<ShortsTab> createState() => _ShortsTabState();
          }

          class _ShortsTabState extends State<ShortsTab> {
            String tab = 'for_you';
            List shorts = [];
            bool loading = true;

            @override
            void initState() {
              super.initState();
              loadShorts();
            }

            Future loadShorts() async {
              setState(() => loading = true);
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
              return Scaffold(
                backgroundColor: Colors.black,
                body: Stack(
                  children: [
                    if (loading)
                      const Center(child: CircularProgressIndicator(color: Colors.white))
                    else if (shorts.isEmpty)
                      const Center(child: Text('No shorts available', style: TextStyle(color: Colors.white)))
                    else
                      PageView.builder(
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
                            avatarUrl: avatar.isNotEmpty ? avatar : kDefaultAvatar,
                            videoUrl: _resolveUrl('${v['video_url'] ?? ''}'),
                            currentUser: widget.currentUser,
                          );
                        },
                      ),
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(
                          children: [
                            IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: widget.onBackHome),
                            const Spacer(),
                            _pill('For You', tab == 'for_you', () {
                              setState(() => tab = 'for_you');
                              loadShorts();
                            }),
                            const SizedBox(width: 8),
                            _pill('Trending', tab == 'trending', () {
                              setState(() => tab = 'trending');
                              loadShorts();
                            }),
                            const Spacer(),
                            const SizedBox(width: 48),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }

            Widget _pill(String label, bool active, VoidCallback onTap) {
              return InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                  decoration: BoxDecoration(
                    color: active ? kBrandBlue : Colors.white.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700)),
                ),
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
            bool liked = false;
            bool subscribed = false;
            int likes = 1;
            List comments = [];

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

            void _openCommentsSheet() {
              String sort = 'top';
              final textCtrl = TextEditingController();
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.white,
                shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
                builder: (ctx) => StatefulBuilder(
                  builder: (ctx, setSheet) => Padding(
                    padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.of(ctx).viewInsets.bottom + 14),
                    child: SizedBox(
                      height: 360,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text('Comments ${comments.length}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                              const Spacer(),
                              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                            ],
                          ),
                          Row(
                            children: [
                              ChoiceChip(label: const Text('Top'), selected: sort == 'top', selectedColor: kBrandBlue, labelStyle: TextStyle(color: sort == 'top' ? Colors.white : Colors.black), onSelected: (_) => setSheet(() => sort = 'top')),
                              const SizedBox(width: 8),
                              ChoiceChip(label: const Text('Newest'), selected: sort == 'newest', selectedColor: kBrandBlue, labelStyle: TextStyle(color: sort == 'newest' ? Colors.white : Colors.black), onSelected: (_) => setSheet(() => sort = 'newest')),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Expanded(
                            child: ListView.builder(
                              itemCount: comments.length,
                              itemBuilder: (_, i) {
                                final c = comments[i] as Map;
                                return ListTile(
                                  dense: true,
                                  leading: CircleAvatar(radius: 15, backgroundColor: kBrandBlue, child: Text('${c['username'] ?? 'U'}'.substring(0, 1).toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 12))),
                                  title: Text('@${c['username'] ?? 'user'}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                                  subtitle: Text('${c['text'] ?? ''}'),
                                );
                              },
                            ),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: textCtrl,
                                  decoration: InputDecoration(
                                    hintText: 'Add a comment...',
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(999)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                style: FilledButton.styleFrom(backgroundColor: kBrandBlue),
                                onPressed: () async {
                                  final t = textCtrl.text.trim();
                                  if (t.isEmpty) return;
                                  try {
                                    await ApiClient.postForm('/api/actions.php', {'action': 'comment', 'video_id': '${widget.videoId}', 'comment_text': t});
                                  } catch (_) {}
                                  setSheet(() {
                                    comments.insert(0, {'username': '${widget.currentUser?['username'] ?? 'you'}', 'text': t});
                                  });
                                  textCtrl.clear();
                                },
                                child: const Text('Post'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }

            void _openMoreSheet() {
              showModalBottomSheet(
                context: context,
                backgroundColor: Colors.white,
                shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
                builder: (_) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w700))),
                      ListTile(
                        title: const Text('Download'),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(builder: (_) => EndpointScreen(title: 'Download', path: '/download.php?id=${widget.videoId}')));
                        },
                      ),
                      ListTile(
                        title: const Text('Share'),
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: '$kBaseUrl/watch.php?id=${widget.videoId}'));
                          Navigator.pop(context);
                        },
                      ),
                      ListTile(title: const Text('Not interested'), onTap: () => Navigator.pop(context)),
                      ListTile(title: const Text("Don't recommend channel"), onTap: () => Navigator.pop(context)),
                      ListTile(title: const Text('Report', style: TextStyle(color: kDangerRed, fontWeight: FontWeight.w700)), onTap: () => Navigator.pop(context)),
                    ],
                  ),
                ),
              );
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
                      GestureDetector(
                        onTap: () => setState(() => ctrl!.value.isPlaying ? ctrl!.pause() : ctrl!.play()),
                        child: Center(child: AspectRatio(aspectRatio: ctrl!.value.aspectRatio, child: VideoPlayer(ctrl!))),
                      )
                    else
                      const Center(child: CircularProgressIndicator(color: Colors.white)),
                    Positioned(
                      right: 12,
                      bottom: 92,
                      child: Column(
                        children: [
                          _actionBtn(liked ? Icons.thumb_up : Icons.thumb_up_outlined, '$likes', active: liked, onTap: () async {
                            try {
                              await ApiClient.postForm('/api/actions.php', {'action': 'like', 'video_id': '${widget.videoId}'});
                            } catch (_) {}
                            setState(() {
                              liked = !liked;
                              likes += liked ? 1 : -1;
                            });
                          }),
                          const SizedBox(height: 14),
                          _actionBtn(Icons.comment_outlined, '${comments.length}', onTap: _openCommentsSheet),
                          const SizedBox(height: 14),
                          _actionBtn(Icons.share_outlined, 'Share', onTap: () => Clipboard.setData(ClipboardData(text: '$kBaseUrl/watch.php?id=${widget.videoId}'))),
                          const SizedBox(height: 14),
                          _actionBtn(Icons.more_horiz, 'More', onTap: _openMoreSheet),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 14,
                      right: 78,
                      bottom: 24,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(radius: 17, backgroundImage: NetworkImage(widget.avatarUrl)),
                              const SizedBox(width: 8),
                              Text('@${widget.username}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                              const SizedBox(width: 10),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: subscribed ? Colors.white24 : kBrandBlue,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                  minimumSize: Size.zero,
                                ),
                                onPressed: () => setState(() => subscribed = !subscribed),
                                child: Text(subscribed ? 'Subscribed' : 'Subscribe', style: const TextStyle(fontSize: 12)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(widget.title, style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }

            Widget _actionBtn(IconData icon, String label, {bool active = false, required VoidCallback onTap}) {
              return InkWell(
                onTap: onTap,
                child: Column(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: active ? kBrandBlue : Colors.white.withOpacity(0.18), shape: BoxShape.circle),
                      child: Icon(icon, color: Colors.white, size: 22),
                    ),
                    const SizedBox(height: 3),
                    Text(label, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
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

          class _ProfileTabState extends State<ProfileTab> with SingleTickerProviderStateMixin {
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
            late TabController _tabCtrl;

            @override
            void initState() {
              super.initState();
              _tabCtrl = TabController(length: 2, vsync: this);
            }

            Future submitAuth() async {
              if (!_formKey.currentState!.validate()) return;
              if (isRegister && !acceptPrivacy) {
                setState(() => errorMsg = 'I have read Privacy Policy চেকবক্সে টিক দিন।');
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
                      'id': 8,
                      'full_name': nameCtrl.text.trim().isEmpty ? 'snannan' : nameCtrl.text.trim(),
                      'username': userCtrl.text.trim().isEmpty ? 'svava' : userCtrl.text.trim(),
                      'email': emailCtrl.text.trim(),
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

            void _openOptionsSheet() {
              showModalBottomSheet(
                context: context,
                backgroundColor: Colors.white,
                shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
                builder: (_) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Padding(padding: EdgeInsets.all(14), child: Text('Aura Tube Options', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                      ListTile(
                        leading: const Icon(Icons.video_call_outlined),
                        title: const Text('Upload Long Video'),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const EndpointScreen(title: 'Upload Long Video', path: '/upload_video.php')));
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.edit_outlined),
                        title: const Text('Edit Channel'),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(builder: (_) => EditChannelScreen(user: widget.user ?? {})));
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.settings_outlined),
                        title: const Text('Settings'),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsScreen(onLogout: () => widget.onAuthChanged(null))));
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.logout, color: kDangerRed),
                        title: const Text('Logout', style: TextStyle(color: kDangerRed, fontWeight: FontWeight.w700)),
                        onTap: () async {
                          Navigator.pop(context);
                          await widget.onAuthChanged(null);
                        },
                      ),
                    ],
                  ),
                ),
              );
            }

            @override
            Widget build(BuildContext context) {
              if (widget.user != null) {
                final u = widget.user!;
                final fullName = '${u['full_name'] ?? 'snannan'}';
                final handle = '${u['username'] ?? 'svava'}';
                return Scaffold(
                  body: ListView(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            height: 132,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(colors: [kBannerDarkBlue, kBrandBlue], begin: Alignment.topLeft, end: Alignment.bottomRight),
                            ),
                            alignment: Alignment.topRight,
                            child: SafeArea(
                              child: IconButton(icon: const Icon(Icons.more_vert, color: Colors.white), onPressed: _openOptionsSheet),
                            ),
                          ),
                          Positioned(
                            left: 16,
                            bottom: -36,
                            child: CircleAvatar(
                              radius: 38,
                              backgroundColor: Colors.white,
                              child: CircleAvatar(
                                radius: 35,
                                backgroundColor: kBrandBlue,
                                child: Text(fullName.isNotEmpty ? fullName.substring(0, 1).toUpperCase() : 'S', style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 46),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(fullName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                            Text('@$handle', style: const TextStyle(color: kMutedText)),
                            const SizedBox(height: 6),
                            const Text('0 followers • 0 videos • 0 shorts', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(side: const BorderSide(color: kBorderGray)),
                                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AnalyticsScreen())),
                                    child: const Text('Analytics', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w700)),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(side: const BorderSide(color: kBorderGray)),
                                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EditChannelScreen(user: u))),
                                    child: const Text('Edit channel', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w700)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      TabBar(controller: _tabCtrl, labelColor: Colors.black, indicatorColor: kBrandBlue, tabs: const [Tab(text: 'Videos'), Tab(text: 'Shorts')]),
                      const SizedBox(height: 64),
                      const Center(child: Text('No videos yet.', style: TextStyle(color: kMutedText))),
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
                                Expanded(child: FilledButton(style: FilledButton.styleFrom(backgroundColor: !isRegister ? kBrandBlue : Colors.grey.shade200, foregroundColor: !isRegister ? Colors.white : Colors.black), onPressed: () => setState(() => isRegister = false), child: const Text('Login'))),
                                const SizedBox(width: 10),
                                Expanded(child: FilledButton(style: FilledButton.styleFrom(backgroundColor: isRegister ? kBrandBlue : Colors.grey.shade200, foregroundColor: isRegister ? Colors.white : Colors.black), onPressed: () => setState(() => isRegister = true), child: const Text('Register'))),
                              ],
                            ),
                            const SizedBox(height: 14),
                            if (isRegister) ...[
                              TextFormField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null),
                              const SizedBox(height: 10),
                              TextFormField(controller: userCtrl, decoration: const InputDecoration(labelText: 'Username'), validator: (v) => (v == null || v.trim().length < 3) ? 'Min 3 chars' : null),
                              const SizedBox(height: 10),
                            ],
                            TextFormField(controller: emailCtrl, decoration: InputDecoration(labelText: isRegister ? 'Email' : 'Email or Username'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null),
                            const SizedBox(height: 10),
                            TextFormField(controller: passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Password'), validator: (v) => (v == null || v.length < 6) ? 'Min 6 chars' : null),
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
                            if (errorMsg != null) Text(errorMsg!, style: const TextStyle(color: kDangerRed, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 12),
                            SizedBox(width: double.infinity, height: 46, child: FilledButton(style: FilledButton.styleFrom(backgroundColor: kBrandBlue), onPressed: busy ? null : submitAuth, child: Text(busy ? 'Please wait...' : (isRegister ? 'Register' : 'Login')))),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }
          }

          class AnalyticsScreen extends StatelessWidget {
            const AnalyticsScreen({super.key});
            @override
            Widget build(BuildContext context) {
              return Scaffold(
                appBar: AppBar(backgroundColor: Colors.white, title: const Text('Creator Analytics')),
                body: ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.55,
                      children: const [
                        _MetricCard(label: 'Videos', value: '0'),
                        _MetricCard(label: 'Total Views', value: '0'),
                        _MetricCard(label: 'Avg / Video', value: '0'),
                        _MetricCard(label: 'Est. Revenue', value: '\$0.0000', sub: 'Not monetized (\$0.0000)'),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: kBorderGray)),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Per-Video Analytics', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          SizedBox(height: 10),
                          Text('No videos uploaded yet.', style: TextStyle(color: kMutedText)),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }
          }

          class _MetricCard extends StatelessWidget {
            final String label;
            final String value;
            final String? sub;
            const _MetricCard({required this.label, required this.value, this.sub});
            @override
            Widget build(BuildContext context) {
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: kBorderGray)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(label, style: const TextStyle(color: kMutedText, fontSize: 12.5)),
                    const SizedBox(height: 4),
                    Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    if (sub != null) Text(sub!, style: const TextStyle(fontSize: 11, color: kMutedText)),
                  ],
                ),
              );
            }
          }

          class EditChannelScreen extends StatefulWidget {
            final Map user;
            const EditChannelScreen({super.key, required this.user});
            @override
            State<EditChannelScreen> createState() => _EditChannelScreenState();
          }

          class _EditChannelScreenState extends State<EditChannelScreen> {
            late final TextEditingController nameCtrl;
            late final TextEditingController handleCtrl;
            final descCtrl = TextEditingController();

            @override
            void initState() {
              super.initState();
              nameCtrl = TextEditingController(text: '${widget.user['full_name'] ?? 'snannan'}');
              handleCtrl = TextEditingController(text: '${widget.user['username'] ?? 'svava'}');
            }

            @override
            Widget build(BuildContext context) {
              final uid = widget.user['id'] ?? 8;
              final profileUrl = '$kBaseUrl/profile.php?id=$uid';
              return Scaffold(
                appBar: AppBar(
                  backgroundColor: Colors.white,
                  title: const Text('Edit channel'),
                  actions: [
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: kBrandBlue),
                        onPressed: () async {
                          await ApiClient.postForm('/edit_account.php', {
                            'full_name': nameCtrl.text.trim(),
                            'username': handleCtrl.text.trim(),
                            'bio': descCtrl.text.trim(),
                          });
                          if (mounted) Navigator.pop(context);
                        },
                        child: const Text('Save'),
                      ),
                    ),
                  ],
                ),
                body: ListView(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          height: 140,
                          decoration: const BoxDecoration(gradient: LinearGradient(colors: [kBannerDarkBlue, kBrandBlue])),
                          alignment: Alignment.bottomRight,
                          padding: const EdgeInsets.all(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                            child: const Text('Banner Photo', style: TextStyle(color: Colors.white, fontSize: 12)),
                          ),
                        ),
                        Positioned(
                          left: 16,
                          bottom: -34,
                          child: CircleAvatar(radius: 36, backgroundColor: kBrandBlue, child: const Icon(Icons.camera_alt_outlined, color: Colors.white)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 46),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Name')),
                          const SizedBox(height: 12),
                          TextField(controller: handleCtrl, decoration: const InputDecoration(labelText: 'Handle')),
                          const SizedBox(height: 14),
                          const Text('Channel URL', style: TextStyle(color: kMutedText, fontSize: 12.5)),
                          Row(
                            children: [
                              Expanded(child: Text(profileUrl, style: const TextStyle(color: kBrandBlue, fontWeight: FontWeight.w600))),
                              OutlinedButton(
                                onPressed: () => Clipboard.setData(ClipboardData(text: profileUrl)),
                                child: const Text('Copy'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextField(controller: descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Description', hintText: 'Write about your channel...')),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }
          }

          class SettingsScreen extends StatelessWidget {
            final Future Function() onLogout;
            const SettingsScreen({super.key, required this.onLogout});
            @override
            Widget build(BuildContext context) {
              return Scaffold(
                appBar: AppBar(backgroundColor: Colors.white, title: const Text('Settings')),
                body: ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    const Text('Account', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    ListTile(title: const Text('Account Edit'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EndpointScreen(title: 'Account Edit', path: '/edit_account.php')))),
                    ListTile(title: const Text('Manage Posts'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EndpointScreen(title: 'Manage Posts', path: '/manage_posts.php')))),
                    ListTile(title: const Text('Analytics'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AnalyticsScreen()))),
                    ListTile(title: const Text('Monetize'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MonetizeScreen()))),
                    const SizedBox(height: 12),
                    const Text('Preferences & Support', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    ListTile(title: const Text('Display & Language'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LanguageDisplayScreen()))),
                    ListTile(title: const Text('Policies'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PoliciesScreen()))),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(side: const BorderSide(color: kDangerRed), padding: const EdgeInsets.symmetric(vertical: 14)),
                      onPressed: () async {
                        await onLogout();
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: const Text('Logout', style: TextStyle(color: kDangerRed, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              );
            }
          }

          class LanguageDisplayScreen extends StatefulWidget {
            const LanguageDisplayScreen({super.key});
            @override
            State<LanguageDisplayScreen> createState() => _LanguageDisplayScreenState();
          }

          class _LanguageDisplayScreenState extends State<LanguageDisplayScreen> {
            String lang = 'বাংলা';
            String region = 'BD';
            String theme = 'Light (#ffffff)';
            @override
            Widget build(BuildContext context) {
              return Scaffold(
                appBar: AppBar(backgroundColor: Colors.white, title: const Text('Settings')),
                body: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Text('Language, Region & Display', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(value: lang, items: const [DropdownMenuItem(value: 'বাংলা', child: Text('বাংলা')), DropdownMenuItem(value: 'English', child: Text('English'))], onChanged: (v) => setState(() => lang = v ?? lang)),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(value: region, items: const [DropdownMenuItem(value: 'BD', child: Text('BD')), DropdownMenuItem(value: 'Global', child: Text('Global'))], onChanged: (v) => setState(() => region = v ?? region)),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(value: theme, items: const [DropdownMenuItem(value: 'Light (#ffffff)', child: Text('Light (#ffffff)'))], onChanged: (v) => setState(() => theme = v ?? theme)),
                    const SizedBox(height: 18),
                    SizedBox(width: 120, child: FilledButton(style: FilledButton.styleFrom(backgroundColor: kBrandBlue), onPressed: () => Navigator.pop(context), child: const Text('Update'))),
                  ],
                ),
              );
            }
          }

          class PoliciesScreen extends StatelessWidget {
            const PoliciesScreen({super.key});
            @override
            Widget build(BuildContext context) {
              return Scaffold(
                appBar: AppBar(backgroundColor: Colors.white, title: const Text('Aura Tube Policies')),
                body: ListView(
                  padding: const EdgeInsets.all(14),
                  children: const [
                    ExpansionTile(title: Text('Privacy Policy', style: TextStyle(fontWeight: FontWeight.w700)), children: [Padding(padding: EdgeInsets.all(12), child: Text('আপনার প্রোফাইল তথ্য, আপলোড করা মিডিয়া ও কমেন্ট শুধুমাত্র প্ল্যাটফর্ম পরিচালনার জন্য ব্যবহৃত হয়।'))]),
                    ExpansionTile(title: Text('View & Engagement Integrity', style: TextStyle(fontWeight: FontWeight.w700))),
                    ExpansionTile(title: Text('Creator Monetization Terms', style: TextStyle(fontWeight: FontWeight.w700))),
                  ],
                ),
              );
            }
          }

          class MonetizeScreen extends StatelessWidget {
            const MonetizeScreen({super.key});
            @override
            Widget build(BuildContext context) {
              return Scaffold(
                appBar: AppBar(backgroundColor: Colors.white, title: const Text('Monetize')),
                body: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Text('Earn on Aura Tube', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: kBorderGray)),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Estimated Revenue (RPM \$0.5000 / 1000 views)', style: TextStyle(color: kMutedText, fontSize: 12.5)),
                          SizedBox(height: 6),
                          Text('\$0.0000', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                          Text('Monetization not active yet', style: TextStyle(color: kMutedText)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: kBorderGray)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text('How to join', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                          SizedBox(height: 10),
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('Followers'), Text('0 / 50')]),
                          SizedBox(height: 8),
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('Public Video Views'), Text('0 / 1000')]),
                          SizedBox(height: 16),
                          SizedBox(width: double.infinity, child: FilledButton(onPressed: null, child: Text('Apply (Complete milestones first)'))),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }
          }

          class ChannelProfileScreen extends StatelessWidget {
            final int userId;
            final String initialName;
            final String initialUsername;
            final String initialAvatar;
            final Map? currentUser;

            const ChannelProfileScreen({
              super.key,
              required this.userId,
              this.initialName = '',
              this.initialUsername = '',
              this.initialAvatar = '',
              this.currentUser,
            });

            @override
            Widget build(BuildContext context) {
              final avatar = _resolveUrl(initialAvatar).isEmpty ? kDefaultAvatar : _resolveUrl(initialAvatar);
              return Scaffold(
                appBar: AppBar(backgroundColor: Colors.white, title: Text('@$initialUsername')),
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      CircleAvatar(radius: 34, backgroundImage: NetworkImage(avatar)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(initialName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                            Text('@$initialUsername • ID #$userId', style: const TextStyle(color: kMutedText)),
                          ],
                        ),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: kBrandBlue),
                        onPressed: () => ApiClient.postForm('/follow_action.php', {'target_id': '$userId', 'action': 'follow'}),
                        child: const Text('Follow'),
                      ),
                    ],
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
            List channels = [];
            List videos = [];

            Future runSearch(String q) async {
              if (q.trim().isEmpty) return;
              try {
                final res = await ApiClient.get('/api/search.php?q=${Uri.encodeComponent(q.trim())}');
                if (res.statusCode == 200 && mounted) {
                  final j = _safeJsonMap(res);
                  setState(() {
                    channels = j['channels'] is List ? j['channels'] : [];
                    videos = j['videos'] is List ? j['videos'] : [];
                  });
                }
              } catch (_) {}
            }

            @override
            Widget build(BuildContext context) {
              return Scaffold(
                appBar: AppBar(
                  backgroundColor: Colors.white,
                  title: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(hintText: 'Search ID, @username, video...', border: InputBorder.none), onSubmitted: runSearch),
                ),
                body: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    if (channels.isNotEmpty) const Text('CHANNELS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: kMutedText)),
                    ...channels.map((c) {
                      final map = c as Map;
                      final uid = int.tryParse('${map['id']}') ?? 0;
                      return ListTile(
                        leading: CircleAvatar(backgroundColor: kBrandBlue, child: Text('${map['full_name'] ?? 'M'}'.substring(0, 1).toUpperCase(), style: const TextStyle(color: Colors.white))),
                        title: Text('${map['full_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text('@${map['username'] ?? ''} • ID #$uid'),
                        trailing: OutlinedButton(
                          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelProfileScreen(userId: uid, initialName: '${map['full_name'] ?? ''}', initialUsername: '${map['username'] ?? ''}', initialAvatar: '${map['avatar_url'] ?? ''}', currentUser: widget.currentUser))),
                          child: const Text('Channel'),
                        ),
                      );
                    }),
                    if (videos.isNotEmpty) const Text('VIDEOS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: kMutedText)),
                    ...videos.map((v) {
                      final map = v as Map;
                      return ListTile(
                        title: Text('${map['title'] ?? ''}'),
                        subtitle: Text('${map['views'] ?? 0} views'),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WatchScreen(videoId: int.tryParse('${map['id']}') ?? 0, fallbackVideoUrl: _resolveUrl('${map['video_url'] ?? ''}'), currentUser: widget.currentUser))),
                      );
                    }),
                  ],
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
            bool liked = false;
            bool saved = false;
            bool muted = false;
            int likesCount = 0;
            List commentsList = [];

            @override
            void initState() {
              super.initState();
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
                          ctrl?.play();
                          setState(() {});
                        }
                      });
                  }
                }
              } catch (_) {}
            }

            Future _sendAction(String action) async {
              try {
                await ApiClient.postForm('/api/actions.php', <String, String>{'action': action, 'video_id': '${widget.videoId}'});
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

            @override
            void dispose() {
              ctrl?.dispose();
              commentCtrl.dispose();
              super.dispose();
            }

            @override
            Widget build(BuildContext context) {
              final ready = ctrl?.value.isInitialized == true;
              return Scaffold(
                appBar: AppBar(
                  backgroundColor: Colors.white,
                  leading: TextButton(onPressed: () => Navigator.pop(context), child: const Text('← Home', style: TextStyle(color: Colors.black))),
                  leadingWidth: 88,
                  actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Shorts', style: TextStyle(color: Colors.black)))],
                ),
                body: ListView(
                  children: [
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Container(
                        color: Colors.black,
                        child: ready ? GestureDetector(onTap: () => setState(() => ctrl!.value.isPlaying ? ctrl!.pause() : ctrl!.play()), child: VideoPlayer(ctrl!)) : const Center(child: CircularProgressIndicator(color: Colors.white)),
                      ),
                    ),
                    Container(
                      color: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      child: Row(
                        children: [
                          InkWell(onTap: () => Navigator.pop(context), child: const Text('Mini', style: TextStyle(color: Colors.white70, fontSize: 12))),
                          const SizedBox(width: 10),
                          InkWell(
                            onTap: () {
                              muted = !muted;
                              ctrl?.setVolume(muted ? 0 : 1);
                              setState(() {});
                            },
                            child: Text(muted ? 'Unmute' : 'Mute', style: const TextStyle(color: Colors.white, fontSize: 12)),
                          ),
                          const Spacer(),
                          const Text('Large', style: TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Video #${widget.videoId}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            children: [
                              ActionChip(label: Text('Like • $likesCount'), onPressed: () => _sendAction('like')),
                              ActionChip(label: Text(saved ? 'Saved' : 'Save'), onPressed: () => _sendAction('save')),
                              ActionChip(label: const Text('Share'), onPressed: () => Clipboard.setData(ClipboardData(text: '$kBaseUrl/watch.php?id=${widget.videoId}'))),
                              ActionChip(label: const Text('Download'), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EndpointScreen(title: 'Download', path: '/download.php?id=${widget.videoId}')))),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text('Comments ${commentsList.length}', style: const TextStyle(fontWeight: FontWeight.w800)),
                          ...commentsList.map((m) => ListTile(dense: true, title: Text('${(m as Map)['comment_text'] ?? ''}'), subtitle: Text('@${m['username'] ?? 'user'}'))),
                        ],
                      ),
                    ),
                  ],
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
              if (SessionStore.cookieHeader.isNotEmpty) headers['Cookie'] = SessionStore.cookieHeader;
              _controller = WebViewController()
                ..setJavaScriptMode(JavaScriptMode.unrestricted)
                ..setNavigationDelegate(NavigationDelegate(onPageFinished: (_) {
                  if (mounted) setState(() => _loading = false);
                }))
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
          DART
