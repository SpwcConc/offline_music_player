
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:audiotags/audiotags.dart';
import 'package:http/http.dart' as http;

import 'models_and_db.dart';

/// =====================================================
/// LOCAL SONG MODEL
/// =====================================================

class LocalSong {
  final int id;
  final String path;
  final String title;
  final String artist;
  final String album;
  final int duration;

  const LocalSong({
    required this.id,
    required this.path,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
  });

  factory LocalSong.fromAudioModel(AudioModel audio) {
    return LocalSong(
      id: audio.id,
      path: audio.data,
      title: audio.title,
      artist: audio.artist ?? 'Unknown Artist',
      album: audio.album ?? 'Unknown Album',
      duration: audio.duration ?? 0,
    );
  }

  String get formattedDuration {
    final int seconds = duration ~/ 1000;
    final int minutes = seconds ~/ 60;
    final int remainingSeconds = seconds % 60;

    return '$minutes:${remainingSeconds.toString().padLeft(2, '0')}';
  }
}

/// =====================================================
/// MUSIC SCANNER
/// =====================================================

class MusicScanner {
  final OnAudioQuery _audioQuery = OnAudioQuery();

  bool _hasPermission = false;

  Future<bool> requestPermission() async {
    if (!Platform.isAndroid) {
      return false;
    }

    PermissionStatus status;

    try {
      status = await Permission.audio.request();
    } catch (_) {
      status = PermissionStatus.denied;
    }

    if (status.isGranted || status.isLimited) {
      _hasPermission = true;
      return true;
    }

    // Fallback for older Android versions.
    status = await Permission.storage.request();

    _hasPermission = status.isGranted;

    return _hasPermission;
  }

  Future<List<LocalSong>> scanMusic() async {
    if (!_hasPermission) {
      final bool granted = await requestPermission();

      if (!granted) {
        throw Exception(
          'Доступ к аудиофайлам не предоставлен.',
        );
      }
    }

    final List<AudioModel> audioFiles =
        await _audioQuery.querySongs();

    final List<LocalSong> songs = [];

    for (final AudioModel audio in audioFiles) {
      if (audio.data.isEmpty) continue;

      if (!File(audio.data).existsSync()) continue;

      songs.add(LocalSong.fromAudioModel(audio));

      await MusicDatabase.saveTrackAddedDate(
        audio.id.toString(),
        DateTime.now(),
      );
    }

    return songs;
  }
}

/// =====================================================
/// AUDIO HANDLER
/// =====================================================

class MusicAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {

  final AudioPlayer player = AudioPlayer();

  List<LocalSong> _songs = [];

  int _currentIndex = -1;

  Timer? _sleepTimer;

  double _originalVolume = 1.0;

  StreamSubscription<PlaybackEvent>? _eventSubscription;
  StreamSubscription<Duration?>? _durationSubscription;
  StreamSubscription<int?>? _indexSubscription;
  StreamSubscription<PlayerState>? _playerStateSubscription;

  MusicAudioHandler() {
    _initialize();
  }

  void _initialize() {
    _eventSubscription = player.playbackEventStream.listen(
      (_) {
        _broadcastState();
      },
      onError: (Object error) {
        debugPrint('Audio playback error: $error');
      },
    );

    _durationSubscription = player.durationStream.listen(
      (_) => _broadcastState(),
    );

    _indexSubscription = player.currentIndexStream.listen(
      (index) {
        if (index != null) {
          _currentIndex = index;
          _updateCurrentMedia();
        }
      },
    );

    _playerStateSubscription = player.playerStateStream.listen(
      (_) => _broadcastState(),
    );
  }

  Future<void> loadSongs(List<LocalSong> songs) async {
    _songs = List<LocalSong>.from(songs);

    queue.add(
      _songs.map((song) {
        return MediaItem(
          id: song.path,
          title: song.title,
          artist: song.artist,
          album: song.album,
          duration: Duration(milliseconds: song.duration),
        );
      }).toList(),
    );

    if (_songs.isEmpty) {
      _currentIndex = -1;
      mediaItem.add(null);
      return;
    }

    await playSong(0);
  }

  Future<void> playSong(int index) async {
    if (index < 0 || index >= _songs.length) {
      return;
    }

    _currentIndex = index;

    final LocalSong song = _songs[index];

    try {
      await player.setAudioSource(
        AudioSource.uri(
          Uri.file(song.path),
          tag: MediaItem(
            id: song.path,
            title: song.title,
            artist: song.artist,
            album: song.album,
            duration: Duration(milliseconds: song.duration),
          ),
        ),
      );

      _updateCurrentMedia();

      await player.play();
    } catch (error) {
      debugPrint('Cannot play ${song.path}: $error');
      rethrow;
    }
  }

