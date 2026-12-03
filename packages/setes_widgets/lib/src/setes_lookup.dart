import 'package:flutter/material.dart';

import 'setes_row_code.dart';

/// Lista de apoio genérica de FK (skill campo-lookup-fk.md, padrão do
/// customer_register_city_list_widget do app antigo): filtro incremental no
/// topo, carga inicial na abertura, `ListView.separated` com `ListTile` e o
/// código do item em [SetesRowCode] (texto alinhado, `SETES-APP#2` — nunca
/// no círculo); retorna o item escolhido via `Navigator.pop`.
///
/// O pacote não depende de easy_localization: [title], [filterHint] e
/// [emptyText] chegam JÁ traduzidos pelo chamador (ex.: 'lookup.countries'.tr(),
/// 'register.filterHint'.tr(), 'register.emptyList'.tr()).
///
/// [itemAvatar] (opcional): o texto do código quando ele NÃO é o [itemId] —
/// ex.: códigos oficiais com zeros à esquerda (CST '000' da classificação
/// IBS/CBS) ou uma forma curta escolhida pela tela (NBS de 9 dígitos →
/// capítulo '1.01'). Ausente = o código mostrado é o [itemId].
///
/// [onCreate] (opcional — "criar na hora", D-PR5/D-PR28 do cadastro de
/// produtos): com filtro digitado e nenhum item de rótulo IGUAL a ele, a
/// lista mostra no topo a linha [createLabel] (texto JÁ traduzido, ex.
/// 'Criar «Acme»'). O toque chama [onCreate] com o filtro; o item devolvido
/// fecha a lista como se tivesse sido escolhido. null ou erro = a lista fica
/// aberta (quem chama mostra o erro — o pacote não conhece a ponte de
/// feedback do app). Ausente = nada muda.
Future<T?> showSetesLookup<T>({
  required BuildContext context,
  required String title,
  required String filterHint,
  required String emptyText,
  required Future<List<T>> Function(String filter) onSearch,
  required int Function(T item) itemId,
  required String Function(T item) itemLabel,
  String Function(T item)? itemAvatar,
  Future<T?> Function(String filter)? onCreate,
  String Function(String filter)? createLabel,
}) =>
    showDialog<T>(
      context: context,
      builder: (_) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
          child: _SetesLookupBody<T>(
            title: title,
            filterHint: filterHint,
            emptyText: emptyText,
            onSearch: onSearch,
            itemId: itemId,
            itemLabel: itemLabel,
            itemAvatar: itemAvatar,
            onCreate: onCreate,
            createLabel: createLabel,
          ),
        ),
      ),
    );

class _SetesLookupBody<T> extends StatefulWidget {
  const _SetesLookupBody({
    required this.title,
    required this.filterHint,
    required this.emptyText,
    required this.onSearch,
    required this.itemId,
    required this.itemLabel,
    this.itemAvatar,
    this.onCreate,
    this.createLabel,
  });

  final String title;
  final String filterHint;
  final String emptyText;
  final Future<List<T>> Function(String filter) onSearch;
  final int Function(T item) itemId;
  final String Function(T item) itemLabel;
  final String Function(T item)? itemAvatar;
  final Future<T?> Function(String filter)? onCreate;
  final String Function(String filter)? createLabel;

  @override
  State<_SetesLookupBody<T>> createState() => _SetesLookupBodyState<T>();
}

class _SetesLookupBodyState<T> extends State<_SetesLookupBody<T>> {
  List<T> _items = [];
  bool _loading = true;
  String? _error;

  /// Filtro corrente (o "criar na hora" usa o texto digitado).
  String _filter = '';

  /// Trava de reentrância do "criar" (duplo toque não cria duas vezes).
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _search(''); // carga inicial já na abertura
  }

  Future<void> _search(String filter) async {
    _filter = filter;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await widget.onSearch(filter);
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (err) {
      // Falha na consulta NUNCA deixa o dialog em loading infinito
      // (fix 2026-07-18): mostra a mensagem e permite tentar outro filtro.
      if (!mounted) return;
      setState(() {
        _items = [];
        _loading = false;
        _error = err.toString();
      });
    }
  }

  /// Linha "criar" visível: há [onCreate], filtro com texto e nenhum item
  /// carregado cujo rótulo seja o próprio filtro (sem caixa nem espaços).
  bool get _showCreate {
    final text = _filter.trim();
    if (widget.onCreate == null || text.isEmpty || _loading) return false;
    final key = text.toLowerCase();
    return !_items.any((i) => widget.itemLabel(i).trim().toLowerCase() == key);
  }

  Future<void> _create() async {
    if (_creating) return;
    final text = _filter.trim();
    setState(() => _creating = true);
    T? created;
    try {
      created = await widget.onCreate!(text);
    } catch (_) {
      created = null; // quem chama já mostrou o erro; a lista segue aberta
    }
    if (!mounted) return;
    setState(() => _creating = false);
    if (created != null) Navigator.of(context).pop(created);
  }

  Widget _buildCreate() => ListTile(
        key: const ValueKey('setes-lookup-create'),
        leading: _creating
            ? const SizedBox(
                width: 24, height: 24,
                child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.add),
        title: Text(widget.createLabel?.call(_filter.trim()) ??
            '+ ${_filter.trim()}'),
        onTap: _creating ? null : _create,
      );

  Widget _buildList() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    }
    if (_items.isEmpty) return Center(child: Text(widget.emptyText));
    String codeOf(T item) =>
        widget.itemAvatar?.call(item) ?? '${widget.itemId(item)}';
    final widest = SetesRowCode.widestOf(_items.map(codeOf));
    return ListView.separated(
      itemCount: _items.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = _items[index];
        return ListTile(
          leading: SetesRowCode(codeOf(item), widest: widest),
          title: Text(widget.itemLabel(item)),
          onTap: () => Navigator.of(context).pop(item),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        // Cabeçalho no estilo AppBar — cores SEMPRE do tema (decisão 16).
        Container(
          color: colors.primary,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              IconButton(
                icon: Icon(Icons.close, color: colors.onPrimary),
                onPressed: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: Text(
                  widget.title,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(color: colors.onPrimary),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            autofocus: true,
            onChanged: _search, // pesquisa incremental
            decoration: InputDecoration(
              hintText: widget.filterHint,
              prefixIcon: const Icon(Icons.search),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        if (_showCreate) _buildCreate(),
        Expanded(child: _buildList()),
      ],
    );
  }
}
