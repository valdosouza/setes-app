// NFE.E1.P1 mudanças 4 e 5 (T2, a parte de tela): a seção "No fisco" da NF-e
// do pedido e da devolução. O que este teste fixa:
// (1) o selo da D-NE280 no detalhe ("Sem NF-e", "NF-e {número}", "Denegada"
//     na cor de erro) e a homologação sinalizada;
// (2) os botões pelo `state` do SERVIDOR e pelo que a página do módulo passou
//     (o privilégio do ramo): Transmitir só nos estados transmissíveis e com
//     TRANSMITIR; Consultar só com tentativa e CONSULTAR; "Cancelar NF-e no
//     fisco" só na autorizada e só quando a página dá o callback (a devolução
//     não dá — Q-P10-1); "Aplicar o cancelamento na nota" só com
//     `localCancelPending`;
// (3) o aviso dos 7 dias (D-NE279) só antes de transmitir;
// (4) documento com a nota cancelada: nada que mude a nota, documentos abrem;
// (5) a voz indisponível é dita como tal, sem botões;
// (6) o diálogo do cancelamento no fisco exige 15 caracteres (TJust) e o de
//     sempre segue sem mínimo;
// (7) NFE.E1.P2 mudança 5 (Q-NFE-P2-2): o PAINEL não vai ao fisco para
//     cancelar — entrega o clique à página, que lê o plano antes; o diálogo do
//     botão de um documento leva o título do documento e o mínimo de 15 só na
//     NF-e (RF-NFE-80).

import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
// Carga direta das traduções no teste (sem o widget EasyLocalization) —
// mesmo recurso do service_order_fiscal_section_test.
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/shared/billing/cancel_invoice_dialog.dart';
import 'package:setes_web/app/shared/fiscal/fiscal.dart';
import 'package:setes_widgets/setes_widgets.dart';

Map<String, dynamic> _load(String lang) =>
    jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;

final _today = DateTime(2026, 12, 5, 10);

const _authorized = NfeFiscalView(
  state: FiscalState.authorized,
  currentAttempt: 1,
  transmissions: [
    NfeTransmission(
        attempt: 1,
        environment: 'P',
        lastKind: 'A',
        lastCode: '100',
        number: '3437',
        protocol: '141260000753808',
        accessKey: '41261212345678000199550010000034371000034371'),
  ],
  voices: [NfeVoice(attempt: 1, event: 1, kind: 'A', authorityCode: '100', source: 'P')],
  xmlAvailable: true,
  danfeAvailable: true,
);

const _neverSent = NfeFiscalView();

class _NfeMock extends Mock implements NfeDatasource {}

/// Falso do aviso ao ERP (NFE.E1.P7): grava o id de cada cópia pedida.
class _NoticeFake implements FiscalNumberDatasource {
  final calls = <int>[];

  @override
  Future<FiscalNumberResult> copy(int orderId) async {
    calls.add(orderId);
    return FiscalNumberResult(orderId: orderId);
  }
}

/// Liga todos os callbacks e grava quem foi chamado.
class _Calls {
  final list = <String>[];
}

Future<_Calls> _pump(
  WidgetTester tester,
  NfeFiscalState state, {
  bool canTransmit = true,
  bool canConsult = true,
  bool withCancel = true,
  bool withApply = true,
  bool documentCancelled = false,
  String? dtEmission,
  bool settle = true,
}) async {
  final calls = _Calls();
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: NfeFiscalSection(
          state: state,
          today: _today,
          dtEmission: dtEmission,
          documentCancelled: documentCancelled,
          canTransmit: canTransmit,
          canConsult: canConsult,
          onTransmit: () => calls.list.add('transmit'),
          onRefresh: () => calls.list.add('refresh'),
          onReconfirm: () => calls.list.add('reconfirm'),
          onXml: () => calls.list.add('xml'),
          onDanfe: () => calls.list.add('danfe'),
          onCancelAtAuthority: withCancel ? () => calls.list.add('cancel') : null,
          onApplyLocalCancel: withApply ? () => calls.list.add('apply') : null,
        ),
      ),
    ),
  ));
  settle ? await tester.pumpAndSettle() : await tester.pump();
  return calls;
}

