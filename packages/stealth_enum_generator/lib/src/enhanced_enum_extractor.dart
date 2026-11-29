import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:source_gen/source_gen.dart';
import 'package:stealth_enum_generator/src/ast_compat.dart';
import 'package:stealth_enum_generator/src/xor_obfuscator.dart';

/// Represents an extracted enhanced-enum `final` instance field and its
/// evaluated constant expressions per enum variant.
class ExtractedEnumField {
  final String name;
  final String typeSource;
  final Map<String, String> valueExprByConstant;
  final List<String> docCommentLines;

  const ExtractedEnumField({
    required this.name,
    required this.typeSource,
    required this.valueExprByConstant,
    required this.docCommentLines,
  });
}

/// Complete extracted enhanced-enum members ready to emit into the generated
/// extension type.
class EnhancedEnumMembers {
  final List<ExtractedEnumField> instanceFields;
  final List<String> staticFieldSources;
  final List<String> memberSources;
  final List<String> warnings;
  final bool usesXorDecoder;

  const EnhancedEnumMembers({
    required this.instanceFields,
    required this.staticFieldSources,
    required this.memberSources,
    required this.warnings,
    required this.usesXorDecoder,
  });

  static const empty = EnhancedEnumMembers(
    instanceFields: [],
    staticFieldSources: [],
    memberSources: [],
    warnings: [],
    usesXorDecoder: false,
  );
}

/// Extracts enhanced-enum fields, getters, methods, operators, and static
/// members from an annotated private enum so they can be synthesized onto the
/// generated extension type.
class EnhancedEnumExtractor {
  EnhancedEnumExtractor._();

  static const Set<String> _objectMemberNames = {
    'toString',
    'hashCode',
    '==',
    'runtimeType',
    'noSuchMethod',
  };