  void _updateCurrentMedia() {
    if (_currentIndex < 0 || _currentIndex >= _songs.length) {
      return;
    }

    final LocalSong song = _songs[_currentIndex];

    mediaItem.add(
      MediaItem(
        id: song.path,
        title: song.title,
        artist: song.artist,
        album: song.album,
        duration: Duration(milliseconds: song.duration),
      ),
    );
  }

  void _broadcastState() {
    final playing = player.playing;

    final processingState = switch (player.processingState) {
      ProcessingState.idle => AudioProcessingState.idle,
      ProcessingState.loading => AudioProcessingState.loading,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.completed => AudioProcessingState.completed,
    };

    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: processingState,
        playing: playing,
        updatePosition: player.position,
        bufferedPosition: player.bufferedPosition,
        speed: player.speed,
        queueIndex: _currentIndex < 0 ? null : _currentIndex,
      ),
    );
  }

  @override
  Future<void> play() async {
    if (player.processingState == ProcessingState.completed) {
      await player.seek(Duration.zero);
    }

    await player.play();
  }

  @override
  Future<void> pause() async {
    await player.pause();
  }

  @override
  Future<void> stop() async {
    cancelSleepTimer();

    await player.stop();

    await super.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    await player.seek(position);
  }

  @override
  Future<void> skipToNext() async {
    if (_songs.isEmpty) return;

    final int next = (_currentIndex + 1) % _songs.length;

    await playSong(next);
  }

  @override
  Future<void> skipToPrevious() async {
    if (_songs.isEmpty) return;

    if (player.position.inSeconds > 3) {
      await player.seek(Duration.zero);
      return;
    }

    final int previous =
        (_currentIndex - 1 + _songs.length) % _songs.length;

    await playSong(previous);
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    await playSong(index);
  }

  /// =================================================
  /// SLEEP TIMER WITH FADE OUT
  /// =================================================

  void startSleepTimer({
    required int minutes,
    bool fadeOut = true,
  }) {
    cancelSleepTimer();

    if (minutes <= 0) return;

    _originalVolume = player.volume;

    final int totalSeconds = minutes * 60;

    int elapsedSeconds = 0;

    _sleepTimer = Timer.periodic(
      const Duration(seconds: 1),
      (timer) async {
        elapsedSeconds++;

        final int remaining = totalSeconds - elapsedSeconds;

        if (fadeOut && remaining <= 15 && remaining > 0) {
          final double factor = remaining / 15;

          await player.setVolume(
            _originalVolume * factor,
          );
        }

        if (remaining <= 0) {
          timer.cancel();
          _sleepTimer = null;

          await player.pause();

          await player.setVolume(_originalVolume);
        }
      },
    );
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;

    player.setVolume(_originalVolume);
  }

  bool get isSleepTimerActive => _sleepTimer != null;

  /// =================================================
  /// PLAYBACK INFORMATION
  /// =================================================

  List<LocalSong> get songs => List.unmodifiable(_songs);

  int get currentIndex => _currentIndex;

  LocalSong? get currentSong {
    if (_currentIndex < 0 || _currentIndex >= _songs.length) {
      return null;
    }

    return _songs[_currentIndex];
  }

  Stream<Duration> get positionStream => player.positionStream;

  Stream<Duration?> get durationStream => player.durationStream;

  Stream<bool> get playingStream => player.playingStream;

  @override
  Future<void> onTaskRemoved() async {
    await stop();
  }

  Future<void> dispose() async {
    cancelSleepTimer();

    await _eventSubscription?.cancel();
    await _durationSubscription?.cancel();
    await _indexSubscription?.cancel();
    await _playerStateSubscription?.cancel();

    await player.dispose();
  }
}

/// =====================================================
/// AUDIO METADATA EDITOR
/// =====================================================

class AudioMetadataEditor {

  /// Read tags directly from an audio file.
  static Future<TrackMetadata?> readMetadata(
    String path,
  ) async {
    try {
      final Tag? tag = await AudioTags.read(path);

      if (tag == null) return null;

      return TrackMetadata(
        id: path,
        title: tag.title ?? 'Unknown',
        artist: tag.trackArtist ?? 'Unknown Artist',
        album: tag.album ?? 'Unknown Album',
        genre: tag.genre ?? '',
        year: tag.year,
      );
    } catch (error) {
      debugPrint('Metadata read error: $error');
      return null;
    }
  }

