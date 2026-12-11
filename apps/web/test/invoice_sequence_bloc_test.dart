import 'package:core/core.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/domain/entity/invoice_sequence_entity.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/domain/entity/number_void_entity.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/domain/repository/invoice_sequence_repository.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/domain/usecase/invoice_sequence_usecases.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/presentation/bloc/invoice_sequence_bloc.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/presentation/bloc/void_notice.dart';

/// setes-app:NFE.E1.P3 mudança 2 (T1): o bloc consulta, lê o emitente,
/// inutiliza (um ato por vez; refaz a consulta depois do 201) e traduz cada
/// resposta da nfe-api pela régua da ficha (§5).
class _FakeRepo implements InvoiceSequenceRepository {
  Either<Failure, List<InvoiceSequenceItem>> list = const Right([]);
  Either<Failure, NfeEmitterAccess> access = const Right(NfeEmitterAccess.enabled('H'));
  Either<Failure, NumberVoidResult> voidResult =
      const Right(NumberVoidResult(serie: 1, from: 4, to: 4, year: 2026, authorityCode: '102'));

  final queries = <InvoiceSequenceQuery>[];
  final voids = <NumberVoidRequest>[];

  @override
  Future<Either<Failure, List<InvoiceSequenceItem>>> getList(InvoiceSequenceQuery query) async {
    queries.add(query);
    return list;
  }

  @override
  Future<Either<Failure, NfeEmitterAccess>> emitter() async => access;

  @override
  Future<Either<Failure, NumberVoidResult>> requestVoid(NumberVoidRequest request) async {
    voids.add(request);
    await Future<void>.delayed(Duration.zero);
    return voidResult;
  }
}

InvoiceSequenceBloc _bloc(_FakeRepo repo) => InvoiceSequenceBloc(
      getlist: InvoiceSequenceGetlist(repository: repo),
      emitter: InvoiceSequenceEmitterGet(repository: repo),
      voidRange: InvoiceSequenceVoid(repository: repo),
    );

const _query = InvoiceSequenceQuery(serie: 1, environment: 'H', from: 1, to: 5);
const _reason = 'Numeros pulados por falha no sistema';
const _sent = NumberVoidRequest(serie: 1, from: 4, to: 4, reason: _reason);
const _voidId26 = 'ID41261251945800013055001000000004000000004';

Failure _f(int status, String code, [Map<String, String> fields = const {}]) => Failure(
      message: 'frase da nfe-api',
      statusCode: status,
      code: code,
      fields: fields.entries.map((e) => FailureField(field: e.key, message: e.value)).toList(),
    );

