import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart';
// Carga direta das traduções no teste (sem o widget EasyLocalization) —
// mesmo recurso do nfe_fiscal_section_test.
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_widgets/setes_widgets.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/domain/entity/invoice_sequence_entity.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/domain/entity/number_void_entity.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/domain/repository/invoice_sequence_repository.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/domain/usecase/invoice_sequence_usecases.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/presentation/bloc/invoice_sequence_bloc.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/presentation/page/invoice_sequence_page.dart';
import 'package:setes_web/app/shared/fiscal/fiscal.dart';

/// setes-app:NFE.E1.P3 mudança 3 (T1): a página mostra o texto de cada
/// situação, o botão "Inutilizar faixa" só para o admin e só no ambiente da
/// habilitação do 55 (Q-NFE-P3-1), e a resposta da nfe-api traduzida na tela.
/// Mudança 4: a linha abre o "No fisco" da nota pela peça comum (D-NE281),
/// sem ação; o número de vida anterior não abre (Q-NFE-P3-5) e o número em uso
/// abre o pedido ao lado (Q-NFE-P3-6).
Map<String, dynamic> _load(String lang) =>
    jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;

class _FakeRepo implements InvoiceSequenceRepository {
  Either<Failure, List<InvoiceSequenceItem>> list = const Right(_items);
  Either<Failure, NfeEmitterAccess> access = const Right(NfeEmitterAccess.enabled('H'));
  final voidResults = <Either<Failure, NumberVoidResult>>[];
  final voids = <NumberVoidRequest>[];
  final queries = <InvoiceSequenceQuery>[];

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
    return voidResults.removeAt(0);
  }
}

const _items = [
  InvoiceSequenceItem(number: 1, situation: InvoiceSequenceSituation.cancelled, orderId: 3436, accessKey: 'K1'),
  InvoiceSequenceItem(number: 2, situation: InvoiceSequenceSituation.authorized, orderId: 3437, accessKey: 'K2'),
  InvoiceSequenceItem(number: 3, situation: InvoiceSequenceSituation.denied, orderId: 3438, accessKey: 'K3'),
  InvoiceSequenceItem(number: 4, situation: InvoiceSequenceSituation.voided, note: 'faixa 4-4'),
  InvoiceSequenceItem(number: 5, situation: InvoiceSequenceSituation.missing, pendingOrderId: 3440),
  InvoiceSequenceItem(number: 6, situation: InvoiceSequenceSituation.missing),
];

const _reason = 'Numeros pulados por falha no sistema';

class _NfeMock extends Mock implements NfeDatasource {}

/// A voz da nota com a tentativa vigente de chave [key] (null = sem tentativa).
NfeFiscalView _view(int invoiceId, String? key) => NfeFiscalView.fromJson({
      'invoiceId': invoiceId,
      'state': key == null ? 'never_sent' : 'authorized',
      'authorityRecorded': key != null,
      'currentAttempt': key == null ? null : 1,
      'transmissions': [
        if (key != null)
          {'attempt': 1, 'environment': 'H', 'accessKey': key, 'protocol': '141260000000002', 'lastKind': 'A', 'lastCode': '100', 'number': 2, 'serie': 1},
      ],
      'voices': [
        if (key != null) {'attempt': 1, 'event': 1, 'kind': 'A', 'authorityCode': '100', 'source': 'P'},
      ],
      'xmlAvailable': key != null,
      'danfeAvailable': key != null,
    });

Future<_FakeRepo> _pump(WidgetTester tester, {_FakeRepo? repo, NfeDatasource? nfe}) async {
  final r = repo ?? _FakeRepo();
  final bloc = InvoiceSequenceBloc(
    getlist: InvoiceSequenceGetlist(repository: r),
    emitter: InvoiceSequenceEmitterGet(repository: r),
    voidRange: InvoiceSequenceVoid(repository: r),
  );
  addTearDown(bloc.close);
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: InvoiceSequencePage(title: 'Controle', bloc: bloc, nfe: nfe ?? _NfeMock())));
  await tester.pumpAndSettle();
  return r;
}

Future<void> _query(WidgetTester tester, {String from = '1', String to = '6'}) async {
  await tester.enterText(find.byKey(const ValueKey('invoiceSequence.from')), from);
  await tester.enterText(find.byKey(const ValueKey('invoiceSequence.to')), to);
  await tester.tap(find.byKey(const ValueKey('invoiceSequence.query')));
  await tester.pumpAndSettle();
}

Future<void> _chooseEnvironment(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(const ValueKey('invoiceSequence.environment')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> _voidRange(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('invoiceSequence.void')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('invoiceSequence.void.from')), '4');
  await tester.enterText(find.byKey(const ValueKey('invoiceSequence.void.to')), '4');
  await tester.enterText(find.byKey(const ValueKey('invoiceSequence.void.reason')), _reason);
  await tester.tap(find.byKey(const ValueKey('invoiceSequence.void.confirm')));
  await tester.pumpAndSettle();
}

