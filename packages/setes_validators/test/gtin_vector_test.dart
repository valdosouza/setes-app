// GTIN (PROD.E2.P3.T1 — ficha `projetos/setes-app/SUBJECT/PROD/ficha-prod-e2-p3-unidades-gtin.md`, item 1; D-PR15/D-PR19,
// RF-NFE-10): o espelho Dart contra o VETOR de casos do setes-api (`setes-api/src/shared/validation/gtin.vector.json` — o MESMO
// arquivo que a suíte TS lê). Pastas-irmãs (inclusive nas worktrees); `SETES_API_DIR` sobrescreve. Sem o arquivo a suíte FALHA
// ALTO (nunca "passa calada").
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:setes_validators/setes_validators.dart';

Map<String, dynamic> _vector() {
  final base = Platform.environment['SETES_API_DIR'] ?? '../../../setes-api';
  final file = File('$base/src/shared/validation/gtin.vector.json');
  if (!file.existsSync()) {
    throw StateError('D-PR19: o vetor ${file.absolute.path} NÃO existe — o espelho Dart precisa do setes-api ao lado '
        '(ou SETES_API_DIR apontando para ele)');
  }
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

void main() {
  final v = _vector();
  final valid = (v['valid'] as List).cast<String>();
  final invalid = (v['invalid'] as List).cast<String>();

  group('D-PR19 — o espelho Dart contra o vetor da API', () {
    test('o vetor tem casos dos dois lados', () {
      expect(valid, isNotEmpty);
      expect(invalid, isNotEmpty);
    });
    for (final gtin in valid) {
      test('válido ${jsonEncode(gtin)}', () => expect(SetesValidators.isGtin(gtin), isTrue));
    }
    for (final gtin in invalid) {
      test('inválido ${jsonEncode(gtin)}', () => expect(SetesValidators.isGtin(gtin), isFalse));
    }
  });

  test('A-PR3 — identidade GS1 de 14 dígitos', () {
    expect(SetesValidators.gtinIdentity('7891234567895'), '07891234567895');
    expect(SetesValidators.gtinIdentity('17891234567892'), '17891234567892');
  });
}
