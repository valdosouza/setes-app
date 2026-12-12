# setes_widgets — o design system do setes-app

Todo o desenho das telas do Gestão 2027 passa por este pacote: são 36 componentes `Setes*` sobre o Material 3, que recebem o tema único de `packages/core` (`SetesTheme`). A tela monta o que precisa com eles e nunca chama um widget visual do Flutter direto. Assim, todas as telas ficam iguais, e trocar o desenho de um componente muda todas de uma vez.

## A regra (decisão 11)

1. **Nenhuma tela usa widget visual do Flutter direto.** Isso vale para botões, campos, listas, diálogos, ícones, textos, abas, menus, cartões, barras, avatares, chips, divisores e o seletor de data. Tudo passa por um `Setes*` daqui.
2. **Um teste cobra a regra.** `apps/web/test/design_system_guard_test.dart` varre `apps/web/lib` e `packages/core/lib`. Quando acha um uso direto, falha com o arquivo e a linha. Não existe lista de exceções.
3. **Faltou um componente? Crie o `Setes*` antes de usar.** O passo a passo está em [Criar um componente novo](#criar-um-componente-novo).
4. **O pacote não conhece o negócio.** Não importa `easy_localization` e não chama API. A tela entrega os textos já traduzidos e os callbacks prontos.
5. **Layout e estrutura não entram na regra.** `Row`, `Column`, `Padding`, `SizedBox`, `Expanded`, `Wrap`, `ListView`, `Form`, `InkWell` e as animações são usados direto. A regra vale para o que aparece na tela.
6. **A tela não define cor, fonte nem medida própria.** Tudo vem do tema: `Theme.of(context)` e a extensão `SetesTokens`. Os parâmetros de estilo dos `Setes*` (`backgroundColor`, `borderRadius`, `labelStyle` e outros) servem só aos casos já desenhados, como o botão ENTRAR verde das telas de acesso.
7. **Código e número nunca vão no círculo** (`SETES-APP#2` e `#3`). O código do registro, o número de documento, o número de evento, a parcela e a posição da linha vão no `SetesRowCode`: texto alinhado à direita, numa coluna com a largura do maior código da lista. O círculo (`SetesAvatar.initial`) é só para a inicial de um tipo, como o "R" do endereço residencial. O mesmo teste da regra 2 acusa o círculo usado fora disso.

## Catálogo

Cada componente tem seu arquivo em `lib/src/setes_<nome>.dart` e é exportado por `lib/setes_widgets.dart`. Os testes ficam em `test/`.

### Ações

| Componente | Para quê | Por baixo |
|---|---|---|
| `SetesButton` | Botão com rótulo. O `kind` escolhe o tipo: `primary`, `secondary`, `text` ou `filled`. Aceita ícone opcional (nos tipos `primary` e `text`) e `loading`. | `ElevatedButton`, `OutlinedButton`, `TextButton`, `FilledButton` |
| `SetesIconButton` | Botão só com ícone. Use sempre com `tooltip`; aceita contagem opcional (`badgeLabel`). | `IconButton` |
| `SetesFloatingActionButton` | Botão "novo" das telas de pesquisa. | `FloatingActionButton` |
| `SetesSegmentedButton` | Escolha entre poucas opções, lado a lado. | `SegmentedButton` |
| `SetesPopupMenuButton` | Menu de mais ações, com itens, itens marcados e divisórias. | `PopupMenuButton` e itens |

### Campos

| Componente | Para quê | Por baixo |
|---|---|---|
| `SetesTextField` | Campo de texto com rótulo, validação, máscara e ícones. | `TextFormField` |
| `SetesDropdown` | Lista curta e fixa, com rótulo e borda. | `DropdownButtonFormField` |
| `SetesDropdownButton` | Lista enxuta fora de formulário, sem rótulo e sem borda (ex.: itens por página). | `DropdownButton` |
| `SetesLookupField` | Campo de chave estrangeira. Mostra a descrição escolhida e abre a lista de apoio. | `TextFormField` somente leitura |
| `showSetesLookup` | A lista de apoio, com filtro. Devolve o item escolhido. | `Dialog` |
| `SetesCheckbox` | Caixa de marcar com rótulo, ou a caixa sozinha com `SetesCheckbox.box`. | `CheckboxListTile`, `Checkbox` |
| `SetesSwitch` | Liga/desliga com efeito imediato. | `SwitchListTile` |
| `SetesRadioGroup` | Poucas opções exclusivas, todas visíveis. | `RadioGroup`, `Radio` |
| `showSetesDatePicker` | Seletor de data. | `showDatePicker` |

### Estrutura

| Componente | Para quê | Por baixo |
|---|---|---|
| `SetesScaffold` | Estrutura da tela: corpo, barra, gaveta e botão flutuante. | `Scaffold` |
| `SetesAppBar` | Barra de título da tela. | `AppBar` |
| `SetesDrawer` | Menu lateral. | `Drawer` |
| `SetesTab`, `SetesTabBar`, `SetesTabBarView` | Abas. | `Tab`, `TabBar`, `TabBarView` |
| `SetesFormShell` | Casca do cadastro: barra com voltar, título, excluir e salvar. | `Scaffold`, `AppBar` |
| `SetesFormGrid`, `SetesFormGridItem` | Grade responsiva de 12 colunas. Cada campo declara o tamanho: `small`, `medium`, `large` ou `full`. | só layout |
| `SetesCard` | Cartão com o respiro padrão. | `Card` |
| `SetesDivider` | Linha que separa blocos. | `Divider` |
| `SetesExpansionTile` | Linha que abre e fecha os filhos. | `ExpansionTile` |

### Listas e dados

| Componente | Para quê | Por baixo |
|---|---|---|
| `SetesListTile` | Linha de lista. | `ListTile` |
| `SetesRowCode` | O código na frente da linha (também número de documento, evento, parcela ou posição): texto alinhado à direita, numa linha só, na largura do maior código da lista. A tela passa o código e o mais comprido da lista (`widest`, tirado com `SetesRowCode.widestOf`). | `Text` numa largura fixa |
| `SetesTreeView` | Árvore dos cadastros recursivos, com o "+" para criar um filho. | `ListView` de linhas |
| `SetesAvatar` | Círculo com a inicial de um tipo na frente da linha (`SetesAvatar.initial`). Nunca leva código nem número. | `CircleAvatar` |
| `SetesChip` | Selo de texto, com remover opcional. | `Chip`, `InputChip` |
| `SetesBadge` | Contagem sobre um ícone. | `Badge` |

### Mensagens

| Componente | Para quê | Por baixo |
|---|---|---|
| `showSetesMessage` | Mostra o desfecho de uma ação: sucesso, informação, validação ou erro. O código técnico vai em `refText`. | `SnackBar`, `AlertDialog` |
| `showSetesDecision` | Pergunta Sim / Não / Cancelar e devolve a resposta tipada. | `AlertDialog` |
| `SetesAlertDialog`, `SetesDialog` | Diálogo com conteúdo próprio. | `AlertDialog`, `Dialog` |
| `SetesTooltip` | Dica ao passar o mouse. | `Tooltip` |
| `SetesCircularProgressIndicator` | Indicador de carregando. | `CircularProgressIndicator` |

### Conteúdo

| Componente | Para quê | Por baixo |
|---|---|---|
| `SetesText` | Texto da tela. `SetesText.title` faz o título de seção. | `Text` |
| `SetesIcon` | Ícone do Material. | `Icon` |
| `SetesImage` | Imagem de asset (`SetesImage.asset`) ou de bytes (`SetesImage.memory`). | `Image` |

## O tema

As cores, a escala de texto e a densidade vêm de `SetesTheme.build` (`packages/core/lib/src/theme/setes_theme.dart`):

- **Cores.** A primária padrão é o azul do "7" da logomarca e a secundária é o azul-marinho. Cada estabelecimento pode trocar as duas no cadastro do tema (decisão 16). Por isso a tela pede a cor ao tema e nunca escreve o valor.
- **Contraste.** O texto chega a 4,5:1 e o ícone e a borda a 3:1 em toda superfície clara do tema (`UX-CTR-01` e `UX-CTR-02`). Onde o azul padrão é texto (botões, aba e item selecionados, rótulo do campo em foco), o tema usa um tom mais escuro, `SetesColors.blueText`; a barra e o botão preenchido ficam no azul da logomarca. A régua é `SetesContrast` (`packages/core/lib/src/theme/setes_contrast.dart`), e o teste de guarda é `apps/web/test/setes_theme_contrast_test.dart`.
- **Cores semânticas.** `success`, `warning`, `danger` e `info` (`SetesTokens`) servem para ícone, selo, borda e texto: dão 4,5:1 em toda superfície clara do tema.
- **Densidade.** É compacta no desktop (Windows, macOS e Linux, inclusive no navegador) e segue o padrão do Material no toque (Android e iOS).
- **Fonte.** Roboto.

## Criar um componente novo

1. Crie `lib/src/setes_<nome>.dart`. A classe repassa ao widget do Material **com os mesmos padrões**, para que o componente novo não mude a aparência do que já existe.
2. Exporte em `lib/setes_widgets.dart`, na ordem alfabética.
3. Escreva o teste em `test/`. Componente simples vai em `setes_widgets_encapsulados_test.dart`; componente com lógica própria ganha o seu arquivo, como `setes_form_grid_test.dart`.
4. Use o componente na tela.
5. Antes de entregar, rode:

```bash
cd packages/setes_widgets && flutter test
cd apps/web && flutter test test/design_system_guard_test.dart
dart analyze
```
