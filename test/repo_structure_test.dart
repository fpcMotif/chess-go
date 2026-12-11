import 'package:flutter_test/flutter_test.dart';

import 'support/repo_lint_rules.dart';

void main() {
  final cc = <String>['/', '/'].join();
  final blockOpen = <String>['/', '*'].join();
  final blockClose = <String>['*', '/'].join();

  group('Dead *Keys constant check', () {
    test('passes when all *Keys static const fields and getters are used', () {
      const screenSrc = '''
abstract final class GomokuKeys {
  static const String _prefix = 'gomoku-';
  static const board = ValueKey<String>('gomoku-board');
  static const ValueKey<String> status = ValueKey<String>('status');
  static ValueKey<String> get reset => const ValueKey<String>('reset');
  static ValueKey<String> cell(int i) => ValueKey<String>('\$_prefix\$i');
}

Widget buildScreen() {
  return Column(
    children: [
      SizedBox(key: GomokuKeys.board),
      Text('ok', key: GomokuKeys.status),
    ],
  );
}
''';
      const testSrc = '''
void testReset() {
  final k = GomokuKeys.reset;
  assert(k != null);
}
''';
      final unused = findUnusedKeysMembers(
        libFiles: const <String, String>{
          'lib/games/gomoku/gomoku_screen.dart': screenSrc,
        },
        allSearchFiles: const <String, String>{
          'lib/games/gomoku/gomoku_screen.dart': screenSrc,
          'test/gomoku_screen_test.dart': testSrc,
        },
      );
      expect(unused, isEmpty);
    });

    test(
      'flags unused *Keys constants even when local board/status identifiers '
      'or inline ValueKey strings exist',
      () {
        final screenSrc =
            '''
abstract final class GomokuKeys {
  static const ValueKey<String> board = ValueKey<String>('gomoku-board');
  static const ValueKey<String> status = ValueKey<String>('status'),
      usedKey = ValueKey<String>('used');
  static ValueKey<String> get deadGetter => const ValueKey<String>('dead');
}

Widget buildScreen(String status) {
  $cc GomokuKeys.board in a comment does not count
  final label = 'GomokuKeys.status';
  final board = SizedBox(key: const ValueKey<String>('gomoku-board'));
  return Column(
    key: GomokuKeys.usedKey,
    children: [board, Text(status, key: const ValueKey<String>('status'))],
  );
}
''';
        final unused = findUnusedKeysMembers(
          libFiles: <String, String>{
            'lib/games/gomoku/gomoku_screen.dart': screenSrc,
          },
          allSearchFiles: <String, String>{
            'lib/games/gomoku/gomoku_screen.dart': screenSrc,
          },
        );
        expect(unused.map((m) => m.qualifiedName).toList(), <String>[
          'GomokuKeys.board',
          'GomokuKeys.status',
          'GomokuKeys.deadGetter',
        ]);
      },
    );
  });

  group('Rule-test UI decoupling check', () {
    test('allows services.dart rootBundle and flutter_test', () {
      const cleanRulesTest = '''
import 'dart:convert';

import 'package:chess_go/games/chess/chess.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
''';
      expect(findForbiddenRuleTestUiImports(cleanRulesTest), isEmpty);
    });

    test('rejects material.dart and widgets.dart but ignores comments', () {
      const badMaterial = '''
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
''';
      const badWidgets = '''
import "package:flutter/widgets.dart" show ValueKey;
''';
      final commentedOnly =
          '''
$cc import 'package:flutter/material.dart';
$blockOpen import 'package:flutter/widgets.dart'; $blockClose
import 'package:flutter_test/flutter_test.dart';
''';
      expect(findForbiddenRuleTestUiImports(badMaterial), <String>[
        'package:flutter/material.dart',
      ]);
      expect(findForbiddenRuleTestUiImports(badWidgets), <String>[
        'package:flutter/widgets.dart',
      ]);
      expect(findForbiddenRuleTestUiImports(commentedOnly), isEmpty);
    });
  });

  group('Zero draft/scratchpad comment check', () {
    test('detects all 6 forbidden draft/monologue markers', () {
      final draftSrc = [
        '$cc Wait, is rank 0 at the bottom?',
        '$cc Actually use a set here',
        '$cc TODO: wire promotion dialog',
        '$cc todo(agent) clean up',
        '$cc FIXME: off by one',
        '$cc fixme later',
        '$cc scratch calculation',
        '$cc false start on bitboards',
      ].join('\n');

      final hits = findDraftComments(draftSrc);
      expect(hits, hasLength(8));
    });

    test('respects word boundaries and ignores string literals', () {
      final cleanSrc =
          '''
final a = '$cc Wait inside string literal';
final b = "$cc TODO inside double-quoted string";
final c = r'$cc FIXME inside raw string';
$cc Waiting for animation frame completion
$cc scratched surface texture
''';
      expect(findDraftComments(cleanSrc), isEmpty);
    });
  });

  group('Condition C prose and doc budget lock', () {
    test('validates Condition C README byte budget (1..120 bytes)', () {
      const conditionCReadme =
          '# Chess-Go\n\nGPL-3.0 board games.\n\n'
          '```sh\nflutter analyze && flutter test\n```\n';
      expect(conditionCReadme.length, 76);
      expect(isValidConditionCReadmeLength(conditionCReadme.length), isTrue);
      expect(isValidConditionCReadmeLength(120), isTrue);
      expect(isValidConditionCReadmeLength(0), isFalse);
      expect(isValidConditionCReadmeLength(121), isFalse);
    });

    test(
      'detects YAML # comment lines while preserving quoted # characters',
      () {
        const cleanYaml = '''
name: chess_go
description: "Board games #1 edition"
version: 1.0.0+1
''';
        const commentedYaml = '''
# Top comment
name: chess_go
  # Indented comment
version: 1.0.0+1 # inline comment
''';
        expect(findYamlCommentLines(cleanYaml), isEmpty);
        expect(findYamlCommentLines(commentedYaml), <int>[1, 3, 4]);
      },
    );

    test('counts HTML <!-- comments', () {
      expect(countHtmlComments('<!DOCTYPE html><html></html>'), 0);
      expect(countHtmlComments('<html><!-- one --><!-- two --></html>'), 2);
    });

    test('classifies unapproved agent/doc files across root and subdirs', () {
      final clean = classifyUnapprovedDocPaths(const <String>[
        'README.md',
        'assets/pieces/cburnett/README.md',
        '.github/workflows/ci.yml',
        '.gitignore',
        'lib/main.dart',
      ]);
      expect(clean.isClean, isTrue);

      final dirty = classifyUnapprovedDocPaths(const <String>[
        'AGENTS.md',
        'native/AGENTS.md',
        'CLAUDE.md',
        '.cursorrules',
        '.cursor/rules/dart.mdc',
        '.agents/skills',
        'sub/.agents/skills/chess/SKILL.md',
      ]);
      expect(dirty.isClean, isFalse);
      expect(dirty.agentsMd, <String>['AGENTS.md', 'native/AGENTS.md']);
      expect(dirty.claudeMd, <String>['CLAUDE.md']);
      expect(dirty.cursorRules, <String>['.cursorrules']);
      expect(dirty.cursorPaths, <String>['.cursor/rules/dart.mdc']);
      expect(dirty.agentsSkills, <String>[
        '.agents/skills',
        'sub/.agents/skills/chess/SKILL.md',
      ]);
    });
  });
}