void main() {
  setUpAll(() {
    Localization.load(const Locale('pt'), translations: Translations(_load('pt')));
  });

  group('selo (D-NE280) e dados da tentativa', () {
    testWidgets('nunca transmitida: "Sem NF-e", Transmitir e nada de Consultar', (tester) async {
      final calls = await _pump(tester, const NfeFiscalState(view: _neverSent));
      expect(find.text('Sem NF-e'), findsOneWidget);
      expect(find.text('Consultar'), findsNothing);
      expect(find.text('Cancelar NF-e no fisco'), findsNothing);
      await tester.tap(find.text('Transmitir'));
      expect(calls.list, ['transmit']);
    });

    testWidgets('autorizada: "NF-e 3437", protocolo, chave e a linha do tempo', (tester) async {
      await _pump(tester, const NfeFiscalState(view: _authorized));
      expect(find.text('NF-e 3437'), findsOneWidget);
      expect(find.text('Protocolo: 141260000753808'), findsOneWidget);
      expect(find.text('Chave de Acesso da NF-e'), findsOneWidget);
      expect(find.text('Voz do fisco'), findsOneWidget);
      expect(find.text('Transmitir'), findsNothing);
    });

    testWidgets('homologação é sinalizada no selo', (tester) async {
      await _pump(
          tester,
          const NfeFiscalState(
              view: NfeFiscalView(
                  state: FiscalState.authorized,
                  currentAttempt: 1,
                  transmissions: [NfeTransmission(attempt: 1, environment: 'H', number: '3')])));
      expect(find.text('NF-e 3 · Homologação'), findsOneWidget);
    });

    testWidgets('denegada: "Denegada" na cor de erro e sem Transmitir', (tester) async {
      await _pump(
          tester,
          const NfeFiscalState(
              view: NfeFiscalView(
                  state: FiscalState.denied,
                  currentAttempt: 1,
                  transmissions: [NfeTransmission(attempt: 1, environment: 'P', lastKind: 'D', lastCode: '302')])));
      final seal = tester.widget<SetesText>(find.widgetWithText(SetesText, 'Denegada').first);
      final context = tester.element(find.text('Denegada').first);
      expect(seal.style?.color, Theme.of(context).colorScheme.error);
      expect(find.text('Transmitir'), findsNothing);
    });
  });

  group('botões pelo estado do servidor e pelo privilégio que a página passou', () {
    testWidgets('autorizada com tudo: Consultar, XML, DANFE e Cancelar NF-e no fisco chamam cada um o seu', (tester) async {
      final calls = await _pump(tester, const NfeFiscalState(view: _authorized));
      for (final label in ['Consultar', 'XML', 'DANFE', 'Cancelar NF-e no fisco']) {
        await tester.tap(find.text(label));
      }
      expect(calls.list, ['refresh', 'xml', 'danfe', 'cancel']);
    });

    testWidgets('devolução (sem o callback do cancelar — Q-P10-1): nada de "Cancelar NF-e no fisco"', (tester) async {
      await _pump(tester, const NfeFiscalState(view: _authorized), withCancel: false, withApply: false);
      expect(find.text('Cancelar NF-e no fisco'), findsNothing);
      expect(find.text('Consultar'), findsOneWidget);
    });

    testWidgets('sem TRANSMITIR não há Transmitir; sem CONSULTAR não há Consultar', (tester) async {
      await _pump(tester, const NfeFiscalState(view: _neverSent), canTransmit: false);
      expect(find.text('Transmitir'), findsNothing);
      await _pump(tester, const NfeFiscalState(view: _authorized), canConsult: false);
      expect(find.text('Consultar'), findsNothing);
    });

    testWidgets('rejeitada: transmite de novo e consulta', (tester) async {
      await _pump(
          tester,
          const NfeFiscalState(
              view: NfeFiscalView(
                  state: FiscalState.rejected,
                  currentAttempt: 1,
                  transmissions: [NfeTransmission(attempt: 1, lastKind: 'R', lastCode: '778')])));
      expect(find.text('Transmitir'), findsOneWidget);
      expect(find.text('Consultar'), findsOneWidget);
      expect(find.text('Código do fisco: 778'), findsOneWidget);
    });

    testWidgets('Reconferir só depois do 217 e com TRANSMITIR', (tester) async {
      const inFlight = NfeFiscalView(
          state: FiscalState.inFlight, currentAttempt: 1, transmissions: [NfeTransmission(attempt: 1)]);
      await _pump(tester, const NfeFiscalState(view: inFlight));
      expect(find.text('Reconferir no fisco'), findsNothing);
      final calls = await _pump(tester, const NfeFiscalState(view: inFlight, reconfirmOffered: true));
      await tester.tap(find.text('Reconferir no fisco'));
      expect(calls.list, ['reconfirm']);
      await _pump(tester, const NfeFiscalState(view: inFlight, reconfirmOffered: true), canTransmit: false);
      expect(find.text('Reconferir no fisco'), findsNothing);
    });

    testWidgets('fisco cancelou e a nota não: aviso e "Aplicar o cancelamento na nota"', (tester) async {
      const cancelled = NfeFiscalView(
          state: FiscalState.cancelled,
          currentAttempt: 1,
          transmissions: [NfeTransmission(attempt: 1, environment: 'P', number: '3436')],
          localCancelPending: true,
          danfeAvailable: true);
      final calls = await _pump(tester, const NfeFiscalState(view: cancelled));
      expect(find.textContaining('A NF-e foi cancelada no fisco'), findsOneWidget);
      await tester.tap(find.text('Aplicar o cancelamento na nota'));
      expect(calls.list, ['apply']);
      expect(find.text('Cancelar NF-e no fisco'), findsNothing);

      await _pump(tester, const NfeFiscalState(view: cancelled), withApply: false);
      expect(find.text('Aplicar o cancelamento na nota'), findsNothing);
      expect(find.text('A NF-e foi cancelada no fisco, mas a nota ainda não foi cancelada no sistema.'), findsOneWidget);
    });

    testWidgets('documento com a nota cancelada: nada muda a nota, o DANFE abre', (tester) async {
      await _pump(tester, const NfeFiscalState(view: _neverSent), documentCancelled: true);
      expect(find.text('Transmitir'), findsNothing);
      await _pump(
          tester,
          const NfeFiscalState(
              view: NfeFiscalView(
                  state: FiscalState.cancelled,
                  currentAttempt: 1,
                  transmissions: [NfeTransmission(attempt: 1)],
                  localCancelPending: true,
                  danfeAvailable: true)),
          documentCancelled: true);
      expect(find.text('Aplicar o cancelamento na nota'), findsNothing);
      expect(find.text('DANFE'), findsOneWidget);
    });

    testWidgets('ato em voo: os botões travam', (tester) async {
      await _pump(tester, const NfeFiscalState(view: _authorized, busy: true), settle: false);
      final buttons = tester.widgetList<SetesButton>(find.byType(SetesButton));
      expect(buttons, hasLength(4)); // Consultar, XML, DANFE, Cancelar NF-e no fisco
      expect(buttons.every((b) => b.onPressed == null), isTrue);
    });
  });

  group('aviso dos 7 dias (D-NE279)', () {
    testWidgets('faturada há 8 dias e por transmitir: avisa; há 6, não', (tester) async {
      await _pump(tester, const NfeFiscalState(view: _neverSent), dtEmission: '2026-11-27');
      expect(find.textContaining('fora de prazo'), findsOneWidget);
      await _pump(tester, const NfeFiscalState(view: _neverSent), dtEmission: '2026-11-29');
      expect(find.textContaining('fora de prazo'), findsNothing);
    });

    testWidgets('já autorizada não avisa', (tester) async {
      await _pump(tester, const NfeFiscalState(view: _authorized), dtEmission: '2026-11-01');
      expect(find.textContaining('fora de prazo'), findsNothing);
    });
  });

  testWidgets('voz indisponível: dita como tal, sem botões', (tester) async {
    await _pump(tester, const NfeFiscalState(failure: Failure(message: 'Fisco indisponível', statusCode: 503)));
    expect(find.text('Situação fiscal indisponível: Fisco indisponível'), findsOneWidget);
    expect(find.text('Transmitir'), findsNothing);
    expect(find.text('Consultar'), findsNothing);
  });

  // NFE.E1.P2 mudança 5 (Q-NFE-P2-2): nenhuma tela vai ao fisco sem o plano
  group('o painel entrega o clique do cancelar à página (NFE.E1.P2)', () {
    Future<({_NfeMock nfe, List<String> clicks})> pumpPanel(WidgetTester tester, NfeFiscalView view,
        {bool withCallbacks = true}) async {
      final nfe = _NfeMock();
      when(() => nfe.getView(any())).thenAnswer((_) async => view);
      final clicks = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: NfeFiscalPanel(
              invoiceId: 3437,
              datasource: nfe,
              today: _today,
              onCancelAtAuthority: withCallbacks ? () => clicks.add('cancel') : null,
              onApplyLocalCancel: withCallbacks ? () => clicks.add('apply') : null,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return (nfe: nfe, clicks: clicks);
    }

    testWidgets('"Cancelar NF-e no fisco" chama a página; a nfe-api não é chamada para cancelar', (tester) async {
      final t = await pumpPanel(tester, _authorized);
      await tester.ensureVisible(find.text('Cancelar NF-e no fisco'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar NF-e no fisco'));
      await tester.pumpAndSettle();

      expect(t.clicks, ['cancel']);
      expect(find.byType(CancelInvoiceDialog), findsNothing, reason: 'o motivo é pedido pela página, depois do plano');
      verifyNever(() => t.nfe.cancel(any(), any()));
      verify(() => t.nfe.getView(3437)).called(1);
    });

    testWidgets('o fisco cancelou e a nota não: "Aplicar o cancelamento na nota" chama a página', (tester) async {
      final t = await pumpPanel(
          tester,
          const NfeFiscalView(
              state: FiscalState.cancelled,
              currentAttempt: 1,
              transmissions: [NfeTransmission(attempt: 1, environment: 'P', number: '3436')],
              localCancelPending: true));
      await tester.tap(find.text('Aplicar o cancelamento na nota'));
      expect(t.clicks, ['apply']);
    });

    testWidgets('sem os callbacks (interface sem CANCELAR; a devolução): nenhum cancelar no painel', (tester) async {
      await pumpPanel(tester, _authorized, withCallbacks: false);
      expect(find.text('NF-e 3437'), findsOneWidget);
      expect(find.textContaining('Cancelar'), findsNothing);
    });

    test('a peça não tem caminho direto ao fisco para cancelar (fonte)', () {
      final section = File('lib/app/shared/fiscal/nfe_fiscal_section.dart').readAsStringSync();
      expect(section, isNot(contains('canCancelAtAuthority')));
      expect(section, isNot(contains('_askCancel')));
      expect(section, isNot(contains('_cubit.cancel(')));
      expect(section, contains('onCancelAtAuthority: widget.onCancelAtAuthority,'));
    });
  });

  group('diálogo do botão de um documento (NFE.E1.P2; RF-NFE-80)', () {
    Future<List<String?>> openDialog(WidgetTester tester, InvoiceBranch branch) async {
      final results = <String?>[];
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => SetesButton(
            label: 'abrir',
            onPressed: () async => results.add(await showAuthorityCancelDialog(context, '1901', branch)),
          ),
        ),
      ));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      return results;
    }

    testWidgets('botão da NF-e: o título da NF-e e o mínimo de 15 caracteres', (tester) async {
      final results = await openDialog(tester, InvoiceBranch.merchandise);
      expect(find.text('Cancelar no fisco a NF-e do documento 1901'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'curto');
      await tester.tap(find.text('Cancelar no fisco'));
      await tester.pumpAndSettle();
      expect(find.text('O motivo deve ter pelo menos 15 caracteres'), findsWidgets);
      expect(results, isEmpty);
    });

    testWidgets('botão da NFS-e: o título da NFS-e e sem mínimo (a nfse-api completa o curto)', (tester) async {
      final results = await openDialog(tester, InvoiceBranch.service);
      expect(find.text('Cancelar no fisco a NFS-e do documento 1901'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'curto');
      await tester.tap(find.text('Cancelar no fisco'));
      await tester.pumpAndSettle();
      expect(results, ['curto']);
    });
  });

  group('diálogo do cancelamento', () {
    Future<List<String?>> openDialog(WidgetTester tester, {int? minLength}) async {
      final results = <String?>[];
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => SetesButton(
            label: 'abrir',
            onPressed: () async => results.add(await showCancelInvoiceDialog(
              context,
              '3437',
              titleKey: minLength == null ? 'forms.billing.cancelInvoiceTitle' : 'forms.fiscal.nfeCancelTitle',
              explainKey: minLength == null ? 'forms.billing.cancelInvoiceExplain' : 'forms.fiscal.nfeCancelExplain',
              confirmKey: minLength == null ? 'forms.billing.cancelInvoiceConfirm' : 'forms.fiscal.nfeCancelConfirm',
              minLength: minLength,
              tooShortKey: minLength == null ? null : 'forms.fiscal.nfeCancelReasonTooShort',
            )),
          ),
        ),
      ));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      return results;
    }

    testWidgets('no fisco: menos de 15 caracteres é pendência; 15 passa', (tester) async {
      final results = await openDialog(tester, minLength: nfeCancelReasonMin);
      expect(find.text('Cancelar no fisco a NF-e do documento 3437'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'curto');
      await tester.tap(find.text('Cancelar no fisco'));
      await tester.pumpAndSettle();
      expect(find.text('O motivo deve ter pelo menos 15 caracteres'), findsWidgets);
      expect(results, isEmpty);
      await tester.tap(find.text('OK').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Desistiu compra'); // 15 caracteres
      await tester.tap(find.text('Cancelar no fisco'));
      await tester.pumpAndSettle();
      expect(results, ['Desistiu compra']);
    });

    testWidgets('o de sempre (cancelar nota) segue sem mínimo', (tester) async {
      final results = await openDialog(tester);
      expect(find.text('Cancelar a nota do documento 3437'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'curto');
      await tester.tap(find.text('Cancelar nota'));
      await tester.pumpAndSettle();
      expect(results, ['curto']);
    });
  });

  // NFE.E1.P7 mudança 2 (D-NE302): o PAINEL entrega a porta do aviso ao cubit.
  group('o painel avisa o ERP depois do ato (NFE.E1.P7)', () {
    Future<_NfeMock> pumpPanel(WidgetTester tester, {FiscalNumberDatasource? notice}) async {
      final nfe = _NfeMock();
      when(() => nfe.getView(any())).thenAnswer((_) async => _neverSent);
      when(() => nfe.transmit(any())).thenAnswer(
          (_) async => const NfeTransmitResult(invoiceId: 3437, kind: 'A', number: '3437', authorityCode: '100'));
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: NfeFiscalPanel(
              invoiceId: 3437,
              datasource: nfe,
              fiscalNumber: notice,
              today: _today,
              canTransmit: true,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return nfe;
    }

    testWidgets('"Transmitir" no painel: a nfe-api transmite e o ERP é avisado da mesma nota', (tester) async {
      final notice = _NoticeFake();
      final nfe = await pumpPanel(tester, notice: notice);
      await tester.tap(find.text('Transmitir'));
      await tester.pumpAndSettle();
      verify(() => nfe.transmit(3437)).called(1);
      expect(notice.calls, [3437]);
    });

    testWidgets('datasource injetado e sem a porta: o painel monta sem o Modular e não avisa', (tester) async {
      final nfe = await pumpPanel(tester);
      await tester.tap(find.text('Transmitir'));
      await tester.pumpAndSettle();
      verify(() => nfe.transmit(3437)).called(1);
    });
  });
}
