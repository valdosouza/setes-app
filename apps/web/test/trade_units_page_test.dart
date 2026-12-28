// PROD.E2.P3.T2 (ficha `projetos/setes-app/SUBJECT/PROD/ficha-prod-e2-p3-unidades-gtin.md`, ordem item 3): a sub-rota "Unidades e
// GTIN" — grade de níveis, designações (só de nível GRAVADO — decisão do Valdo de 2026-11-20; ausente = mantém, A-PR2), prévia
// fiscal com avisos sem bloquear (decisão do Valdo de 2026-11-20; RF-NFE-10/11), GTIN pelo espelho Dart e os 409 da API
// (`GTIN_TAKEN` com o id do outro produto — D-PR19; `TRADE_UNIT_DUPLICATE` — D-PR31; `TRADE_UNIT_DESIGNATED` — D-PR30;
// `TRADE_UNIT_BASE_LOCKED` — D-PR40/42). Montagem no molde do `merchandise_page_test.dart` (Modular.init com binds mocktail;
// traduções pt reais); bloc e casos de uso REAIS sobre o repositório simulado; contrato de setes-api (branch merchandise, cdf7eeb).

import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart' hide Bind;
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/modules/merchandise/data/datasource/merchandise_lookup_datasource.dart';
import 'package:setes_web/app/modules/merchandise/domain/entity/merchandise_entity.dart';
import 'package:setes_web/app/modules/merchandise/domain/entity/trade_unit_entity.dart';
import 'package:setes_web/app/modules/merchandise/domain/repository/merchandise_repository.dart';
import 'package:setes_web/app/modules/merchandise/domain/usecase/merchandise_get.dart';
import 'package:setes_web/app/modules/merchandise/domain/usecase/merchandise_trade_units_get.dart';
import 'package:setes_web/app/modules/merchandise/domain/usecase/merchandise_trade_units_put.dart';
import 'package:setes_web/app/modules/merchandise/presentation/bloc/trade_units_bloc.dart';
import 'package:setes_web/app/modules/merchandise/presentation/page/trade_units_page.dart';
import 'package:setes_web/app/shared/session/current_interface.dart';
import 'package:setes_widgets/setes_widgets.dart';

class _RepoMock extends Mock implements MerchandiseRepository {}

class _LookupMock extends Mock implements MerchandiseLookupDatasource {}

class _FakeInput extends Fake implements MerchandiseTradeUnitsInput {}

class _PageModule extends Module {
  _PageModule(this._repo, this._lookup);
  final MerchandiseRepository _repo;
  final MerchandiseLookupDatasource _lookup;

  @override
  List<Bind> get binds => [
        Bind.factory<TradeUnitsBloc>((_) => TradeUnitsBloc(
              getMerchandise: MerchandiseGet(repository: _repo),
              getTradeUnits: MerchandiseTradeUnitsGet(repository: _repo),
              putTradeUnits: MerchandiseTradeUnitsPut(repository: _repo),
            )),
        Bind.instance<MerchandiseLookupDatasource>(_lookup),
      ];
}

const _header = MerchandiseFull(id: 7, identifier: 'A-7', description: 'Parafuso');

const _un = MerchandiseTradeUnit(
    level: 1, measureId: 1, measureAbbreviation: 'UN', measureDescription: 'Unidade', factor: 1, gtin: '7891234567895');
const _cx = MerchandiseTradeUnit(level: 2, measureId: 2, measureAbbreviation: 'CX', measureDescription: 'Caixa', factor: 12);
const _units = MerchandiseTradeUnits(levels: [_un, _cx], taxableTradeLevel: 2);

const _measures = [
  MerchandiseLookup(id: 1, abbreviation: 'UN', description: 'Unidade'),
  MerchandiseLookup(id: 3, abbreviation: 'PC', description: 'Peça'),
];

