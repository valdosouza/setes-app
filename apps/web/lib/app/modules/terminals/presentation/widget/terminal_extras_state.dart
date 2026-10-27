import '../../domain/entity/terminal_entity.dart';

/// Estado dos campos do formulário de Terminal que vivem FORA dos values da
/// fábrica (tipo e ativo — `extraChildren`), com a regra de QUANDO ele é
/// sincronizado com o registro (gate socrático da onda 0, §10.8 do prompt):
///
/// - toda ABERTURA do formulário (Novo ou Editar) parte do registro — nunca
///   da escolha deixada numa abertura anterior cancelada (reabrir o mesmo
///   "Caixa 1" depois de explorar o radio e cancelar NÃO pode mandar kind 'L');
/// - a tentativa de salvar em curso (`saving`) e a reemissão do formulário
///   DEPOIS de uma falha de salvar mantêm a escolha do usuário (ele vai
///   corrigir, não recomeçar);
/// - voltar à lista limpa qualquer marca pendente.
///
/// Puro (sem Flutter) para ser testado sem Modular.
class TerminalExtrasState {
  String kind = TerminalKind.pdv;
  bool active = true;

  /// Marca "a próxima reemissão do formulário é a volta de uma falha de salvar".
  bool _keepOnce = false;

  /// Formulário emitido pelo bloc: [editing] null = inclusão; [saving] = a
  /// tentativa em curso. Devolve true quando os extras foram (re)carregados.
  bool onForm({TerminalEntity? editing, required bool saving}) {
    if (saving) return false;
    if (_keepOnce) {
      _keepOnce = false;
      return false;
    }
    kind = editing?.kind ?? TerminalKind.pdv;
    active = editing?.active ?? true;
    return true;
  }

  /// Falha de uma ação enquanto o formulário está montado: a reemissão que
  /// vem a seguir preserva a escolha.
  void onFailureWithFormOpen() => _keepOnce = true;

  /// Lista emitida: nenhuma marca sobrevive à volta para a pesquisa.
  void onList() => _keepOnce = false;
}
