import 'dart:convert';
import 'dart:io';

import '../test/support/chess_vectors_data.dart';
import '../test/support/repo_lint_rules.dart';

void main() {
  final checker = _RepoStructureChecker(Directory.current);
  checker.runAll();
  if (checker.errors.isNotEmpty) {
    for (final error in checker.errors) {
      stderr.writeln('ERROR: $error');
    }
    stderr.writeln(
      'Repository structure verification failed '
      '(${checker.errors.length} issue(s)).',
    );
    exitCode = 1;
    return;
  }
  stdout.writeln(
    'Repository structure verification passed '
    '(${checker.checksRun} invariant checks).',
  );
}

final class _RepoStructureChecker {
  _RepoStructureChecker(this.root);

  final Directory root;
  final List<String> errors = <String>[];
  int checksRun = 0;

  void _check(bool condition, String message) {
    checksRun++;
    if (!condition) {
      errors.add(message);
    }
  }

  File _file(String relativePath) =>
      File('${root.path}${Platform.pathSeparator}$relativePath');

  Directory _dir(String relativePath) =>
      Directory('${root.path}${Platform.pathSeparator}$relativePath');

  String? _readText(String relativePath) {
    final file = _file(relativePath);
    if (!file.existsSync()) {
      errors.add('Missing required file: $relativePath');
      return null;
    }
    return file.readAsStringSync();
  }

  List<File> _filesWithExtensions(
    String relativeDir,
    Set<String> extensions, {
    bool recursive = true,
  }) {
    final dir = _dir(relativeDir);
    if (!dir.existsSync()) {
      errors.add('Missing required directory: $relativeDir');
      return const <File>[];
    }
    final result = <File>[];
    for (final entity in dir.listSync(recursive: recursive)) {
      if (entity is File) {
        final name = _basename(entity.path);
        final dot = name.lastIndexOf('.');
        if (dot >= 0 && extensions.contains(name.substring(dot))) {
          result.add(entity);
        }
      }
    }
    result.sort((a, b) => a.path.compareTo(b.path));
    return result;
  }

