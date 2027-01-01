// setes-app:AUTH.E4.P1 (ficha `projetos/setes-app/SUBJECT/AUTH/ficha-auth-e4-p1-marca-vendor-only.md`, mudança 2): o cadastro de
// telas mostra a marca "tela só da Setes" (`vendorOnly` 'S'/'N', obrigatória na criação na auth-api desde o auth-api:AUTH.E4.P1).
// SETES-APP#49: na tela nova a marca começa sem escolha e salvar sem ela é pendência; na alteração vale a que a tela tem.
// SETES-APP#50: a linha das telas só da Setes ganha o selo "Só da Setes". Montagem no molde de `merchandise_page_test.dart`
// (Modular.init com binds mocktail; traduções pt reais); bloc e casos de uso REAIS sobre o repositório simulado.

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
import 'package:setes_web/app/modules/interfaces/data/datasource/interface_config_catalog_datasource.dart';
import 'package:setes_web/app/modules/interfaces/data/datasource/interface_datasource.dart';
import 'package:setes_web/app/modules/interfaces/domain/entity/interface_entity.dart';
import 'package:setes_web/app/modules/interfaces/domain/repository/interface_repository.dart';
import 'package:setes_web/app/modules/interfaces/domain/usecase/interface_delete.dart';
import 'package:setes_web/app/modules/interfaces/domain/usecase/interface_getlist.dart';
import 'package:setes_web/app/modules/interfaces/domain/usecase/interface_post.dart';
import 'package:setes_web/app/modules/interfaces/domain/usecase/interface_put.dart';
import 'package:setes_web/app/modules/interfaces/presentation/bloc/interface_bloc.dart';
import 'package:setes_web/app/modules/interfaces/presentation/page/interface_page.dart';
import 'package:setes_web/app/shared/field_config/datasource/field_config_datasource.dart';
import 'package:setes_web/app/shared/search/search_criteria_datasource.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';
import 'package:setes_widgets/setes_widgets.dart';

import 'support/memory_preferences.dart';

class _RepoMock extends Mock implements InterfaceRepository {}

class _DatasourceMock extends Mock implements InterfaceDatasource {}

class _ConfigsMock extends Mock implements InterfaceConfigCatalogDatasource {}

class _SearchMock extends Mock implements SearchCriteriaDatasource {}

class _FieldsMock extends Mock implements FieldConfigDatasource {}

class _PageModule extends Module {
  _PageModule(this.bloc);
  final InterfaceBloc bloc;

  @override
  List<Bind> get binds => [
        Bind.instance<InterfaceBloc>(bloc),
        Bind.instance<InterfaceDatasource>(_datasource),
        Bind.instance<InterfaceConfigCatalogDatasource>(_configs),
        Bind.instance<SearchCriteriaDatasource>(_search),
        Bind.instance<FieldConfigDatasource>(_fields),
      ];
}

/// Sem grupo e sem chave: a linha de baixo da lista fica só com o selo (a fábrica junta grupo · chave · selo).
const _setesScreen = InterfaceEntity(id: 7, description: 'Bancos', kind: 'T', vendorOnly: 'S');
const _customerScreen = InterfaceEntity(id: 8, description: 'Clientes', kind: 'T', vendorOnly: 'N');

late _RepoMock _repo;
late _DatasourceMock _datasource;
late _ConfigsMock _configs;
late _SearchMock _search;
late _FieldsMock _fields;

Future<InterfaceBloc> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1;
  final bloc = InterfaceBloc(
    getlist: InterfaceGetlist(repository: _repo),
    post: InterfacePost(repository: _repo),
    put: InterfacePut(repository: _repo),
    delete: InterfaceDelete(repository: _repo),
    sortPreference: MemoryPreferences().listSort(),
  );
  Modular.init(_PageModule(bloc));
  addTearDown(() {
    try {
      Modular.destroy();
    } catch (_) {}
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(const MaterialApp(home: InterfacePage(title: 'Interfaces')));
  await _settle(tester);
  return bloc;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _close(WidgetTester tester, InterfaceBloc bloc) async {
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(bloc.close);
}

Finder get _markField => find.byWidgetPredicate((w) => w is SetesDropdown<String> && w.label == 'De quem é a tela');

Future<void> _typeDescription(WidgetTester tester, String text) async {
  await tester.enterText(
      find.descendant(
          of: find.byWidgetPredicate((w) => w is SetesTextField && w.label == 'Descrição da Interface'),
          matching: find.byType(EditableText)),
      text);
  await tester.pump();
}

Future<void> _chooseMark(WidgetTester tester, String label) async {
  await tester.tap(_markField);
  await _settle(tester);
  await tester.tap(find.text(label).last);
  await _settle(tester);
}

/// O foco do teclado está dentro do campo da marca?
bool _focusInMark() {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) return false;
  var inside = false;
  focused.visitAncestorElements((e) {
    if (e.widget is SetesDropdown<String> && (e.widget as SetesDropdown<String>).label == 'De quem é a tela') {
      inside = true;
      return false;
    }
    return true;
  });
  return inside;
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.check));
  await _settle(tester);
}

/// Texto do diálogo aberto + OK.
Future<String> _dismissDialog(WidgetTester tester) async {
  final texts = [
    for (final e in find.descendant(of: find.byType(AlertDialog), matching: find.byType(Text)).evaluate())
      (e.widget as Text).data ?? '',
  ];
  await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('OK')).first);
  await _settle(tester);
  return texts.join(' | ');
}

