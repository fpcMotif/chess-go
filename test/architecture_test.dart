@TestOn('vm')
library;

import 'dart:io';

import 'package:chess_go/board/board_widget.dart';
import 'package:chess_go/games/chess/chess.dart';
import 'package:chess_go/games/chess/chess_screen.dart';
import 'package:chess_go/main.dart' as app;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final _directivePattern = RegExp(
  r'''^\s*(?:import|export|part)\s+['"]([^'"]+)['"]''',
  multiLine: true,
);

final _ignorePragmaPattern = RegExp(r'//\s*ignore(?:_for_file)?:');

List<String> _directivesOf(File file) => [
  for (final m in _directivePattern.allMatches(file.readAsStringSync()))
    m.group(1)!,
];

List<File> _dartFilesIn(String dirPath) =>
    Directory(dirPath)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

Map<String, Set<String>> _parseTopLevelYamlSections(String content) {
  final sections = <String, Set<String>>{};
  String? current;
  for (final raw in content.split('\n')) {
    final line = raw.replaceFirst(RegExp(r'#.*$'), '');
    if (line.trim().isEmpty) continue;
    final topMatch = RegExp(r'^([a-zA-Z0-9_]+):\s*$').firstMatch(line);
    if (topMatch != null) {
      current = topMatch.group(1);
      sections.putIfAbsent(current!, () => <String>{});
      continue;
    }
    if (!line.startsWith(' ')) {
      current = null;
      continue;
    }
    if (current != null) {
      final keyMatch = RegExp(r'^\s{2}([a-zA-Z0-9_]+):').firstMatch(line);
      if (keyMatch != null) {
        sections[current]!.add(keyMatch.group(1)!);
      }
    }
  }
  return sections;
}

String _slugForTitle(String title) =>
    title.split('/').first.trim().toLowerCase();

