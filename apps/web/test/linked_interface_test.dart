// Telas vinculadas (D-PR25 — prompt_modulo_products.md §10.5; ficha PROD.E2.P1): o contrato `criteria` + `returnTo`, o deep link `?id=N`,
// a abertura pela rota da interface de destino e o cartão do painel.
import 'dart:convert';
import 'dart:io';

// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/home/home_module.dart';
import 'package:setes_web/app/modules/home/interface_routes.dart';
import 'package:setes_web/app/shared/linked/linked_card.dart';
import 'package:setes_web/app/shared/linked/linked_origin_banner.dart';
import 'package:setes_web/app/shared/linked/linked_route.dart';
import 'package:setes_web/app/shared/linked/linked_routes.dart';
import 'package:setes_web/app/shared/linked/open_linked_interface.dart';

const _routes = {'tax-rules': '/home/tax-rules/'};
const _back = '/home/merchandise/?id=5';
const _backEncoded = '%2Fhome%2Fmerchandise%2F%3Fid%3D5';

void main() {
  setUpAll(() {
    final json = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(json));
  });

  group('safeReturnTo — só rota interna /home/…', () {
    test('aceita rota da casa, com e sem query', () {
      expect(safeReturnTo(_back), _back);
      expect(safeReturnTo('/home/tax-rules/'), '/home/tax-rules/');
      expect(safeReturnTo('/home/tax-rules/?criteria=%7B%22a%22%3A%22x%2Fy%22%7D'), isNotNull,
          reason: '%2F na QUERY é valor legítimo');
    });

    for (final bad in [
      null,
      '',
      '/login',
      '/homex/',
      '/home',
      'https://x/home/',
      '//evil/home/',
      '/home/../login',
      '/home/%2e%2e/login',
      '/home/%2E%2E/login',
      '/home/a%2fb/',
      r'/home/a\b',
      'javascript:/home/',
      '/home/a\nb/',
      '/home/${'a' * 507}', // 513 caracteres
    ]) {
      test('recusa ${bad == null ? 'null' : jsonEncode(bad.length > 40 ? '${bad.substring(0, 20)}…(${bad.length})' : bad)}', () {
        expect(safeReturnTo(bad), isNull);
      });
    }

    test('512 caracteres ainda vale', () {
      final s = '/home/${'a' * 506}';
      expect(s.length, 512);
      expect(safeReturnTo(s), s);
    });
  });

  group('deepLinkId — ?id=N', () {
    test('aceita inteiro positivo até 15 dígitos', () {
      expect(deepLinkId({'id': '5'}), 5);
      expect(deepLinkId({'id': '999999999999999'}), 999999999999999);
    });
    for (final bad in ['0', '-1', '05', '5a', '', '1234567890123456', '9007199254740993']) {
      test('recusa "$bad"', () => expect(deepLinkId({'id': bad}), isNull));
    }
    test('ausente = null', () => expect(deepLinkId({}), isNull));
  });

  group('linkedInterfaceUrl — rota do destino + criteria + returnTo', () {
    test('critério e volta', () {
      expect(
        linkedInterfaceUrl('tax-rules', criteria: {'merchandise': 5}, returnTo: _back, routes: _routes),
        '/home/tax-rules/?criteria=%7B%22merchandise%22%3A5%7D&returnTo=$_backEncoded',
      );
    });
    test('criteria vazio: só a volta', () {
      expect(linkedInterfaceUrl('tax-rules', returnTo: _back, routes: _routes), '/home/tax-rules/?returnTo=$_backEncoded');
    });
    test('sem critério e sem volta: só a rota', () {
      expect(linkedInterfaceUrl('tax-rules', routes: _routes), '/home/tax-rules/');
    });
    test('returnTo recusado some da URL', () {
      expect(linkedInterfaceUrl('tax-rules', criteria: {'merchandise': 5}, returnTo: 'https://x/home/', routes: _routes),
          '/home/tax-rules/?criteria=%7B%22merchandise%22%3A5%7D');
    });
    test('critério em branco some (mesma limpeza do SearchCriteriaValues.from)', () {
      expect(linkedInterfaceUrl('tax-rules', criteria: {'description': '  ', 'tags': <String>[], 'x': null}, routes: _routes),
          '/home/tax-rules/');
    });
    test('interface sem rota = null', () {
      expect(linkedInterfaceUrl('nada', routes: _routes), isNull);
    });
  });

  group('readLinkedEntry — lado do destino', () {
    test('ida e volta pela query da URL', () {
      final url = linkedInterfaceUrl('tax-rules',
          criteria: {'merchandise': 5, 'description': ' a/b ', 'amount': {'from': 1, 'to': 2}}, returnTo: _back, routes: _routes)!;
      final entry = readLinkedEntry(Uri.parse(url).queryParameters);
      expect(entry.criteria, {'merchandise': 5, 'description': 'a/b', 'amount': {'from': 1, 'to': 2}});
      expect(entry.returnTo, _back);
    });
    test('returnTo de fora da casa não passa', () {
      expect(readLinkedEntry({'returnTo': '//evil/home/'}).returnTo, isNull);
    });
    final tooMany = jsonEncode({for (var i = 0; i < 21; i++) 'k$i': i});
    final tooLong = jsonEncode({'description': 'a' * 1983});
    test('criteria com 2000 caracteres ainda vale', () {
      final raw = jsonEncode({'description': 'a' * 1982});
      expect(raw.length, 2000);
      expect(readLinkedEntry({'criteria': raw}).criteria, {'description': 'a' * 1982});
    });
    for (final (name, raw) in [
      ('não é objeto', '[1]'),
      ('não é JSON', 'abc'),
      ('21 chaves', tooMany),
      ('2001 caracteres', tooLong),
    ]) {
      test('criteria $name = vazio, sem exceção', () {
        if (name == '2001 caracteres') expect(raw.length, 2001);
        expect(readLinkedEntry({'criteria': raw}).criteria, isEmpty);
      });
    }
    test('sem nada = vazio', () => expect(readLinkedEntry({}).isEmpty, isTrue));
  });

  group('openLinkedInterface', () {
    tearDown(() => LinkedRoutes.routes = const {});

    test('navega pela rota do registro com o título da interface', () {
      LinkedRoutes.routes = _routes;
      final calls = <(String, Object?)>[];
      final ok = openLinkedInterface('tax-rules', {'merchandise': 5}, _back, navigate: (u, t) => calls.add((u, t)));
      expect(ok, isTrue);
      expect(calls, [('/home/tax-rules/?criteria=%7B%22merchandise%22%3A5%7D&returnTo=$_backEncoded', 'Regras de Tributação')]);
    });

    test('interface sem rota: não navega e devolve false', () {
      LinkedRoutes.routes = _routes;
      var called = false;
      expect(openLinkedInterface('nada', const {}, null, navigate: (_, __) => called = true), isFalse);
      expect(called, isFalse);
    });

    test('o HomeModule liga o registro ao interfaceRoutes', () {
      HomeModule();
      expect(identical(LinkedRoutes.routes, interfaceRoutes), isTrue);
    });
  });

  group('LinkedCard', () {
    Future<void> pump(WidgetTester tester, {required bool enabled, int? count, required VoidCallback onOpen}) =>
        tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: LinkedCard(
                icon: Icons.receipt_long, titleKey: 'menu.interfaces.tax-rules', count: count, enabled: enabled, onOpen: onOpen),
          ),
        ));

    testWidgets('habilitado: título, contagem e "Abrir" chama onOpen', (tester) async {
      var opened = 0;
      await pump(tester, enabled: true, count: 3, onOpen: () => opened++);
      expect(find.text('Regras de Tributação'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('Salve o registro para abrir'), findsNothing);
      await tester.tap(find.text('Abrir'));
      expect(opened, 1);
    });

    testWidgets('desabilitado: mostra o motivo e não chama onOpen; sem contagem mostra "—"', (tester) async {
      var opened = 0;
      await pump(tester, enabled: false, onOpen: () => opened++);
      expect(find.text('Salve o registro para abrir'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      await tester.tap(find.text('Abrir'));
      expect(opened, 0);
    });
  });

  // PROD.E2.P4: a faixa da lista aberta por vinculada C (D-PR25 §10.5 item 5) — a volta sem leading na lista.
  group('LinkedOriginBanner', () {
    Future<void> pump(WidgetTester tester, {VoidCallback? onBack}) => tester.pumpWidget(MaterialApp(
          home: Scaffold(body: LinkedOriginBanner(text: 'Aberta a partir do produto 12', onBack: onBack)),
        ));

    testWidgets('mostra o texto; com onBack, "Voltar" chama o retorno', (tester) async {
      var back = 0;
      await pump(tester, onBack: () => back++);
      expect(find.text('Aberta a partir do produto 12'), findsOneWidget);
      await tester.tap(find.text('Voltar'));
      expect(back, 1);
    });

    testWidgets('sem onBack não há botão', (tester) async {
      await pump(tester);
      expect(find.text('Aberta a partir do produto 12'), findsOneWidget);
      expect(find.text('Voltar'), findsNothing);
    });

    test('as chaves novas existem e não estão vazias no pt.json e no en.json', () {
      for (final lang in ['pt', 'en']) {
        final json = jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;
        for (final path in ['linked.back', 'linked.openedFrom', 'forms.taxRules.linkedFromProduct']) {
          Object? node = json;
          for (final part in path.split('.')) {
            node = node is Map<String, dynamic> ? node[part] : null;
          }
          expect(node, isA<String>().having((s) => s.trim(), 'texto', isNotEmpty), reason: '$lang: $path');
        }
      }
    });
  });
}
