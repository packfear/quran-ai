import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/data/repositories/quran_repository.dart';
import 'package:quran_ai/state/app_state.dart';
import 'package:quran_ai/ui/screens/main_shell.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = QuranRepository();
  final appState = AppState(repository: repository);
  await appState.initialize();

  runApp(QuranAiApp(appState: appState));
}

class QuranAiApp extends StatelessWidget {
  final AppState appState;

  const QuranAiApp({super.key, required this.appState});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: appState,
      child: MaterialApp(
        title: 'Quran AI',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          );
        },
        home: const MainShell(),
      ),
    );
  }
}
