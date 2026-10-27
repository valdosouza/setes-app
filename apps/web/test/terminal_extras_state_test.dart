// Estado dos extras do formulário de Terminal (gate socrático da onda 0, §10.8):
// toda ABERTURA parte do registro (reabrir o mesmo registro depois de cancelar não
// herda a escolha anterior; "Novo" repetido não herda o 1º); a tentativa em curso e
// a reemissão após falha de salvar PRESERVAM a escolha; a lista limpa a marca.
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/terminals/domain/entity/terminal_entity.dart';
import 'package:setes_web/app/modules/terminals/presentation/widget/terminal_extras_state.dart';

const _caixa = TerminalEntity(id: 3, description: 'Caixa 1', kind: 'P', active: true);
const _servidor = TerminalEntity(id: 1, description: 'Servidor', kind: 'L', active: false);

void main() {
  test('reabrir o MESMO registro depois de cancelar parte do registro, não da escolha anterior', () {
    final s = TerminalExtrasState();
    expect(s.onForm(editing: _caixa, saving: false), isTrue);
    s.kind = 'L';                      // usuário explorou o radio…
    s.onList();                        // …e cancelou (volta à lista)
    expect(s.onForm(editing: _caixa, saving: false), isTrue);
    expect(s.kind, 'P');               // o PDV continua PDV
  });

  test('"Novo" repetido não herda o tipo/ativo do "Novo" anterior', () {
    final s = TerminalExtrasState();
    s.onForm(editing: null, saving: false);
    s.kind = 'L';
    s.active = false;
    s.onList();
    s.onForm(editing: null, saving: false);
    expect(s.kind, TerminalKind.pdv);
    expect(s.active, isTrue);
  });

  test('tentativa em curso e reemissão após FALHA de salvar preservam a escolha; a próxima abertura recarrega', () {
    final s = TerminalExtrasState();
    s.onForm(editing: _caixa, saving: false);
    s.kind = 'L';
    expect(s.onForm(editing: _caixa, saving: true), isFalse);     // saving
    expect(s.kind, 'L');
    s.onFailureWithFormOpen();                                      // 409 chegou
    expect(s.onForm(editing: _caixa, saving: false), isFalse);    // reemissão após a falha
    expect(s.kind, 'L');                                            // o usuário corrige a partir do que escolheu
    s.onList();
    expect(s.onForm(editing: _servidor, saving: false), isTrue);  // outra abertura = do registro
    expect(s.kind, 'L');
    expect(s.active, isFalse);
  });

  test('falha fora do formulário (lista) não deixa marca para a próxima abertura', () {
    final s = TerminalExtrasState();
    s.onForm(editing: _caixa, saving: false);
    s.kind = 'L';
    s.onList();
    // falha de exclusão disparada da lista: a página só chama onFailureWithFormOpen com o form montado
    expect(s.onForm(editing: _caixa, saving: false), isTrue);
    expect(s.kind, 'P');
  });
}