  /// Save metadata to local database and attempt to write
  /// the changes into the original audio file.
  static Future<bool> saveMetadata({
    required String path,
    required String title,
    required String artist,
    required String album,
    required String genre,
    int? year,
    String? artworkPath,
  }) async {
    final File audioFile = File(path);

    if (!await audioFile.exists()) {
      throw Exception('Аудиофайл не найден.');
    }

    // Read existing tags to preserve track number and pictures.
    Tag? oldTag;

    try {
      oldTag = await AudioTags.read(path);
    } catch (_) {
      oldTag = null;
    }

    List<Picture> pictures = oldTag?.pictures ?? [];

    if (artworkPath != null && artworkPath.isNotEmpty) {
      final File artworkFile = File(artworkPath);

      if (await artworkFile.exists()) {
        final Uint8List bytes = await artworkFile.readAsBytes();

        final String extension =
            artworkPath.toLowerCase().split('.').last;

        final String mimeType =
            extension == 'png' ? 'image/png' : 'image/jpeg';

        pictures = [
          Picture(
            bytes: bytes,
            mimeType: mimeType,
            pictureType: PictureType.other,
          ),
        ];
      }
    }

    final TrackMetadata metadata = TrackMetadata(
      id: path,
      title: title,
      artist: artist,
      album: album,
      genre: genre,
      year: year,
      artworkPath: artworkPath,
    );

    // Always save the edited metadata locally first.
    await MusicDatabase.saveTrack(metadata);

    // Attempt to rewrite the original file tags.
    try {
      final Tag newTag = Tag(
        title: title,
        trackArtist: artist,
        album: album,
        albumArtist: oldTag?.albumArtist,
        genre: genre,
        year: year,
        trackNumber: oldTag?.trackNumber,
        trackTotal: oldTag?.trackTotal,
        discNumber: oldTag?.discNumber,
        discTotal: oldTag?.discTotal,
        pictures: pictures,
      );

      await AudioTags.write(path, newTag);

      return true;
    } catch (error) {
      debugPrint('File tag writing failed: $error');

      // Local database still contains the edited metadata.
      return false;
    }
  }
}

/// =====================================================
/// ARTIST ONLINE API
/// =====================================================

class ArtistApi {

  static const String _baseUrl =
      'https://en.wikipedia.org/api/rest_v1/page/summary/';

  static Future<ArtistProfile> getArtist(
    String artistName,
  ) async {
    final String name = artistName.trim();

    if (name.isEmpty || name.toLowerCase() == 'unknown artist') {
      return ArtistProfile(name: name);
    }

    // First check offline cache.
    final ArtistProfile? cached =
        MusicDatabase.getArtist(name);

    // Use cached information immediately when available.
    if (cached != null && cached.hasInformation) {
      _refreshInBackground(name);
      return cached;
    }

    // If no cache exists, attempt online lookup.
    try {
      return await _fetchArtist(name);
    } catch (error) {
      debugPrint('Artist API error: $error');

      return cached ??
          ArtistProfile(
            name: name,
            biography: 'Информация пока недоступна.',
          );
    }
  }

  static Future<ArtistProfile> _fetchArtist(
    String name,
  ) async {
    final Uri uri = Uri.parse(
      '$_baseUrl${Uri.encodeComponent(name)}',
    );

    final http.Response response = await http.get(
      uri,
      headers: {
        'Accept': 'application/json',
        'User-Agent': 'OfflineMusicPlayer/1.0',
      },
    ).timeout(
      const Duration(seconds: 12),
    );

    if (response.statusCode != 200) {
      throw Exception(
        'Wikipedia returned ${response.statusCode}',
      );
    }

    final Map<String, dynamic> data =
        jsonDecode(response.body) as Map<String, dynamic>;

    final String biography =
        data['extract']?.toString() ?? '';

    final Map<String, dynamic>? thumbnail =
        data['thumbnail'] is Map
            ? Map<String, dynamic>.from(data['thumbnail'] as Map)
            : null;

    final String? imageUrl =
        thumbnail?['source']?.toString();

    final ArtistProfile profile = ArtistProfile(
      name: name,
      biography: biography,
      imageUrl: imageUrl,
      descriptionSource: data['content_urls'] is Map
          ? 'Wikipedia'
          : null,
    );

    await MusicDatabase.saveArtist(profile);

    return profile;
  }

  static Future<void> _refreshInBackground(
    String name,
  ) async {
    try {
      await _fetchArtist(name);
    } catch (error) {
      debugPrint('Artist refresh failed: $error');
    }
  }

  static Future<bool> hasCachedProfile(
    String name,
  ) async {
    final ArtistProfile? profile =
        MusicDatabase.getArtist(name);

    return profile != null && profile.hasInformation;
  }
}
