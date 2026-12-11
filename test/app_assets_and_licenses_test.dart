@TestOn('vm')
library;

import 'dart:io';

import 'package:chess_go/games/chess/chess.dart';
import 'package:chess_go/games/chess/chess_screen.dart';
import 'package:chess_go/main.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('registerLicenses publishes cburnett GPLv2+ attribution once', () async {
    registerLicenses();
    registerLicenses();
    final entries = await LicenseRegistry.licenses.toList();
    final cburnett = entries
        .where((e) => e.packages.contains('cburnett chess pieces'))
        .toList();
    expect(cburnett, hasLength(1));
    final text = cburnett.single.paragraphs.map((p) => p.text).join('\n');
    expect(text, contains('Colin M.L. Burnett'));
    expect(text, contains('GPLv2'));
  });

  testWidgets('home screen Licenses button opens license page', (t) async {
    registerLicenses();
    await t.pumpWidget(const ChessGoApp());
    await t.tap(find.byTooltip('Licenses'));
    await t.pumpAndSettle();
    expect(find.text('Chess-Go'), findsWidgets);
    expect(find.textContaining('GPL-3.0'), findsOneWidget);
  });

  testWidgets('all 12 cburnett SVG assets load and README is not bundled', (
    t,
  ) async {
    for (final side in Side.values) {
      for (final role in Role.values) {
        final asset = ChessPieceView(Piece(side, role)).asset;
        final svg = await rootBundle.loadString(asset);
        expect(svg, contains('<svg'), reason: asset);
      }
    }
    await expectLater(
      rootBundle.loadString('assets/pieces/cburnett/README.md'),
      throwsA(isA<FlutterError>()),
    );
  });

  group('architecture boundaries', () {
    final importLine = RegExp(r'^\s*import\s+', multiLine: true);

    test('pure rule files have zero import directives', () {
      const ruleFiles = [
        'lib/games/chess/chess.dart',
        'lib/games/go/go.dart',
        'lib/games/xiangqi/xiangqi.dart',
        'lib/games/shogi/shogi.dart',
        'lib/games/gomoku/gomoku.dart',
      ];
      for (final path in ruleFiles) {
        final src = File(path).readAsStringSync();
        expect(importLine.hasMatch(src), isFalse, reason: path);
      }
    });

    test('lib/board/board_widget.dart and pieces.dart stay decoupled', () {
      const boardFiles = [
        'lib/board/board_widget.dart',
        'lib/board/pieces.dart',
      ];
      for (final path in boardFiles) {
        final src = File(path).readAsStringSync();
        expect(src, isNot(contains('package:flutter/material.dart')));
        expect(src, isNot(contains('games/')));
      }
      final layoutSrc = File('lib/board/game_layout.dart').readAsStringSync();
      expect(layoutSrc, isNot(contains('games/')));
    });
  });
}