void main() {
  group('layer & dependency boundaries', () {
    test('pure game rule modules have zero Flutter or third-party imports', () {
      const canonicalEngines = [
        'lib/games/chess/chess.dart',
        'lib/games/go/go.dart',
        'lib/games/xiangqi/xiangqi.dart',
        'lib/games/shogi/shogi.dart',
        'lib/games/gomoku/gomoku.dart',
      ];
      for (final path in canonicalEngines) {
        expect(File(path).existsSync(), isTrue, reason: 'Missing $path');
      }

      final ruleFiles = _dartFilesIn('lib/games')
          .where((f) => !f.path.endsWith('_screen.dart'))
          .toList();
      expect(ruleFiles, isNotEmpty);

      const bannedDartLibs = {
        'dart:ui',
        'dart:html',
        'dart:js',
        'dart:js_interop',
        'dart:js_util',
        'dart:ffi',
      };

      for (final file in ruleFiles) {
        for (final uri in _directivesOf(file)) {
          expect(
            uri.startsWith('package:'),
            isFalse,
            reason:
                '${file.path} imports "$uri": rule engines must be pure Dart '
                'with zero Flutter or third-party package imports.',
          );
          expect(
            bannedDartLibs.contains(uri),
            isFalse,
            reason: '${file.path} imports disallowed platform library "$uri".',
          );
          expect(
            uri.contains('board/') || uri.endsWith('_screen.dart'),
            isFalse,
            reason: '${file.path} must not import UI/board layer "$uri".',
          );
        }
      }
    });

    test('lib/board/** knows nothing about game rules (lib/games/**)', () {
      final boardFiles = _dartFilesIn('lib/board');
      expect(
        boardFiles.map((f) => f.path),
        containsAll([
          'lib/board/board_widget.dart',
          'lib/board/game_layout.dart',
          'lib/board/pieces.dart',
        ]),
      );

      for (final file in boardFiles) {
        for (final uri in _directivesOf(file)) {
          expect(
            uri.contains('games/'),
            isFalse,
            reason: '${file.path} must not depend on game rules ("$uri").',
          );
          final allowed =
              uri.startsWith('dart:') ||
              uri.startsWith('package:flutter/') ||
              (!uri.startsWith('package:') && !uri.contains('games/'));
          expect(
            allowed,
            isTrue,
            reason: '${file.path} has unexpected import "$uri".',
          );
        }
      }
    });

    test('pubspec.yaml contains no third-party game or rule dependencies', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final sections = _parseTopLevelYamlSections(pubspec);

      expect(sections['dependencies'], {
        'flutter',
        'cupertino_icons',
        'flutter_svg',
      });
      expect(sections['dev_dependencies'], {
        'flutter_test',
        'flutter_lints',
        'integration_test',
      });
      expect(
        sections.containsKey('dependency_overrides'),
        isFalse,
        reason: 'dependency_overrides must not be used.',
      );
      expect(pubspec, contains('- assets/pieces/cburnett/'));
    });

    test('no analyzer ignore pragmas in lib, test, or integration_test', () {
      final allDartFiles = [
        ..._dartFilesIn('lib'),
        ..._dartFilesIn('test'),
        ..._dartFilesIn('integration_test'),
      ];
      for (final file in allDartFiles) {
        if (file.path == 'test/architecture_test.dart') continue;
        expect(
          _ignorePragmaPattern.hasMatch(file.readAsStringSync()),
          isFalse,
          reason: '${file.path} contains an // ignore pragma.',
        );
      }
    });
  });

  group('HomeScreen game registry & test coverage parity', () {
    testWidgets(
      'every HomeScreen game has rules, screen, rules test, screen test, and opens cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(const app.ChessGoApp());
        await tester.pumpAndSettle();

        final tiles = tester
            .widgetList<ListTile>(find.byType(ListTile))
            .toList();
        expect(tiles, isNotEmpty);

        final titles = <String>[];
        for (final tile in tiles) {
          expect(tile.enabled, isTrue);
          expect(tile.onTap, isNotNull);
          titles.add((tile.title! as Text).data!);
        }

        final slugsFromHome = titles.map(_slugForTitle).toSet();
        final gameDirs = Directory('lib/games')
            .listSync()
            .whereType<Directory>()
            .map((d) => d.uri.pathSegments.where((s) => s.isNotEmpty).last)
            .toSet();
        expect(
          slugsFromHome,
          equals(gameDirs),
          reason:
              'HomeScreen games and lib/games/* directories must match 1:1.',
        );

        final sharedScreenTests =
            File('test/games_screen_test.dart').existsSync()
            ? File('test/games_screen_test.dart').readAsStringSync()
            : '';
        final integrationTests = File('integration_test/app_test.dart')
            .readAsStringSync();

        for (final title in titles) {
          final slug = _slugForTitle(title);
          expect(
            File('lib/games/$slug/$slug.dart').existsSync(),
            isTrue,
            reason: 'Missing rules engine lib/games/$slug/$slug.dart',
          );
          expect(
            File('lib/games/$slug/${slug}_screen.dart').existsSync(),
            isTrue,
            reason: 'Missing screen lib/games/$slug/${slug}_screen.dart',
          );
          expect(
            File('test/${slug}_rules_test.dart').existsSync(),
            isTrue,
            reason: 'Missing rules test test/${slug}_rules_test.dart',
          );

          final hasDedicatedScreenTest = File('test/${slug}_screen_test.dart')
              .existsSync();
          final hasSharedScreenGroup =
              sharedScreenTests.contains(
                'package:chess_go/games/$slug/${slug}_screen.dart',
              ) &&
              sharedScreenTests.contains("group('$slug'");
          expect(
            hasDedicatedScreenTest || hasSharedScreenGroup,
            isTrue,
            reason: 'Missing screen widget tests for $slug',
          );
          expect(
            integrationTests.contains("'$title'"),
            isTrue,
            reason: 'integration_test/app_test.dart does not cover "$title"',
          );

          await tester.tap(find.text(title));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(
            find.byKey(ValueKey('$slug-board')),
            findsOneWidget,
            reason:
                '$title screen must render BoardWidget with key $slug-board',
          );
          expect(find.byType(BoardWidget), findsOneWidget);
          expect(find.byKey(const ValueKey('status')), findsOneWidget);

          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      },
    );
  });

  group('cburnett SVG assets & GPL licensing', () {
    test('all 12 cburnett SVG files exist with valid SVG markup', () async {
      final expectedFiles = {
        for (final side in const ['w', 'b'])
          for (final role in const ['K', 'Q', 'R', 'B', 'N', 'P'])
            '$side$role.svg',
      };
      expect(expectedFiles.length, 12);

      final mappedAssets = <String>{};
      for (final side in Side.values) {
        for (final role in Role.values) {
          final assetPath = ChessPieceView(Piece(side, role)).asset;
          mappedAssets.add(assetPath);
          final file = File(assetPath);
          expect(file.existsSync(), isTrue, reason: 'Missing $assetPath');

          final diskSvg = file.readAsStringSync().trim();
          expect(diskSvg, startsWith('<svg '));
          expect(diskSvg, contains('xmlns="http://www.w3.org/2000/svg"'));
          expect(diskSvg, contains('viewBox="0 0 45 45"'));
          expect(diskSvg, endsWith('</svg>'));

          final bundledSvg = (await rootBundle.loadString(assetPath)).trim();
          expect(bundledSvg, equals(diskSvg));
        }
      }
      expect(mappedAssets.length, 12);

      final actualSvgs = Directory('assets/pieces/cburnett')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.svg'))
          .map((f) => f.uri.pathSegments.last)
          .toSet();
      expect(actualSvgs, equals(expectedFiles));

      final rootLicense = File('LICENSE').readAsStringSync();
      expect(rootLicense, contains('GNU GENERAL PUBLIC LICENSE'));
      expect(rootLicense, contains('Version 3, 29 June 2007'));
    });

    testWidgets(
      'LicenseRegistry includes cburnett GPLv2+ Colin M.L. Burnett attribution and HomeScreen exposes GPL-3.0 license page',
      (tester) async {
        app.main();
        await tester.pumpAndSettle();

        final entries = await tester.runAsync(
          () => LicenseRegistry.licenses.toList(),
        );
        expect(entries, isNotNull);

        final cburnettEntries = entries!
            .where(
              (e) =>
                  e.packages.any((p) => p.toLowerCase().contains('cburnett')),
            )
            .toList();
        expect(
          cburnettEntries,
          isNotEmpty,
          reason: 'LicenseRegistry must credit cburnett chess pieces.',
        );

        final text = cburnettEntries
            .expand((e) => e.paragraphs)
            .map((p) => p.text)
            .join('\n');
        expect(text, contains('Colin M.L. Burnett'));
        expect(text, contains('GPLv2'));
        expect(text, contains('lichess-org/lila'));

        await tester.tap(find.byTooltip('Licenses'));
        await tester.pumpAndSettle();
        expect(find.byType(LicensePage), findsOneWidget);
        expect(find.textContaining('GPL-3.0'), findsOneWidget);
      },
    );
  });

  group('unstructured prose budget & zero agent-bloat gate', () {
    test('only minimal root README.md (<= 250 B) exists; pruned prose, skills, symlinks, and config tutorial comments stay deleted', () {
      final readme = File('README.md');
      expect(readme.existsSync(), isTrue);
      expect(
        readme.lengthSync(),
        lessThanOrEqualTo(250),
        reason:
            'Root README.md exceeded the empirically validated Condition C '
            'minimal budget (<= 250 bytes). Encode rules in lints/types/tests instead.',
      );

      const forbiddenPaths = [
        'AGENTS.md',
        'CLAUDE.md',
        '.cursorrules',
        '.cursor',
        '.claude',
        '.agents',
        'assets/pieces/cburnett/README.md',
        'chess3d/CLAUDE.md',
        'chess3d/AGENTS.md',
        'chess3d/README.md',
        'chess3d/.agents',
        'chess3d/.claude',
      ];
      for (final rel in forbiddenPaths) {
        expect(
          FileSystemEntity.typeSync(rel, followLinks: false),
          equals(FileSystemEntityType.notFound),
          reason: 'Pruned prose/skill path "$rel" must not return.',
        );
      }

      const ignoredTopDirs = {
        '.git',
        '.dart_tool',
        'build',
        '.flutter-plugins-dependencies',
      };
      final markdownFiles = <String>[];
      final trackedSymlinks = <String>[];

      void walk(Directory dir, String prefix) {
        for (final entity in dir.listSync(followLinks: false)) {
          final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
          final rel = prefix.isEmpty ? name : '$prefix/$name';
          if (prefix.isEmpty && ignoredTopDirs.contains(name)) continue;
          if (rel == 'chess3d/node_modules' ||
              rel == 'chess3d/dist' ||
              rel.startsWith('android/.gradle') ||
              rel.startsWith('macos/Flutter/ephemeral') ||
              rel.startsWith('linux/flutter/ephemeral')) {
            continue;
          }
          if (entity is Link) {
            trackedSymlinks.add(rel);
          } else if (entity is File) {
            if (name.endsWith('.md') || name.endsWith('.mdc')) {
              markdownFiles.add(rel);
            }
          } else if (entity is Directory) {
            walk(entity, rel);
          }
        }
      }

      walk(Directory.current, '');
      expect(
        markdownFiles,
        equals(['README.md']),
        reason: 'Unexpected markdown/rule prose files in repository.',
      );
      expect(
        trackedSymlinks,
        isEmpty,
        reason: 'Repository must not track symlinks (such as skill links into node_modules).',
      );

      for (final yamlPath in ['pubspec.yaml', 'analysis_options.yaml']) {
        final commentLines = File(yamlPath)
            .readAsLinesSync()
            .where((line) => line.trimLeft().startsWith('#'))
            .toList();
        expect(
          commentLines,
          isEmpty,
          reason: '$yamlPath must remain free of prose comment bloat.',
        );
      }
    });
  });
}
