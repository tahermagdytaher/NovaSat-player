import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'config.dart';
import 'screens/add_playlist_screen.dart';
import 'screens/home_screen.dart';
import 'screens/locked_screen.dart';
import 'screens/splash_screen.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  await state.init();
  state.revalidate();
  runApp(ChangeNotifierProvider<AppState>.value(value: state, child: const NovaApp()));
}

class NovaApp extends StatelessWidget {
  const NovaApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF2D7BFF);
    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark);

    return MaterialApp(
      title: kAppName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: const Color(0xFF0A101C),
      ),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // زر OK في ريموت Android TV
      shortcuts: <ShortcutActivator, Intent>{
        ...WidgetsApp.defaultShortcuts,
        const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
      },
      // ريموت التلفزيون: السهم لفوق/لتحت يتنقل بين الخانات بدل ما يتحرك جوه النص
      builder: (context, child) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _dpadTextNavigation,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const SplashScreen(next: Gate()),
    );
  }
}

/// لو مفيش اشتراك → شاشة الإضافة، غير كده → الرئيسية
class Gate extends StatelessWidget {
  const Gate({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (s.active == null) return const AddPlaylistScreen(canPop: false);
    if (s.lockMessage != null) return LockedScreen(message: s.lockMessage!);
    return HomeScreen(key: ValueKey('${s.activeId}_${s.generation}'));
  }
}

KeyEventResult _dpadTextNavigation(FocusNode node, KeyEvent e) {
  if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
  final k = e.logicalKey;
  if (k != LogicalKeyboardKey.arrowDown && k != LogicalKeyboardKey.arrowUp) {
    return KeyEventResult.ignored;
  }
  final primary = FocusManager.instance.primaryFocus;
  final ctx = primary?.context;
  if (primary == null || ctx == null) return KeyEventResult.ignored;
  if (ctx.findAncestorWidgetOfExactType<EditableText>() == null) return KeyEventResult.ignored;
  final down = k == LogicalKeyboardKey.arrowDown;
  final moved = primary.focusInDirection(down ? TraversalDirection.down : TraversalDirection.up);
  if (!moved) {
    if (down) {
      primary.nextFocus();
    } else {
      primary.previousFocus();
    }
  }
  return KeyEventResult.handled;
}
