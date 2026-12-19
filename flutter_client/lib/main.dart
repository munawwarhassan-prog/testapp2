import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as path;

import 'api.dart';

const ink = Color(0xFF25263B);
const panel = Color(0xFF303148);
const panelSoft = Color(0xFF393A54);
const violet = Color(0xFF9B7BFF);
const orange = Color(0xFFFFAA35);
const muted = Color(0xFFAAAABD);

void main() => runApp(const KuConfessionApp());

class KuConfessionApp extends StatelessWidget {
  const KuConfessionApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'KU Confession',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: ink,
          colorScheme: const ColorScheme.dark(
            primary: violet,
            secondary: orange,
            surface: panel,
          ),
          useMaterial3: true,
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: panel,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            hintStyle: const TextStyle(color: muted),
          ),
        ),
        home: const MainShell(),
      );
}

class Confession {
  const Confession({
    this.id,
    required this.alias,
    required this.body,
    required this.distance,
    required this.time,
    required this.question,
    required this.answer,
    this.reactions = 0,
  });

  final int? id;
  final String alias;
  final String body;
  final double distance;
  final String time;
  final String question;
  final String answer;
  final int reactions;
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tab = 0;
  int _chatRefresh = 0;
  double _radius = 10;
  final _api = KuApi();
  final List<Confession> _posts = [];
  String? _feedError = 'Sign in from Your profile to load live confessions.';
  bool _loadingFeed = false;

  @override
  void initState() {
    super.initState();
    _refreshPosts();
  }

