import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// OGTunes by Shub Pixel
/// Free, open-source music app for Android + Windows (one Flutter codebase).
///
/// Music sources (all legal & free):
///  - Audius: millions of tracks, free streaming API, no key needed.
///  - Internet Archive: millions of free audio recordings / live concerts.
///  - Jamendo: Creative Commons music. Optional: paste your free client ID
///    below (get one at devportal.jamendo.com). Free for non-commercial use.
///  - Your own MP3 / audio files from your phone or PC.
///
/// Copyrighted Bollywood/Hollywood songs are NOT included, because no app
/// can legally give those free. Everything here is artist-shared or
/// Creative Commons / public archive music.

const String kAppName = 'OGTunes';
const String kJamendoClientId = ''; // <-- optional: your free Jamendo client ID

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const OGTunesApp());
}

class OGTunesApp extends StatelessWidget {
  const OGTunesApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: kAppName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFD4AF37),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF050505),
      ),
      home: const HomePage(),
    );
  }
}

// ---------------------------------------------------------------------------
// Model
// ---------------------------------------------------------------------------

class Track {
  final String id;
  final String title;
  final String artist;
  final String genre;
  final int durationSec;
  final String? artwork;
  final String streamUrl; // https URL, or local file path when [isLocal]
  final String source; // Audius / Archive / Jamendo / My Music
  final bool isLocal;

  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.genre,
    required this.durationSec,
    required this.artwork,
    required this.streamUrl,
    required this.source,
    this.isLocal = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'genre': genre,
        'durationSec': durationSec,
        'artwork': artwork,
        'streamUrl': streamUrl,
        'source': source,
        'isLocal': isLocal,
      };

  factory Track.fromJson(Map<String, dynamic> j) => Track(
        id: j['id'] as String,
        title: j['title'] as String,
        artist: j['artist'] as String,
        genre: (j['genre'] as String?) ?? '',
        durationSec: (j['durationSec'] as num?)?.toInt() ?? 0,
        artwork: j['artwork'] as String?,
        streamUrl: j['streamUrl'] as String,
        source: (j['source'] as String?) ?? 'Audius',
        isLocal: (j['isLocal'] as bool?) ?? false,
      );

  String get durationLabel {
    if (durationSec <= 0) return '';
    final m = durationSec ~/ 60;
    final s = (durationSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

// ---------------------------------------------------------------------------
// Music services
// ---------------------------------------------------------------------------

class MusicService {
  static const _audius = 'https://api.audius.co/v1';

  static Future<List<Track>> audiusTrending() async {
    final uri = Uri.parse('$_audius/tracks/trending?app_name=$kAppName&limit=40');
    return _audiusTracks(uri);
  }

  static Future<List<Track>> audiusSearch(String query) async {
    final uri = Uri.parse(
        '$_audius/tracks/search?query=${Uri.encodeQueryComponent(query)}&app_name=$kAppName&limit=40');
    return _audiusTracks(uri);
  }

  static Future<List<Track>> _audiusTracks(Uri uri) async {
    final res = await http.get(uri).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw Exception('Audius error ${res.statusCode}');
    final data = (jsonDecode(res.body) as Map<String, dynamic>)['data'] as List? ?? [];
    final tracks = <Track>[];
    for (final raw in data) {
      final t = raw as Map<String, dynamic>;
      if (t['is_streamable'] == false) continue;
      final user = (t['user'] as Map<String, dynamic>?) ?? {};
      final art = (t['artwork'] as Map<String, dynamic>?) ?? {};
      tracks.add(Track(
        id: 'audius-${t['id']}',
        title: (t['title'] as String?) ?? 'Unknown title',
        artist: (user['name'] as String?) ?? 'Unknown artist',
        genre: (t['genre'] as String?) ?? '',
        durationSec: (t['duration'] as num?)?.toInt() ?? 0,
        artwork: (art['480x480'] as String?) ?? (art['150x150'] as String?),
        streamUrl: '$_audius/tracks/${t['id']}/stream?app_name=$kAppName',
        source: 'Audius',
      ));
    }
    return tracks;
  }

  /// Internet Archive: search free audio, then resolve a playable MP3 file.
  static Future<List<Track>> archiveSearch(String query) async {
    final q = Uri.encodeQueryComponent('mediatype:audio AND ($query)');
    final uri = Uri.parse(
        'https://archive.org/advancedsearch.php?q=$q&fl[]=identifier&fl[]=title&fl[]=creator&rows=15&output=json');
    final res = await http.get(uri).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) return [];
    final docs = (((jsonDecode(res.body) as Map<String, dynamic>)['response']
            as Map<String, dynamic>)['docs'] as List?) ??
        [];
    final tracks = <Track>[];
    for (final raw in docs.take(8)) {
      final d = raw as Map<String, dynamic>;
      final id = d['identifier'] as String?;
      if (id == null) continue;
      try {
        final meta = await http
            .get(Uri.parse('https://archive.org/metadata/$id'))
            .timeout(const Duration(seconds: 15));
        if (meta.statusCode != 200) continue;
        final files = ((jsonDecode(meta.body) as Map<String, dynamic>)['files']
                as List?) ??
            [];
        String? fileName;
        for (final f in files) {
          final name = ((f as Map<String, dynamic>)['name'] as String?) ?? '';
          final lower = name.toLowerCase();
          if (lower.endsWith('.mp3') || lower.endsWith('.ogg')) {
            fileName = name;
            if (lower.endsWith('.mp3')) break;
          }
        }
        if (fileName == null) continue;
        final creator = d['creator'];
        tracks.add(Track(
          id: 'archive-$id',
          title: (d['title'] as String?) ?? id,
          artist: creator is List
              ? creator.join(', ')
              : (creator as String?) ?? 'Internet Archive',
          genre: 'Archive',
          durationSec: 0,
          artwork: 'https://archive.org/services/img/$id',
          streamUrl:
              'https://archive.org/download/$id/${Uri.encodeComponent(fileName)}',
          source: 'Archive',
        ));
      } catch (_) {
        // Skip items that fail; other results still show.
      }
    }
    return tracks;
  }

  /// Jamendo Creative Commons music (only when a client ID is configured).
  static Future<List<Track>> jamendoSearch(String query) async {
    if (kJamendoClientId.isEmpty) return [];
    final uri = Uri.parse(
        'https://api.jamendo.com/v3.0/tracks/?client_id=$kJamendoClientId&format=json&limit=25&audioformat=mp32&search=${Uri.encodeQueryComponent(query)}');
    final res = await http.get(uri).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) return [];
    final results =
        ((jsonDecode(res.body) as Map<String, dynamic>)['results'] as List?) ?? [];
    return results.map((raw) {
      final t = raw as Map<String, dynamic>;
      return Track(
        id: 'jamendo-${t['id']}',
        title: (t['name'] as String?) ?? 'Unknown title',
        artist: (t['artist_name'] as String?) ?? 'Unknown artist',
        genre: 'Creative Commons',
        durationSec: (t['duration'] as num?)?.toInt() ?? 0,
        artwork: t['image'] as String?,
        streamUrl: (t['audio'] as String?) ?? '',
        source: 'Jamendo',
      );
    }).where((t) => t.streamUrl.isNotEmpty).toList();
  }

  /// Search every free source at once.
  static Future<List<Track>> searchAll(String query) async {
    final results = await Future.wait([
      audiusSearch(query).catchError((_) => <Track>[]),
      archiveSearch(query).catchError((_) => <Track>[]),
      jamendoSearch(query).catchError((_) => <Track>[]),
    ]);
    return [...results[0], ...results[2], ...results[1]];
  }
}

