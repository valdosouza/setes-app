import 'package:core/core.dart';
import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import 'fiscal_number_datasource.dart';
import 'invoice_cancel_datasource.dart';
import 'invoice_cancel_plan.dart';
import 'nfe_datasource.dart';
import 'nfse_datasource.dart';

// A SAGA do cancelamento da nota — peça comum de `shared/fiscal` (NFE.E1.P2;
// D-NE22, D-F139: o pedido é o 2º consumidor; a OS segue com a saga dela até a
// NFE.E1.P5). Uma venda com mercadoria e serviço emite DUAS notas (NF-e e
// NFS-e — `SETES-APP#42`): a peça é o passo NO FISCO de UM documento, indexado
// pelo ramo da nota ([InvoiceBranch]); a saga roda esse passo para cada ramo
// que ainda segura a nota e, por fim, cancela a nota no ERP.
//
// Só a ORDEM é do app (D-F28: o fisco fala primeiro; só com o "ok" dele o ERP
// é chamado). Quem DECIDE é a API que recebe cada ato: o setes-api diz, no
// plano e no 409 do POST, o que ainda segura a nota — o app nunca decide fato
// fiscal nem olha o ambiente (D-F142, D-F150). Retomada por DERIVAÇÃO, nunca
// diário no cliente (D-F28): nada do que a saga fez fica guardado aqui; a tela
// relê as vozes e o plano, e o que restar é esta mesma saga com o `standing`
// do plano novo.

/// A ordem NOMEADA da cadeia do "Cancelar nota": a NF-e (mercadoria) antes da
/// NFS-e (serviço). Nunca a ordem do array do plano — o servidor manda o bloco
/// do serviço primeiro. Vale só para a cadeia do [InvoiceCancelSaga.call]; no
/// botão de um documento a ordem é livre (Q-NFE-P2-5).
const invoiceCancelAuthorityOrder = [InvoiceBranch.merchandise, InvoiceBranch.service];

/// Em que passo a saga parou — a tela diz a coisa certa: [plan] = o plano
/// RELIDO logo antes do fisco (D-F149) não deixa ir, ou não se leu — nada foi
/// feito NAQUELE documento; [authority] = o fisco do ramo não cancelou, ou o
/// desfecho é desconhecido (o evento pode estar em voo: releia e consulte);
/// [invoice] = a nota no ERP não foi cancelada.
enum InvoiceCancelStage { plan, authority, invoice }

/// O cancelamento NO FISCO de um documento, feito por esta execução.
class InvoiceAuthorityCancelled extends Equatable {
  const InvoiceAuthorityCancelled({required this.branch, this.warnings = const [], this.incident});

  final InvoiceBranch branch;

  /// Avisos NÃO bloqueantes do fisco (prazo vencido e os demais).
  final List<String> warnings;

  /// Pendência que a API do fisco registrou junto com o cancelamento aceito
  /// (na nfe-api, `file-conflict`) — só para o aviso; o cancelamento vale.
  final String? incident;

  @override
  List<Object?> get props => [branch, warnings, incident];
}

class InvoiceCancelFailure extends Equatable {
  const InvoiceCancelFailure({required this.stage, required this.failure, this.branch, this.authority = const []});

  final InvoiceCancelStage stage;

  /// O ramo do documento em cujo passo a saga parou ([InvoiceCancelStage.plan]
  /// e [InvoiceCancelStage.authority]); null no passo da nota.
  final InvoiceBranch? branch;
  final Failure failure;

  /// O que ESTA execução já cancelou no fisco antes de parar (vazio = nada).
  /// Com algo aqui e a nota de pé, a tela diz o parcial e relê.
  final List<InvoiceAuthorityCancelled> authority;

  @override
  List<Object?> get props => [stage, branch, failure, authority];
}

class InvoiceCancelOutcome extends Equatable {
  const InvoiceCancelOutcome({required this.result, this.authority = const []});

  final InvoiceCancelResult result;

  /// O que esta execução cancelou no fisco antes da nota (avisos e pendências).
  final List<InvoiceAuthorityCancelled> authority;

  @override
  List<Object?> get props => [result, authority];
}

