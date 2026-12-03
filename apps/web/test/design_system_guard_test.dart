// Decisão 11 da Fase 1 (setes-app:BASE.E7.P1, PM-25): nenhuma tela usa widget
// visual do Flutter direto — só os Setes* de packages/setes_widgets, para que o
// widget obsoleto se troque num lugar só.
//
// Este teste lê as fontes do app web (lib/) e do core (../../packages/core/lib)
// e falha mostrando arquivo e linha de cada uso direto. Fica de fora o que a
// ficha tira (§3): layout (Row, Column, Padding, Container…), estrutura e
// estado (Material, DefaultTabController…), comportamento (InkWell,
// GestureDetector…) e os métodos de estilo (`X.styleFrom`) e de busca
// (`X.of`).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Os widgets visuais do Flutter que as telas não chamam direto.
const visuaisDoFlutter = <String>[
  'Text', 'RichText', 'SelectableText', 'Icon', 'IconButton', 'ElevatedButton',
  'TextButton', 'OutlinedButton', 'FilledButton', 'FloatingActionButton',
  'Scaffold', 'AppBar', 'Drawer', 'AlertDialog', 'Dialog', 'SimpleDialog',
  'SnackBar', 'Card', 'ListTile', 'CheckboxListTile', 'SwitchListTile',
  'RadioListTile', 'Checkbox', 'Switch', 'Radio', 'Divider', 'VerticalDivider',
  'Tooltip', 'Chip', 'ActionChip', 'FilterChip', 'ChoiceChip', 'InputChip',
  'CircularProgressIndicator', 'LinearProgressIndicator', 'TextField',
  'TextFormField', 'DropdownButton', 'DropdownButtonFormField', 'DropdownMenu',
  'DropdownMenuItem', 'PopupMenuButton', 'PopupMenuItem', 'CheckedPopupMenuItem',
  'PopupMenuDivider', 'MenuAnchor', 'MenuItemButton', 'Badge', 'Image',
  'ExpansionTile', 'TabBar', 'Tab', 'TabBarView', 'DataTable',
  'PaginatedDataTable', 'Stepper', 'Slider', 'SegmentedButton', 'ButtonSegment',
  'ToggleButtons', 'NavigationRail', 'NavigationBar', 'BottomNavigationBar',
  'CircleAvatar', 'MaterialBanner', 'BackButton', 'CloseButton', 'DrawerHeader',
  'Autocomplete', 'SearchBar', 'SearchAnchor', 'InputDecorator',
  'ExpansionPanelList',
  // Função que abre o seletor de data do Flutter (P-BASE7-2): showSetesDatePicker.
  'showDatePicker',
];

/// Métodos estáticos que não montam widget (`Scaffold.of`, `X.styleFrom`).
const _naoSaoWidget = ['of', 'maybeOf', 'styleFrom', 'hasDrawer', 'geometryOf'];

final _chamada = RegExp(
  r'(?<![\w.$])(' +
      visuaisDoFlutter.join('|') +
      r')(?:<[^()]*?>)?(?:\.(?!(?:' +
      _naoSaoWidget.join('|') +
      r')\b)[a-z]\w*)?\(',
);

/// Os usos diretos numa fonte: `linha: Widget(`.
List<String> usosDiretos(String fonte) {
  final achados = <String>[];
  final linhas = fonte.split('\n');
  for (var i = 0; i < linhas.length; i++) {
    final linha = linhas[i].trimLeft();
    if (linha.startsWith('//') || linha.startsWith('*')) continue;
    for (final m in _chamada.allMatches(linhas[i])) {
      achados.add('${i + 1}: ${m.group(1)}(');
    }
  }
  return achados;
}

