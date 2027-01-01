import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'data/services.dart';
import 'ui/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr');
  await Services.init();
  runApp(const IlanTakipApp());
}

class IlanTakipApp extends StatelessWidget {
  const IlanTakipApp({super.key});

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness brightness) => ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2F5D8A), brightness: brightness),
          useMaterial3: true,
        );
    return MaterialApp(
      title: 'İlan Takip',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      home: const HomePage(),
    );
  }
}
