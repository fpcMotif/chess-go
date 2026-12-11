const int maxConditionCReadmeBytes = 120;

const List<String> forbiddenRuleTestUiPackages = <String>[
  'package:flutter/material.dart',
  'package:flutter/widgets.dart',
];

final RegExp _leadingMonologuePattern = RegExp(
  r'^\s*(?:Wait|Actually|scratch|false\s+start)\b',
);

final RegExp _todoFixmePattern = RegExp(
  r'\b(?:TODO|FIXME)\b',
  caseSensitive: false,
);

final class DartLineComment {
  const DartLineComment({
    required this.line,
    required this.raw,
    required this.body,
  });

  final int line;
  final String raw;
  final String body;
}

final class KeysClassMember {
  const KeysClassMember({
    required this.filePath,
    required this.className,
    required this.identifier,
    required this.classBodyStart,
    required this.classBodyEnd,
    required this.declStart,
    required this.declEnd,
  });

  final String filePath;
  final String className;
  final String identifier;
  final int classBodyStart;
  final int classBodyEnd;
  final int declStart;
  final int declEnd;

  String get qualifiedName => '$className.$identifier';
}

final class UnapprovedDocScan {
  const UnapprovedDocScan({
    required this.agentsMd,
    required this.claudeMd,
    required this.cursorRules,
    required this.cursorPaths,
    required this.agentsSkills,
  });

  final List<String> agentsMd;
  final List<String> claudeMd;
  final List<String> cursorRules;
  final List<String> cursorPaths;
  final List<String> agentsSkills;

  bool get isClean =>
      agentsMd.isEmpty &&
      claudeMd.isEmpty &&
      cursorRules.isEmpty &&
      cursorPaths.isEmpty &&
      agentsSkills.isEmpty;
}

List<DartLineComment> extractDartLineComments(String source) {
  final comments = <DartLineComment>[];
  _lexDart(source, maskStringLiterals: true, commentsOut: comments);
  return comments;
}

String stripDartComments(String source) =>
    _lexDart(source, maskStringLiterals: false);

String maskDartCommentsAndStrings(String source) =>
    _lexDart(source, maskStringLiterals: true);

List<String> findDraftComments(String source) {
  final hits = <String>[];
  for (final comment in extractDartLineComments(source)) {
    if (_leadingMonologuePattern.hasMatch(comment.body) ||
        _todoFixmePattern.hasMatch(comment.body)) {
      hits.add('line ${comment.line}: ${comment.raw.trim()}');
    }
  }
  return hits;
}

List<String> findForbiddenRuleTestUiImports(String dartSource) {
  final stripped = stripDartComments(dartSource);
  return <String>[
    for (final pkg in forbiddenRuleTestUiPackages)
      if (stripped.contains(pkg)) pkg,
  ];
}

List<KeysClassMember> extractKeysClassMembers(
  String filePath,
  String dartSource,
) {
  final masked = maskDartCommentsAndStrings(dartSource);
  final members = <KeysClassMember>[];
  final classHeader = RegExp(
    r'\bclass\s+([A-Za-z_$][A-Za-z0-9_$]*Keys)\b[^{;]*\{',
  );

  for (final match in classHeader.allMatches(masked)) {
    final className = match.group(1)!;
    final openBrace = match.end - 1;
    final closeBrace = _findMatchingCloseBrace(masked, openBrace);
    if (closeBrace == null) continue;
    final bodyStart = openBrace + 1;
    final bodyEnd = closeBrace;

    for (final (mStart, mEnd) in _splitClassMembers(
      masked,
      bodyStart,
      bodyEnd,
    )) {
      final rawMember = masked.substring(mStart, mEnd);
      final leadOffset = _skipLeadingTriviaAndAnnotations(rawMember);
      final stmtStart = mStart + leadOffset;
      final stmt = masked.substring(stmtStart, mEnd);

      final staticConstMatch = RegExp(r'^static\s+const\b').firstMatch(stmt);
      if (staticConstMatch != null) {
        final afterKeywords = stmtStart + staticConstMatch.end;
        final declEndLimit = stmt.endsWith(';') ? mEnd - 1 : mEnd;
        for (final (dStart, dEnd) in _splitVariableDeclarators(
          masked,
          afterKeywords,
          declEndLimit,
        )) {
          final ident = _extractDeclaratorIdentifier(
            masked.substring(dStart, dEnd),
          );
          if (ident != null) {
            members.add(
              KeysClassMember(
                filePath: filePath,
                className: className,
                identifier: ident,
                classBodyStart: bodyStart,
                classBodyEnd: bodyEnd,
                declStart: dStart,
                declEnd: dEnd,
              ),
            );
          }
        }
        continue;
      }

      final bodyOpener = _firstTopLevelGetterBodyIndex(stmt);
      if (bodyOpener != null) {
        final header = stmt.substring(0, bodyOpener);
        final getterMatch = RegExp(
          r'^static\b[\s\S]*?\bget\s+([A-Za-z_$][A-Za-z0-9_$]*)\s*$',
        ).firstMatch(header);
        if (getterMatch != null) {
          members.add(
            KeysClassMember(
              filePath: filePath,
              className: className,
              identifier: getterMatch.group(1)!,
              classBodyStart: bodyStart,
              classBodyEnd: bodyEnd,
              declStart: stmtStart,
              declEnd: mEnd,
            ),
          );
        }
      }
    }
  }

  return members;
}