  Future<void> _refreshPosts({bool requestLocation = false}) async {
    if (await _api.token == null) {
      if (mounted) setState(() => _feedError = 'Sign in from Your profile to load live confessions.');
      return;
    }
    if (mounted) setState(() { _loadingFeed = true; _feedError = null; });
    double? latitude;
    double? longitude;
    try {
      final permission = requestLocation ? await Geolocator.requestPermission() : await Geolocator.checkPermission();
      if (requestLocation && permission != LocationPermission.whileInUse && permission != LocationPermission.always) {
        if (mounted) setState(() => _feedError = 'Allow location permission to search nearby.');
        return;
      }
      if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
        final locationEnabled = await Geolocator.isLocationServiceEnabled();
        if (requestLocation && !locationEnabled) {
          if (mounted) setState(() => _feedError = 'Turn on location services to search nearby.');
          return;
        }
        final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.low),
        );
        latitude = position.latitude;
        longitude = position.longitude;
      }
      final data = await _api.feed(radius: _radius, latitude: latitude, longitude: longitude);
      if (!mounted) return;
      setState(() {
        _feedError = null;
        _posts
          ..clear()
          ..addAll(data.map((post) => Confession(
                id: post['id'] as int,
                alias: post['nickname'] as String,
                body: post['body'] as String,
                distance: (post['distance_km'] as num?)?.toDouble() ?? 0,
                time: post['created_at'] as String,
                question: post['question'] as String,
                answer: '',
              )));
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _feedError = error.message);
    } catch (_) {
      if (mounted) setState(() => _feedError = 'Could not load live confessions. Check the API URL and internet connection.');
    } finally {
      if (mounted) setState(() => _loadingFeed = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _feed(),
      _discover(),
      ChatListPage(key: ValueKey(_chatRefresh)),
      ProfilePage(onAuthenticated: _refreshPosts),
    ];
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: _tab, children: pages)),
      bottomNavigationBar: NavigationBar(
        backgroundColor: const Color(0xFF33344C),
        indicatorColor: violet.withOpacity(.24),
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() { _tab = index; if (index == 2) _chatRefresh++; }),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Feed'),
          NavigationDestination(icon: Icon(Icons.place_outlined), label: 'Nearby'),
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: 'Chats'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'You'),
        ],
      ),
    );
  }

  Widget _feed() => CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('KU CONFESSION', style: TextStyle(color: orange, fontWeight: FontWeight.w800, letterSpacing: 1.4, fontSize: 12)),
                        SizedBox(height: 4),
                        Text('The things we don’t say', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                  IconButton(onPressed: _showFilters, icon: const Icon(Icons.tune_rounded), tooltip: 'Feed filters'),
                  IconButton(onPressed: _compose, icon: const Icon(Icons.add_circle_outline_rounded), tooltip: 'Write a confession'),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 48,
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                scrollDirection: Axis.horizontal,
                children: [
                  _filterChip('Live feed', true),
                  _filterChip('Near me · ${_radius.round()} km', false, onTap: _showFilters),
                  _filterChip('Campus', false),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: InkWell(
                onTap: _compose,
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18)),
                  child: const Row(children: [
                    CircleAvatar(backgroundColor: panelSoft, child: Icon(Icons.edit_note_rounded, color: orange)),
                    SizedBox(width: 12),
                    Expanded(child: Text('What’s on your mind?', style: TextStyle(color: muted, fontSize: 15))),
                    Icon(Icons.arrow_forward_rounded, color: muted, size: 19),
                  ]),
                ),
              ),
            ),
          ),
          if (_loadingFeed)
            const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())))
          else if (_posts.isEmpty)
            SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.all(24), child: Column(children: [
              Text(_feedError ?? 'No live confessions yet.', textAlign: TextAlign.center, style: const TextStyle(color: muted)),
              const SizedBox(height: 12),
              FilledButton(onPressed: _feedError?.startsWith('Sign in') == true ? () => setState(() => _tab = 3) : _refreshPosts, child: Text(_feedError?.startsWith('Sign in') == true ? 'Open profile' : 'Try again')),
            ])))
          else
            SliverList.builder(itemCount: _posts.length, itemBuilder: (context, index) => _postCard(_posts[index])),
        ],
      );

  Widget _filterChip(String label, bool selected, {VoidCallback? onTap}) => Padding(
        padding: const EdgeInsets.only(right: 9),
        child: ActionChip(
          label: Text(label),
          onPressed: onTap ?? () {},
          backgroundColor: selected ? panelSoft : ink,
          side: BorderSide(color: selected ? violet : panelSoft),
          labelStyle: TextStyle(color: selected ? Colors.white : muted, fontWeight: FontWeight.w600),
          shape: const StadiumBorder(),
        ),
      );

  Widget _postCard(Confession post) => Container(
        margin: const EdgeInsets.fromLTRB(14, 5, 14, 9),
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 12),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              CircleAvatar(radius: 17, backgroundColor: violet.withOpacity(.24), child: Text(post.alias.substring(0, 1).toUpperCase(), style: const TextStyle(color: violet, fontWeight: FontWeight.bold))),
              const SizedBox(width: 9),
              Expanded(child: Text(post.alias, style: const TextStyle(fontWeight: FontWeight.w700))),
              Text('${post.distance.toStringAsFixed(1)} km · ${post.time}', style: const TextStyle(color: muted, fontSize: 12)),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_horiz, color: muted),
                onSelected: (value) => value == 'report' ? _reportPost(post) : ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Post hidden from your feed.'))),
                itemBuilder: (_) => const [PopupMenuItem(value: 'report', child: Text('Report post')), PopupMenuItem(value: 'hide', child: Text('Hide post'))],
              ),
            ]),
            const SizedBox(height: 13),
            Text(post.body, style: const TextStyle(fontSize: 16, height: 1.45)),
            const SizedBox(height: 12),
            Row(children: [
              _actionPill(Icons.favorite_border_rounded, 'That’s me', onTap: () => _verify(post)),
              const Spacer(),
              Text('${post.reactions} hearts', style: const TextStyle(color: muted, fontSize: 12)),
            ]),
          ],
        ),
      );

  Widget _actionPill(IconData icon, String label, {required VoidCallback onTap}) =>
      OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 16),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: panelSoft),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          visualDensity: VisualDensity.compact,
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      );

  Widget _discover() => _pageScaffold(
        title: 'Nearby',
        subtitle: 'Confessions around your chosen area',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              const Icon(Icons.radar_rounded, color: violet, size: 28),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Search within ${_radius.round()} km', style: const TextStyle(fontWeight: FontWeight.bold)), const Text('Your exact location is never shown.', style: TextStyle(color: muted, fontSize: 12))])),
              IconButton(onPressed: _showFilters, icon: const Icon(Icons.tune)),
            ]),
          ),
          const SizedBox(height: 12),
          if (_posts.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(_feedError ?? 'No live confessions yet.', textAlign: TextAlign.center, style: const TextStyle(color: muted)))),
          for (final post in _posts) _postCard(post),
        ]),
      );

  Widget _pageScaffold({required String title, required String subtitle, required Widget child}) => CustomScrollView(slivers: [
        SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(20, 21, 20, 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)), const SizedBox(height: 4), Text(subtitle, style: const TextStyle(color: muted))]))),
        SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: child)),
      ]);

  void _showFilters() => showModalBottomSheet<void>(
        context: context,
        backgroundColor: panel,
        showDragHandle: true,
        builder: (context) => StatefulBuilder(builder: (context, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 28),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Tune your feed', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 5),
            const Text('Only approximate distance is shown to other people.', style: TextStyle(color: muted)),
            const SizedBox(height: 20),
            Text('Radius: ${_radius.round()} km', style: const TextStyle(fontWeight: FontWeight.w600)),
            Slider(value: _radius, min: 1, max: 30, divisions: 29, label: '${_radius.round()} km', onChanged: (value) { setState(() => _radius = value); setSheetState(() {}); }),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: () { Navigator.pop(context); _refreshPosts(requestLocation: true); }, child: const Text('Apply filters'))),
          ]),
        )),
      );

  Future<void> _verify(Confession post) async {
    final answer = TextEditingController();
    final response = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Is this your story?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(post.question),
          const SizedBox(height: 13),
          TextField(controller: answer, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: 'Your answer')),
          const SizedBox(height: 9),
          const Text('Only the person who posted this can confirm your answer.', style: TextStyle(color: muted, fontSize: 12)),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Not now')), FilledButton(onPressed: () { if (answer.text.trim().isNotEmpty) Navigator.pop(context, answer.text.trim()); }, child: const Text('Check'))],
      ),
    );
    if (!mounted || response == null) return;
    if (post.id != null) {
      try {
        final conversationId = await _api.verify(post.id!, response);
        if (mounted) _openChat(post.alias, conversationId: conversationId);
      } on ApiException catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } else if (response.toLowerCase() == post.answer.toLowerCase()) {
      _openChat(post.alias);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('That answer did not match. Your attempt was not shared.')));
    }
  }

  Future<void> _compose() async {
    final body = TextEditingController();
    final alias = TextEditingController(text: 'Anon');
    final question = TextEditingController();
    final answer = TextEditingController();
    final created = await showDialog<Confession>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Write a confession'),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: alias, decoration: const InputDecoration(labelText: 'Nickname')),
          const SizedBox(height: 10),
          TextField(controller: body, maxLines: 4, maxLength: 500, decoration: const InputDecoration(labelText: 'Your confession')),
          const SizedBox(height: 10),
          TextField(controller: question, decoration: const InputDecoration(labelText: 'Private identity question')),
          const SizedBox(height: 10),
          TextField(controller: answer, decoration: const InputDecoration(labelText: 'Private answer')),
        ]))),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), FilledButton(onPressed: () {
          if (body.text.trim().isEmpty || question.text.trim().isEmpty || answer.text.trim().isEmpty) return;
          Navigator.pop(context, Confession(alias: alias.text.trim().isEmpty ? 'Anon' : alias.text.trim(), body: body.text.trim(), distance: 0.8, time: 'now', question: question.text.trim(), answer: answer.text.trim()));
        }, child: const Text('Post'))],
      ),
    );
    if (created != null && mounted) {
      var post = created;
      if (await _api.token != null) {
        try {
          final id = await _api.createPost(body: created.body, question: created.question, answer: created.answer);
          post = Confession(id: id, alias: created.alias, body: created.body, distance: created.distance, time: created.time, question: created.question, answer: '');
        } on ApiException catch (error) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
          return;
        }
      }
      setState(() => _posts.insert(0, post));
    }
  }

  void _openChat(String alias, {int? conversationId}) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatPage(alias: alias, conversationId: conversationId)));

  Future<void> _reportPost(Confession post) async {
    final reason = TextEditingController();
    final submitted = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      backgroundColor: panel,
      title: const Text('Report confession'),
      content: TextField(controller: reason, maxLength: 300, maxLines: 3, decoration: const InputDecoration(hintText: 'Tell the moderators what happened')),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(context, reason.text.trim().isNotEmpty), child: const Text('Send report'))],
    ));
    if (submitted != true || !mounted) return;
    if (post.id == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sample post reported locally.')));
      return;
    }
    try {
      await _api.reportPost(post.id!, reason.text.trim());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report sent to moderators.')));
    } on ApiException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    }
  }
}