  String _rel(String path) {
    final prefix = '${root.path}${Platform.pathSeparator}';
    final rel = path.startsWith(prefix) ? path.substring(prefix.length) : path;
    return rel.replaceAll(r'\', '/');
  }

  static String _basename(String path) {
    final idx = path.lastIndexOf(Platform.pathSeparator);
    return idx >= 0 ? path.substring(idx + 1) : path;
  }

  void runAll() {
    _verifyLayerIsolation();
    _verifyAssetsAndLicenses();
    _verifySwiftMetalAndAntiRegression();
    _verifyBalancedDelimiters();
    _verifySharedVectorsSpec();
    _verifyKeysConstantsUsed();
    _verifyRuleTestsUiDecoupled();
    _verifyZeroDraftComments();
    _verifyConditionCProseAndDocBudget();
  }

  void _verifyLayerIsolation() {
    final chessEngine = _file('lib/games/chess/chess.dart');
    _check(
      chessEngine.existsSync(),
      'Expected pure chess domain engine at lib/games/chess/chess.dart',
    );

    final gamesDir = _dir('lib/games');
    if (gamesDir.existsSync()) {
      for (final entity in gamesDir.listSync()) {
        if (entity is! Directory) continue;
        final gameName = _basename(entity.path);
        final engineRel = 'lib/games/$gameName/$gameName.dart';
        final engineFile = _file(engineRel);
        if (!engineFile.existsSync()) continue;
        final src = engineFile.readAsStringSync();
        for (final forbidden in const <String>[
          'package:flutter/',
          'dart:ui',
          'flutter_svg',
          'board_widget.dart',
        ]) {
          _check(
            !src.contains(forbidden),
            '$engineRel must remain pure Dart (found "$forbidden")',
          );
        }
      }
    } else {
      errors.add('Missing required directory: lib/games');
    }

    final boardFiles = _filesWithExtensions('lib/board', const <String>{
      '.dart',
    });
    _check(
      boardFiles.any((f) => _basename(f.path) == 'board_widget.dart'),
      'Expected lib/board/board_widget.dart to exist',
    );
    final gamesImportPattern = RegExp(
      r'''import\s+['"](?:[^'"]*games/|package:chess_go/games/)''',
    );
    for (final file in boardFiles) {
      final rel = _rel(file.path);
      final src = file.readAsStringSync();
      _check(
        !gamesImportPattern.hasMatch(src),
        '$rel must not import from lib/games/',
      );
      _check(
        !src.contains('package:flutter/material.dart'),
        '$rel must not import package:flutter/material.dart',
      );
    }

    final chessCoreFiles = _filesWithExtensions(
      'native/WizardChess/Sources/ChessCore',
      const <String>{'.swift'},
    );
    final chessCoreNames = chessCoreFiles.map((f) => _basename(f.path)).toSet();
    _check(
      chessCoreNames.contains('Chess.swift') &&
          chessCoreNames.contains('LaunchOptions.swift'),
      'Sources/ChessCore must contain Chess.swift and LaunchOptions.swift',
    );
    final appleFrameworkPattern = RegExp(
      r'^\s*import\s+'
      r'(AppKit|SwiftUI|RealityKit|Metal|AVFoundation|Combine|UIKit|'
      r'SceneKit|SpriteKit|CoreGraphics|QuartzCore)\b',
      multiLine: true,
    );
    for (final file in chessCoreFiles) {
      final rel = _rel(file.path);
      final src = file.readAsStringSync();
      _check(
        !appleFrameworkPattern.hasMatch(src),
        '$rel must remain pure Swift without Apple UI/3D framework imports',
      );
    }
  }

  void _verifyAssetsAndLicenses() {
    const sides = <String>['w', 'b'];
    const roles = <String>['P', 'N', 'B', 'R', 'Q', 'K'];
    final expectedSvgs = <String>{
      for (final s in sides)
        for (final r in roles) '$s$r.svg',
    };
    final cburnettDir = _dir('assets/pieces/cburnett');
    _check(
      cburnettDir.existsSync(),
      'Missing directory assets/pieces/cburnett',
    );
    if (cburnettDir.existsSync()) {
      final actualSvgs = <String>{};
      for (final entity in cburnettDir.listSync()) {
        if (entity is! File) continue;
        final name = _basename(entity.path);
        if (!name.endsWith('.svg')) continue;
        actualSvgs.add(name);
        final content = entity.readAsStringSync();
        _check(
          content.trim().isNotEmpty && content.contains('<svg'),
          'assets/pieces/cburnett/$name must be a non-empty <svg> document',
        );
      }
      _check(
        actualSvgs.length == 12 &&
            actualSvgs.containsAll(expectedSvgs) &&
            expectedSvgs.containsAll(actualSvgs),
        'assets/pieces/cburnett/ must contain exact 12 piece SVGs '
        '(expected $expectedSvgs, found $actualSvgs)',
      );
    }

    final licenseFile = _file('LICENSE');
    _check(licenseFile.existsSync(), 'Missing root LICENSE file');
    if (licenseFile.existsSync()) {
      final len = licenseFile.lengthSync();
      final text = licenseFile.readAsStringSync();
      _check(
        len == 34674,
        'LICENSE must be exact 34,674-byte GPLv3 text (found $len bytes)',
      );
      _check(
        text.contains('GNU GENERAL PUBLIC LICENSE') &&
            text.contains('Version 3, 29 June 2007'),
        'LICENSE must contain GNU GPLv3 header',
      );
    }

    final cburnettReadme = _readText('assets/pieces/cburnett/README.md');
    if (cburnettReadme != null) {
      _check(
        cburnettReadme.contains('Colin M.L. Burnett') &&
            cburnettReadme.contains('GPLv2'),
        'assets/pieces/cburnett/README.md must retain Burnett GPLv2 attribution',
      );
    }

    final mainDart = _readText('lib/main.dart');
    if (mainDart != null) {
      _check(
        mainDart.contains('LicenseRegistry.addLicense') &&
            mainDart.contains('Colin M.L. Burnett') &&
            mainDart.contains('GPLv2'),
        'lib/main.dart must register Burnett GPLv2 attribution in '
        'LicenseRegistry',
      );
    }

    final artSwift = _readText(
      'native/WizardChess/Sources/WizardChess/Art.swift',
    );
    final artDir = _dir('native/WizardChess/Sources/WizardChess/Art');
    _check(
      artDir.existsSync(),
      'Missing directory native/WizardChess/Sources/WizardChess/Art',
    );
    if (artSwift != null && artDir.existsSync()) {
      final stemMatches = RegExp(r'"(Gemini_Generated_Image_[A-Za-z0-9_]+)"')
          .allMatches(artSwift)
          .map((m) => m.group(1)!)
          .toList();
      final swiftStems = stemMatches.toSet();
      _check(
        swiftStems.isNotEmpty && swiftStems.length == stemMatches.length,
        'Art.swift Gemini_Generated_Image_* stems must be non-empty and unique',
      );

      final diskStems = <String>{};
      for (final entity in artDir.listSync()) {
        if (entity is! File) continue;
        final name = _basename(entity.path);
        if (name.startsWith('.')) continue;
        _check(
          entity.lengthSync() > 0,
          'native/WizardChess/Sources/WizardChess/Art/$name must be non-empty',
        );
        final dot = name.lastIndexOf('.');
        final stem = dot > 0 ? name.substring(0, dot) : name;
        final added = diskStems.add(stem);
        _check(
          added,
          'Duplicate asset stem "$stem" in Sources/WizardChess/Art/',
        );
      }

      _check(
        swiftStems.length == diskStems.length &&
            swiftStems.containsAll(diskStems),
        '1:1 bijection mismatch between Art.swift stems ($swiftStems) '
        'and Sources/WizardChess/Art/ files ($diskStems)',
      );
    }
  }

  void _verifySwiftMetalAndAntiRegression() {
    final sagaSwift = _readText(
      'native/WizardChess/Sources/WizardChess/Saga.swift',
    );
    final artSwift = _readText(
      'native/WizardChess/Sources/WizardChess/Art.swift',
    );
    final wizardrySwift = _readText(
      'native/WizardChess/Sources/WizardChess/Wizardry.swift',
    );
    final shadersMetal = _readText(
      'native/WizardChess/Sources/WizardChess/Shaders.metal',
    );
    final gameModelSwift = _readText(
      'native/WizardChess/Sources/WizardChess/GameModel.swift',
    );
    final boardViewSwift = _readText(
      'native/WizardChess/Sources/WizardChess/BoardView.swift',
    );
    final appSwift = _readText(
      'native/WizardChess/Sources/WizardChess/WizardChessApp.swift',
    );
    final pieceFactorySwift = _readText(
      'native/WizardChess/Sources/WizardChess/PieceFactory.swift',
    );
    final arenaSwift = _readText(
      'native/WizardChess/Sources/WizardChess/Arena.swift',
    );

    if (wizardrySwift != null && shadersMetal != null) {
      final enumBlock = _extractBracedBody(
        wizardrySwift,
        RegExp(r'\benum\s+ShaderFunction\b[^{]*\{'),
      );
      final swiftShaders = <String>{};
      if (enumBlock != null) {
        for (final m in RegExp(
          r'\bcase\s+([A-Za-z_][A-Za-z0-9_]*)',
        ).allMatches(enumBlock)) {
          swiftShaders.add(m.group(1)!);
        }
      }
      final metalShaders = RegExp(
        r'\[\[visible\]\]\s*void\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(\s*realitykit::surface_parameters\b',
      ).allMatches(shadersMetal).map((m) => m.group(1)!).toSet();
      _check(
        swiftShaders.isNotEmpty &&
            swiftShaders.length == metalShaders.length &&
            swiftShaders.containsAll(metalShaders),
        'ShaderFunction cases ($swiftShaders) must match [[visible]] void '
        'surface shaders in Shaders.metal ($metalShaders)',
      );
    }

    if (sagaSwift != null && shadersMetal != null) {
      final swiftBlock = _extractBracedBody(
        sagaSwift,
        RegExp(r'\benum\s+AbyssStyle\b[^{]*\{'),
      );
      final swiftStyles = <String, int>{};
      if (swiftBlock != null) {
        for (final m in RegExp(
          r'\bcase\s+([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(-?\d+)',
        ).allMatches(swiftBlock)) {
          final name = m.group(1)!;
          final pascal =
              'AbyssStyle${name[0].toUpperCase()}${name.substring(1)}';
          swiftStyles[pascal] = int.parse(m.group(2)!);
        }
      }
      final metalBlock = _extractBracedBody(
        shadersMetal,
        RegExp(r'\benum\s+AbyssStyle\s*:\s*int\s*\{'),
      );
      final metalStyles = <String, int>{};
      if (metalBlock != null) {
        for (final m in RegExp(
          r'\b(AbyssStyle[A-Za-z0-9_]+)\s*=\s*(-?\d+)',
        ).allMatches(metalBlock)) {
          metalStyles[m.group(1)!] = int.parse(m.group(2)!);
        }
      }
      _check(
        swiftStyles.length == 3 && _mapsEqual(swiftStyles, metalStyles),
        'Swift AbyssStyle ($swiftStyles) must match Metal enum AbyssStyle : int '
        '($metalStyles)',
      );
      _check(
        shadersMetal.contains('switch (styleId)') &&
            !shadersMetal.contains('style < 0.5') &&
            !shadersMetal.contains('style < 1.5'),
        'Shaders.metal must dispatch AbyssStyle via switch (styleId) without '
        'float threshold branches',
      );
    }

    if (sagaSwift != null) {
      _check(
        sagaSwift.contains('let id: SagaID') &&
            sagaSwift.contains('struct HeroRoster') &&
            sagaSwift.contains('SagaID.allCases.map(Saga.of)'),
        'Saga.swift must use SagaID, HeroRoster, and SagaID.allCases.map(Saga.of)',
      );
    }

    if (artSwift != null) {
      _check(
        !RegExp(r'\bdefault\s*:').hasMatch(artSwift),
        'Art.swift must use exhaustive switches with zero default: clauses',
      );
      _check(
        !artSwift.contains(r'backdrop_\(') && !artSwift.contains(r'sigil_\('),
        'Art.swift must not use string-interpolated saga asset keys',
      );
    }

    if (gameModelSwift != null) {
      _check(
        gameModelSwift.contains('struct BannerAlert') &&
            gameModelSwift.contains('let rook: RookHop?') &&
            gameModelSwift.contains('before.castlingRookHop(') &&
            gameModelSwift.contains('ChoreographedScene.operaGameMoves'),
        'GameModel.swift must use BannerAlert, RookHop?, castlingRookHop, and '
        'ChoreographedScene.operaGameMoves',
      );
    }

    if (boardViewSwift != null) {
      _check(
        boardViewSwift.contains('ChoreographedScene.trailerScenes') &&
            !boardViewSwift.contains('CommandLine.arguments'),
        'BoardView.swift must use ChoreographedScene.trailerScenes without '
        'CommandLine.arguments',
      );
    }

    if (appSwift != null) {
      _check(
        appSwift.contains('LaunchOptions.parse(CommandLine.arguments)') &&
            appSwift.contains('Role.promotionRoles') &&
            appSwift.contains('.unicodeSymbol'),
        'WizardChessApp.swift must parse LaunchOptions once and use '
        'Role.promotionRoles + Piece.unicodeSymbol',
      );
    }

    if (pieceFactorySwift != null && arenaSwift != null) {
      _check(
        pieceFactorySwift.contains('struct BoardPieceComponent: Component') &&
            arenaSwift.contains('BoardPieceComponent.self') &&
            arenaSwift.contains('struct GhostSlot: Hashable'),
        'PieceFactory.swift and Arena.swift must use BoardPieceComponent and '
        'GhostSlot',
      );
    }

    final allSwiftFiles = _filesWithExtensions(
      'native/WizardChess',
      const <String>{'.swift'},
    );
    for (final file in allSwiftFiles) {
      final rel = _rel(file.path);
      final src = file.readAsStringSync();
      _check(
        !src.contains('.dropFirst(7)'),
        '$rel must not contain magic CLI slice .dropFirst(7)',
      );
      _check(
        !src.contains('hasPrefix("white-")') &&
            !src.contains('hasPrefix("black-")'),
        '$rel must not match entity names via hasPrefix("white-") / '
        'hasPrefix("black-")',
      );
      if (_basename(file.path) != 'WizardChessApp.swift' &&
          _basename(file.path) != 'LaunchOptions.swift') {
        _check(
          !src.contains('CommandLine.arguments'),
          '$rel must not read CommandLine.arguments directly',
        );
      }
    }

    _verifyRookOffsetConfinement();
  }

  void _verifyRookOffsetConfinement() {
    const allowedRelPaths = <String>{
      'lib/games/chess/chess.dart',
      'native/WizardChess/Sources/ChessCore/Chess.swift',
    };

    for (final rel in allowedRelPaths) {
      final src = _readText(rel);
      if (src == null) continue;
      final castleBlock = _extractBracedBody(
        src,
        RegExp(r'\benum\s+CastleSide\b[^{]*\{'),
      );
      _check(
        castleBlock != null &&
            castleBlock.contains('rookFromOffset') &&
            RegExp(r'\b3\b').hasMatch(castleBlock) &&
            castleBlock.contains('-4'),
        '$rel must confine rookFromOffset (3 / -4) inside enum CastleSide',
      );
      if (castleBlock != null) {
        final outside = src.replaceFirst(castleBlock, '');
        _check(
          !RegExp(r'\b(?:from|kingFrom|home)\s*(?:\+\s*3|-\s*4)\b')
              .hasMatch(outside),
          '$rel must not duplicate + 3 / - 4 rook square offsets outside '
          'CastleSide',
        );
      }
    }

    final sourceFiles = <File>[
      ..._filesWithExtensions('lib', const <String>{'.dart'}),
      ..._filesWithExtensions('native/WizardChess/Sources', const <String>{
        '.swift',
      }),
    ];
    final plus3 = RegExp(r'\+\s*3\b');
    final minus4 = RegExp(r'-\s*4\b');
    final squareRookMath = RegExp(
      r'\b(?:from|kingFrom|home)\s*(?:\+\s*3|-\s*4)\b',
    );
    for (final file in sourceFiles) {
      final rel = _rel(file.path);
      if (allowedRelPaths.contains(rel)) continue;
      final src = file.readAsStringSync();
      _check(
        !src.contains('rookFromOffset') &&
            !squareRookMath.hasMatch(src) &&
            !(plus3.hasMatch(src) && minus4.hasMatch(src)),
        '$rel must not duplicate castling rook offsets (+ 3 / - 4)',
      );
    }
  }

  void _verifyBalancedDelimiters() {
    final nativeFiles = _filesWithExtensions(
      'native/WizardChess',
      const <String>{'.swift', '.metal'},
    );
    _check(
      nativeFiles.isNotEmpty,
      'Expected Swift and Metal files under native/WizardChess',
    );
    for (final file in nativeFiles) {
      final rel = _rel(file.path);
      final issue = _findDelimiterImbalance(file.readAsStringSync());
      _check(issue == null, '$rel has unbalanced delimiters: $issue');
    }
  }

  void _verifySharedVectorsSpec() {
    final rawSpec = _readText('spec/chess_vectors.json');
    if (rawSpec != null) {
      Object? decoded;
      try {
        decoded = jsonDecode(rawSpec);
      } on FormatException catch (e) {
        errors.add('spec/chess_vectors.json is not valid JSON: $e');
      }
      if (decoded is! Map<String, Object?>) {
        errors.add('spec/chess_vectors.json root must be a JSON object');
      } else {
        _check(
          decoded['schemaVersion'] == 1,
          'spec/chess_vectors.json schemaVersion must equal 1',
        );
        for (final key in const <String>[
          'perft',
          'fenRoundTrip',
          'invalidFens',
          'moveGeneration',
          'san',
          'insufficientMaterial',
          'gameSequences',
        ]) {
          final section = decoded[key];
          _check(
            section is List<Object?> && section.isNotEmpty,
            'spec/chess_vectors.json section "$key" must be a non-empty list',
          );
        }
        final uci = decoded['uciParsing'];
        _check(
          uci is Map<String, Object?> &&
              uci['valid'] is List<Object?> &&
              (uci['valid']! as List<Object?>).isNotEmpty &&
              uci['invalid'] is List<Object?> &&
              (uci['invalid']! as List<Object?>).isNotEmpty,
          'spec/chess_vectors.json section "uciParsing" must have non-empty '
          'valid and invalid lists',
        );

        for (final key in const <String>[
          'perft',
          'invalidFens',
          'moveGeneration',
          'san',
          'gameSequences',
        ]) {
          final section = decoded[key];
          if (section is! List<Object?>) continue;
          final ids = <String>{};
          for (final item in section) {
            if (item is! Map<String, Object?> || item['id'] is! String) {
              errors.add('Section "$key" entry missing string "id"');
              continue;
            }
            final id = item['id']! as String;
            _check(
              id.isNotEmpty && ids.add(id),
              'Duplicate or empty vector id "$id" in section "$key"',
            );
          }
        }
      }
    }

    final pubspec = _readText('pubspec.yaml');
    if (pubspec != null) {
      _check(
        pubspec.contains('spec/chess_vectors.json'),
        'pubspec.yaml must bundle spec/chess_vectors.json under flutter.assets',
      );
    }

    final swiftTests = _readText(
      'native/WizardChess/Tests/ChessCoreTests/ChessTests.swift',
    );
    if (swiftTests != null) {
      _check(
        swiftTests.contains('spec/chess_vectors.json'),
        'ChessTests.swift must load spec/chess_vectors.json',
      );
    }

    _check(
      rawSpec?.trim() == chessVectorsJson.trim(),
      'test/support/chess_vectors_data.dart must match spec/chess_vectors.json byte-for-byte',
    );

    final dartRulesTest = _file('test/chess_rules_test.dart');
    if (dartRulesTest.existsSync()) {
      final rulesTestSrc = dartRulesTest.readAsStringSync();
      _check(
        rulesTestSrc.contains('chessVectorsJson'),
        'test/chess_rules_test.dart must execute shared chessVectorsJson vectors',
      );
    }
  }

  void _verifyKeysConstantsUsed() {
    final libFiles = <String, String>{
      for (final file in _filesWithExtensions('lib', const <String>{'.dart'}))
        _rel(file.path): file.readAsStringSync(),
    };
    final allSearchFiles = <String, String>{
      ...libFiles,
      for (final file in _filesWithExtensions('test', const <String>{'.dart'}))
        _rel(file.path): file.readAsStringSync(),
      for (final file in _filesWithExtensions(
        'integration_test',
        const <String>{'.dart'},
      ))
        _rel(file.path): file.readAsStringSync(),
    };
    final maskedSearch = <String, String>{
      for (final entry in allSearchFiles.entries)
        entry.key: maskDartCommentsAndStrings(entry.value),
    };

    final allMembers = <KeysClassMember>[];
    final sortedLibPaths = libFiles.keys.toList()..sort();
    for (final path in sortedLibPaths) {
      allMembers.addAll(extractKeysClassMembers(path, libFiles[path]!));
    }

    _check(
      allMembers.isNotEmpty,
      'Expected at least one static const field/getter in a *Keys class '
      'under lib/',
    );
    for (final member in allMembers) {
      _check(
        isKeysMemberReferenced(member, maskedSearch),
        'Unused static const/getter ${member.qualifiedName} declared in '
        '${member.filePath}',
      );
    }
  }

  void _verifyRuleTestsUiDecoupled() {
    final ruleTests = _filesWithExtensions('test', const <String>{
      '.dart',
    }).where((f) => _basename(f.path).endsWith('_rules_test.dart')).toList();
    _check(
      ruleTests.isNotEmpty,
      'Expected at least one test/*_rules_test.dart file',
    );
    for (final file in ruleTests) {
      final rel = _rel(file.path);
      final forbidden = findForbiddenRuleTestUiImports(file.readAsStringSync());
      for (final pkg in forbiddenRuleTestUiPackages) {
        _check(!forbidden.contains(pkg), '$rel must not import $pkg');
      }
    }
  }

  void _verifyZeroDraftComments() {
    for (final dirName in const <String>[
      'lib',
      'test',
      'integration_test',
      'tool',
    ]) {
      final files = _nonHiddenFiles(dirName);
      _check(
        files.isNotEmpty,
        'Expected non-empty source directory "$dirName"',
      );
      for (final file in files) {
        final rel = _rel(file.path);
        final hits = findDraftComments(file.readAsStringSync());
        _check(
          hits.isEmpty,
          '$rel must not contain draft/scratchpad comments '
          '(found: ${hits.join('; ')})',
        );
      }
    }
  }

  void _verifyConditionCProseAndDocBudget() {
    final readmeFile = _file('README.md');
    _check(readmeFile.existsSync(), 'Missing root README.md');
    if (readmeFile.existsSync()) {
      final len = readmeFile.lengthSync();
      _check(
        isValidConditionCReadmeLength(len),
        'README.md must be 1..$maxConditionCReadmeBytes bytes under '
        'Condition C budget (found $len bytes)',
      );
    }

    final pubspec = _readText('pubspec.yaml');
    if (pubspec != null) {
      final commentLines = findYamlCommentLines(pubspec);
      _check(
        commentLines.isEmpty,
        'pubspec.yaml must have 0 # comment lines (found lines: $commentLines)',
      );
    }

    final analysisOptions = _readText('analysis_options.yaml');
    if (analysisOptions != null) {
      final commentLines = findYamlCommentLines(analysisOptions);
      _check(
        commentLines.isEmpty,
        'analysis_options.yaml must have 0 # comment lines '
        '(found lines: $commentLines)',
      );
      for (final rule in const <String>[
        'directives_ordering',
        'unnecessary_lambdas',
        'use_super_parameters',
      ]) {
        _check(
          RegExp(
            '^\\s*-\\s*$rule\\s*\$',
            multiLine: true,
          ).hasMatch(analysisOptions),
          'analysis_options.yaml must enable linter rule "$rule"',
        );
      }
    }

    final webIndex = _readText('web/index.html');
    if (webIndex != null) {
      final htmlComments = countHtmlComments(webIndex);
      _check(
        htmlComments == 0,
        'web/index.html must have 0 <!-- HTML comments (found $htmlComments)',
      );
    }

    final visitedPaths = <String>[];
    _collectRepoRelativePaths(root, visitedPaths);
    final scan = classifyUnapprovedDocPaths(visitedPaths);
    _check(
      scan.agentsMd.isEmpty,
      'Repository must contain 0 AGENTS.md files (found: ${scan.agentsMd})',
    );
    _check(
      scan.claudeMd.isEmpty,
      'Repository must contain 0 CLAUDE.md files (found: ${scan.claudeMd})',
    );
    _check(
      scan.cursorRules.isEmpty,
      'Repository must contain 0 .cursorrules paths '
      '(found: ${scan.cursorRules})',
    );
    _check(
      scan.cursorPaths.isEmpty,
      'Repository must contain 0 .cursor paths (found: ${scan.cursorPaths})',
    );
    _check(
      scan.agentsSkills.isEmpty,
      'Repository must contain 0 .agents/skills paths '
      '(found: ${scan.agentsSkills})',
    );
  }

  List<File> _nonHiddenFiles(String relativeDir) {
    final dir = _dir(relativeDir);
    if (!dir.existsSync()) {
      errors.add('Missing required directory: $relativeDir');
      return const <File>[];
    }
    final files = <File>[];
    for (final entity in dir.listSync(recursive: true)) {
      if (entity is File && !_basename(entity.path).startsWith('.')) {
        files.add(entity);
      }
    }
    files.sort((a, b) => a.path.compareTo(b.path));
    return files;
  }

  void _collectRepoRelativePaths(Directory current, List<String> out) {
    const skippedDirs = <String>{
      '.git',
      '.dart_tool',
      'build',
      '.build',
      '.gradle',
      'Pods',
      '.symlinks',
      '.plugin_symlinks',
    };
    final entries = current.listSync(followLinks: false)
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final entity in entries) {
      final name = _basename(entity.path);
      if (entity is Directory) {
        if (skippedDirs.contains(name)) continue;
        out.add(_rel(entity.path));
        _collectRepoRelativePaths(entity, out);
      } else if (entity is File) {
        out.add(_rel(entity.path));
      }
    }
  }

