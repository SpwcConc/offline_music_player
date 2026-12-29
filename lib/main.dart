
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:audio_service/audio_service.dart';

import 'audio_and_api.dart';
import 'screens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Инициализация локальной базы данных
  await Hive.initFlutter();

  await Hive.openBox<dynamic>('app_data');
  await Hive.openBox<dynamic>('artist_cache');

  // Инициализация фонового аудиосервиса
  final AudioHandler audioHandler = await AudioService.init(
    builder: () => MusicAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.offlinemusic.player.audio',
      androidNotificationChannelName: 'Offline Music Player',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );

  runApp(
    OfflineMusicApp(audioHandler: audioHandler),
  );
}

class OfflineMusicApp extends StatelessWidget {
  final AudioHandler audioHandler;

  const OfflineMusicApp({
    super.key,
    required this.audioHandler,
  });

  @override
  Widget build(BuildContext context) {
    final settings = Hive.box<dynamic>('app_data');

    return ValueListenableBuilder<Box<dynamic>>(
      valueListenable: settings.listenable(),
      builder: (context, box, child) {
        final String themeMode =
            box.get('theme_mode', defaultValue: 'dark') as String;

        final dynamic savedAccent = box.get(
          'accent_color',
          defaultValue: 0xFF7C4DFF,
        );

        final int accentColor = savedAccent is int
            ? savedAccent
            : 0xFF7C4DFF;

        final bool isAmoled = themeMode == 'amoled';

        final Color accent = Color(accentColor);

        final ColorScheme lightScheme = ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.light,
        );

        final ColorScheme darkScheme = ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.dark,
        );

        final ThemeData lightTheme = ThemeData(
          useMaterial3: true,
          colorScheme: lightScheme,
          brightness: Brightness.light,
          scaffoldBackgroundColor: const Color(0xFFF7F7FA),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFFF7F7FA),
            elevation: 0,
            centerTitle: false,
          ),
        );

        final ThemeData darkTheme = ThemeData(
          useMaterial3: true,
          colorScheme: isAmoled
              ? darkScheme.copyWith(
                  surface: Colors.black,
                )
              : darkScheme,
          brightness: Brightness.dark,
          scaffoldBackgroundColor:
              isAmoled ? Colors.black : const Color(0xFF121212),
          canvasColor: isAmoled ? Colors.black : const Color(0xFF121212),
          cardColor:
              isAmoled ? const Color(0xFF101010) : const Color(0xFF1E1E1E),
          appBarTheme: AppBarTheme(
            backgroundColor:
                isAmoled ? Colors.black : const Color(0xFF121212),
            elevation: 0,
            centerTitle: false,
          ),
        );

        return MaterialApp(
          title: 'Offline Music Player',
          debugShowCheckedModeBanner: false,

          theme: lightTheme,
          darkTheme: darkTheme,

          themeMode: themeMode == 'light'
              ? ThemeMode.light
              : ThemeMode.dark,

          home: HomeScreen(
            audioHandler: audioHandler,
          ),
        );
      },
    );
  }
}
