// setes-app:PROD.E3.P1.T1 e PROD.E3.P2.T1 — a aba Estabelecimento:
//  - "Origem dos cadastros" (D-PR66): Web / ERP Desktop, obrigatória na inclusão;
//  - na edição só troca de ERP Desktop para Web, pelo salvar (D-PR73/D-PR76) —
//    o que trava é a origem GRAVADA, nunca a escolhida no rascunho;
//  - a seção da chave do sincronizador bloqueia e desbloqueia (D-PR43/D-PR48).
// Sem diálogo de motivo e sem botão "Encerrar a transição" (D-PR75/D-PR76).

import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/institutions/domain/entity/object_institution.dart';
import 'package:setes_web/app/modules/institutions/domain/entity/sync_api_key.dart';
import 'package:setes_web/app/modules/institutions/presentation/page/institution_page.dart';
import 'package:setes_web/app/modules/institutions/presentation/widget/institution_tab.dart';
import 'package:setes_widgets/setes_widgets.dart';

import 'support/fake_institution_datasource.dart';

const _hintStart = 'Só é possível trocar para Web';
const _activeKey = SyncApiKey(apiKey: 'chave-1', establishmentCode: '001', active: true);
const _blockedKey = SyncApiKey(apiKey: 'chave-1', establishmentCode: '001', active: false);

ObjectInstitution _recorded(String kind, {String? endedAt, String? endedBy}) => ObjectInstitution.fromJson({
      'id': 7,
      'schemaName': 'setes_cliente',
      'active': 'S',
      'sourceKind': kind,
      'transitionEndedAt': endedAt,
      'transitionEndedByName': endedBy,
      'entity': {'nameCompany': 'CLIENTE LTDA', 'nickTrade': 'Cliente'},
      'personType': 'J',
    });