// ---------------------------------------------------------------------------
// Home page
// ---------------------------------------------------------------------------

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final AudioPlayer _player = AudioPlayer();
  final TextEditingController _searchCtrl = TextEditingController();
  final Random _random = Random();

  int _tab = 0; // 0 Home, 1 Search, 2 Favourites, 3 My Music
  bool _loading = true;
  String? _error;
  String _genre = 'Trending';

  List<Track> _homeTracks = [];
  List<Track> _searchTracks = [];
  List<Track> _favourites = [];
  List<Track> _localTracks = [];

  List<Track> _queue = [];
  int _queueIndex = -1;
  bool _shuffle = false;
  bool _repeatOne = false;

  static const _genres = [
    'Trending',
    'Electronic',
    'Phonk',
    'Lo-Fi',
    'Hip-Hop',
    'Gaming',
    'Rock',
    'Jazz',
    'Classical',
    'Bengali',
    'Indian',
  ];

  Track? get _current =>
      (_queueIndex >= 0 && _queueIndex < _queue.length) ? _queue[_queueIndex] : null;

  @override
  void initState() {
    super.initState();
    _loadFavourites();
    _loadHome('Trending');
    _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        if (_repeatOne) {
          _player.seek(Duration.zero);
          _player.play();
        } else {
          _next(auto: true);
        }
      }
    });
  }

  @override
  void dispose() {
    _player.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadFavourites() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList('favourites') ?? [];
    setState(() {
      _favourites = raw
          .map((s) => Track.fromJson(jsonDecode(s) as Map<String, dynamic>))
          .toList();
    });
  }

  Future<void> _saveFavourites() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
        'favourites', _favourites.map((t) => jsonEncode(t.toJson())).toList());
  }

  bool _isFav(Track t) => _favourites.any((f) => f.id == t.id);

  void _toggleFav(Track t) {
    setState(() {
      if (_isFav(t)) {
        _favourites.removeWhere((f) => f.id == t.id);
      } else {
        _favourites.insert(0, t);
      }
    });
    _saveFavourites();
  }

  Future<void> _loadHome(String genre) async {
    setState(() {
      _genre = genre;
      _loading = true;
      _error = null;
    });
    try {
      final tracks = genre == 'Trending'
          ? await MusicService.audiusTrending()
          : await MusicService.audiusSearch(genre);
      if (!mounted) return;
      setState(() {
        _homeTracks = tracks;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load music. Check internet and tap retry.';
      });
    }
  }

  Future<void> _search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    setState(() {
      _tab = 1;
      _loading = true;
      _error = null;
    });
    try {
      final tracks = await MusicService.searchAll(q);
      if (!mounted) return;
      setState(() {
        _searchTracks = tracks;
        _loading = false;
        if (tracks.isEmpty) _error = 'No free songs found for "$q". Try another name.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Search failed. Check internet and try again.';
      });
    }
  }

  Future<void> _pickLocalMusic() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      allowMultiple: true,
    );
    final files = result?.files ?? <PlatformFile>[];
    if (files.isEmpty) return;
    final added = <Track>[];
    for (final f in files) {
      final path = f.path;
      if (path == null) continue;
      added.add(Track(
        id: 'local-$path',
        title: f.name.replaceAll(RegExp(r'\.[^.]+$'), ''),
        artist: 'My Music',
        genre: 'Local file',
        durationSec: 0,
        artwork: null,
        streamUrl: path,
        source: 'My Music',
        isLocal: true,
      ));
    }
    setState(() => _localTracks = [...added, ..._localTracks]);
    if (added.isNotEmpty) _playFrom(_localTracks, 0);
  }

  Future<void> _playFrom(List<Track> list, int index) async {
    setState(() {
      _queue = List.of(list);
      _queueIndex = index;
    });
    await _playCurrent();
  }

  Future<void> _playCurrent() async {
    final track = _current;
    if (track == null) return;
    try {
      if (track.isLocal) {
        await _player.setFilePath(track.streamUrl);
      } else {
        await _player.setUrl(track.streamUrl);
      }
      await _player.play();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not play "${track.title}". Trying next…')),
      );
      _next(auto: true);
    }
  }

  void _next({bool auto = false}) {
    if (_queue.isEmpty) return;
    int next;
    if (_shuffle && _queue.length > 1) {
      do {
        next = _random.nextInt(_queue.length);
      } while (next == _queueIndex);
    } else {
      next = _queueIndex + 1;
      if (next >= _queue.length) {
        if (auto) return; // queue finished
        next = 0;
      }
    }
    setState(() => _queueIndex = next);
    _playCurrent();
  }

  void _previous() {
    if (_queue.isEmpty) return;
    if (_player.position.inSeconds > 4) {
      _player.seek(Duration.zero);
      return;
    }
    setState(() =>
        _queueIndex = (_queueIndex - 1 + _queue.length) % _queue.length);
    _playCurrent();
  }

  // -------------------------------------------------------------------------
  // UI
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final lists = [_homeTracks, _searchTracks, _favourites, _localTracks];
    final currentList = lists[_tab];

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            _searchBar(),
            if (_tab == 0) _genreChips(),
            Expanded(child: _body(currentList)),
            if (_current != null) _playerBar(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
          NavigationDestination(icon: Icon(Icons.favorite), label: 'Favourites'),
          NavigationDestination(icon: Icon(Icons.library_music), label: 'My Music'),
        ],
      ),
    );
  }

  Widget _header() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1A1405), Color(0xFF050505)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.asset('assets/logo.png', width: 58, height: 58),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('OGTunes',
                    style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFF5D76E))),
                SizedBox(height: 2),
                Text('Free music for everyone • by Shub Pixel • OG Mode ON',
                    style: TextStyle(color: Colors.white60, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: TextField(
        controller: _searchCtrl,
        textInputAction: TextInputAction.search,
        onSubmitted: _search,
        decoration: InputDecoration(
          hintText: 'Search songs, artists, mood… (lofi, phonk, bengali)',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: IconButton(
            icon: const Icon(Icons.arrow_forward),
            onPressed: () => _search(_searchCtrl.text),
          ),
          filled: true,
          fillColor: Colors.white10,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _genreChips() {
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        itemCount: _genres.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final g = _genres[i];
          return ChoiceChip(
            label: Text(g),
            selected: _genre == g,
            onSelected: (_) => _loadHome(g),
          );
        },
      ),
    );
  }

  Widget _body(List<Track> list) {
    if (_tab == 3 && list.isEmpty) {
      return _emptyState(
        icon: Icons.library_music,
        text: 'Play your own MP3 files here.\nNo upload — files stay on your device.',
        actionLabel: 'Add music files',
        onAction: _pickLocalMusic,
      );
    }
    if (_tab == 2 && list.isEmpty) {
      return _emptyState(
        icon: Icons.favorite_border,
        text: 'No favourites yet.\nTap the heart on any song to save it here.',
      );
    }
    if (_tab == 1 && list.isEmpty && !_loading && _error == null) {
      return _emptyState(
        icon: Icons.search,
        text: 'Search millions of free songs\nfrom Audius, Jamendo & Internet Archive.',
      );
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && list.isEmpty) {
      return _emptyState(
        icon: Icons.wifi_off,
        text: _error!,
        actionLabel: 'Retry',
        onAction: () => _tab == 1 ? _search(_searchCtrl.text) : _loadHome(_genre),
      );
    }
    return Column(
      children: [
        if (_tab == 3)
          Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton.icon(
              onPressed: _pickLocalMusic,
              icon: const Icon(Icons.add),
              label: const Text('Add more music files'),
            ),
          ),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) => _trackTile(list, i),
          ),
        ),
      ],
    );
  }

  Widget _emptyState({
    required IconData icon,
    required String text,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Colors.white38),
            const SizedBox(height: 16),
            Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, height: 1.5)),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              FilledButton(onPressed: onAction, child: Text(actionLabel)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _trackTile(List<Track> list, int i) {
    final track = list[i];
    final isPlaying = _current?.id == track.id;
    return ListTile(
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: track.artwork != null
            ? Image.network(track.artwork!,
                width: 52, height: 52, fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _artPlaceholder())
            : _artPlaceholder(),
      ),
      title: Text(track.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontWeight: isPlaying ? FontWeight.bold : FontWeight.normal,
              color: isPlaying ? const Color(0xFFF5D76E) : null)),
      subtitle: Text(
        '${track.artist}${track.genre.isNotEmpty ? ' • ${track.genre}' : ''} • ${track.source}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (track.durationLabel.isNotEmpty)
            Text(track.durationLabel,
                style: const TextStyle(color: Colors.white54, fontSize: 12)),
          IconButton(
            icon: Icon(
              _isFav(track) ? Icons.favorite : Icons.favorite_border,
              color: _isFav(track) ? Color(0xFFF5D76E) : null,
            ),
            onPressed: () => _toggleFav(track),
          ),
        ],
      ),
      onTap: () => _playFrom(list, i),
    );
  }

  Widget _artPlaceholder() {
    return Container(
      width: 52,
      height: 52,
      color: const Color(0xFF1A1405),
      child: const Icon(Icons.music_note, color: Colors.white70),
    );
  }

  Widget _playerBar() {
    final track = _current!;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      decoration: const BoxDecoration(
        color: Color(0xFF14110A),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: track.artwork != null
                    ? Image.network(track.artwork!,
                        width: 48, height: 48, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _artPlaceholder())
                    : _artPlaceholder(),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text('${track.artist} • ${track.source}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white60, fontSize: 12)),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(_isFav(track) ? Icons.favorite : Icons.favorite_border,
                    color: _isFav(track) ? Color(0xFFF5D76E) : null),
                onPressed: () => _toggleFav(track),
              ),
            ],
          ),
          _seekBar(),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                icon: Icon(Icons.shuffle,
                    color: _shuffle ? const Color(0xFFF5D76E) : Colors.white54),
                onPressed: () => setState(() => _shuffle = !_shuffle),
              ),
              IconButton(
                  icon: const Icon(Icons.skip_previous, size: 34),
                  onPressed: _previous),
              StreamBuilder<PlayerState>(
                stream: _player.playerStateStream,
                builder: (_, snap) {
                  final playing = snap.data?.playing ?? false;
                  final loading = snap.data?.processingState ==
                          ProcessingState.loading ||
                      snap.data?.processingState == ProcessingState.buffering;
                  if (loading) {
                    return const SizedBox(
                      width: 56,
                      height: 56,
                      child: Padding(
                        padding: EdgeInsets.all(14),
                        child: CircularProgressIndicator(strokeWidth: 3),
                      ),
                    );
                  }
                  return IconButton(
                    iconSize: 56,
                    icon: Icon(playing
                        ? Icons.pause_circle_filled
                        : Icons.play_circle_filled),
                    onPressed: () => playing ? _player.pause() : _player.play(),
                  );
                },
              ),
              IconButton(
                  icon: const Icon(Icons.skip_next, size: 34),
                  onPressed: () => _next()),
              IconButton(
                icon: Icon(Icons.repeat_one,
                    color: _repeatOne ? const Color(0xFFF5D76E) : Colors.white54),
                onPressed: () => setState(() => _repeatOne = !_repeatOne),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _seekBar() {
    return StreamBuilder<Duration>(
      stream: _player.positionStream,
      builder: (_, snap) {
        final position = snap.data ?? Duration.zero;
        final total = _player.duration ?? Duration.zero;
        final max = total.inMilliseconds.toDouble();
        final value =
            max > 0 ? position.inMilliseconds.clamp(0, max.toInt()).toDouble() : 0.0;
        String fmt(Duration d) =>
            '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
        return Row(
          children: [
            Text(fmt(position),
                style: const TextStyle(fontSize: 11, color: Colors.white54)),
            Expanded(
              child: Slider(
                value: value,
                max: max > 0 ? max : 1,
                onChanged: max > 0
                    ? (v) => _player.seek(Duration(milliseconds: v.toInt()))
                    : null,
              ),
            ),
            Text(fmt(total),
                style: const TextStyle(fontSize: 11, color: Colors.white54)),
          ],
        );
      },
    );
  }
}