void main() {
  group('consulta', () {
    test('filtro inválido não vai ao setes-api e dá a chave do erro', () async {
      final repo = _FakeRepo();
      final bloc = _bloc(repo);
      bloc.add(const InvoiceSequenceQueried(InvoiceSequenceQuery(serie: 1, environment: 'H', from: 1, to: 1001)));
      await pumpEventQueue();
      expect(repo.queries, isEmpty);
      expect(bloc.state.invalidKey, 'forms.invoiceSequence.errors.range');
      await bloc.close();
    });

    test('consulta boa guarda a consulta e os itens; falha guarda a falha e esvazia a lista', () async {
      final repo = _FakeRepo()
        ..list = const Right([InvoiceSequenceItem(number: 1, situation: InvoiceSequenceSituation.authorized, orderId: 9)]);
      final bloc = _bloc(repo);
      bloc.add(const InvoiceSequenceQueried(_query));
      await pumpEventQueue();
      expect(bloc.state.query, _query);
      expect(bloc.state.items.single.orderId, 9);
      expect(bloc.state.loading, isFalse);

      repo.list = Left(_f(503, 'FISCAL_VOICE_UNAVAILABLE'));
      bloc.add(const InvoiceSequenceQueried(_query));
      await pumpEventQueue();
      expect(bloc.state.items, isEmpty);
      expect(bloc.state.loadFailure?.code, 'FISCAL_VOICE_UNAVAILABLE');
      await bloc.close();
    });
  });

  group('emitente e botão', () {
    Future<InvoiceSequenceState> started(Either<Failure, NfeEmitterAccess> access) async {
      final bloc = _bloc(_FakeRepo()..access = access);
      bloc.add(const InvoiceSequenceStarted());
      await pumpEventQueue();
      final s = bloc.state;
      await bloc.close();
      return s;
    }

    test('admin com o 55 em H: o botão só em H', () async {
      final s = await started(const Right(NfeEmitterAccess.enabled('H')));
      expect(voidAvailabilityOf(s.emitter, 'H'), VoidAvailability.available);
      expect(voidAvailabilityOf(s.emitter, 'P'), VoidAvailability.otherEnvironment);
    });

    test('403 ADMIN_REQUIRED some sem mensagem; sem 55 e 55 desabilitado dizem por quê; 503 = emitente indisponível', () async {
      expect(voidAvailabilityOf((await started(const Right(NfeEmitterAccess.notAdmin()))).emitter, 'H'),
          VoidAvailability.hidden);
      expect(voidAvailabilityOf((await started(const Right(NfeEmitterAccess.notEnabled()))).emitter, 'H'),
          VoidAvailability.notEnabled);
      expect(voidAvailabilityOf((await started(Left(_f(503, 'SESSION_UNAVAILABLE')))).emitter, 'H'),
          VoidAvailability.emitterUnavailable);
      expect(voidAvailabilityOf(const NfeEmitterAccess.unknown(), 'H'), VoidAvailability.hidden);
    });
  });

  group('inutilizar', () {
    test('201: avisa "feita" e refaz a consulta (D-NE309)', () async {
      final repo = _FakeRepo();
      final bloc = _bloc(repo);
      bloc.add(const InvoiceSequenceQueried(_query));
      await pumpEventQueue();
      bloc.add(const InvoiceSequenceVoidRequested(_sent));
      await pumpEventQueue();
      expect(repo.voids, [_sent]);
      expect(bloc.state.notice, const VoidNotice(VoidNoticeKind.done, args: ['1', '4', '4']));
      expect(bloc.state.notice!.key, 'forms.invoiceSequence.void.done');
      expect(repo.queries, [_query, _query]);
      expect(bloc.state.voiding, isFalse);
      await bloc.close();
    });

    test('um ato por vez: o segundo pedido durante o primeiro é ignorado', () async {
      final repo = _FakeRepo();
      final bloc = _bloc(repo);
      bloc.add(const InvoiceSequenceVoidRequested(_sent));
      bloc.add(const InvoiceSequenceVoidRequested(_sent));
      await pumpEventQueue();
      expect(repo.voids, hasLength(1));
      await bloc.close();
    });

    test('a régua chega ao estado com noticeSeq novo a cada resposta', () async {
      final repo = _FakeRepo()..voidResult = Left(_f(409, 'RESOURCE_BUSY'));
      final bloc = _bloc(repo);
      bloc.add(const InvoiceSequenceVoidRequested(_sent));
      await pumpEventQueue();
      expect(bloc.state.notice!.kind, VoidNoticeKind.busy);
      expect(bloc.state.noticeSeq, 1);
      bloc.add(const InvoiceSequenceVoidRequested(_sent));
      await pumpEventQueue();
      expect(bloc.state.noticeSeq, 2);
      expect(repo.queries, isEmpty, reason: 'só o 201 refaz a consulta');
      await bloc.close();
    });
  });

  group('régua (uma linha por resposta da nfe-api)', () {
    void line(String name, Failure f, VoidNoticeKind kind, {String? key, List<String>? args, NumberVoidRequest? resend}) {
      test(name, () {
        final n = voidNoticeOf(f, _sent);
        expect(n.kind, kind);
        expect(n.key, key ?? 'forms.invoiceSequence.void.${kind.name}');
        if (args != null) expect(n.args, args);
        expect(n.resend, resend);
      });
    }

    line('400 VALIDATION_FAILED → a frase de cada campo', _f(400, 'VALIDATION_FAILED', {'reason': 'curto'}),
        VoidNoticeKind.invalid, key: 'forms.invoiceSequence.void.invalid');
    line('422 FISCAL_DOCUMENT_INVALID → a frase da nfe-api', _f(422, 'FISCAL_DOCUMENT_INVALID', {'year': '453'}),
        VoidNoticeKind.refused);
    line('422 FISCAL_VOID_REJECTED → o fisco recusou, com o código',
        _f(422, 'FISCAL_VOID_REJECTED', {'authorityCode': '256', 'voidId': _voidId26}), VoidNoticeKind.rejected,
        args: ['256']);
    line('422 FISCAL_EMITTER_INCOMPLETE → a frase da nfe-api', _f(422, 'FISCAL_EMITTER_INCOMPLETE'), VoidNoticeKind.refused);
    line('409 FISCAL_VOID_IN_FLIGHT da mesma faixa → espere e reenvie com o ano do pendente',
        _f(409, 'FISCAL_VOID_IN_FLIGHT', {'voidId': _voidId26}), VoidNoticeKind.inFlightSame,
        args: ['2026'], resend: _sent.withYear(2026));
    line('409 FISCAL_VOID_IN_FLIGHT de outra faixa → diz qual está pendente',
        _f(409, 'FISCAL_VOID_IN_FLIGHT', {'voidId': 'ID41261251945800013055001000000010000000020'}),
        VoidNoticeKind.inFlightOther, args: ['1', '10', '20', '2026']);
    line('409 FISCAL_VOID_IN_FLIGHT sem voidId legível → a frase da nfe-api', _f(409, 'FISCAL_VOID_IN_FLIGHT'),
        VoidNoticeKind.refused);
    line('409 NUMBER_VOID_ALREADY_WITHDRAWN → a frase da nfe-api',
        _f(409, 'NUMBER_VOID_ALREADY_WITHDRAWN', {'voidId': _voidId26}), VoidNoticeKind.refused);
    line('409 FISCAL_VOID_RANGE_IN_USE → a frase da nfe-api', _f(409, 'FISCAL_VOID_RANGE_IN_USE', {'from': '4'}),
        VoidNoticeKind.refused);
    line('409 FISCAL_ISSUER_MISSING → a frase da nfe-api', _f(409, 'FISCAL_ISSUER_MISSING'), VoidNoticeKind.refused);
    line('409 FISCAL_CERT_EXPIRED → a frase da nfe-api', _f(409, 'FISCAL_CERT_EXPIRED'), VoidNoticeKind.refused);
    line('409 RESOURCE_BUSY → tente em instantes', _f(409, 'RESOURCE_BUSY'), VoidNoticeKind.busy);
    line('429 (disjuntor) → tente em instantes', _f(429, 'FISCAL_CIRCUIT_OPEN'), VoidNoticeKind.busy);
    line('502 FISCAL_AUTHORITY_UNKNOWN_RESPONSE com next → pendente, reenvio com o ano do voidId',
        _f(502, 'FISCAL_AUTHORITY_UNKNOWN_RESPONSE', {'voidId': _voidId26, 'next': resendSameRange}),
        VoidNoticeKind.pending, resend: _sent.withYear(2026));
    line('503 FISCAL_AUTHORITY_UNAVAILABLE com next → pendente, reenvio com o ano do voidId',
        _f(503, 'FISCAL_AUTHORITY_UNAVAILABLE', {'voidId': _voidId26, 'next': resendSameRange, 'authorityCode': '656'}),
        VoidNoticeKind.pending, resend: _sent.withYear(2026));
    line('502 FISCAL_AUTHORITY_AUTH_FAILED (sem fields) → credencial recusada, reenvio igual ao enviado',
        _f(502, 'FISCAL_AUTHORITY_AUTH_FAILED'), VoidNoticeKind.authFailed, resend: _sent);
    line('503 sem next → nada ficou pendente', _f(503, 'SESSION_UNAVAILABLE'), VoidNoticeKind.unavailable);
    line('403 ADMIN_REQUIRED → não admin', _f(403, 'ADMIN_REQUIRED'), VoidNoticeKind.notAdmin);
    line('415 → falha técnica', _f(415, 'UNSUPPORTED_MEDIA_TYPE'), VoidNoticeKind.failed);
    line('rede → falha técnica', const NetworkFailure(detail: 'NETWORK · nfe-api'), VoidNoticeKind.failed);
    line('resposta ilegível → falha técnica',
        const Failure(message: 'core.errors.invalidResponse', code: ClientFailureCodes.invalidResponse),
        VoidNoticeKind.failed);

    test('o 409 em voo de ano 26 num envio sem ano (2027) oferece "Reenviar com o ano 2026"', () {
      final n = voidNoticeOf(_f(409, 'FISCAL_VOID_IN_FLIGHT', {'voidId': _voidId26}), _sent);
      expect(_sent.year, isNull);
      expect(n.resend!.year, 2026);
      expect(n.resend!.toJson(), {'serie': '1', 'year': 2026, 'from': 4, 'to': 4, 'reason': _reason});
    });
  });
}