  /// Extracts enhanced members for [enumEl] given [sourceCode].
  static EnhancedEnumMembers extract({
    required EnumElement enumEl,
    required String sourceCode,
    required String sourceName,
    required String publicName,
    required List<FieldElement> constants,
    required Set<String> reservedNames,
    required bool obfuscateStringFields,
    String? keyOverride,
    int? seedOverride,
  }) {
    final parsed = parseString(
      content: sourceCode,
      throwIfDiagnostics: false,
    );
    final enumDecl = findEnumDeclaration(parsed.unit, sourceName);
    if (enumDecl == null) {
      return EnhancedEnumMembers.empty;
    }

    final astMembers = enumDeclarationMembers(enumDecl);
    if (astMembers.isEmpty) {
      return EnhancedEnumMembers.empty;
    }

    final warnings = <String>[];
    final instanceFields = <ExtractedEnumField>[];
    final staticFieldSources = <String>[];
    final memberSources = <String>[];
    var usesXorDecoder = false;

    // 1. Collect AST FieldDeclarations so we keep exact declared types & doc comments.
    final astFieldDeclsByName = <String, FieldDeclaration>{};
    for (final member in astMembers) {
      if (member is FieldDeclaration) {
        if (member.isStatic) {
          for (final v in member.fields.variables) {
            final varName = v.name.lexeme;
            if (reservedNames.contains(varName)) {
              throw InvalidGenerationSourceError(
                'Static field "$varName" in enum "$publicName" collides with a generated extension type member.',
                element: enumEl,
                todo: 'Rename "$varName" to avoid collision.',
              );
            }
          }
          final rewritten = _rewriteSourceSnippet(
            sourceCode: sourceCode,
            node: member,
            sourceName: sourceName,
            publicName: publicName,
            paramEnumNames: const {},
          );
          staticFieldSources.add(_reindentMember(rewritten));
        } else {
          for (final v in member.fields.variables) {
            astFieldDeclsByName[v.name.lexeme] = member;
          }
        }
      }
    }

    // 2. Evaluate instance final fields across all enum constants.
    final instanceFieldElements = enumEl.fields.where((f) {
      if (f.isEnumConstant || f.isStatic) return false;
      final n = elementNameCompat(f) ?? f.displayName;
      return astFieldDeclsByName.containsKey(n);
    }).toList();

    for (final fieldEl in instanceFieldElements) {
      final fieldName = elementNameCompat(fieldEl) ?? fieldEl.displayName;
      if (reservedNames.contains(fieldName)) {
        throw InvalidGenerationSourceError(
          'Instance field "$fieldName" in enum "$publicName" collides with a generated extension type member.',
          element: fieldEl,
          todo: 'Rename "$fieldName" to avoid collision.',
        );
      }

      final astField = astFieldDeclsByName[fieldName];
      final rawTypeSource =
          astField?.fields.type?.toSource() ?? fieldEl.type.getDisplayString();
      final typeSource = astField?.fields.type != null
          ? _rewriteSourceSnippet(
              sourceCode: sourceCode,
              node: astField!.fields.type!,
              sourceName: sourceName,
              publicName: publicName,
              paramEnumNames: const {},
            )
          : _rewriteIdentifierText(rawTypeSource, sourceName, publicName);

      final docComments = _extractDocLines(astField?.documentationComment);
      final valueMap = <String, String>{};

      for (final constEl in constants) {
        final constName = elementNameCompat(constEl) ?? constEl.displayName;
        final constObj = constEl.computeConstantValue();
        final fieldVal = constObj?.getField(fieldName);
        if (fieldVal == null) {
          throw InvalidGenerationSourceError(
            'Could not evaluate compile-time value of field "$fieldName" on '
            'constant "$constName" in enum "$publicName".',
            element: constEl,
          );
        }

        final serialized = _serializeDartObject(
          obj: fieldVal,
          sourceEnumEl: enumEl,
          sourceName: sourceName,
          publicName: publicName,
          domainSalt: '$publicName::$constName::field::$fieldName',
          obfuscateStringFields: obfuscateStringFields,
          keyOverride: keyOverride,
          seedOverride: seedOverride,
          errorElement: constEl,
          fieldName: fieldName,
        );
        if (serialized.usesXorDecoder) {
          usesXorDecoder = true;
        }
        valueMap[constName] = serialized.expression;
      }

      instanceFields.add(
        ExtractedEnumField(
          name: fieldName,
          typeSource: typeSource,
          valueExprByConstant: valueMap,
          docCommentLines: docComments,
        ),
      );
    }

    // 3. Extract custom getters, methods, operators, and factory constructors.
    for (final member in astMembers) {
      if (member is MethodDeclaration) {
        final memberName = member.name.lexeme;
        if (_objectMemberNames.contains(memberName)) {
          warnings.add(
            'stealth_enum: Enum "$publicName" defines "$memberName()", which '
            'cannot be declared on a Dart extension type and was omitted. '
            'Use .name (with generateName: true), .debugName, or a custom getter instead.',
          );
          continue;
        }
        if (reservedNames.contains(memberName)) {
          throw InvalidGenerationSourceError(
            'Member "$memberName" in enum "$publicName" collides with a generated extension type member.',
            element: enumEl,
            todo: 'Rename "$memberName" to avoid collision.',
          );
        }

        final paramEnumNames = _collectEnumTypedParams(
          member.parameters,
          sourceName,
        );
        final rewritten = _rewriteSourceSnippet(
          sourceCode: sourceCode,
          node: member,
          sourceName: sourceName,
          publicName: publicName,
          paramEnumNames: paramEnumNames,
        );
        memberSources.add(_reindentMember(rewritten));
      } else if (member is ConstructorDeclaration &&
          member.factoryKeyword != null) {
        // Non-generative factory constructors can be ported directly onto the extension type.
        final dynamic dynCtor = member;
        String? ctorName;
        try {
          ctorName = (dynCtor.name?.lexeme as String?);
        } catch (_) {}
        if (ctorName != null && reservedNames.contains(ctorName)) {
          throw InvalidGenerationSourceError(
            'Factory constructor "$ctorName" in enum "$publicName" collides with a generated extension type member.',
            element: enumEl,
            todo: 'Rename factory constructor "$ctorName".',
          );
        }
        final paramEnumNames = _collectEnumTypedParams(
          member.parameters,
          sourceName,
        );
        final rewritten = _rewriteSourceSnippet(
          sourceCode: sourceCode,
          node: member,
          sourceName: sourceName,
          publicName: publicName,
          paramEnumNames: paramEnumNames,
        );
        memberSources.add(_reindentMember(rewritten));
      }
    }

    return EnhancedEnumMembers(
      instanceFields: instanceFields,
      staticFieldSources: staticFieldSources,
      memberSources: memberSources,
      warnings: warnings,
      usesXorDecoder: usesXorDecoder,
    );
  }

