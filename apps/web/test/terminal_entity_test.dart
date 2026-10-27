// Entidade Terminal (módulo terminals — frente tb_terminal, onda 0): contrato
// JSON da API (/api/terminals — paired boolean/0-1, active 'S'/'N', pairedAt
// na hora do estabelecimento), body do POST/PUT sem id, rótulo do pareamento
// e do tipo (L servidor local · P PDV; a web é o 0 e nunca aparece).
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/terminals/domain/entity/terminal_entity.dart';

void main() {
  test('fromJson: active S/N vira bool; paired aceita true e 1; pairedAt fica como veio', () {
    final t = TerminalEntity.fromJson({
      'id': 3, 'description': 'Caixa 1', 'kind': 'P', 'active': 'N',
      'paired': 1, 'pairedAt': '2026-10-21 09:00:00',
    });
    expect(t.id, 3);
    expect(t.active, isFalse);
    expect(t.paired, isTrue);
    expect(t.isLocalServer, isFalse);
    expect(t.pairedAt, '2026-10-21 09:00:00');

    final free = TerminalEntity.fromJson({'id': 1, 'description': 'Servidor', 'kind': 'L', 'active': 'S', 'paired': false, 'pairedAt': null});
    expect(free.paired, isFalse);
    expect(free.isLocalServer, isTrue);
    expect(free.pairedAtLabel, isNull);
  });

  test('toBody: description/kind/active S-N — nunca o id (cunhado pelo backend / PK da rota)', () {
    const t = TerminalEntity(id: 9, description: 'PDV 2', kind: 'P', active: false);
    expect(t.toBody(), {'description': 'PDV 2', 'kind': 'P', 'active': 'N'});
  });

  test('pairedAtLabel: YYYY-MM-DD HH:MM:SS → DD/MM/YYYY HH:MM (só apresentação)', () {
    const t = TerminalEntity(id: 1, description: 'x', kind: 'P', paired: true, pairedAt: '2026-10-21 09:05:33');
    expect(t.pairedAtLabel, '21/10/2026 09:05');
    const odd = TerminalEntity(id: 1, description: 'x', kind: 'P', paired: true, pairedAt: 'ontem');
    expect(odd.pairedAtLabel, 'ontem');
  });

  test('TerminalKind: só L e P são escolha (o W/0 é a web — D-TM16); rótulo por chave i18n', () {
    expect(TerminalKind.values, ['L', 'P']);
    expect(TerminalKind.labelKey('L'), 'forms.terminal.kindLocalServer');
    expect(TerminalKind.labelKey('P'), 'forms.terminal.kindPdv');
  });
}
