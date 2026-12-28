import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/data/repositories/quran_repository.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:quran_ai/ui/screens/main_shell.dart';
import 'package:quran_ai/ui/screens/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = QuranRepository();
  final appState = AppState(repository: repository);
  await appState.initialize();

  runApp(QuranAiApp(appState: appState));
}

class QuranAiApp extends StatelessWidget {
  final AppState appState;
  final bool showSplash;

  const QuranAiApp({
    super.key,
    required this.appState,
    this.showSplash = true,
  });

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: appState,
      child: Consumer<AppState>(
        builder: (context, state, _) {
          final effectiveBrightness = switch (state.themeMode) {
            ThemeMode.light => Brightness.light,
            ThemeMode.dark => Brightness.dark,
            ThemeMode.system => MediaQuery.platformBrightnessOf(context),
          };
          AppColors.syncBrightness(effectiveBrightness);
          return MaterialApp(
            title: 'Quran AI',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme(),
            darkTheme: AppTheme.darkTheme(),
            themeMode: state.themeMode,
            themeAnimationDuration: Duration.zero,
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) {
              AppColors.syncBrightness(Theme.of(context).brightness);
              return Directionality(
                textDirection: TextDirection.rtl,
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: showSplash ? const SplashScreen() : const MainShell(),
          );
        },
      ),
    );
  }
}