  static Set<String> _collectEnumTypedParams(
    FormalParameterList? params,
    String sourceName,
  ) {
    if (params == null) return const {};
    final names = <String>{};
    for (final dynamic p in params.parameters) {
      dynamic actual = p;
      try {
        // Analyzer <= 13 wrapped defaults in DefaultFormalParameter.parameter.
        final inner = actual.parameter;
        if (inner != null) actual = inner;
      } catch (_) {}
      try {
        final dynamic type = actual.type;
        if (type is NamedType &&
            namedTypeTokenCompat(type)?.lexeme == sourceName) {
          final paramName = (actual.name?.lexeme as String?);
          if (paramName != null) names.add(paramName);
        }
      } catch (_) {}
    }
    return names;
  }

  static String _rewriteSourceSnippet({
    required String sourceCode,
    required AstNode node,
    required String sourceName,
    required String publicName,
    required Set<String> paramEnumNames,
  }) {
    final start = node.offset;
    final end = node.end;
    final snippet = sourceCode.substring(start, end);
    final visitor = _MemberRewriteVisitor(
      baseOffset: start,
      sourceName: sourceName,
      publicName: publicName,
      paramEnumNames: paramEnumNames,
    );
    node.accept(visitor);
    return applyTextEdits(snippet, visitor.edits);
  }

  static String _rewriteIdentifierText(
    String input,
    String sourceName,
    String publicName,
  ) {
    return input.replaceAllMapped(
      RegExp('\\b${RegExp.escape(sourceName)}\\b'),
      (_) => publicName,
    );
  }

  static List<String> _extractDocLines(Comment? comment) {
    if (comment == null) return const [];
    return comment.tokens.map((t) => t.lexeme).toList();
  }