void main() {
  setUpAll(() {
    registerFallbackValue(const ListRequest());
    registerFallbackValue(const InterfaceEntity(id: 0));
    registerFallbackValue(SearchCriteriaValues.empty);
    final pt = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(pt));
  });

  setUp(() {
    _repo = _RepoMock();
    _datasource = _DatasourceMock();
    _configs = _ConfigsMock();
    _search = _SearchMock();
    _fields = _FieldsMock();
    when(() => _search.criteria()).thenAnswer((_) async => const []);
    when(() => _fields.byModule('interfaces')).thenAnswer((_) async => const []);
    when(() => _datasource.getPrivileges()).thenAnswer((_) async => const []);
    when(() => _configs.getConfigs(any())).thenAnswer((_) async => const []);
    when(() => _repo.getList(any()))
        .thenAnswer((_) async => const Right(
            PagedResult(items: [_setesScreen, _customerScreen], page: 1, pageSize: 25, total: 2)));
    when(() => _repo.post(any())).thenAnswer((_) async => const Right(31));
    when(() => _repo.put(any())).thenAnswer((_) async => const Right(unit));
  });

  testWidgets('(a) tela nova: a marca começa sem escolha e salvar sem ela é pendência; nada vai à API', (tester) async {
    final bloc = await _pump(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await _settle(tester);
    expect(tester.widget<SetesDropdown<String>>(_markField).value, isNull);
    await _typeDescription(tester, 'Tela nova');
    await _save(tester);
    expect(await _dismissDialog(tester), contains('Escolha de quem é a tela: só da Setes ou do cliente'));
    verifyNever(() => _repo.post(any()));
    // R3 (UX-MSG-03): depois do OK, só a marca fica marcada, com o texto sob ela, e o foco vai para ela
    expect(find.descendant(of: _markField, matching: find.text('Escolha de quem é a tela: só da Setes ou do cliente')),
        findsOneWidget);
    expect(_focusInMark(), isTrue);
    await _close(tester, bloc);
  });

  testWidgets('(b) escolher "Do cliente" e salvar: o POST leva vendorOnly N', (tester) async {
    final bloc = await _pump(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await _settle(tester);
    await _typeDescription(tester, 'Tela nova');
    await _chooseMark(tester, 'Do cliente');
    await _save(tester);
    final posted = verify(() => _repo.post(captureAny())).captured.single as InterfaceEntity;
    expect(posted.vendorOnly, 'N');
    expect(posted.description, 'Tela nova');
    await _close(tester, bloc);
  });

  testWidgets('(c) abrir uma tela só da Setes: o campo mostra "Só da Setes" e salvar faz PUT com S', (tester) async {
    final bloc = await _pump(tester);
    await tester.tap(find.text('Bancos'));
    await _settle(tester);
    expect(tester.widget<SetesDropdown<String>>(_markField).value, 'S');
    expect(find.descendant(of: _markField, matching: find.text('Só da Setes')), findsOneWidget);
    await _save(tester);
    final put = verify(() => _repo.put(captureAny())).captured.single as InterfaceEntity;
    expect(put.id, 7);
    expect(put.vendorOnly, 'S');
    await _close(tester, bloc);
  });

  testWidgets('(d) a lista: a linha da tela só da Setes tem o selo e a do cliente não', (tester) async {
    final bloc = await _pump(tester);
    expect(find.text('Bancos'), findsOneWidget);
    expect(find.text('Clientes'), findsOneWidget);
    // a única linha de baixo é a da tela 'S' (nenhuma das duas tem grupo nem chave)
    final tiles = find.byType(SetesListTile);
    expect(find.descendant(of: tiles.at(0), matching: find.text('Só da Setes')), findsOneWidget);
    expect(find.descendant(of: tiles.at(1), matching: find.text('Só da Setes')), findsNothing);
    await _close(tester, bloc);
  });

  testWidgets('(f) a recusa da guarda da auth-api (fields: vendorOnly) aparece no diálogo', (tester) async {
    when(() => _repo.put(any())).thenAnswer((_) async => const Left(Failure(
          message: 'A interface "customers" é tela do menu e o código a usa — não pode virar recurso (R) nem tela da Setes',
          statusCode: 400,
          code: 'INTERFACE_KEY_IN_USE',
          fields: [FailureField(field: 'vendorOnly', message: 'A interface "customers" é tela do menu e o código a usa')],
        )));
    final bloc = await _pump(tester);
    await tester.tap(find.text('Clientes'));
    await _settle(tester);
    await _chooseMark(tester, 'Só da Setes');
    await _save(tester);
    final text = await _dismissDialog(tester);
    expect(text, contains('é tela do menu e o código a usa'));
    // UX-MSG-02/04: nada do nome técnico na tela, e o foco vai para a marca
    expect(text, isNot(contains('vendorOnly')));
    expect(_focusInMark(), isTrue);
    await _close(tester, bloc);
  });

  test('(e) as chaves da marca existem em pt e en, com texto', () {
    for (final lang in ['pt', 'en']) {
      final json = jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;
      final forms = (json['forms'] as Map<String, dynamic>)['interface'] as Map<String, dynamic>;
      for (final key in ['vendorOnly', 'vendorOnlySetes', 'vendorOnlyCustomer', 'vendorOnlyRequired', 'vendorOnlyBadge']) {
        expect((forms[key] as String?)?.trim(), isNotEmpty, reason: '$lang: forms.interface.$key');
      }
    }
  });
}