  static String? _extractBracedBody(String source, RegExp header) {
    final match = header.firstMatch(source);
    if (match == null) return null;
    final openBrace = match.end - 1;
    var depth = 1;
    var i = openBrace + 1;
    while (i < source.length && depth > 0) {
      final ch = source[i];
      if (ch == '{') {
        depth++;
      } else if (ch == '}') {
        depth--;
        if (depth == 0) {
          return source.substring(openBrace + 1, i);
        }
      }
      i++;
    }
    return null;
  }

  static bool _mapsEqual(Map<String, int> a, Map<String, int> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  static String? _findDelimiterImbalance(String source) {
    final stack = <({String char, int line})>[];
    var line = 1;
    var i = 0;

    while (i < source.length) {
      final ch = source[i];
      if (ch == '\n') {
        line++;
        i++;
        continue;
      }
      if (ch == '/' && i + 1 < source.length && source[i + 1] == '/') {
        i += 2;
        while (i < source.length && source[i] != '\n') {
          i++;
        }
        continue;
      }
      if (ch == '/' && i + 1 < source.length && source[i + 1] == '*') {
        i += 2;
        var blockDepth = 1;
        while (i < source.length && blockDepth > 0) {
          if (source[i] == '\n') {
            line++;
            i++;
          } else if (source[i] == '/' &&
              i + 1 < source.length &&
              source[i + 1] == '*') {
            blockDepth++;
            i += 2;
          } else if (source[i] == '*' &&
              i + 1 < source.length &&
              source[i + 1] == '/') {
            blockDepth--;
            i += 2;
          } else {
            i++;
          }
        }
        if (blockDepth > 0) return 'unclosed block comment';
        continue;
      }
      if (source.startsWith('"""', i)) {
        i += 3;
        while (i < source.length && !source.startsWith('"""', i)) {
          if (source[i] == '\n') line++;
          if (source[i] == r'\' && i + 1 < source.length) {
            i += 2;
          } else {
            i++;
          }
        }
        if (i >= source.length) return 'unclosed multiline string';
        i += 3;
        continue;
      }
      if (ch == '"') {
        i++;
        while (i < source.length && source[i] != '"') {
          if (source[i] == '\n') {
            return 'unclosed string literal at line $line';
          }
          if (source[i] == r'\' && i + 1 < source.length) {
            i += 2;
          } else {
            i++;
          }
        }
        if (i >= source.length) return 'unclosed string literal';
        i++;
        continue;
      }
      if (ch == '{' || ch == '(' || ch == '[') {
        stack.add((char: ch, line: line));
      } else if (ch == '}' || ch == ')' || ch == ']') {
        if (stack.isEmpty) {
          return 'unexpected "$ch" at line $line';
        }
        final top = stack.removeLast();
        final expected = switch (top.char) {
          '{' => '}',
          '(' => ')',
          '[' => ']',
          _ => '',
        };
        if (ch != expected) {
          return 'mismatched "$ch" at line $line '
              '(opened "${top.char}" at line ${top.line})';
        }
      }
      i++;
    }

    if (stack.isNotEmpty) {
      final top = stack.last;
      return 'unclosed "${top.char}" opened at line ${top.line}';
    }
    return null;
  }
}
