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

/// As pastas que a guarda lê: o app web e o core.
const _pastas = ['lib', '../../packages/core/lib'];

/// As fontes Dart das [_pastas]: caminho com `/` → conteúdo.
Map<String, String> _fontes() {
  final fontes = <String, String>{};
  for (final caminho in _pastas) {
    final pasta = Directory(caminho);
    expect(pasta.existsSync(), isTrue, reason: 'pasta não achada: ${pasta.path}');
    for (final arquivo in pasta.listSync(recursive: true).whereType<File>()) {
      if (!arquivo.path.endsWith('.dart')) continue;
      fontes[arquivo.path.replaceAll(r'\', '/')] = arquivo.readAsStringSync();
    }
  }
  return fontes;
}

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

// setes-app:BASE.E7.P2 (SETES-APP#2 e #3): o círculo (SetesAvatar) é só para a
// inicial de um tipo. Código, número de documento, número de evento, parcela e
// posição da linha vão no SetesRowCode.
final _circuloSemNome = RegExp(r'(?<![\w.$])SetesAvatar\s*\(');
final _circuloInicial = RegExp(r'(?<![\w.$])SetesAvatar\.initial\s*\(');
final _codigoOuNumero =
    RegExp(r'\b(?:id|number|code|event|parcel|index|\w+(?:Id|Number|Code))\b');

/// O argumento da chamada: de [depois] (logo após o `(`) até o `)` que fecha.
String _ateFechar(String fonte, int depois) {
  var nivel = 1;
  for (var i = depois; i < fonte.length; i++) {
    if (fonte[i] == '(') nivel++;
    if (fonte[i] == ')' && --nivel == 0) return fonte.substring(depois, i);
  }
  return fonte.substring(depois);
}

/// Os usos do círculo fora da regra numa fonte: `linha: SetesAvatar(` (sem
/// construtor nomeado) e `linha: SetesAvatar.initial(` cujo argumento tem
/// interpolação ou cara de código ou número. Lê o arquivo inteiro: a chamada
/// pode estar quebrada em duas linhas.
List<String> usosDoCirculo(String fonte) {
  int linhaDe(int pos) => '\n'.allMatches(fonte.substring(0, pos)).length + 1;
  bool emComentario(int pos) {
    final antes = fonte.substring(fonte.lastIndexOf('\n', pos) + 1, pos).trimLeft();
    return antes.startsWith('//') || antes.startsWith('*');
  }

  final achados = <(int, String)>[];
  for (final m in _circuloSemNome.allMatches(fonte)) {
    if (!emComentario(m.start)) achados.add((linhaDe(m.start), 'SetesAvatar('));
  }
  for (final m in _circuloInicial.allMatches(fonte)) {
    if (emComentario(m.start)) continue;
    final argumento = _ateFechar(fonte, m.end);
    if (argumento.contains(r'$') || _codigoOuNumero.hasMatch(argumento)) {
      achados.add((linhaDe(m.start), 'SetesAvatar.initial('));
    }
  }
  achados.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (linha, uso) in achados) '$linha: $uso'];
}

void main() {
  test('nenhuma tela usa widget visual do Flutter direto (decisão 11)', () {
    final achados = <String>[
      for (final MapEntry(key: caminho, value: fonte) in _fontes().entries)
        for (final uso in usosDiretos(fonte)) '$caminho:$uso',
    ];
    expect(
      achados,
      isEmpty,
      reason: 'Use o Setes* de packages/setes_widgets (decisão 11):\n'
          '${achados.join('\n')}',
    );
  });

  test('o círculo é só para a inicial de um tipo (SETES-APP#2 e #3)', () {
    final achados = <String>[
      for (final MapEntry(key: caminho, value: fonte) in _fontes().entries)
        for (final uso in usosDoCirculo(fonte)) '$caminho:$uso',
    ];
    expect(
      achados,
      isEmpty,
      reason: 'O círculo é só para a inicial de um tipo; código e número vão no '
          'SetesRowCode (SETES-APP#2 e #3):\n${achados.join('\n')}',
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

  group('o detector do círculo', () {
    test('acusa o círculo sem nome e o initial com código, número ou interpolação, também em duas linhas', () {
      expect(usosDoCirculo('leading: SetesAvatar(child: x),'), ['1: SetesAvatar(']);
      expect(usosDoCirculo(r"SetesAvatar.initial('${order.id}')"), ['1: SetesAvatar.initial(']);
      expect(usosDoCirculo('SetesAvatar.initial(item.code)'), ['1: SetesAvatar.initial(']);
      expect(usosDoCirculo('SetesAvatar.initial(row.priceListId)'), ['1: SetesAvatar.initial(']);
      expect(usosDoCirculo('a,\n  leading: SetesAvatar.initial(\n      p.parcel),'),
          ['2: SetesAvatar.initial(']);
    });

    test('deixa passar a inicial do tipo, o comentário e o SetesRowCode', () {
      expect(usosDoCirculo('SetesAvatar.initial(a.kind)'), isEmpty);
      expect(usosDoCirculo('SetesAvatar.initial(widget.provider.width)'), isEmpty);
      expect(usosDoCirculo('// SetesAvatar(child: x)'), isEmpty);
      expect(usosDoCirculo(r"SetesRowCode('${order.id}')"), isEmpty);
    });
  });
}