bool isKeysMemberReferenced(
  KeysClassMember member,
  Map<String, String> maskedSearchFiles,
) {
  final qualified = RegExp(
    '\\b${RegExp.escape(member.className)}'
    '\\s*\\.\\s*'
    '${RegExp.escape(member.identifier)}\\b',
  );
  final unqualifiedInClass = RegExp(
    '\\b${RegExp.escape(member.identifier)}\\b',
  );

  for (final entry in maskedSearchFiles.entries) {
    final path = entry.key;
    final masked = entry.value;
    if (path != member.filePath) {
      if (qualified.hasMatch(masked)) return true;
      continue;
    }

    final beforeClass = masked.substring(0, member.classBodyStart);
    final afterClass = masked.substring(member.classBodyEnd);
    if (qualified.hasMatch(beforeClass) || qualified.hasMatch(afterClass)) {
      return true;
    }

    final inClassBefore = masked.substring(
      member.classBodyStart,
      member.declStart,
    );
    final inClassAfter = masked.substring(member.declEnd, member.classBodyEnd);
    if (unqualifiedInClass.hasMatch(inClassBefore) ||
        unqualifiedInClass.hasMatch(inClassAfter)) {
      return true;
    }
  }
  return false;
}

List<KeysClassMember> findUnusedKeysMembers({
  required Map<String, String> libFiles,
  required Map<String, String> allSearchFiles,
}) {
  final maskedSearch = <String, String>{
    for (final entry in allSearchFiles.entries)
      entry.key: maskDartCommentsAndStrings(entry.value),
  };
  final unused = <KeysClassMember>[];
  final sortedPaths = libFiles.keys.toList()..sort();
  for (final path in sortedPaths) {
    final members = extractKeysClassMembers(path, libFiles[path]!);
    for (final member in members) {
      if (!isKeysMemberReferenced(member, maskedSearch)) {
        unused.add(member);
      }
    }
  }
  return unused;
}

List<int> findYamlCommentLines(String yamlSource) {
  final lines = yamlSource.split('\n');
  final commentLines = <int>[];
  for (var idx = 0; idx < lines.length; idx++) {
    final line = lines[idx];
    var inSingle = false;
    var inDouble = false;
    var j = 0;
    while (j < line.length) {
      final ch = line[j];
      if (inSingle) {
        if (ch == "'" && j + 1 < line.length && line[j + 1] == "'") {
          j += 2;
          continue;
        }
        if (ch == "'") {
          inSingle = false;
        }
        j++;
        continue;
      }
      if (inDouble) {
        if (ch == r'\' && j + 1 < line.length) {
          j += 2;
          continue;
        }
        if (ch == '"') {
          inDouble = false;
        }
        j++;
        continue;
      }
      if (ch == "'") {
        inSingle = true;
        j++;
        continue;
      }
      if (ch == '"') {
        inDouble = true;
        j++;
        continue;
      }
      if (ch == '#' && (j == 0 || line[j - 1] == ' ' || line[j - 1] == '\t')) {
        commentLines.add(idx + 1);
        break;
      }
      j++;
    }
  }
  return commentLines;
}