void main() {
  test('nenhuma tela usa widget visual do Flutter direto (decisão 11)', () {
    final pastas = [Directory('lib'), Directory('../../packages/core/lib')];
    final achados = <String>[];
    for (final pasta in pastas) {
      expect(pasta.existsSync(), isTrue, reason: 'pasta não achada: ${pasta.path}');
      for (final arquivo in pasta.listSync(recursive: true).whereType<File>()) {
        if (!arquivo.path.endsWith('.dart')) continue;
        for (final uso in usosDiretos(arquivo.readAsStringSync())) {
          achados.add('${arquivo.path.replaceAll(r'\', '/')}:$uso');
        }
      }
    }
    expect(
      achados,
      isEmpty,
      reason: 'Use o Setes* de packages/setes_widgets (decisão 11):\n'
          '${achados.join('\n')}',
    );
  });

  // setes-app:BASE.E7.P2 (SETES-APP#2 e #3): os lugares que mostravam o código,
  // o número, a parcela ou a posição da linha num círculo passam a mostrá-lo no
  // SetesRowCode — texto alinhado, na largura do maior código da lista.
  test('o código na frente da linha sai no SetesRowCode nos 20 lugares (SETES-APP#2)', () {
    const esperado = <String, int>{
      'lib/app/shared/register/register_search_page.dart': 1,
      'lib/app/modules/orders/presentation/page/order_page.dart': 1,
      'lib/app/modules/orders/presentation/page/order_negotiation_section.dart': 2,
      'lib/app/modules/order_returns/presentation/page/order_return_page.dart': 1,
      'lib/app/modules/service_orders/presentation/page/service_order_page.dart': 2,
      'lib/app/modules/service_orders/presentation/widget/service_order_fiscal_section.dart': 1,
      'lib/app/modules/bank_slips/presentation/page/bank_slip_page.dart': 1,
      'lib/app/modules/bank_slips/presentation/page/bank_slip_detail_view.dart': 3,
      'lib/app/modules/checks/presentation/page/check_page.dart': 1,
      'lib/app/modules/checks/presentation/page/check_detail_view.dart': 1,
      'lib/app/modules/contracts/presentation/page/contract_page.dart': 1,
      'lib/app/modules/customers/presentation/widget/customer_partnership_tab.dart': 1,
      'lib/app/modules/institutions/presentation/widget/institution_users_tab.dart': 1,
      'lib/app/modules/merchandise/presentation/page/merchandise_page.dart': 1,
      'lib/app/modules/modules/presentation/widget/module_interfaces_section.dart': 1,
      'lib/app/modules/services/presentation/page/service_page.dart': 1,
    };
    final chamada = RegExp(r'SetesRowCode\(');
    final achado = {
      for (final caminho in esperado.keys)
        caminho: chamada.allMatches(File(caminho).readAsStringSync()).length,
    };
    expect(achado, esperado);
    expect(achado.values.fold<int>(0, (soma, n) => soma + n), 20);
  });

  group('o detector', () {
    test('acusa o widget cru, o genérico e o construtor nomeado', () {
      expect(usosDiretos('final a = Icon(Icons.add);'), ['1: Icon(']);
      expect(usosDiretos('PopupMenuButton<String>(itemBuilder: f)'), ['1: PopupMenuButton(']);
      expect(usosDiretos('Image.asset("a.png")'), ['1: Image(']);
      expect(usosDiretos('const TabBar(tabs: [])'), ['1: TabBar(']);
    });

    test('deixa passar Setes*, layout, comentário, Icons e os métodos estáticos', () {
      expect(usosDiretos('const SetesIcon(Icons.add)'), isEmpty);
      expect(usosDiretos('Row(children: [Padding(padding: p)])'), isEmpty);
      expect(usosDiretos('// Text("só comentário")'), isEmpty);
      expect(usosDiretos('final s = Scaffold.of(context);'), isEmpty);
      expect(usosDiretos('ElevatedButton.styleFrom(backgroundColor: c)'), isEmpty);
      expect(usosDiretos('widget.icon(x)'), isEmpty);
    });
  });
}