/// Usecase de COMPOSIÇÃO sobre os três datasources (o plano e a nota no
/// setes-api; a NF-e na nfe-api; a NFS-e na nfse-api) — nunca o bloc chamando
/// as APIs. Os datasources LANÇAM; a saga captura em cada chamada, pela régua
/// do `_asFailure` das peças do "No fisco" ([Failure] passa; o resto vira falha
/// técnica com o serviço da chamada), e devolve `Either` com o estágio.
///
/// NFE.E1.P7 (D-NE302): depois de a NF-e ser cancelada no fisco a saga avisa o
/// ERP ([fiscalNumber] — `POST /api/billing/{id}/fiscal-number`), que copia a
/// situação nova para a nota e para o controle de sequência. A falha do aviso
/// é calada e nunca muda o desfecho; [fiscalNumber] nulo = não avisa. A NFS-e
/// não avisa (a cópia é só do modelo numerado na transmissão).
class InvoiceCancelSaga {
  const InvoiceCancelSaga({required this.invoice, required this.nfe, required this.nfse, this.fiscalNumber});

  final InvoiceCancelDatasource invoice;
  final NfeDatasource nfe;
  final NfseDatasource nfse;

  /// O aviso ao ERP (setes-api); nulo = sem aviso.
  final FiscalNumberDatasource? fiscalNumber;

  /// Só do app (D-F149): o plano relido não é o que a tela viu.
  static const _changed =
      Failure(message: 'forms.serviceOrder.fiscalSituationChanged', code: FiscalCodes.cancelPlanChanged);

  static bool _known(InvoiceBranch branch) => invoiceCancelAuthorityOrder.contains(branch);

  static bool _same(Set<InvoiceBranch> a, Set<InvoiceBranch> b) => a.length == b.length && a.containsAll(b);

  static String _serviceOf(InvoiceBranch branch) => branch == InvoiceBranch.merchandise ? 'nfe-api' : 'nfse-api';

  Failure _asFailure(Object err, String service) => switch (err) {
        Failure() => err,
        _ => invalidResponseFailure(err, service: service),
      };

  /// Lê o plano do [orderId] e LANÇA [Failure]: a do setes-api pela régua do
  /// [_asFailure], ou a técnica quando a resposta é o plano de OUTRO documento
  /// (F2B-RG-05: nunca decidir por ele). Plano sem `orderId` leva o id pedido.
  Future<InvoiceCancelPlan> _readPlan(int orderId) async {
    final InvoiceCancelPlan plan;
    try {
      plan = await invoice.cancelPlan(orderId);
    } catch (err) {
      throw _asFailure(err, 'setes-api');
    }
    if (plan.orderId == 0) return plan.withOrderId(orderId);
    if (plan.orderId != orderId) {
      throw invalidResponseFailure('plano do documento ${plan.orderId} para o documento $orderId',
          service: 'setes-api');
    }
    return plan;
  }

  /// A 1ª leitura do plano, a da TELA (D-F140): todo cancelamento começa por
  /// ela — a tela decide o próximo passo só pelo plano
  /// ([InvoiceCancelPlan.cancelStep], [InvoiceCancelPlan.authorityStep]). Só
  /// lê; nada é cancelado.
  Future<Either<Failure, InvoiceCancelPlan>> plan(int orderId) async {
    try {
      return Right(await _readPlan(orderId));
    } on Failure catch (failure) {
      return Left(failure);
    }
  }

  /// O fisco de UM ramo: a mercadoria na nfe-api, o serviço na nfse-api.
  Future<InvoiceAuthorityCancelled> _cancelAt(InvoiceBranch branch, int orderId, String reason) async {
    if (branch == InvoiceBranch.merchandise) {
      final r = await nfe.cancel(orderId, reason);
      // o fisco cancelou: o ERP é avisado antes de a saga seguir (NFE.E1.P7)
      await notifyErpFiscalNumber(fiscalNumber, orderId);
      return InvoiceAuthorityCancelled(branch: branch, warnings: r.warnings, incident: r.incident);
    }
    final r = await nfse.cancel(orderId, reason);
    return InvoiceAuthorityCancelled(branch: branch, warnings: r.warnings);
  }