class ChatListPage extends StatefulWidget {
  const ChatListPage({super.key});

  @override
  State<ChatListPage> createState() => _ChatListPageState();
}

class _ChatListPageState extends State<ChatListPage> {
  final _api = KuApi();
  List<Map<String, dynamic>> _items = [];
  bool _signedIn = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (await _api.token == null) {
      if (mounted) setState(() { _loading = false; _error = 'Sign in from Your profile to view your conversations.'; });
      return;
    }
    try {
      final items = await _api.conversations();
      if (mounted) setState(() { _items = items; _signedIn = true; });
    } on ApiException catch (error) {
      if (mounted) setState(() { _signedIn = true; _error = error.message; });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => CustomScrollView(slivers: [
        const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.fromLTRB(20, 22, 20, 16), child: Text('Chats', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)))),
        if (_loading)
          const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())))
        else if (!_signedIn || _error != null)
          SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.all(24), child: Center(child: Column(children: [
            Text(_error ?? 'Could not load conversations.', textAlign: TextAlign.center, style: const TextStyle(color: muted)),
            if (_signedIn) TextButton(onPressed: () { setState(() { _loading = true; _error = null; }); _load(); }, child: const Text('Try again')),
          ]))))
        else if (_items.isEmpty)
          const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No verified conversations yet.', style: TextStyle(color: muted)))))
        else
        SliverList(delegate: SliverChildBuilderDelegate((context, index) {
          final item = _items[index];
          final name = item['nickname'] as String? ?? 'KU member';
          final conversationId = item['id'] as int?;
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
            leading: const CircleAvatar(radius: 25, backgroundColor: panelSoft, child: Icon(Icons.chat_bubble_outline, color: violet)),
            title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Padding(padding: EdgeInsets.only(top: 5), child: Text('Verified conversation', style: TextStyle(color: muted))),
            trailing: const Icon(Icons.chevron_right, color: muted),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatPage(alias: name, conversationId: conversationId))),
          );
        }, childCount: _items.length)),
      ]);
}