/// Monta a aba como o formulário faz: o rascunho volta pelo onChanged e a aba
/// é remontada com ele. Devolve o último rascunho por [drafts].
Future<List<ObjectInstitution>> _pump(
  WidgetTester tester, {
  required ObjectInstitution value,
  required bool creating,
  FakeInstitutionDatasource? datasource,
}) async {
  tester.view.physicalSize = const Size(1200, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final drafts = <ObjectInstitution>[value];
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: StatefulBuilder(
        builder: (context, setState) => InstitutionTab(
          value: drafts.last,
          creating: creating,
          institutionId: creating ? null : drafts.last.id,
          datasource: datasource,
          onChanged: (draft) => setState(() => drafts.add(draft)),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return drafts;
}

SetesDropdown<String> _selector(WidgetTester tester) =>
    tester.widget<SetesDropdown<String>>(find.byType(SetesDropdown<String>));

Future<void> _choose(WidgetTester tester, String label) async {
  await tester.tap(find.byType(SetesDropdown<String>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  late Map<String, dynamic> pt;
  late Map<String, dynamic> en;

  setUpAll(() {
    pt = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
    en = jsonDecode(File('assets/translations/en.json').readAsStringSync()) as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(pt));
  });

  group('inclusão', () {
    testWidgets('o seletor nasce sem valor, com Web e ERP Desktop, e devolve a escolhida', (tester) async {
      final drafts = await _pump(tester, value: const ObjectInstitution(), creating: true);
      final selector = _selector(tester);
      expect(selector.label, 'Origem dos cadastros');
      expect(selector.value, isNull);
      expect(selector.enabled, isTrue);
      expect(selector.items, ['W', 'D']);
      expect(selector.items.map(selector.itemLabel!), ['Web', 'ERP Desktop']);
      expect(selector.validator!(null), isNotNull, reason: 'obrigatório na inclusão');
      expect(selector.validator!('W'), isNull);

      await _choose(tester, 'ERP Desktop');
      expect(drafts.last.sourceKind, 'D');
      await _choose(tester, 'Web');
      expect(drafts.last.sourceKind, 'W');
      expect(_selector(tester).enabled, isTrue, reason: 'na inclusão a escolha segue aberta');
    });

    testWidgets('sem aviso da troca, sem linha de troca e sem seção da chave', (tester) async {
      await _pump(tester, value: const ObjectInstitution(), creating: true);
      expect(find.textContaining(_hintStart), findsNothing);
      expect(find.textContaining('Trocada para Web'), findsNothing);
      expect(find.text('Bloquear chave'), findsNothing);
    });

    test('salvar sem escolher a origem para na pendência do campo; escolhida, passa', () {
      final pendency = institutionSourceKindPendency(creating: true, sourceKind: null);
      expect(pendency, (pt['register'] as Map)['requiredField'].toString().replaceAll('{}', 'Origem dos cadastros'));
      expect(pendency, contains('Origem dos cadastros'));
      expect(institutionSourceKindPendency(creating: true, sourceKind: 'W'), isNull);
      expect(institutionSourceKindPendency(creating: true, sourceKind: 'D'), isNull);
    });

    test('na edição o campo nunca pende (o gravado já existe; API antiga sem o campo não trava o salvar)', () {
      expect(institutionSourceKindPendency(creating: false, sourceKind: null), isNull);
      expect(institutionSourceKindPendency(creating: false, sourceKind: 'D'), isNull);
    });
  });

  group('edição — origem gravada Web', () {
    testWidgets('o seletor mostra Web e não deixa mudar; sem aviso', (tester) async {
      final drafts = await _pump(tester, value: _recorded('W'), creating: false);
      final selector = _selector(tester);
      expect(selector.value, 'W');
      expect(selector.enabled, isFalse);
      expect(find.text('Web'), findsOneWidget);
      expect(find.textContaining(_hintStart), findsNothing);

      await tester.tap(find.byType(SetesDropdown<String>));
      await tester.pumpAndSettle();
      expect(find.text('ERP Desktop'), findsNothing, reason: 'a lista não abre');
      expect(drafts, hasLength(1));
    });

    testWidgets('com troca feita, mostra a data (hora local) e o autor', (tester) async {
      const iso = '2026-11-22T18:30:00.000Z';
      await _pump(tester, value: _recorded('W', endedAt: iso, endedBy: 'Valdo'), creating: false);
      final local = DateTime.parse(iso).toLocal();
      String two(int n) => n.toString().padLeft(2, '0');
      final when = '${two(local.day)}/${two(local.month)}/${local.year} ${two(local.hour)}:${two(local.minute)}';
      expect(find.text('Trocada para Web em $when por Valdo'), findsOneWidget);
    });

    testWidgets('nativo web (sem troca) não mostra a linha de troca', (tester) async {
      await _pump(tester, value: _recorded('W'), creating: false);
      expect(find.textContaining('Trocada para Web'), findsNothing);
    });
  });

  group('edição — origem gravada ERP Desktop', () {
    testWidgets('o seletor fica aberto, mostra o aviso e oferece Web', (tester) async {
      final drafts = await _pump(tester, value: _recorded('D'), creating: false);
      final selector = _selector(tester);
      expect(selector.value, 'D');
      expect(selector.enabled, isTrue);
      expect(selector.validator, isNull);
      expect(find.textContaining(_hintStart), findsOneWidget);

      await _choose(tester, 'Web');
      expect(drafts.last.sourceKind, 'W');
      expect(drafts.last.recordedSourceKind, 'D');
      expect(drafts.last.toJson(creating: false)['sourceKind'], 'W', reason: 'a troca vai no PUT do salvar (D-PR76)');
    });

    testWidgets('escolher Web NÃO trava o campo antes do salvar — dá para voltar a ERP Desktop', (tester) async {
      final drafts = await _pump(tester, value: _recorded('D'), creating: false);
      await _choose(tester, 'Web');
      expect(_selector(tester).enabled, isTrue);
      expect(find.textContaining(_hintStart), findsOneWidget);

      await _choose(tester, 'ERP Desktop');
      expect(drafts.last.sourceKind, 'D');
    });
  });

  group('chave do sincronizador — bloquear e desbloquear', () {
    testWidgets('chave ativa: mostra "Ativa" e "Bloquear chave"; confirmar bloqueia e o estado vira "Bloqueada"',
        (tester) async {
      final datasource = FakeInstitutionDatasource(syncKey: _activeKey);
      await _pump(tester, value: _recorded('D'), creating: false, datasource: datasource);
      expect(find.text('Ativa'), findsOneWidget);
      expect(find.text('Bloquear chave'), findsOneWidget);
      expect(find.text('Desbloquear chave'), findsNothing);

      await tester.tap(find.text('Bloquear chave'));
      await tester.pumpAndSettle();
      expect(find.textContaining('faz o ERP Desktop parar de enviar dados'), findsOneWidget);
      expect(datasource.switches, isEmpty, reason: 'nada acontece antes da confirmação');

      await tester.tap(find.text('Bloquear chave').last);
      await tester.pumpAndSettle();
      expect(datasource.switches, [(7, false)]);
      expect(find.text('Bloqueada'), findsOneWidget);
      expect(find.text('Desbloquear chave'), findsOneWidget);
    });

    testWidgets('cancelar a confirmação não bloqueia', (tester) async {
      final datasource = FakeInstitutionDatasource(syncKey: _activeKey);
      await _pump(tester, value: _recorded('D'), creating: false, datasource: datasource);
      await tester.tap(find.text('Bloquear chave'));
      await tester.pumpAndSettle();
      await tester.tap(find.text((pt['register'] as Map)['cancel'] as String));
      await tester.pumpAndSettle();
      expect(datasource.switches, isEmpty);
      expect(find.text('Ativa'), findsOneWidget);
    });

    testWidgets('chave bloqueada em ERP Desktop: "Desbloquear chave" retoma a mesma chave, sem confirmação',
        (tester) async {
      final datasource = FakeInstitutionDatasource(syncKey: _blockedKey);
      await _pump(tester, value: _recorded('D'), creating: false, datasource: datasource);
      expect(find.text('Bloqueada'), findsOneWidget);
      expect(find.text('Bloquear chave'), findsNothing);

      await tester.tap(find.text('Desbloquear chave'));
      await tester.pumpAndSettle();
      expect(datasource.switches, [(7, true)]);
      expect(find.text('Ativa'), findsOneWidget);
      expect(find.text('Bloquear chave'), findsOneWidget);
    });

    testWidgets('a origem escolhida no rascunho não esconde o "Desbloquear": vale a GRAVADA', (tester) async {
      final datasource = FakeInstitutionDatasource(syncKey: _blockedKey);
      await _pump(tester, value: _recorded('D'), creating: false, datasource: datasource);
      await _choose(tester, 'Web');
      expect(find.text('Desbloquear chave'), findsOneWidget);
    });

    testWidgets('falha da API ao bloquear: o estado não muda', (tester) async {
      final datasource = FakeInstitutionDatasource(
          syncKey: _activeKey, switchFailure: const Failure(message: 'Estabelecimento sem chave'));
      await _pump(tester, value: _recorded('D'), creating: false, datasource: datasource);
      await tester.tap(find.text('Bloquear chave'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bloquear chave').last);
      await tester.pumpAndSettle();
      expect(datasource.switches, [(7, false)]);
      expect(find.text('Estabelecimento sem chave'), findsOneWidget);
      expect(find.text('Bloqueada'), findsNothing);
    });

    testWidgets('gravado Web com a chave bloqueada: mostra "Bloqueada" e nenhum botão de desbloquear',
        (tester) async {
      final datasource = FakeInstitutionDatasource(syncKey: _blockedKey);
      await _pump(tester, value: _recorded('W'), creating: false, datasource: datasource);
      expect(find.text('Bloqueada'), findsOneWidget);
      expect(find.text('Desbloquear chave'), findsNothing);
      expect(find.text('Bloquear chave'), findsNothing);
    });

    testWidgets('gravado Web sem chave: a seção não aparece — nem "Gerar chave"', (tester) async {
      final datasource = FakeInstitutionDatasource();
      await _pump(tester, value: _recorded('W'), creating: false, datasource: datasource);
      expect(find.text((pt['forms'] as Map)['institution']['syncApiKeyGenerate'] as String), findsNothing);
      expect(find.text((pt['forms'] as Map)['institution']['syncApiKeySection'] as String), findsNothing);
    });

    testWidgets('gravado ERP Desktop sem chave: "Gerar chave" segue lá', (tester) async {
      final datasource = FakeInstitutionDatasource();
      await _pump(tester, value: _recorded('D'), creating: false, datasource: datasource);
      expect(find.text((pt['forms'] as Map)['institution']['syncApiKeyGenerate'] as String), findsOneWidget);
    });
  });

  test('as chaves novas existem em pt e en, com os textos da D-PR66', () {
    const keys = [
      'sourceKind', 'sourceKindWeb', 'sourceKindDesktop', 'sourceKindHint', 'sourceKindSwitched',
      'syncApiKeyActive', 'syncApiKeyBlocked', 'syncApiKeyBlock', 'syncApiKeyUnblock',
      'syncApiKeyBlockConfirm', 'syncApiKeyBlockedDone', 'syncApiKeyUnblockedDone',
    ];
    final ptForm = (pt['forms'] as Map)['institution'] as Map;
    final enForm = (en['forms'] as Map)['institution'] as Map;
    for (final key in keys) {
      expect([key, (ptForm[key] as String?)?.isNotEmpty], [key, true]);
      expect([key, (enForm[key] as String?)?.isNotEmpty], [key, true]);
    }
    expect(ptForm['sourceKind'], 'Origem dos cadastros');
    expect(ptForm['sourceKindWeb'], 'Web');
    expect(ptForm['sourceKindDesktop'], 'ERP Desktop');
    expect('{}'.allMatches(ptForm['sourceKindSwitched'] as String), hasLength(2));
    expect('{}'.allMatches(enForm['sourceKindSwitched'] as String), hasLength(2));
    // D-PR75/D-PR76: sem ato e sem motivo — nenhuma chave de "encerrar a transição"
    expect(ptForm.keys.where((k) => k.toString().toLowerCase().contains('transition')), isEmpty);
  });
}
