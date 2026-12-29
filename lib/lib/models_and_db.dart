
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// ===============================================
/// TRACK METADATA
/// ===============================================

class TrackMetadata {
  final String id;
  String title;
  String artist;
  String album;
  String genre;
  int? year;
  String? artworkPath;
  DateTime updatedAt;

  TrackMetadata({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    this.genre = '',
    this.year,
    this.artworkPath,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'artist': artist,
      'album': album,
      'genre': genre,
      'year': year,
      'artworkPath': artworkPath,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory TrackMetadata.fromMap(Map<dynamic, dynamic> map) {
    return TrackMetadata(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? 'Unknown',
      artist: map['artist']?.toString() ?? 'Unknown Artist',
      album: map['album']?.toString() ?? 'Unknown Album',
      genre: map['genre']?.toString() ?? '',
      year: map['year'] is int ? map['year'] as int : null,
      artworkPath: map['artworkPath']?.toString(),
      updatedAt: DateTime.tryParse(
            map['updatedAt']?.toString() ?? '',
          ) ??
          DateTime.now(),
    );
  }
}

/// ===============================================
/// ARTIST PROFILE
/// ===============================================

class ArtistProfile {
  final String name;
  String biography;
  String? imageUrl;
  String? descriptionSource;
  DateTime updatedAt;

  ArtistProfile({
    required this.name,
    this.biography = '',
    this.imageUrl,
    this.descriptionSource,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'biography': biography,
      'imageUrl': imageUrl,
      'descriptionSource': descriptionSource,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory ArtistProfile.fromMap(Map<dynamic, dynamic> map) {
    return ArtistProfile(
      name: map['name']?.toString() ?? '',
      biography: map['biography']?.toString() ?? '',
      imageUrl: map['imageUrl']?.toString(),
      descriptionSource: map['descriptionSource']?.toString(),
      updatedAt: DateTime.tryParse(
            map['updatedAt']?.toString() ?? '',
          ) ??
          DateTime.now(),
    );
  }

  bool get hasInformation =>
      biography.isNotEmpty || imageUrl != null;
}

/// ===============================================
/// APPLICATION SETTINGS
/// ===============================================

class AppSettings {
  String themeMode;
  int accentColor;
  String playerArtworkStyle;
  bool sleepTimerEnabled;
  int sleepTimerMinutes;
  bool fadeOutEnabled;
  bool recentlyAddedFirst;

  AppSettings({
    this.themeMode = 'dark',
    this.accentColor = 0xFF7C4DFF,
    this.playerArtworkStyle = 'square',
    this.sleepTimerEnabled = false,
    this.sleepTimerMinutes = 30,
    this.fadeOutEnabled = true,
    this.recentlyAddedFirst = true,
  });

  Color get accent => Color(accentColor);

  Map<String, dynamic> toMap() {
    return {
      'theme_mode': themeMode,
      'accent_color': accentColor,
      'player_artwork_style': playerArtworkStyle,
      'sleep_timer_enabled': sleepTimerEnabled,
      'sleep_timer_minutes': sleepTimerMinutes,
      'fade_out_enabled': fadeOutEnabled,
      'recently_added_first': recentlyAddedFirst,
    };
  }

  factory AppSettings.fromMap(Map<dynamic, dynamic> map) {
    return AppSettings(
      themeMode: map['theme_mode']?.toString() ?? 'dark',
      accentColor: map['accent_color'] is int
          ? map['accent_color'] as int
          : 0xFF7C4DFF,
      playerArtworkStyle:
          map['player_artwork_style']?.toString() ?? 'square',
      sleepTimerEnabled:
          map['sleep_timer_enabled'] == true,
      sleepTimerMinutes:
          map['sleep_timer_minutes'] is int
              ? map['sleep_timer_minutes'] as int
              : 30,
      fadeOutEnabled:
          map['fade_out_enabled'] != false,
      recentlyAddedFirst:
          map['recently_added_first'] != false,
    );
  }
}

/// ===============================================
/// LOCAL DATABASE
/// ===============================================

class MusicDatabase {
  static Box<dynamic> get _appBox =>
      Hive.box<dynamic>('app_data');

  static Box<dynamic> get _artistBox =>
      Hive.box<dynamic>('artist_cache');

  /// Save track metadata.
  static Future<void> saveTrack(TrackMetadata track) async {
    await _appBox.put(
      'track_${track.id}',
      track.toMap(),
    );
  }

  /// Get metadata for one track.
  static TrackMetadata? getTrack(String id) {
    final dynamic data = _appBox.get('track_$id');

    if (data is Map) {
      return TrackMetadata.fromMap(data);
    }

    return null;
  }

  /// Get all saved track metadata.
  static List<TrackMetadata> getAllTracks() {
    final List<TrackMetadata> tracks = [];

    for (final dynamic key in _appBox.keys) {
      if (key is String && key.startsWith('track_')) {
        final dynamic data = _appBox.get(key);

        if (data is Map) {
          tracks.add(TrackMetadata.fromMap(data));
        }
      }
    }

    return tracks;
  }

  /// Delete saved track metadata.
  static Future<void> deleteTrack(String id) async {
    await _appBox.delete('track_$id');
  }

  /// Save artist profile.
  static Future<void> saveArtist(
    ArtistProfile profile,
  ) async {
    await _artistBox.put(
      profile.name.toLowerCase().trim(),
      profile.toMap(),
    );
  }

  /// Read cached artist profile.
  static ArtistProfile? getArtist(String name) {
    final dynamic data = _artistBox.get(
      name.toLowerCase().trim(),
    );

    if (data is Map) {
      return ArtistProfile.fromMap(data);
    }

    return null;
  }

  /// Get all cached artists.
  static List<ArtistProfile> getAllArtists() {
    final List<ArtistProfile> artists = [];

    for (final dynamic data in _artistBox.values) {
      if (data is Map) {
        artists.add(ArtistProfile.fromMap(data));
      }
    }

    return artists;
  }

  /// Save application settings.
  static Future<void> saveSettings(
    AppSettings settings,
  ) async {
    for (final entry in settings.toMap().entries) {
      await _appBox.put(entry.key, entry.value);
    }
  }

  /// Load application settings.
  static AppSettings loadSettings() {
    return AppSettings.fromMap(_appBox.toMap());
  }

  /// Save recently added timestamp for a track.
  static Future<void> saveTrackAddedDate(
    String id,
    DateTime date,
  ) async {
    await _appBox.put(
      'added_$id',
      date.toIso8601String(),
    );
  }

  /// Get recently added tracks.
  static List<Map<String, dynamic>> getRecentlyAdded() {
    final List<Map<String, dynamic>> result = [];

    for (final dynamic key in _appBox.keys) {
      if (key is String && key.startsWith('added_')) {
        final String id = key.substring(6);

        final DateTime? date = DateTime.tryParse(
          _appBox.get(key).toString(),
        );

        if (date != null) {
          result.add({
            'id': id,
            'date': date,
          });
        }
      }
    }

    result.sort(
      (a, b) => (b['date'] as DateTime)
          .compareTo(a['date'] as DateTime),
    );

    return result;
  }

  /// Clear artist cache.
  static Future<void> clearArtistCache() async {
    await _artistBox.clear();
  }

  /// Clear all custom track metadata.
  static Future<void> clearTrackMetadata() async {
    final keys = _appBox.keys
        .where(
          (key) =>
              key is String && key.startsWith('track_'),
        )
        .toList();

    await _appBox.deleteAll(keys);
  }
}
