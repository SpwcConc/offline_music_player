
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:audio_service/audio_service.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:on_audio_query/on_audio_query.dart';

import 'models_and_db.dart';
import 'audio_and_api.dart';

/// =====================================================
/// HOME SCREEN
/// =====================================================

class HomeScreen extends StatefulWidget {
  final AudioHandler audioHandler;

  const HomeScreen({
    super.key,
    required this.audioHandler,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final MusicAudioHandler handler;

  final MusicScanner scanner = MusicScanner();

  List<LocalSong> songs = [];

  bool loading = false;
  String searchQuery = '';

  int selectedTab = 0;

  @override
  void initState() {
    super.initState();

    handler = widget.audioHandler as MusicAudioHandler;

    scanLibrary();
  }

  Future<void> scanLibrary() async {
    if (loading) return;

    setState(() => loading = true);

    try {
      final result = await scanner.scanMusic();

      if (!mounted) return;

      setState(() {
        songs = result;
      });

      if (handler.songs.isEmpty && result.isNotEmpty) {
        await handler.loadSongs(result);
      }
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString()),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  List<LocalSong> get filteredSongs {
    final query = searchQuery.toLowerCase().trim();

    if (query.isEmpty) return songs;

    return songs.where((song) {
      return song.title.toLowerCase().contains(query) ||
          song.artist.toLowerCase().contains(query) ||
          song.album.toLowerCase().contains(query);
    }).toList();
  }

  Future<void> playSong(LocalSong song) async {
    final index = handler.songs.indexWhere(
      (item) => item.path == song.path,
    );

    if (index == -1) {
      await handler.loadSongs(songs);
      return;
    }

    await handler.playSong(index);

    if (!mounted) return;

    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      libraryPage(),
      recentlyAddedPage(),
      artistsPage(),
      SettingsScreen(audioHandler: handler),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Offline Music',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Обновить библиотеку',
            onPressed: scanLibrary,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Настройки',
            onPressed: () {
              setState(() => selectedTab = 3);
            },
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: IndexedStack(
              index: selectedTab,
              children: pages,
            ),
          ),

          MiniPlayer(
            handler: handler,
            onOpen: openFullPlayer,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedTab,
        onDestinationSelected: (index) {
          setState(() => selectedTab = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.library_music_outlined),
            selectedIcon: Icon(Icons.library_music),
            label: 'Музыка',
          ),
          NavigationDestination(
            icon: Icon(Icons.access_time),
            label: 'Недавние',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Артисты',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Настройки',
          ),
        ],
      ),
    );
  }

