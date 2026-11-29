import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';

/// Represents a surgical source text replacement at `[offset, offset + length)`.
class TextEdit {
  final int offset;
  final int length;
  final String replacement;

  const TextEdit(this.offset, this.length, this.replacement);
}

/// Applies non-overlapping [edits] to [source] in reverse offset order.
String applyTextEdits(String source, List<TextEdit> edits) {
  if (edits.isEmpty) return source;
  final sorted = List<TextEdit>.from(edits)
    ..sort((a, b) => b.offset.compareTo(a.offset));
  var result = source;
  var prevStart = result.length + 1;
  for (final edit in sorted) {
    if (edit.offset + edit.length > prevStart) {
      // Skip overlapping edit to keep source well-formed.
      continue;
    }
    result = result.replaceRange(
      edit.offset,
      edit.offset + edit.length,
      edit.replacement,
    );
    prevStart = edit.offset;
  }
  return result;
}

/// Returns the declared name of an [EnumDeclaration] across analyzer 6..14.
String enumDeclarationName(EnumDeclaration decl) {
  final dynamic d = decl;
  try {
    final dynamic namePart = d.namePart;
    if (namePart != null) {
      return (namePart.typeName as Token).lexeme;
    }
  } catch (_) {}
  return (d.name as Token).lexeme;
}

/// Returns the name token of an [EnumDeclaration] across analyzer 6..14.
Token enumDeclarationNameToken(EnumDeclaration decl) {
  final dynamic d = decl;
  try {
    final dynamic namePart = d.namePart;
    if (namePart != null) {
      return namePart.typeName as Token;
    }
  } catch (_) {}
  return d.name as Token;
}

/// Returns the constant declarations of an [EnumDeclaration] across analyzer 6..14.
List<EnumConstantDeclaration> enumDeclarationConstants(EnumDeclaration decl) {
  final dynamic d = decl;
  try {
    final dynamic body = d.body;
    if (body != null) {
      return List<EnumConstantDeclaration>.from(body.constants as Iterable);
    }
  } catch (_) {}
  return List<EnumConstantDeclaration>.from(d.constants as Iterable);
}

/// Returns the class members declared in an [EnumDeclaration] across analyzer 6..14.
List<ClassMember> enumDeclarationMembers(EnumDeclaration decl) {
  final dynamic d = decl;
  try {
    final dynamic body = d.body;
    if (body != null) {
      return List<ClassMember>.from(body.members as Iterable);
    }
  } catch (_) {}
  return List<ClassMember>.from(d.members as Iterable);
}

/// Returns the opening `{` token of an [EnumDeclaration] body across analyzer 6..14.
Token enumDeclarationLeftBracket(EnumDeclaration decl) {
  final dynamic d = decl;
  try {
    final dynamic body = d.body;
    if (body != null) {
      return body.leftBracket as Token;
    }
  } catch (_) {}
  return d.leftBracket as Token;
}

/// Returns the closing `}` token of an [EnumDeclaration] body across analyzer 6..14.
Token enumDeclarationRightBracket(EnumDeclaration decl) {
  final dynamic d = decl;
  try {
    final dynamic body = d.body;
    if (body != null) {
      return body.rightBracket as Token;
    }
  } catch (_) {}
  return d.rightBracket as Token;
}

/// Returns the semicolon token after enum constants, if any, across analyzer 6..14.
Token? enumDeclarationSemicolon(EnumDeclaration decl) {
  final dynamic d = decl;
  try {
    final dynamic body = d.body;
    if (body != null) {
      return body.semicolon as Token?;
    }
  } catch (_) {}
  return d.semicolon as Token?;
}

/// Returns the name string of an [Element] or legacy element across analyzer 6..14.
String? elementNameCompat(dynamic element) {
  if (element == null) return null;
  try {
    final dynamic n = element.name;
    if (n is String) return n;
  } catch (_) {}
  try {
    final dynamic dn = element.displayName;
    if (dn is String) return dn;
  } catch (_) {}
  return null;
}

/// Reads metadata annotations of an element across analyzer 6..14.
Iterable<dynamic> elementMetadataCompat(dynamic element) {
  if (element == null) return const [];
  final dynamic meta = element.metadata;
  if (meta is Iterable) return meta;
  if (meta != null) {
    try {
      return meta.annotations as Iterable;
    } catch (_) {}
  }
  return const [];
}

/// Finds the [EnumDeclaration] in [unit] matching [name], or `null`.
EnumDeclaration? findEnumDeclaration(CompilationUnit unit, String name) {
  for (final decl in unit.declarations) {
    if (decl is EnumDeclaration && enumDeclarationName(decl) == name) {
      return decl;
    }
  }
  return null;
}

/// Extracts `(name, expression)` from a named argument AST node across analyzer 6..14.
///
/// Analyzer <= 11 uses `NamedExpression` (`arg.name.label.name`, `arg.expression`),
/// whereas analyzer >= 12 uses `NamedArgument` (`arg.name.lexeme`, `arg.argumentExpression`).
({String name, Expression expression})? namedArgumentParts(dynamic arg) {
  if (arg == null) return null;
  try {
    final dynamic expr = arg.argumentExpression;
    final dynamic nameTok = arg.name;
    if (expr is Expression && nameTok is Token) {
      return (name: nameTok.lexeme, expression: expr);
    }
  } catch (_) {}
  try {
    final dynamic expr = arg.expression;
    final dynamic nameNode = arg.name;
    if (expr is Expression && nameNode != null) {
      return (name: (nameNode.label.name as String), expression: expr);
    }
  } catch (_) {}
  return null;
}

/// Returns the identifier [Token] of a [NamedType] across analyzer 6..14.
Token? namedTypeTokenCompat(NamedType node) {
  final dynamic n = node;
  try {
    final dynamic tok = n.name;
    if (tok is Token) return tok;
  } catch (_) {}
  try {
    final dynamic tok = n.name2;
    if (tok is Token) return tok;
  } catch (_) {}
  return null;
}