late _RepoMock _repo;
late _LookupMock _lookup;
late List<String> _navigated;

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 2400);
  tester.view.devicePixelRatio = 1;
  Modular.init(_PageModule(_repo, _lookup));
  addTearDown(() {
    try {
      Modular.destroy();
    } catch (_) {}
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(MaterialApp(home: TradeUnitsPage(merchandiseId: 7, navigate: _navigated.add)));
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Finder _fieldAt(String label, int index) => find
    .descendant(of: find.byWidgetPredicate((w) => w is SetesTextField && w.label == label), matching: find.byType(EditableText))
    .at(index);

Future<void> _type(WidgetTester tester, String label, int index, String text) async {
  await tester.enterText(_fieldAt(label, index), text);
  await tester.pump();
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.check));
  await _settle(tester);
}

Future<String> _dismissDialog(WidgetTester tester) async {
  final texts = [
    for (final e in find.descendant(of: find.byType(AlertDialog), matching: find.byType(Text)).evaluate())
      (e.widget as Text).data ?? '',
  ];
  await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('OK')).first);
  await _settle(tester);
  return texts.join(' | ');
}

Future<void> _addLevel(WidgetTester tester, String unit, String factor, {String gtin = ''}) async {
  await tester.tap(find.text('Acrescentar nível'));
  await _settle(tester);
  final units = find.byWidgetPredicate((w) => w is SetesLookupField && w.label == 'Unidade');
  await tester.tap(find.descendant(of: units.last, matching: find.byIcon(Icons.search)));
  await _settle(tester);
  await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text(unit)).last);
  await _settle(tester);
  final rows = find.byWidgetPredicate((w) => w is SetesTextField && w.label == 'Fator (unidades-base)').evaluate().length;
  await _type(tester, 'Fator (unidades-base)', rows - 1, factor);
  if (gtin.isNotEmpty) await _type(tester, 'GTIN', rows - 1, gtin);
}

Future<void> _designate(WidgetTester tester, String key, String option) async {
  await tester.tap(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(DropdownButtonFormField<int?>)));
  await _settle(tester);
  await tester.tap(find.text(option).last);
  await _settle(tester);
}