class ChatPage extends StatefulWidget {
  const ChatPage({required this.alias, this.conversationId, super.key});
  final String alias;
  final int? conversationId;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _input = TextEditingController();
  final _store = LocalMessageStore();
  final _api = KuApi();
  List<Map<String, Object?>> _messages = [];
  bool _loading = true;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await _sync();
    final messages = await _store.read(_conversationKey);
    if (mounted) setState(() { _messages = messages; _loading = false; });
  }

  String get _conversationKey => widget.conversationId?.toString() ?? widget.alias;

  Future<void> _sync() async {
    if (_syncing || widget.conversationId == null || await _api.token == null) return;
    _syncing = true;
    try {
      final outgoing = await _store.pendingOutgoing(_conversationKey);
      for (final item in outgoing) {
        try {
          await _api.sendMessage(widget.conversationId!, item['body'] as String);
          await _store.markSynced(item['id'] as int);
        } on ApiException {
          break;
        }
      }
      final incoming = await _api.pendingMessages();
      final receivedIds = <int>[];
      for (final item in incoming.where((message) => message['conversation_id'] == widget.conversationId)) {
        final id = item['id'] as int;
        await _store.save(_conversationKey, item['body'] as String? ?? '[Media attachment]', direction: 'incoming', syncState: 'received', remoteId: id);
        receivedIds.add(id);
      }
      await _api.acknowledgeMessages(receivedIds);
    } on ApiException {
      // Keep local messages available while the server is unreachable.
    } finally {
      _syncing = false;
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    final blocked = RegExp(r'\b[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}\b|\+?\d[\d ()-]{7,}\d').hasMatch(text);
    if (blocked) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sharing phone numbers or email addresses is disabled for safety.')));
      return;
    }
    _input.clear();
    await _store.save(_conversationKey, text, syncState: widget.conversationId == null ? 'local' : 'pending');
    await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(widget.alias, style: const TextStyle(fontSize: 16)), const Text('Private conversation', style: TextStyle(color: muted, fontSize: 11))]), backgroundColor: ink),
        body: Column(children: [
          Container(width: double.infinity, color: panel, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9), child: const Text('Keep it kind. Contact details are restricted.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12))),
          Expanded(child: _loading ? const Center(child: CircularProgressIndicator()) : _messages.isEmpty ? const Center(child: Text('Start with a kind hello.', style: TextStyle(color: muted))) : ListView.builder(padding: const EdgeInsets.all(16), itemCount: _messages.length, itemBuilder: (context, index) {
            final item = _messages[index];
            final outgoing = item['direction'] != 'incoming';
            return Align(alignment: outgoing ? Alignment.centerRight : Alignment.centerLeft, child: Container(margin: const EdgeInsets.only(bottom: 9), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), constraints: const BoxConstraints(maxWidth: 290), decoration: BoxDecoration(color: outgoing ? violet.withOpacity(.26) : panelSoft, borderRadius: BorderRadius.circular(15)), child: Text(item['body'] as String)));
          })),
          SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 10), child: Row(children: [
            IconButton(onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Voice notes are available when media sync is configured.'))), icon: const Icon(Icons.mic_none_rounded), tooltip: 'Voice note'),
            Expanded(child: TextField(controller: _input, minLines: 1, maxLines: 4, textInputAction: TextInputAction.send, onSubmitted: (_) => _send(), decoration: const InputDecoration(hintText: 'Message', contentPadding: EdgeInsets.symmetric(horizontal: 15, vertical: 11)))),
            const SizedBox(width: 7),
            IconButton.filled(onPressed: _send, icon: const Icon(Icons.send_rounded), tooltip: 'Send message'),
          ]))),
        ]),
      );
}