int countHtmlComments(String htmlSource) =>
    '<!--'.allMatches(htmlSource).length;

bool isValidConditionCReadmeLength(int byteLength) =>
    byteLength > 0 && byteLength <= maxConditionCReadmeBytes;

UnapprovedDocScan classifyUnapprovedDocPaths(Iterable<String> relativePaths) {
  final agentsMd = <String>{};
  final claudeMd = <String>{};
  final cursorRules = <String>{};
  final cursorPaths = <String>{};
  final agentsSkills = <String>{};

  for (final raw in relativePaths) {
    final normalized = raw.replaceAll(r'\', '/');
    final trimmed = normalized.endsWith('/')
        ? normalized.substring(0, normalized.length - 1)
        : normalized;
    if (trimmed.isEmpty) continue;
    final segments = trimmed.split('/');
    final base = segments.last;
    final lowerBase = base.toLowerCase();

    if (lowerBase == 'agents.md') {
      agentsMd.add(trimmed);
    }
    if (lowerBase == 'claude.md') {
      claudeMd.add(trimmed);
    }
    if (segments.contains('.cursorrules')) {
      cursorRules.add(trimmed);
    }
    if (segments.any(
      (s) => s == '.cursor' || (s.startsWith('.cursor') && s != '.cursorrules'),
    )) {
      cursorPaths.add(trimmed);
    }
    for (var i = 0; i + 1 < segments.length; i++) {
      if (segments[i] == '.agents' && segments[i + 1] == 'skills') {
        agentsSkills.add(trimmed);
        break;
      }
    }
  }

  return UnapprovedDocScan(
    agentsMd: agentsMd.toList()..sort(),
    claudeMd: claudeMd.toList()..sort(),
    cursorRules: cursorRules.toList()..sort(),
    cursorPaths: cursorPaths.toList()..sort(),
    agentsSkills: agentsSkills.toList()..sort(),
  );
}

bool _isIdentStart(int code) =>
    (code >= 65 && code <= 90) ||
    (code >= 97 && code <= 122) ||
    code == 95 ||
    code == 36;

bool _isIdentChar(int code) =>
    _isIdentStart(code) || (code >= 48 && code <= 57);

final class _DartLexerState {
  _DartLexerState(
    this.source, {
    required this.maskStringLiterals,
    required this.commentsOut,
  });

  final String source;
  final bool maskStringLiterals;
  final List<DartLineComment>? commentsOut;
  final StringBuffer out = StringBuffer();
  int index = 0;
  int line = 1;

  void emitMaskChar(String ch) {
    if (ch == '\n') {
      line++;
      out.write('\n');
    } else {
      out.write(' ');
    }
  }

  void emitStringChar(String ch) {
    if (ch == '\n') {
      line++;
      out.write('\n');
    } else {
      out.write(maskStringLiterals ? ' ' : ch);
    }
  }

  void lexCode({required bool stopAtCloseBrace}) {
    var braceDepth = stopAtCloseBrace ? 1 : 0;
    while (index < source.length) {
      final ch = source[index];
      if (ch == '\n') {
        line++;
        out.write('\n');
        index++;
        continue;
      }
      if (ch == '/' && index + 1 < source.length && source[index + 1] == '/') {
        final start = index;
        var bodyStart = index + 2;
        while (bodyStart < source.length && source[bodyStart] == '/') {
          bodyStart++;
        }
        var end = bodyStart;
        while (end < source.length && source[end] != '\n') {
          end++;
        }
        commentsOut?.add(
          DartLineComment(
            line: line,
            raw: source.substring(start, end),
            body: source.substring(bodyStart, end),
          ),
        );
        for (var k = start; k < end; k++) {
          out.write(' ');
        }
        index = end;
        continue;
      }
      if (ch == '/' && index + 1 < source.length && source[index + 1] == '*') {
        out.write('  ');
        index += 2;
        while (index < source.length) {
          if (source[index] == '*' &&
              index + 1 < source.length &&
              source[index + 1] == '/') {
            out.write('  ');
            index += 2;
            break;
          }
          emitMaskChar(source[index]);
          index++;
        }
        continue;
      }
      if (ch == 'r' &&
          (index == 0 || !_isIdentChar(source.codeUnitAt(index - 1))) &&
          index + 1 < source.length &&
          (source[index + 1] == "'" || source[index + 1] == '"')) {
        _lexRawString();
        continue;
      }
      if (ch == "'" || ch == '"') {
        _lexNormalString();
        continue;
      }
      if (stopAtCloseBrace) {
        if (ch == '{') {
          braceDepth++;
          out.write(ch);
          index++;
          continue;
        }
        if (ch == '}') {
          braceDepth--;
          if (braceDepth == 0) {
            return;
          }
          out.write(ch);
          index++;
          continue;
        }
      }
      out.write(ch);
      index++;
    }
  }

  void _lexRawString() {
    final q = source[index + 1];
    final triple = '$q$q$q';
    if (source.startsWith(triple, index + 1)) {
      for (var k = 0; k < 4; k++) {
        emitStringChar(source[index + k]);
      }
      index += 4;
      while (index < source.length && !source.startsWith(triple, index)) {
        emitStringChar(source[index]);
        index++;
      }
      if (source.startsWith(triple, index)) {
        for (var k = 0; k < 3; k++) {
          emitStringChar(q);
        }
        index += 3;
      }
      return;
    }

    emitStringChar('r');
    emitStringChar(q);
    index += 2;
    while (index < source.length &&
        source[index] != q &&
        source[index] != '\n') {
      emitStringChar(source[index]);
      index++;
    }
    if (index < source.length && source[index] == q) {
      emitStringChar(q);
      index++;
    }
  }

  void _lexNormalString() {
    final q = source[index];
    final triple = '$q$q$q';
    final isTriple = source.startsWith(triple, index);
    final delimLen = isTriple ? 3 : 1;
    for (var k = 0; k < delimLen; k++) {
      emitStringChar(q);
    }
    index += delimLen;

    while (index < source.length) {
      if (isTriple) {
        if (source.startsWith(triple, index)) {
          for (var k = 0; k < 3; k++) {
            emitStringChar(q);
          }
          index += 3;
          return;
        }
      } else {
        if (source[index] == q) {
          emitStringChar(q);
          index++;
          return;
        }
        if (source[index] == '\n') {
          return;
        }
      }

      if (source[index] == r'\' && index + 1 < source.length) {
        emitStringChar(source[index]);
        emitStringChar(source[index + 1]);
        index += 2;
        continue;
      }

      if (source[index] == r'$' && index + 1 < source.length) {
        final next = source[index + 1];
        if (next == '{') {
          emitStringChar(r'$');
          emitStringChar('{');
          index += 2;
          lexCode(stopAtCloseBrace: true);
          if (index < source.length && source[index] == '}') {
            emitStringChar('}');
            index++;
          }
          continue;
        }
        if (_isIdentStart(source.codeUnitAt(index + 1))) {
          emitStringChar(r'$');
          index++;
          while (index < source.length &&
              _isIdentChar(source.codeUnitAt(index))) {
            out.write(source[index]);
            index++;
          }
          continue;
        }
      }

      emitStringChar(source[index]);
      index++;
    }
  }
}

String _lexDart(
  String source, {
  required bool maskStringLiterals,
  List<DartLineComment>? commentsOut,
}) {
  final lexer = _DartLexerState(
    source,
    maskStringLiterals: maskStringLiterals,
    commentsOut: commentsOut,
  )..lexCode(stopAtCloseBrace: false);
  return lexer.out.toString();
}

int? _findMatchingCloseBrace(String masked, int openBrace) {
  var depth = 1;
  var i = openBrace + 1;
  while (i < masked.length) {
    final ch = masked[i];
    if (ch == '{') {
      depth++;
    } else if (ch == '}') {
      depth--;
      if (depth == 0) return i;
    }
    i++;
  }
  return null;
}

List<(int, int)> _splitClassMembers(String masked, int start, int end) {
  final spans = <(int, int)>[];
  var memberStart = start;
  var braceDepth = 0;
  var parenDepth = 0;
  var bracketDepth = 0;

  for (var i = start; i < end; i++) {
    final ch = masked[i];
    if (ch == '(') {
      parenDepth++;
    } else if (ch == ')' && parenDepth > 0) {
      parenDepth--;
    } else if (ch == '[') {
      bracketDepth++;
    } else if (ch == ']' && bracketDepth > 0) {
      bracketDepth--;
    } else if (ch == '{') {
      braceDepth++;
    } else if (ch == '}' && braceDepth > 0) {
      braceDepth--;
      if (braceDepth == 0 && parenDepth == 0 && bracketDepth == 0) {
        spans.add((memberStart, i + 1));
        memberStart = i + 1;
      }
    } else if (ch == ';' &&
        braceDepth == 0 &&
        parenDepth == 0 &&
        bracketDepth == 0) {
      spans.add((memberStart, i + 1));
      memberStart = i + 1;
    }
  }
  return spans;
}

int _skipLeadingTriviaAndAnnotations(String member) {
  var i = 0;
  while (i < member.length) {
    while (i < member.length && member.codeUnitAt(i) <= 32) {
      i++;
    }
    if (i >= member.length || member[i] != '@') break;
    i++;
    while (i < member.length &&
        (_isIdentChar(member.codeUnitAt(i)) || member[i] == '.')) {
      i++;
    }
    if (i < member.length && member[i] == '<') {
      i = _skipBalanced(member, i, '<', '>');
    }
    if (i < member.length && member[i] == '(') {
      i = _skipBalanced(member, i, '(', ')');
    }
  }
  return i;
}

int _skipBalanced(String s, int openIdx, String open, String close) {
  var depth = 0;
  var i = openIdx;
  while (i < s.length) {
    if (s[i] == open) {
      depth++;
    } else if (s[i] == close) {
      depth--;
      if (depth == 0) return i + 1;
    }
    i++;
  }
  return s.length;
}

List<(int, int)> _splitVariableDeclarators(String masked, int start, int end) {
  final spans = <(int, int)>[];
  var declStart = start;
  var parenDepth = 0;
  var braceDepth = 0;
  var bracketDepth = 0;
  var angleDepth = 0;
  var seenEquals = false;

  for (var i = start; i < end; i++) {
    final ch = masked[i];
    if (ch == '(') {
      parenDepth++;
    } else if (ch == ')' && parenDepth > 0) {
      parenDepth--;
    } else if (ch == '{') {
      braceDepth++;
    } else if (ch == '}' && braceDepth > 0) {
      braceDepth--;
    } else if (ch == '[') {
      bracketDepth++;
    } else if (ch == ']' && bracketDepth > 0) {
      bracketDepth--;
    } else if (!seenEquals && ch == '<') {
      angleDepth++;
    } else if (!seenEquals && ch == '>' && angleDepth > 0) {
      angleDepth--;
    } else if (ch == '=' &&
        parenDepth == 0 &&
        braceDepth == 0 &&
        bracketDepth == 0 &&
        angleDepth == 0) {
      seenEquals = true;
    } else if (ch == ',' &&
        parenDepth == 0 &&
        braceDepth == 0 &&
        bracketDepth == 0 &&
        angleDepth == 0) {
      spans.add((declStart, i));
      declStart = i + 1;
    }
  }
  if (declStart < end) {
    spans.add((declStart, end));
  }
  return spans;
}

String? _extractDeclaratorIdentifier(String declarator) {
  final eq = declarator.indexOf('=');
  final lhs = eq >= 0 ? declarator.substring(0, eq) : declarator;
  final match = RegExp(r'([A-Za-z_$][A-Za-z0-9_$]*)\s*$').firstMatch(lhs);
  return match?.group(1);
}

int? _firstTopLevelGetterBodyIndex(String stmt) {
  var parenDepth = 0;
  var angleDepth = 0;
  for (var i = 0; i < stmt.length; i++) {
    final ch = stmt[i];
    if (ch == '(') {
      parenDepth++;
    } else if (ch == ')' && parenDepth > 0) {
      parenDepth--;
    } else if (ch == '<') {
      angleDepth++;
    } else if (ch == '>' && angleDepth > 0) {
      angleDepth--;
    } else if (parenDepth == 0 && angleDepth == 0) {
      if (ch == '{') return i;
      if (ch == '=' && i + 1 < stmt.length && stmt[i + 1] == '>') return i;
    }
  }
  return null;
}