  /// O passo no fisco de UM documento — o mesmo nas duas operações. D-F149:
  /// relê o plano IMEDIATAMENTE antes do fisco (entre a leitura da tela e a
  /// confirmação passa o tempo humano do motivo); exige que ir ao fisco siga
  /// seguro ([InvoiceCancelPlan.clearToCancel]) e que o que segura a nota seja
  /// o [expected]; só então chama o fisco do [branch]. Não impõe ordem entre os
  /// ramos. [done] = o que a execução já cancelou (vai na falha).
  Future<Either<InvoiceCancelFailure, InvoiceAuthorityCancelled>> _step(
    int orderId,
    String reason,
    InvoiceBranch branch, {
    required Set<InvoiceBranch> expected,
    List<InvoiceAuthorityCancelled> done = const [],
  }) async {
    InvoiceCancelFailure stopped(InvoiceCancelStage stage, Failure failure) =>
        InvoiceCancelFailure(stage: stage, branch: branch, failure: failure, authority: List.unmodifiable(done));

    // ramo desconhecido nunca vai a fisco nenhum
    if (!_known(branch) || !expected.every(_known)) return Left(stopped(InvoiceCancelStage.plan, _changed));

    final InvoiceCancelPlan plan;
    try {
      plan = await _readPlan(orderId);
    } on Failure catch (failure) {
      // não se leu, ou é o plano de OUTRO documento: nunca autoriza ir ao fisco
      return Left(stopped(InvoiceCancelStage.plan, failure));
    }
    if (!plan.clearToCancel || !_same(plan.standing, expected)) {
      return Left(stopped(InvoiceCancelStage.plan, _changed));
    }

    try {
      return Right(await _cancelAt(branch, orderId, reason));
    } catch (err) {
      return Left(stopped(InvoiceCancelStage.authority, _asFailure(err, _serviceOf(branch))));
    }
  }

  /// A venda inteira ("Cancelar nota" e "Aplicar o cancelamento na nota").
  /// [standing] = os ramos que o plano LIDO PELA TELA dizia que seguravam a
  /// nota quando o humano confirmou. Roda o passo no fisco para cada um, na
  /// ordem nomeada ([invoiceCancelAuthorityOrder]), esperando no plano relido o
  /// [standing] menos o que esta execução já cancelou; no fim, a nota no ERP.
  ///
  /// [standing] vazio = só o cancelamento local, sem reler o plano (o POST
  /// refaz o cálculo no servidor e recusa com 409 se algo ainda segura).
  Future<Either<InvoiceCancelFailure, InvoiceCancelOutcome>> call(
    int orderId,
    String reason, {
    required Set<InvoiceBranch> standing,
  }) async {
    if (!standing.every(_known)) {
      return const Left(InvoiceCancelFailure(stage: InvoiceCancelStage.plan, failure: _changed));
    }
    final done = <InvoiceAuthorityCancelled>[];
    for (final branch in invoiceCancelAuthorityOrder) {
      if (!standing.contains(branch)) continue;
      final step = await _step(orderId, reason, branch,
          expected: standing.difference({for (final d in done) d.branch}), done: done);
      final failure = step.fold<InvoiceCancelFailure?>((f) => f, (cancelled) {
        done.add(cancelled);
        return null;
      });
      if (failure != null) return Left(failure);
    }
    try {
      final result = await invoice.cancel(orderId, reason);
      return Right(InvoiceCancelOutcome(result: result, authority: List.unmodifiable(done)));
    } catch (err) {
      return Left(InvoiceCancelFailure(
          stage: InvoiceCancelStage.invoice,
          failure: _asFailure(err, 'setes-api'),
          authority: List.unmodifiable(done)));
    }
  }

  /// Só o fisco de UM documento (o botão do painel — Q-NFE-P2-2): o passo, sem
  /// o cancelamento local; a nota fica para o "Aplicar o cancelamento na nota".
  /// [standing] = o que o plano lido pela tela dizia que segurava a nota; vazio
  /// é o caso em que nenhuma nota autorizada vira barreira (homologação —
  /// Q-CA5b): o plano é relido do mesmo jeito e só o [branch] vai ao fisco.
  Future<Either<InvoiceCancelFailure, InvoiceAuthorityCancelled>> atAuthority(
    int orderId,
    String reason,
    InvoiceBranch branch, {
    required Set<InvoiceBranch> standing,
  }) =>
      _step(orderId, reason, branch, expected: standing);
}