  static String _reindentMember(String source) {
    final lines = source.split('\n');
    if (lines.isEmpty) return '';
    // Keep first line indented by 2 spaces and normalize common leading indent of subsequent lines.
    final nonEmptyTail =
        lines.skip(1).where((l) => l.trim().isNotEmpty).toList();
    var minIndent = 0;
    if (nonEmptyTail.isNotEmpty) {
      minIndent = nonEmptyTail
          .map((l) => l.length - l.trimLeft().length)
          .reduce((a, b) => a < b ? a : b);
    }
    final out = StringBuffer();
    out.writeln('  ${lines.first.trimLeft()}');
    for (var i = 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().isEmpty) {
        out.writeln();
      } else {
        final stripped = line.length >= minIndent
            ? line.substring(minIndent)
            : line.trimLeft();
        out.writeln('  $stripped');
      }
    }
    return out.toString().trimRight();
  }

  static _SerializedValue _serializeDartObject({
    required DartObject obj,
    required EnumElement sourceEnumEl,
    required String sourceName,
    required String publicName,
    required String domainSalt,
    required bool obfuscateStringFields,
    required String? keyOverride,
    required int? seedOverride,
    required Element errorElement,
    required String fieldName,
    bool insideCollection = false,
  }) {
    if (obj.isNull) {
      return const _SerializedValue('null');
    }

    final boolVal = obj.toBoolValue();
    if (boolVal != null) {
      return _SerializedValue(boolVal ? 'true' : 'false');
    }

    final intVal = obj.toIntValue();
    if (intVal != null) {
      return _SerializedValue('$intVal');
    }

    final doubleVal = obj.toDoubleValue();
    if (doubleVal != null) {
      if (doubleVal.isNaN) return const _SerializedValue('double.nan');
      if (doubleVal.isInfinite) {
        return _SerializedValue(
          doubleVal.isNegative ? 'double.negativeInfinity' : 'double.infinity',
        );
      }
      if (doubleVal == 0.0 && doubleVal.isNegative) {
        return const _SerializedValue('-0.0');
      }
      return _SerializedValue('$doubleVal');
    }

    final strVal = obj.toStringValue();
    if (strVal != null) {
      if (obfuscateStringFields) {
        final encoded = StealthXorObfuscator.encode(
          strVal,
          domainSalt,
          keyOverride: keyOverride,
          seedOverride: seedOverride,
        );
        return _SerializedValue(
          encoded.toDartExpression(),
          usesXorDecoder: encoded.encodedUnits.isNotEmpty,
        );
      }
      return _SerializedValue(_escapeDartString(strVal));
    }

    final listVal = obj.toListValue();
    if (listVal != null) {
      var anyXor = false;
      final itemExprs = <String>[];
      for (var i = 0; i < listVal.length; i++) {
        final item = _serializeDartObject(
          obj: listVal[i],
          sourceEnumEl: sourceEnumEl,
          sourceName: sourceName,
          publicName: publicName,
          domainSalt: '$domainSalt[$i]',
          obfuscateStringFields: obfuscateStringFields,
          keyOverride: keyOverride,
          seedOverride: seedOverride,
          errorElement: errorElement,
          fieldName: fieldName,
          insideCollection: true,
        );
        if (item.usesXorDecoder) anyXor = true;
        itemExprs.add(item.expression);
      }
      final prefix = anyXor ? '' : (insideCollection ? '' : 'const ');
      return _SerializedValue(
        '$prefix[${itemExprs.join(', ')}]',
        usesXorDecoder: anyXor,
      );
    }

    final setVal = obj.toSetValue();
    if (setVal != null) {
      var anyXor = false;
      final itemExprs = <String>[];
      var i = 0;
      for (final el in setVal) {
        final item = _serializeDartObject(
          obj: el,
          sourceEnumEl: sourceEnumEl,
          sourceName: sourceName,
          publicName: publicName,
          domainSalt: '$domainSalt{$i}',
          obfuscateStringFields: obfuscateStringFields,
          keyOverride: keyOverride,
          seedOverride: seedOverride,
          errorElement: errorElement,
          fieldName: fieldName,
          insideCollection: true,
        );
        if (item.usesXorDecoder) anyXor = true;
        itemExprs.add(item.expression);
        i++;
      }
      final prefix = anyXor ? '' : (insideCollection ? '' : 'const ');
      return _SerializedValue(
        '$prefix{${itemExprs.join(', ')}}',
        usesXorDecoder: anyXor,
      );
    }

    final mapVal = obj.toMapValue();
    if (mapVal != null) {
      var anyXor = false;
      final entries = <String>[];
      var i = 0;
      for (final entry in mapVal.entries) {
        final k = _serializeDartObject(
          obj: entry.key!,
          sourceEnumEl: sourceEnumEl,
          sourceName: sourceName,
          publicName: publicName,
          domainSalt: '$domainSalt.k$i',
          obfuscateStringFields: obfuscateStringFields,
          keyOverride: keyOverride,
          seedOverride: seedOverride,
          errorElement: errorElement,
          fieldName: fieldName,
          insideCollection: true,
        );
        final v = _serializeDartObject(
          obj: entry.value!,
          sourceEnumEl: sourceEnumEl,
          sourceName: sourceName,
          publicName: publicName,
          domainSalt: '$domainSalt.v$i',
          obfuscateStringFields: obfuscateStringFields,
          keyOverride: keyOverride,
          seedOverride: seedOverride,
          errorElement: errorElement,
          fieldName: fieldName,
          insideCollection: true,
        );
        if (k.usesXorDecoder || v.usesXorDecoder) anyXor = true;
        entries.add('${k.expression}: ${v.expression}');
        i++;
      }
      final prefix = anyXor ? '' : (insideCollection ? '' : 'const ');
      return _SerializedValue(
        '$prefix{${entries.join(', ')}}',
        usesXorDecoder: anyXor,
      );
    }

    final objTypeEl = obj.type?.element;
    if (objTypeEl is EnumElement) {
      final constName = _resolveEnumConstantName(objTypeEl, obj);
      if (constName != null) {
        if (objTypeEl == sourceEnumEl) {
          return _SerializedValue('$publicName.$constName');
        }
        final otherName = elementNameCompat(objTypeEl) ?? objTypeEl.displayName;
        return _SerializedValue('$otherName.$constName');
      }
    }

    throw InvalidGenerationSourceError(
      'Enhanced enum field "$fieldName" on "$publicName" has an unsupported '
      'constant type (${obj.type?.getDisplayString() ?? 'unknown'}). '
      'Supported constant field types are primitives (int, double, bool, String, Null), '
      'collections (List, Set, Map), and enums.',
      element: errorElement,
    );
  }

  static String? _resolveEnumConstantName(EnumElement enumEl, DartObject obj) {
    final varName = elementNameCompat(obj.variable);
    if (varName != null) return varName;
    final internalName = obj.getField('_name')?.toStringValue();
    if (internalName != null) return internalName;
    for (final f in enumEl.fields) {
      if (f.isEnumConstant && f.computeConstantValue() == obj) {
        return elementNameCompat(f) ?? f.displayName;
      }
    }
    return null;
  }

  static String _escapeDartString(String s) {
    final buf = StringBuffer("'");
    for (final code in s.codeUnits) {
      switch (code) {
        case 0x0A:
          buf.write(r'\n');
        case 0x0D:
          buf.write(r'\r');
        case 0x09:
          buf.write(r'\t');
        case 0x24: // $
          buf.write(r'\$');
        case 0x27: // '
          buf.write(r"\'");
        case 0x5C: // \
          buf.write(r'\\');
        default:
          if (code < 0x20 || code == 0x7F) {
            buf.write('\\x${code.toRadixString(16).padLeft(2, '0')}');
          } else {
            buf.writeCharCode(code);
          }
      }
    }
    buf.write("'");
    return buf.toString();
  }
}

