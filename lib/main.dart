import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'games/chess/chess_screen.dart';

bool _licensesRegistered = false;

void ensureLicensesRegistered() {
  if (_licensesRegistered) return;
  _licensesRegistered = true;
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks([
      'cburnett chess pieces',
    ], 'Chess piece images by Colin M.L. Burnett, licensed GPLv2 or later.');
  });
}

void main() {
  ensureLicensesRegistered();
  runApp(const ChessGoApp());
}

class ChessGoApp extends StatelessWidget {
  const ChessGoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chess-Go',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF8B5A2B)),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xFF8B5A2B),
        brightness: Brightness.dark,
      ),
      home: const HomeScreen(),
    );
  }
}

enum GameCatalog {
  chess(
    title: 'Chess',
    subtitle: 'Two players, legal-move hints',
    screenBuilder: _buildChessScreen,
  ),
  go(title: 'Go'),
  xiangqi(title: 'Xiangqi'),
  shogi(title: 'Shogi'),
  gomoku(title: 'Gomoku / Renju');

  const GameCatalog({
    required this.title,
    this.subtitle = 'Coming soon',
    this.screenBuilder,
  });

  final String title;
  final String subtitle;
  final WidgetBuilder? screenBuilder;

  bool get isAvailable => screenBuilder != null;

  static Widget _buildChessScreen(BuildContext _) => const ChessScreen();
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chess-Go'),
        actions: [
          IconButton(
            tooltip: 'Licenses',
            icon: const Icon(Icons.info_outline),
            onPressed: () => showLicensePage(
              context: context,
              applicationName: 'Chess-Go',
              applicationLegalese: 'GPL-3.0. Source code is available.',
            ),
          ),
        ],
      ),
      body: ListView(
        children: [
          for (final game in GameCatalog.values)
            ListTile(
              title: Text(game.title),
              subtitle: Text(game.subtitle),
              enabled: game.isAvailable,
              trailing: const Icon(Icons.chevron_right),
              onTap: switch (game.screenBuilder) {
                final builder? => () => unawaited(
                  Navigator.push<void>(
                    context,
                    MaterialPageRoute<void>(builder: builder),
                  ),
                ),
                null => null,
              },
            ),
        ],
      ),
    );
  }
}