  Widget libraryPage() {
    final filtered = filteredSongs;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            onChanged: (value) {
              setState(() => searchQuery = value);
            },
            decoration: InputDecoration(
              hintText: 'Поиск музыки...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: searchQuery.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        setState(() => searchQuery = '');
                      },
                      icon: const Icon(Icons.close),
                    )
                  : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),

        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 16,
          ),
          child: Row(
            children: [
              Text(
                'Все песни',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Spacer(),
              Text(
                '${filtered.length} треков',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),

        const SizedBox(height: 8),

        Expanded(
          child: loading && songs.isEmpty
              ? const Center(
                  child: CircularProgressIndicator(),
                )
              : filtered.isEmpty
                  ? emptyState(
                      Icons.music_off,
                      'Музыка не найдена',
                      'Нажми обновить, чтобы просканировать устройство.',
                    )
                  : ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final song = filtered[index];

                        return SongTile(
                          song: song,
                          onTap: () => playSong(song),
                          onEdit: () => openEditor(song),
                          onArtist: () => openArtist(song.artist),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget recentlyAddedPage() {
    final recent = MusicDatabase.getRecentlyAdded();

    final sortedSongs = recent.map((entry) {
      return songs.where(
        (song) => song.id.toString() == entry['id'],
      ).firstOrNull;
    }).whereType<LocalSong>().toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Недавно добавленные',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        Expanded(
          child: sortedSongs.isEmpty
              ? emptyState(
                  Icons.history,
                  'Пока пусто',
                  'Здесь появятся найденные музыкальные файлы.',
                )
              : ListView.builder(
                  itemCount: sortedSongs.length,
                  itemBuilder: (context, index) {
                    final song = sortedSongs[index];

                    return SongTile(
                      song: song,
                      onTap: () => playSong(song),
                      onEdit: () => openEditor(song),
                      onArtist: () => openArtist(song.artist),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget artistsPage() {
    final artistNames = songs
        .map((song) => song.artist)
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    return artistNames.isEmpty
        ? emptyState(
            Icons.person_outline,
            'Исполнители не найдены',
            'Сначала добавь музыку в библиотеку.',
          )
        : ListView.builder(
            itemCount: artistNames.length,
            itemBuilder: (context, index) {
              final artist = artistNames[index];

              final count = songs
                  .where((song) => song.artist == artist)
                  .length;

              return ListTile(
                leading: CircleAvatar(
                  child: const Icon(Icons.person),
                ),
                title: Text(artist),
                subtitle: Text('$count треков'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openArtist(artist),
              );
            },
          );
  }

  Widget emptyState(
    IconData icon,
    String title,
    String description,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 64,
              color: Theme.of(context).colorScheme.secondary,
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  void openFullPlayer() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FullPlayerScreen(
          handler: handler,
        ),
      ),
    );
  }

  void openEditor(LocalSong song) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TagEditorScreen(song: song),
      ),
    );
  }

  void openArtist(String artist) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ArtistScreen(artistName: artist),
      ),
    );
  }
}

/// =====================================================
/// SONG TILE
/// =====================================================

class SongTile extends StatelessWidget {
  final LocalSong song;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onArtist;

  const SongTile({
    super.key,
    required this.song,
    required this.onTap,
    required this.onEdit,
    required this.onArtist,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: QueryArtworkWidget(
        id: song.id,
        type: ArtworkType.AUDIO,
        artworkBorder: BorderRadius.circular(8),
        nullArtworkWidget: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(Icons.music_note),
        ),
      ),
      title: Text(
        song.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: InkWell(
        onTap: onArtist,
        child: Text(
          song.artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      trailing: PopupMenuButton<String>(
        onSelected: (value) {
          if (value == 'edit') onEdit();
          if (value == 'artist') onArtist();
        },
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'edit',
            child: Text('Редактировать теги'),
          ),
          PopupMenuItem(
            value: 'artist',
            child: Text('Профиль исполнителя'),
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}

/// =====================================================
/// MINI PLAYER
/// =====================================================

class MiniPlayer extends StatelessWidget {
  final MusicAudioHandler handler;
  final VoidCallback onOpen;

  const MiniPlayer({
    super.key,
    required this.handler,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      builder: (context, snapshot) {
        final item = snapshot.data;

        if (item == null) return const SizedBox.shrink();

        return Container(
          margin: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 4,
          ),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
          ),
          child: ListTile(
            onTap: onOpen,
            leading: const Icon(
              Icons.album,
              size: 36,
            ),
            title: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              item.artist ?? 'Unknown Artist',
              maxLines: 1,
            ),
            trailing: StreamBuilder<bool>(
              stream: handler.playingStream,
              builder: (context, snapshot) {
                final playing = snapshot.data ?? false;

                return IconButton(
                  onPressed: () {
                    if (playing) {
                      handler.pause();
                    } else {
                      handler.play();
                    }
                  },
                  icon: Icon(
                    playing ? Icons.pause : Icons.play_arrow,
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// =====================================================
/// FULL PLAYER
/// =====================================================

class FullPlayerScreen extends StatefulWidget {
  final MusicAudioHandler handler;

  const FullPlayerScreen({
    super.key,
    required this.handler,
  });

  @override
  State<FullPlayerScreen> createState() =>
      _FullPlayerScreenState();
}

class _FullPlayerScreenState extends State<FullPlayerScreen>
    with SingleTickerProviderStateMixin {

  late AnimationController rotationController;

  @override
  void initState() {
    super.initState();

    rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();

    widget.handler.playingStream.listen((playing) {
      if (!mounted) return;

      if (playing) {
        rotationController.repeat();
      } else {
        rotationController.stop();
      }
    });
  }

  @override
  void dispose() {
    rotationController.dispose();
    super.dispose();
  }

  Widget buildArtwork(String style) {
    final song = widget.handler.currentSong;

    final metadata = song == null
        ? null
        : MusicDatabase.getTrack(song.path);

    Widget artwork;

    if (metadata?.artworkPath != null &&
        File(metadata!.artworkPath!).existsSync()) {
      artwork = Image.file(
        File(metadata.artworkPath!),
        fit: BoxFit.cover,
      );
    } else if (song != null) {
      artwork = QueryArtworkWidget(
        id: song.id,
        type: ArtworkType.AUDIO,
        artworkFit: BoxFit.cover,
        nullArtworkWidget: Container(
          color: Colors.black12,
          child: const Icon(
            Icons.album,
            size: 100,
          ),
        ),
      );
    } else {
      artwork = const Icon(Icons.album, size: 100);
    }

    final image = ClipRRect(
      borderRadius: style == 'circle'
          ? BorderRadius.circular(200)
          : BorderRadius.circular(18),
      child: SizedBox(
        width: 280,
        height: 280,
        child: artwork,
      ),
    );

    if (style == 'vinyl') {
      return AnimatedBuilder(
        animation: rotationController,
        builder: (context, child) {
          return Transform.rotate(
            angle: rotationController.value * 6.283185,
            child: Container(
              width: 280,
              height: 280,
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                color: Color(0xFF171717),
                shape: BoxShape.circle,
              ),
              child: ClipOval(child: image),
            ),
          );
        },
      );
    }

    return image;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: Hive.box<dynamic>('app_data').listenable(),
      builder: (context, box, child) {
        final style = box.get(
          'player_artwork_style',
          defaultValue: 'square',
        );

        return Scaffold(
          appBar: AppBar(
            title: const Text('Сейчас играет'),
            centerTitle: true,
          ),
          body: StreamBuilder<MediaItem?>(
            stream: widget.handler.mediaItem,
            builder: (context, snapshot) {
              final item = snapshot.data;

              if (item == null) {
                return const Center(
                  child: Text('Нет выбранной песни'),
                );
              }

              return Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Spacer(),

                    buildArtwork(style),

                    const SizedBox(height: 36),

                    Text(
                      item.title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),

                    const SizedBox(height: 8),

                    Text(
                      item.artist ?? 'Unknown Artist',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),

                    const SizedBox(height: 30),

                    StreamBuilder<Duration>(
                      stream: widget.handler.positionStream,
                      builder: (context, snapshot) {
                        final position =
                            snapshot.data ?? Duration.zero;

                        final duration =
                            widget.handler.player.duration ??
                                Duration.zero;

                        final max = duration.inMilliseconds > 0
                            ? duration.inMilliseconds.toDouble()
                            : 1.0;

                        return Column(
                          children: [
                            Slider(
                              min: 0,
                              max: max,
                              value: position.inMilliseconds
                                  .toDouble()
                                  .clamp(0.0, max),
                              onChanged: (value) {
                                widget.handler.seek(
                                  Duration(
                                    milliseconds: value.toInt(),
                                  ),
                                );
                              },
                            ),
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                Text(formatDuration(position)),
                                Text(formatDuration(duration)),
                              ],
                            ),
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 16),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          iconSize: 38,
                          onPressed: widget.handler.skipToPrevious,
                          icon: const Icon(Icons.skip_previous),
                        ),

                        StreamBuilder<bool>(
                          stream: widget.handler.playingStream,
                          builder: (context, snapshot) {
                            final playing = snapshot.data ?? false;

                            return IconButton.filled(
                              iconSize: 48,
                              onPressed: () {
                                if (playing) {
                                  widget.handler.pause();
                                } else {
                                  widget.handler.play();
                                }
                              },
                              icon: Icon(
                                playing
                                    ? Icons.pause
                                    : Icons.play_arrow,
                              ),
                            );
                          },
                        ),

                        IconButton(
                          iconSize: 38,
                          onPressed: widget.handler.skipToNext,
                          icon: const Icon(Icons.skip_next),
                        ),
                      ],
                    ),

                    const Spacer(),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

String formatDuration(Duration duration) {
  final minutes = duration.inMinutes;
  final seconds = duration.inSeconds % 60;

  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

/// =====================================================
/// TAG EDITOR
/// =====================================================

class TagEditorScreen extends StatefulWidget {
  final LocalSong song;

  const TagEditorScreen({
    super.key,
    required this.song,
  });

  @override
  State<TagEditorScreen> createState() =>
      _TagEditorScreenState();
}

class _TagEditorScreenState extends State<TagEditorScreen> {
  final titleController = TextEditingController();
  final artistController = TextEditingController();
  final albumController = TextEditingController();
  final genreController = TextEditingController();
  final yearController = TextEditingController();

  String? artworkPath;

  bool loading = true;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    loadMetadata();
  }

  Future<void> loadMetadata() async {
    final metadata =
        MusicDatabase.getTrack(widget.song.path) ??
            await AudioMetadataEditor.readMetadata(
              widget.song.path,
            );

    if (!mounted) return;

    titleController.text =
        metadata?.title ?? widget.song.title;

    artistController.text =
        metadata?.artist ?? widget.song.artist;

    albumController.text =
        metadata?.album ?? widget.song.album;

    genreController.text = metadata?.genre ?? '';

    yearController.text =
        metadata?.year?.toString() ?? '';

    artworkPath = metadata?.artworkPath;

    setState(() => loading = false);
  }

  Future<void> selectArtwork() async {
    final picker = ImagePicker();

    final image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );

    if (image == null) return;

    setState(() => artworkPath = image.path);
  }

  Future<void> save() async {
    if (saving) return;

    setState(() => saving = true);

    try {
      final year = int.tryParse(yearController.text.trim());

      final success = await AudioMetadataEditor.saveMetadata(
        path: widget.song.path,
        title: titleController.text.trim(),
        artist: artistController.text.trim(),
        album: albumController.text.trim(),
        genre: genreController.text.trim(),
        year: year,
        artworkPath: artworkPath,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success
                ? 'Метаданные записаны в файл.'
                : 'Сохранено в базе. Запись в файл не удалась.',
          ),
        ),
      );

      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  @override
  void dispose() {
    titleController.dispose();
    artistController.dispose();
    albumController.dispose();
    genreController.dispose();
    yearController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Редактор тегов'),
        actions: [
          IconButton(
            onPressed: saving ? null : save,
            icon: const Icon(Icons.save),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: GestureDetector(
              onTap: selectArtwork,
              child: Container(
                width: 190,
                height: 190,
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(18),
                ),
                clipBehavior: Clip.antiAlias,
                child: artworkPath != null &&
                        File(artworkPath!).existsSync()
                    ? Image.file(
                        File(artworkPath!),
                        fit: BoxFit.cover,
                      )
                    : const Icon(
                        Icons.add_photo_alternate,
                        size: 64,
                      ),
              ),
            ),
          ),

          const SizedBox(height: 10),

          const Center(
            child: Text('Нажми на обложку, чтобы изменить её'),
          ),

          const SizedBox(height: 28),

          metadataField('Название', titleController),
          metadataField('Исполнитель', artistController),
          metadataField('Альбом', albumController),
          metadataField('Жанр', genreController),

          metadataField(
            'Год выпуска',
            yearController,
            keyboardType: TextInputType.number,
          ),

          const SizedBox(height: 20),

          FilledButton.icon(
            onPressed: saving ? null : save,
            icon: const Icon(Icons.save),
            label: Text(
              saving ? 'Сохранение...' : 'Сохранить изменения',
            ),
          ),
        ],
      ),
    );
  }

  Widget metadataField(
    String label,
    TextEditingController controller, {
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }
}

/// =====================================================
/// ARTIST PROFILE
/// =====================================================

class ArtistScreen extends StatefulWidget {
  final String artistName;

  const ArtistScreen({
    super.key,
    required this.artistName,
  });

  @override
  State<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends State<ArtistScreen> {
  ArtistProfile? profile;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    loadArtist();
  }

  Future<void> loadArtist() async {
    final result = await ArtistApi.getArtist(
      widget.artistName,
    );

    if (!mounted) return;

    setState(() {
      profile = result;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Исполнитель'),
      ),
      body: loading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : profile == null
              ? const Center(
                  child: Text('Профиль недоступен'),
                )
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Center(
                      child: CircleAvatar(
                        radius: 70,
                        backgroundImage:
                            profile!.imageUrl != null
                                ? NetworkImage(
                                    profile!.imageUrl!,
                                  )
                                : null,
                        child: profile!.imageUrl == null
                            ? const Icon(
                                Icons.person,
                                size: 70,
                              )
                            : null,
                      ),
                    ),

                    const SizedBox(height: 20),

                    Text(
                      profile!.name,
                      textAlign: TextAlign.center,
                      style: Theme.of(context)
                          .textTheme
                          .headlineMedium,
                    ),

                    const SizedBox(height: 24),

                    Text(
                      'Биография',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),

                    const SizedBox(height: 12),

                    SelectableText(
                      profile!.biography.isEmpty
                          ? 'Биография пока недоступна.'
                          : profile!.biography,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),

                    const SizedBox(height: 16),

                    Text(
                      'Источник: ${profile!.descriptionSource ?? 'Локальная база'}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),

                    const SizedBox(height: 16),

                    OutlinedButton.icon(
                      onPressed: () {
                        setState(() => loading = true);
                        loadArtist();
                      },
                      icon: const Icon(Icons.refresh),
                      label: const Text('Обновить профиль'),
                    ),
                  ],
                ),
    );
  }
}

/// =====================================================
/// SETTINGS SCREEN
/// =====================================================

class SettingsScreen extends StatefulWidget {
  final MusicAudioHandler audioHandler;

  const SettingsScreen({
    super.key,
    required this.audioHandler,
  });

  @override
  State<SettingsScreen> createState() =>
      _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {

  final List<Color> accentColors = [
    const Color(0xFF7C4DFF),
    const Color(0xFF2196F3),
    const Color(0xFF00BCD4),
    const Color(0xFF4CAF50),
    const Color(0xFFFF9800),
    const Color(0xFFE91E63),
    const Color(0xFFF44336),
    const Color(0xFF9E9E9E),
  ];

  Future<void> saveSetting(
    String key,
    dynamic value,
  ) async {
    await Hive.box<dynamic>('app_data').put(
      key,
      value,
    );

    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final box = Hive.box<dynamic>('app_data');

    final themeMode = box.get(
      'theme_mode',
      defaultValue: 'dark',
    );

    final accent = box.get(
      'accent_color',
      defaultValue: 0xFF7C4DFF,
    );

    final artworkStyle = box.get(
      'player_artwork_style',
      defaultValue: 'square',
    );

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Text(
          'Внешний вид',
          style: Theme.of(context).textTheme.titleLarge,
        ),

        const SizedBox(height: 12),

        const Text('Тема приложения'),

        const SizedBox(height: 8),

        Wrap(
          spacing: 8,
          children: [
            themeButton('Светлая', 'light', themeMode),
            themeButton('Тёмная', 'dark', themeMode),
            themeButton('AMOLED', 'amoled', themeMode),
          ],
        ),

        const SizedBox(height: 24),

        const Text('Акцентный цвет'),

        const SizedBox(height: 12),

        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: accentColors.map((color) {
            final selected = color.toARGB32() == accent;

            return GestureDetector(
              onTap: () {
                saveSetting(
                  'accent_color',
                  color.toARGB32(),
                );
              },
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: selected
                      ? Border.all(
                          color: Theme.of(context).colorScheme.onSurface,
                          width: 3,
                        )
                      : null,
                ),
                child: selected
                    ? const Icon(
                        Icons.check,
                        color: Colors.white,
                      )
                    : null,
              ),
            );
          }).toList(),
        ),

        const SizedBox(height: 28),

        Text(
          'Оформление плеера',
          style: Theme.of(context).textTheme.titleLarge,
        ),

        const SizedBox(height: 12),

        RadioGroup<String>(
          groupValue: artworkStyle,
          onChanged: (value) {
            if (value != null) {
              saveSetting('player_artwork_style', value);
            }
          },
          child: const Column(
            children: [
              RadioListTile<String>(
                value: 'square',
                title: Text('Квадратная обложка'),
              ),
              RadioListTile<String>(
                value: 'circle',
                title: Text('Круглая обложка'),
              ),
              RadioListTile<String>(
                value: 'vinyl',
                title: Text('Вращающийся винил'),
              ),
            ],
          ),
        ),

        const Divider(height: 36),

        Text(
          'Воспроизведение',
          style: Theme.of(context).textTheme.titleLarge,
        ),

        const SizedBox(height: 12),

        ListTile(
          leading: const Icon(Icons.timer_outlined),
          title: const Text('Таймер сна'),
          subtitle: const Text(
            'Автоматическая остановка музыки',
          ),
          onTap: showSleepTimer,
        ),

        ListTile(
          leading: const Icon(Icons.stop_circle_outlined),
          title: const Text('Отключить таймер'),
          onTap: () {
            widget.audioHandler.cancelSleepTimer();

            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Таймер отключён'),
              ),
            );
          },
        ),

        const Divider(height: 36),

        Text(
          'Данные',
          style: Theme.of(context).textTheme.titleLarge,
        ),

        ListTile(
          leading: const Icon(Icons.people_outline),
          title: const Text('Очистить кэш исполнителей'),
          subtitle: const Text(
            'Удалить сохранённые биографии',
          ),
          onTap: () async {
            await MusicDatabase.clearArtistCache();

            if (!mounted) return;

            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Кэш исполнителей очищен'),
              ),
            );
          },
        ),

        const SizedBox(height: 24),

        const Center(
          child: Text(
            'Offline Music Player • 1.0.0',
            style: TextStyle(
              color: Colors.grey,
            ),
          ),
        ),
      ],
    );
  }

  Widget themeButton(
    String label,
    String value,
    String current,
  ) {
    return ChoiceChip(
      label: Text(label),
      selected: current == value,
      onSelected: (_) {
        saveSetting('theme_mode', value);
      },
    );
  }

  Future<void> showSleepTimer() async {
    int minutes = 30;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, updateDialog) {
            return AlertDialog(
              title: const Text('Таймер сна'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$minutes минут',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),

                  Slider(
                    min: 5,
                    max: 120,
                    divisions: 23,
                    value: minutes.toDouble(),
                    onChanged: (value) {
                      updateDialog(() {
                        minutes = value.round();
                      });
                    },
                  ),

                  const Text(
                    'Громкость будет плавно снижаться '
                    'в последние 15 секунд.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Отмена'),
                ),

                FilledButton(
                  onPressed: () {
                    widget.audioHandler.startSleepTimer(
                      minutes: minutes,
                      fadeOut: true,
                    );

                    Navigator.pop(dialogContext);

                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Таймер установлен на $minutes минут',
                        ),
                      ),
                    );
                  },
                  child: const Text('Запустить'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