class LocalMessageStore {
  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final root = await getDatabasesPath();
    _database = await openDatabase(path.join(root, 'ku_confession.db'), version: 2, onCreate: (db, version) async {
      await db.execute('CREATE TABLE messages (id INTEGER PRIMARY KEY AUTOINCREMENT, conversation TEXT NOT NULL, body TEXT NOT NULL, created_at TEXT NOT NULL, direction TEXT NOT NULL DEFAULT \'outgoing\', sync_state TEXT NOT NULL DEFAULT \'local\', remote_id INTEGER)');
      await db.execute('CREATE UNIQUE INDEX messages_remote_id ON messages(remote_id) WHERE remote_id IS NOT NULL');
    }, onUpgrade: (db, oldVersion, newVersion) async {
      if (oldVersion < 2) {
        await db.execute("ALTER TABLE messages ADD COLUMN direction TEXT NOT NULL DEFAULT 'outgoing'");
        await db.execute("ALTER TABLE messages ADD COLUMN sync_state TEXT NOT NULL DEFAULT 'local'");
        await db.execute('ALTER TABLE messages ADD COLUMN remote_id INTEGER');
        await db.execute('CREATE UNIQUE INDEX messages_remote_id ON messages(remote_id) WHERE remote_id IS NOT NULL');
      }
    });
    return _database!;
  }

  Future<List<Map<String, Object?>>> read(String conversation) async {
    final rows = await (await database).query('messages', where: 'conversation = ?', whereArgs: [conversation], orderBy: 'id DESC', limit: 40);
    return rows.reversed.toList();
  }

  Future<void> save(String conversation, String body, {String direction = 'outgoing', String syncState = 'local', int? remoteId}) async {
    final db = await database;
    if (remoteId != null && (await db.query('messages', where: 'remote_id = ?', whereArgs: [remoteId], limit: 1)).isNotEmpty) return;
    await db.insert('messages', {'conversation': conversation, 'body': body, 'created_at': DateTime.now().toIso8601String(), 'direction': direction, 'sync_state': syncState, 'remote_id': remoteId});
  }

  Future<List<Map<String, Object?>>> pendingOutgoing(String conversation) async => (await database).query('messages', where: 'conversation = ? AND sync_state = ?', whereArgs: [conversation, 'pending'], orderBy: 'id ASC');

  Future<void> markSynced(int id) async => (await database).update('messages', {'sync_state': 'sent'}, where: 'id = ?', whereArgs: [id]);
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({this.onAuthenticated, super.key});
  final Future<void> Function()? onAuthenticated;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _nickname = TextEditingController();
  final _realName = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _api = KuApi();
  bool _consent = false;
  bool _loginMode = false;
  bool _busy = false;
  bool _authenticated = false;
  bool _checkingServer = false;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    try {
      final session = await _api.token;
      if (mounted) setState(() => _authenticated = session != null);
    } catch (_) {
      if (mounted) setState(() => _authenticated = false);
    }
  }

  @override
  Widget build(BuildContext context) => CustomScrollView(slivers: [
        const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.fromLTRB(20, 22, 20, 17), child: Text('Your profile', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)))),
        SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: double.infinity, padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(_authenticated ? 'You’re signed in' : _loginMode ? 'Sign in to KU Confession' : 'Create your KU account', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)), const SizedBox(height: 5), Text(_authenticated ? _email.text : 'Your real name, phone and email stay private.', style: const TextStyle(color: muted, fontSize: 13))])),
          const SizedBox(height: 16),
          if (_authenticated) ...[
            const Text('Your account is connected to the KU Confession server.', style: TextStyle(color: muted)),
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: _logout, icon: const Icon(Icons.logout), label: const Text('Sign out'))),
          ] else ...[
          if (!_loginMode) ...[
            TextField(controller: _nickname, decoration: const InputDecoration(labelText: 'Nickname')),
            const SizedBox(height: 11),
            TextField(controller: _realName, decoration: const InputDecoration(labelText: 'Real name · private')),
            const SizedBox(height: 11),
            TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone number · private')),
            const SizedBox(height: 11),
          ],
          TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email address · private')),
          const SizedBox(height: 5),
          TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'Password · at least 10 characters')),
          if (!_loginMode) CheckboxListTile(value: _consent, onChanged: (value) => setState(() => _consent = value ?? false), contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, title: const Text('I am 18 or older and agree to the community rules.', style: TextStyle(fontSize: 13))),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _register, child: Text(_busy ? 'Please wait…' : _loginMode ? 'Sign in' : 'Create account'))),
          TextButton(onPressed: () => setState(() => _loginMode = !_loginMode), child: Text(_loginMode ? 'Create a new account' : 'Already registered? Sign in')),
          SizedBox(width: double.infinity, child: TextButton.icon(onPressed: _checkingServer ? null : _checkServer, icon: const Icon(Icons.cloud_done_outlined), label: Text(_checkingServer ? 'Checking server…' : 'Test server connection'))),
          const SizedBox(height: 15),
          const Text('Privacy controls', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          const SizedBox(height: 4),
          const ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.location_on_outlined, color: violet), title: Text('Approximate distance only'), subtitle: Text('Precise coordinates are not shown on your profile.', style: TextStyle(color: muted, fontSize: 12))),
          const ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.block_outlined, color: orange), title: Text('Contact sharing restriction'), subtitle: Text('Phone numbers and email addresses are blocked in chat.', style: TextStyle(color: muted, fontSize: 12))),
          ],
        ]))),
      ]);

  Future<void> _register() async {
    if (!_email.text.contains('@') || _password.text.length < 10 || (!_loginMode && (!_consent || _nickname.text.trim().isEmpty || _realName.text.trim().isEmpty || _phone.text.trim().isEmpty))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Complete each field and confirm the age requirement.')));
      return;
    }
    setState(() => _busy = true);
    try {
      if (_loginMode) {
        await _api.login(_email.text.trim(), _password.text);
      } else {
        await _api.register(nickname: _nickname.text.trim(), realName: _realName.text.trim(), phone: _phone.text.trim(), email: _email.text.trim(), password: _password.text, confirmed18: _consent);
      }
      if (mounted) setState(() => _authenticated = true);
      await widget.onAuthenticated?.call();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_loginMode ? 'Signed in.' : 'Account created.')));
    } on ApiException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkServer() async {
    setState(() => _checkingServer = true);
    try {
      await _api.checkServer();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Server connection succeeded.')));
    } on ApiException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _checkingServer = false);
    }
  }

  Future<void> _logout() async {
    await _api.clearSession();
    if (mounted) setState(() { _authenticated = false; _loginMode = true; _password.clear(); });
  }
}