MerchandiseTradeUnitsInput _put() =>
    verify(() => _repo.putTradeUnits(7, captureAny())).captured.single as MerchandiseTradeUnitsInput;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(_FakeInput());
    final pt = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(pt));
  });

  setUp(() {
    _repo = _RepoMock();
    _lookup = _LookupMock();
    _navigated = [];
    when(() => _repo.getById(7)).thenAnswer((_) async => const Right(_header));
    when(() => _repo.getTradeUnits(7)).thenAnswer((_) async => const Right(_units));
    when(() => _repo.putTradeUnits(any(), any())).thenAnswer((_) async => const Right(unit));
    when(() => _lookup.measures(any())).thenAnswer((_) async => _measures);
    when(() => _lookup.packages(any())).thenAnswer((_) async => const []);
  });

  testWidgets('(a) cabeçalho, linhas, selo Base com fator 1 só leitura e sem excluir', (tester) async {
    await _pump(tester);
    expect(find.text('A-7 — Parafuso'), findsOneWidget);
    expect(find.text('Nível 1'), findsOneWidget);
    expect(find.text('Nível 2'), findsOneWidget);
    expect(find.text('Base'), findsOneWidget);
    final factors = tester.widgetList<SetesTextField>(
        find.byWidgetPredicate((w) => w is SetesTextField && w.label == 'Fator (unidades-base)')).toList();
    expect(factors[0].readOnly, isTrue);
    expect(factors[0].controller!.text, '1');
    expect(factors[1].readOnly, isFalse);
    expect(factors[1].controller!.text, '12');
    expect(find.byIcon(Icons.delete_outline), findsOneWidget); // só o nível 2
  });

  testWidgets('(b) nível novo vai num PUT só, com level null, e a grade é relida', (tester) async {
    await _pump(tester);
    await _addLevel(tester, 'PC — Peça', '6', gtin: '17891234567892');
    await _save(tester);
    final input = _put();
    expect(input.levels, hasLength(3));
    expect(input.levels[2].toJson(), {'level': null, 'measureId': 3, 'packageId': null, 'factor': 6.0, 'gtin': '17891234567892'});
    expect(input.levels[0].level, 1);
    expect(input.levels[1].level, 2);
    verify(() => _repo.getTradeUnits(7)).called(2); // abertura + releitura
  });

  testWidgets('(c) GTIN com DV errado aparece ao digitar e barra; repetidos pela identidade e (unidade, fator) barram', (tester) async {
    await _pump(tester);
    await _type(tester, 'GTIN', 1, '7891234567894');
    expect(find.text('O GTIN deve ter 8, 12, 13 ou 14 dígitos com o dígito verificador GS1'), findsOneWidget);
    await _save(tester);
    expect(await _dismissDialog(tester), contains('dígito verificador GS1'));

    await _type(tester, 'GTIN', 1, '07891234567895'); // mesma identidade GS1 do nível 1 (A-PR3)
    await _save(tester);
    expect(await _dismissDialog(tester), contains('GTIN repetido na grade'));

    await _type(tester, 'GTIN', 1, '');
    await _addLevel(tester, 'UN — Unidade', '1');
    await _save(tester);
    expect(await _dismissDialog(tester), contains('Unidade e fator repetidos na grade'));
    verifyNever(() => _repo.putTradeUnits(any(), any()));
  });

  testWidgets('(d) fator 0, com 7 casas ou acima do teto barra', (tester) async {
    await _pump(tester);
    for (final (text, message) in [
      ('0', 'O fator deve ser maior que zero'),
      ('1,0000001', 'O fator tem no máximo 6 casas decimais'),
      ('100.000.000', 'O fator máximo é 99.999.999,999999'),
    ]) {
      await _type(tester, 'Fator (unidades-base)', 1, text);
      await _save(tester);
      expect(await _dismissDialog(tester), contains(message));
    }
    verifyNever(() => _repo.putTradeUnits(any(), any()));
  });

  testWidgets('(e) A-PR2: designações intocadas vão AUSENTES', (tester) async {
    await _pump(tester);
    await _save(tester);
    final json = _put().toJson();
    expect(json.containsKey('taxableTradeLevel'), isFalse);
    expect(json.containsKey('defaultSaleTradeLevel'), isFalse);
  });

  testWidgets('(e) trocar a tributável para o nível 1 manda 1; limpar manda null', (tester) async {
    await _pump(tester);
    await _designate(tester, 'taxableTradeLevel', 'Nível 1 — UN × 1');
    await _save(tester);
    expect(_put().toJson()['taxableTradeLevel'], 1);

    clearInteractions(_repo);
    // a releitura trouxe a tributável 2 de novo (o simulado não muda); limpar = null
    await _designate(tester, 'taxableTradeLevel', 'A própria unidade vendida');
    await _save(tester);
    final json = _put().toJson();
    expect(json.containsKey('taxableTradeLevel'), isTrue);
    expect(json['taxableTradeLevel'], isNull);
    expect(json.containsKey('defaultSaleTradeLevel'), isFalse);
  });

  testWidgets('(e) linha nova não entra nas designações e pede salvar (decisão 2)', (tester) async {
    await _pump(tester);
    await _addLevel(tester, 'PC — Peça', '6');
    expect(find.text('Salve a grade para poder designá-la'), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('taxableTradeLevel')), matching: find.byType(DropdownButtonFormField<int?>)));
    await _settle(tester);
    expect(find.textContaining('PC ×'), findsNothing);
    expect(find.text('Nível 2 — CX × 12'), findsWidgets);
  });

  testWidgets('(f) remover o nível designado: pendência e nada vai à API (D-PR30)', (tester) async {
    await _pump(tester);
    await tester.tap(find.byIcon(Icons.delete_outline));
    await _settle(tester);
    expect(await _dismissDialog(tester), contains('Este nível é a unidade tributável'));
    expect(find.text('Nível 2'), findsOneWidget);
    verifyNever(() => _repo.putTradeUnits(any(), any()));
  });

  testWidgets('(g) 409 GTIN_TAKEN com o id do outro produto e repetido na grade', (tester) async {
    await _pump(tester);
    when(() => _repo.putTradeUnits(any(), any())).thenAnswer((_) async => const Left(Failure(
          message: 'O GTIN 17891234567892 já é do produto 42',
          statusCode: 409,
          code: 'GTIN_TAKEN',
          fields: [
            FailureField(field: 'levels.1.gtin', message: 'GTIN já usado pelo produto 42'),
            FailureField(field: 'id', message: '42'),
          ],
        )));
    await _save(tester);
    expect(await _dismissDialog(tester), contains('GTIN já usado pelo produto 42'));
    expect(tester.widget<EditableText>(_fieldAt('GTIN', 1)).focusNode.hasFocus, isTrue);

    when(() => _repo.putTradeUnits(any(), any())).thenAnswer((_) async => const Left(Failure(
          message: 'GTIN repetido na grade',
          statusCode: 409,
          code: 'GTIN_TAKEN',
          fields: [FailureField(field: 'levels.1.gtin', message: 'GTIN repetido na grade')],
        )));
    await _save(tester);
    final text = await _dismissDialog(tester);
    expect(text, contains('GTIN repetido na grade'));
    expect(text, isNot(contains('produto')));
  });

  testWidgets('(h) TRADE_UNIT_DUPLICATE ancora no fator; DESIGNATED e BASE_LOCKED pela ponte', (tester) async {
    await _pump(tester);
    when(() => _repo.putTradeUnits(any(), any())).thenAnswer((_) async => const Left(Failure(
          message: 'Dois níveis com a mesma unidade e o mesmo fator',
          statusCode: 409,
          code: 'TRADE_UNIT_DUPLICATE',
          fields: [FailureField(field: 'levels.1.factor', message: 'Unidade e fator repetidos')],
        )));
    await _save(tester);
    expect(await _dismissDialog(tester), contains('Unidade e fator repetidos'));
    expect(tester.widget<EditableText>(_fieldAt('Fator (unidades-base)', 1)).focusNode.hasFocus, isTrue);

    when(() => _repo.putTradeUnits(any(), any())).thenAnswer((_) async => const Left(Failure(
          message: 'O nível 2 é a unidade tributável — troque a designação antes de removê-lo',
          statusCode: 409,
          code: 'TRADE_UNIT_DESIGNATED',
          fields: [FailureField(field: 'taxableTradeLevel', message: 'Nível 2 fora da grade')],
        )));
    await _save(tester);
    expect(await _dismissDialog(tester), contains('Nível 2 fora da grade'));

    when(() => _repo.putTradeUnits(any(), any())).thenAnswer((_) async => const Left(Failure(
          message: 'A unidade-base não pode ser trocada',
          statusCode: 409,
          code: 'TRADE_UNIT_BASE_LOCKED',
          fields: [FailureField(field: 'levels.0.measureId', message: 'Remova os outros níveis antes de trocar a unidade-base')],
        )));
    await _save(tester);
    expect(await _dismissDialog(tester), contains('Remova os outros níveis'));
    expect(find.text('Nível 2'), findsOneWidget); // a grade digitada continua
  });

  testWidgets('(h) 404 na abertura: mostra a falha e volta', (tester) async {
    when(() => _repo.getTradeUnits(7))
        .thenAnswer((_) async => const Left(Failure(message: 'Não encontrado', statusCode: 404)));
    await _pump(tester);
    expect(await _dismissDialog(tester), contains('Não encontrado'));
    expect(_navigated, ['/home/merchandise/?id=7']);
  });

  testWidgets('(i) a prévia acompanha a tributável e avisa sem barrar o salvar', (tester) async {
    await _pump(tester);
    const pair = 'A nota será recusada (885/886): um GTIN informado e o outro sem GTIN';
    const smallest = 'A unidade tributável não é a menor unidade com GTIN — a nota pode ser recusada (I12/893)';
    // tributável 2 (CX sem GTIN): vendendo a UN → (a) e (b); vendendo a CX → (b)
    expect(find.text(pair), findsOneWidget);
    expect(find.text(smallest), findsNWidgets(2));
    expect(find.text('uCom UN · cEAN 7891234567895 · uTrib CX · cEANTrib SEM GTIN · qTrib 0,083333'), findsOneWidget);

    await _designate(tester, 'taxableTradeLevel', 'Nível 1 — UN × 1');
    // tributável 1: a UN sem aviso; a CX (sem GTIN) com o (a)
    expect(find.text(smallest), findsNothing);
    expect(find.text(pair), findsOneWidget);
    expect(find.text('uCom CX · cEAN SEM GTIN · uTrib UN · cEANTrib 7891234567895 · qTrib 12'), findsOneWidget);

    await _save(tester);
    verify(() => _repo.putTradeUnits(7, any())).called(1);
  });

  testWidgets('(j) voltar vai à ficha do produto', (tester) async {
    await _pump(tester);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_rounded));
    await _settle(tester);
    expect(_navigated, ['/home/merchandise/?id=7']);
  });

  // PROD.E2.P7.T1 (ficha `projetos/setes-app/SUBJECT/PROD/ficha-prod-e2-p7-criar-na-hora-catalogar.md`, mudança 1; D-PR33, PM-48):
  // o "criar na hora" de unidade e embalagem só aparece com o CATALOGAR na interface `merchandise`; menu ausente libera (D-PV17).
  group('criar na hora só com o CATALOGAR', () {
    const createRow = ValueKey('setes-lookup-create');
    const noCatalog = ['VISUALIZAR', 'INSERIR', 'ALTERAR'];
    tearDown(CurrentInterface.reset);

    testWidgets('(k) sem o CATALOGAR a unidade e a embalagem só pesquisam', (tester) async {
      CurrentInterface.value = const MenuInterface(id: 1, description: 'merchandise', privileges: noCatalog);
      await _pump(tester);
      await _openLookup(tester, 'Unidade', 'Caixa 12');
      expect(find.byKey(createRow), findsNothing);
      expect(find.text('Criar «Caixa 12»'), findsNothing);
      await _closeLookup(tester);
      await _openLookup(tester, 'Embalagem', 'Fardo');
      expect(find.byKey(createRow), findsNothing);
      expect(find.text('Criar «Fardo»'), findsNothing);
      await _closeLookup(tester);
      verifyNever(() => _lookup.createMeasure(any(), any()));
      verifyNever(() => _lookup.createPackage(any(), any()));
    });

    testWidgets('(l) com o CATALOGAR a unidade e a embalagem oferecem criar', (tester) async {
      CurrentInterface.value =
          const MenuInterface(id: 1, description: 'merchandise', privileges: [...noCatalog, 'CATALOGAR']);
      await _pump(tester);
      await _openLookup(tester, 'Unidade', 'Caixa 12');
      expect(find.descendant(of: find.byKey(createRow), matching: find.text('Criar «Caixa 12»')), findsOneWidget);
      await _closeLookup(tester);
      await _openLookup(tester, 'Embalagem', 'Fardo');
      expect(find.descendant(of: find.byKey(createRow), matching: find.text('Criar «Fardo»')), findsOneWidget);
      await _closeLookup(tester);
    });

    testWidgets('(m) com o menu ausente o app libera e a API decide (D-PV17)', (tester) async {
      CurrentInterface.reset();
      expect(CurrentInterface.menuLoaded, isFalse);
      await _pump(tester);
      await _openLookup(tester, 'Unidade', 'Caixa 12');
      expect(find.descendant(of: find.byKey(createRow), matching: find.text('Criar «Caixa 12»')), findsOneWidget);
      await _closeLookup(tester);
    });
  });
}

/// Abre a lista de apoio do campo [label] da primeira linha da grade e digita [filter].
Future<void> _openLookup(WidgetTester tester, String label, String filter) async {
  final field = find.byWidgetPredicate((w) => w is SetesLookupField && w.label == label).first;
  await tester.tap(find.descendant(of: field, matching: find.byIcon(Icons.search)));
  await _settle(tester);
  await tester.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)), filter);
  await _settle(tester);
}

Future<void> _closeLookup(WidgetTester tester) async {
  Navigator.of(tester.element(find.byType(Dialog))).pop();
  await _settle(tester);
}