class _SerializedValue {
  final String expression;
  final bool usesXorDecoder;

  const _SerializedValue(this.expression, {this.usesXorDecoder = false});
}

class _MemberRewriteVisitor extends RecursiveAstVisitor<void> {
  final int baseOffset;
  final String sourceName;
  final String publicName;
  final Set<String> paramEnumNames;
  final List<TextEdit> edits = [];

  _MemberRewriteVisitor({
    required this.baseOffset,
    required this.sourceName,
    required this.publicName,
    required this.paramEnumNames,
  });

  @override
  void visitNamedType(NamedType node) {
    final token = namedTypeTokenCompat(node);
    if (token != null && token.lexeme == sourceName) {
      edits.add(TextEdit(token.offset - baseOffset, token.length, publicName));
    }
    super.visitNamedType(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.name == sourceName) {
      final parent = node.parent;
      final isRightHandProperty =
          (parent is PropertyAccess && parent.propertyName == node) ||
              (parent is PrefixedIdentifier && parent.identifier == node) ||
              (parent is MethodInvocation &&
                  parent.methodName == node &&
                  parent.target != null);
      if (!isRightHandProperty) {
        edits.add(TextEdit(node.offset - baseOffset, node.length, publicName));
      }
    }
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitSwitchExpression(SwitchExpression node) {
    if (_looksLikeSelfEnumSwitch(node.expression) &&
        !_switchExprHasCatchAll(node)) {
      final hasCases = node.cases.isNotEmpty;
      final lastTokenEnd =
          hasCases ? node.cases.last.end : node.leftBracket.end;
      final trailingComma =
          hasCases && node.cases.last.endToken.next?.lexeme == ','
              ? ''
              : (hasCases ? ',' : '');
      final insertionOffset =
          hasCases && node.cases.last.endToken.next?.lexeme == ','
              ? node.cases.last.endToken.next!.end - baseOffset
              : lastTokenEnd - baseOffset;
      edits.add(
        TextEdit(
          insertionOffset,
          0,
          "$trailingComma _ => throw StateError('')",
        ),
      );
    }
    super.visitSwitchExpression(node);
  }

  @override
  void visitSwitchStatement(SwitchStatement node) {
    if (_looksLikeSelfEnumSwitch(node.expression) &&
        !_switchStmtHasCatchAll(node)) {
      edits.add(
        TextEdit(
          node.rightBracket.offset - baseOffset,
          0,
          "default: throw StateError(''); ",
        ),
      );
    }
    super.visitSwitchStatement(node);
  }

  bool _looksLikeSelfEnumSwitch(Expression expr) {
    if (expr is ThisExpression) return true;
    if (expr is SimpleIdentifier && paramEnumNames.contains(expr.name)) {
      return true;
    }
    return false;
  }

  static bool _switchExprHasCatchAll(SwitchExpression node) {
    for (final c in node.cases) {
      if (c.guardedPattern.whenClause == null &&
          c.guardedPattern.pattern is WildcardPattern) {
        return true;
      }
    }
    return false;
  }

  static bool _switchStmtHasCatchAll(SwitchStatement node) {
    for (final m in node.members) {
      if (m is SwitchDefault) return true;
      if (m is SwitchPatternCase &&
          m.guardedPattern.whenClause == null &&
          m.guardedPattern.pattern is WildcardPattern) {
        return true;
      }
    }
    return false;
  }
}