Future<void> _tapRow(WidgetTester tester, int number) async {
  await tester.tap(find.byKey(ValueKey('invoiceSequence.row.$number')));
  await tester.pumpAndSettle();
}

final _panel = find.byType(NfeFiscalPanel);
final _voidButton = find.byKey(const ValueKey('invoiceSequence.void'));
final _availability = find.byKey(const ValueKey('invoiceSequence.availability'));

void main() {
  setUpAll(() {
    Localization.load(const Locale('pt'), translations: Translations(_load('pt')));
  });

  testWidgets('cada linha mostra o texto da situação (os seis)', (tester) async {
    final repo = await _pump(tester);
    await _query(tester);
    expect(repo.queries.single, const InvoiceSequenceQuery(serie: 1, environment: 'H', from: 1, to: 6));
    const texts = {
      1: 'Cancelada',
      2: 'Autorizada',
      3: 'Denegada',
      4: 'Inutilizada',
      5: 'Número gerado — em uso por um pedido, sem registro do fisco',
      6: 'Faltando',
    };
    for (final MapEntry(key: n, value: text) in texts.entries) {
      final row = find.byKey(ValueKey('invoiceSequence.row.$n'));
      expect(find.descendant(of: row, matching: find.text(text)), findsOneWidget, reason: 'linha $n');
      // o número na frente da linha (SetesRowCode — SETES-APP#2 e #3)
      expect(find.descendant(of: row, matching: find.byWidgetPredicate((w) => w is SetesRowCode && w.code == '$n')),
          findsOneWidget, reason: 'linha $n');
    }
    // Q-NFE-P3-6: a linha não traz o id do pedido
    expect(find.textContaining('3440'), findsNothing);
  });

  testWidgets('filtro inválido: a tela diz o erro e não consulta', (tester) async {
    final repo = await _pump(tester);
    await _query(tester, from: '1', to: '1001');
    expect(repo.queries, isEmpty);
    expect(find.text('Peça no máximo 1000 números por vez'), findsOneWidget);
  });

  testWidgets('não admin: o botão some, sem mensagem, e o ambiente começa vazio', (tester) async {
    final repo = await _pump(tester, repo: _FakeRepo()..access = const Right(NfeEmitterAccess.notAdmin()));
    expect(_voidButton, findsNothing);
    expect(_availability, findsNothing);
    await _query(tester);
    expect(repo.queries, isEmpty);
    expect(find.text('Escolha o ambiente: homologação ou produção'), findsOneWidget);
  });

  testWidgets('habilitação em H: o botão em H; em P some e a tela diz por quê', (tester) async {
    await _pump(tester);
    expect(_voidButton, findsOneWidget);
    expect(_availability, findsNothing);
    await _chooseEnvironment(tester, 'Produção');
    expect(_voidButton, findsNothing);
    expect(find.text('A inutilização vale só para o ambiente em uso pelo modelo 55 (Homologação)'), findsOneWidget);
  });

  testWidgets('55 desabilitado e emitente ilegível: o botão some e a tela diz por quê', (tester) async {
    await _pump(tester, repo: _FakeRepo()..access = const Right(NfeEmitterAccess.notEnabled()));
    expect(_voidButton, findsNothing);
    expect(find.text('A inutilização não está disponível: o modelo 55 não está habilitado'), findsOneWidget);
  });

  testWidgets('emitente indisponível: o botão some e a tela diz por quê', (tester) async {
    await _pump(tester,
        repo: _FakeRepo()..access = const Left(Failure(message: 'x', statusCode: 503, code: 'SESSION_UNAVAILABLE')));
    expect(_voidButton, findsNothing);
    expect(find.text('Não foi possível ler o emitente na nfe-api: a inutilização não está disponível agora'),
        findsOneWidget);
  });

  testWidgets('o motivo curto não sai do diálogo', (tester) async {
    final repo = await _pump(tester);
    await tester.tap(_voidButton);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('invoiceSequence.void.from')), '4');
    await tester.enterText(find.byKey(const ValueKey('invoiceSequence.void.to')), '4');
    await tester.enterText(find.byKey(const ValueKey('invoiceSequence.void.reason')), 'curto');
    await tester.tap(find.byKey(const ValueKey('invoiceSequence.void.confirm')));
    await tester.pumpAndSettle();
    expect(repo.voids, isEmpty);
    expect(find.text('O motivo precisa ter de 15 a 255 caracteres'), findsOneWidget);
  });

  testWidgets('422 da nfe-api: a tela mostra a régua e a frase dela', (tester) async {
    final repo = _FakeRepo()
      ..voidResults.add(const Left(Failure(
          message: 'A inutilização não foi aceita pela nfe-api', statusCode: 422, code: 'FISCAL_DOCUMENT_INVALID',
          fields: [FailureField(field: 'to', message: 'Acima do último número gerado')])));
    await _pump(tester, repo: repo);
    await _voidRange(tester);
    expect(repo.voids.single, const NumberVoidRequest(serie: 1, from: 4, to: 4, reason: _reason));
    expect(find.textContaining('A inutilização não foi aceita\nA inutilização não foi aceita pela nfe-api'), findsOneWidget);
    expect(find.textContaining('Acima do último número gerado'), findsOneWidget);
  });

  testWidgets('502 com next: a tela oferece o reenvio com o ano do pedido pendente', (tester) async {
    final repo = _FakeRepo()
      ..voidResults.addAll(const [
        Left(Failure(message: 'O fisco não respondeu', statusCode: 502, code: 'FISCAL_AUTHORITY_UNKNOWN_RESPONSE', fields: [
          FailureField(field: 'voidId', message: 'ID41261251945800013055001000000004000000004'),
          FailureField(field: 'next', message: 'resend-same-range'),
        ])),
        Right(NumberVoidResult(serie: 1, from: 4, to: 4, year: 2026, authorityCode: '563')),
      ]);
    await _pump(tester, repo: repo);
    await _query(tester);
    await _voidRange(tester);
    expect(find.text('O fisco não respondeu: a faixa ficou pendente. Reenvie a mesma faixa'), findsOneWidget);
    await tester.tap(find.text('Reenviar a mesma faixa (ano 2026)'));
    await tester.pumpAndSettle();
    expect(repo.voids.last, const NumberVoidRequest(serie: 1, from: 4, to: 4, reason: _reason, year: 2026));
    expect(find.text('Faixa inutilizada: série 1, do número 4 ao 4'), findsOneWidget);
    // D-NE309: refaz a consulta depois do 201
    expect(repo.queries, hasLength(2));
  });

  group('linha → "No fisco" (mudança 4)', () {
    testWidgets('a autorizada abre o painel sem ação, e o DANFE sai do botão dele', (tester) async {
      final nfe = _NfeMock();
      when(() => nfe.getView(3437)).thenAnswer((_) async => _view(3437, 'K2'));
      when(() => nfe.danfe(3437)).thenAnswer((_) async => 'JVBERi0=');
      await _pump(tester, nfe: nfe);
      await _query(tester);
      await _tapRow(tester, 2);
      final panel = tester.widget<NfeFiscalPanel>(_panel);
      expect(panel.invoiceId, 3437);
      expect(panel.canTransmit, isFalse);
      expect(panel.canConsult, isFalse);
      expect(panel.onCancelAtAuthority, isNull);
      expect(panel.onApplyLocalCancel, isNull);
      expect(find.text('No fisco — nota nº 2'), findsOneWidget);
      await tester.ensureVisible(find.text('DANFE'));
      await tester.tap(find.text('DANFE'));
      await tester.pumpAndSettle();
      verify(() => nfe.danfe(3437)).called(1);
    });

    testWidgets('a inutilizada e a faltando sem pedido não abrem nada', (tester) async {
      final nfe = _NfeMock();
      await _pump(tester, nfe: nfe);
      await _query(tester);
      await _tapRow(tester, 4);
      await _tapRow(tester, 6);
      expect(_panel, findsNothing);
      verifyNever(() => nfe.getView(any()));
    });

    testWidgets('número de vida anterior (chave diferente ou sem tentativa) avisa e não abre o painel', (tester) async {
      final nfe = _NfeMock();
      when(() => nfe.getView(3436)).thenAnswer((_) async => _view(3436, 'K-NOVA'));
      when(() => nfe.getView(3438)).thenAnswer((_) async => _view(3438, null));
      await _pump(tester, nfe: nfe);
      await _query(tester);
      const message = 'Este número é de uma vida anterior da nota: o DANFE dele não está disponível aqui';
      await _tapRow(tester, 1);
      expect(find.text(message), findsOneWidget);
      expect(_panel, findsNothing);
      await tester.tap(find.text('OK').last);
      await tester.pumpAndSettle();
      await _tapRow(tester, 3);
      expect(find.text(message), findsOneWidget);
      expect(_panel, findsNothing);
    });

    testWidgets('falha ao ler a voz mostra a falha e não abre o painel', (tester) async {
      final nfe = _NfeMock();
      when(() => nfe.getView(3437)).thenThrow(const NetworkFailure(detail: 'NETWORK · nfe-api'));
      await _pump(tester, nfe: nfe);
      await _query(tester);
      await _tapRow(tester, 2);
      expect(_panel, findsNothing);
      expect(find.textContaining('NETWORK · nfe-api'), findsOneWidget);
    });

    testWidgets('o número em uso abre o "No fisco" do pedido ao lado, sem comparar chave', (tester) async {
      final nfe = _NfeMock();
      when(() => nfe.getView(3440)).thenAnswer((_) async => _view(3440, null));
      await _pump(tester, nfe: nfe);
      await _query(tester);
      await _tapRow(tester, 5);
      expect(tester.widget<NfeFiscalPanel>(_panel).invoiceId, 3440);
      expect(find.text('No fisco — nota nº 5'), findsOneWidget);
    });
  });
}
