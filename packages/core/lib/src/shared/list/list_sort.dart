import 'package:equatable/equatable.dart';

/// Direção da ordenação — os nomes são os do contrato da API (`asc`/`desc`).
enum SortDirection { asc, desc }

/// A ordem de uma lista: campo + direção (PAG.E2, `SETES-APP#52` a `#55`).
/// UMA forma em texto (`chave:asc`) para os três usos: o parâmetro `sort` da
/// requisição, o `sort` do envelope e o valor da preferência do usuário.
class ListSort extends Equatable {
  const ListSort({required this.key, required this.direction});

  /// Texto → ordem; null quando ausente ou malformado (nunca lança). Se a
  /// chave existe na lista quem decide é a API — o app não valida.
  static ListSort? tryParse(Object? text) {
    if (text is! String) return null;
    final cut = text.lastIndexOf(':');
    if (cut <= 0) return null;
    final direction = SortDirection.values
        .where((d) => d.name == text.substring(cut + 1))
        .firstOrNull;
    return direction == null
        ? null
        : ListSort(key: text.substring(0, cut), direction: direction);
  }

  final String key;
  final SortDirection direction;

  /// O mesmo campo na outra direção.
  ListSort get reversed => ListSort(
        key: key,
        direction: direction == SortDirection.asc
            ? SortDirection.desc
            : SortDirection.asc,
      );

  String toText() => '$key:${direction.name}';

  @override
  List<Object?> get props => [key, direction];
}

/// Um campo pelo qual a API ordena a lista (`sortOptions` do envelope).
class ListSortOption extends Equatable {
  const ListSortOption({
    required this.key,
    required this.labelKey,
    this.initialDirection = SortDirection.asc,
  });

  /// Item do envelope; null quando falta a chave ou o rótulo — a opção é
  /// descartada, como no `SearchCriterion.tryFromJson`.
  static ListSortOption? tryFromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final key = json['key'];
    final labelKey = json['labelKey'];
    if (key is! String || labelKey is! String) return null;
    return ListSortOption(
      key: key,
      labelKey: labelKey,
      initialDirection: json['initialDirection'] == SortDirection.desc.name
          ? SortDirection.desc
          : SortDirection.asc,
    );
  }

  final String key;

  /// Chave i18n do rótulo (`sort.<lista>.<key>`).
  final String labelKey;

  /// Direção com que o campo entra quando é escolhido.
  final SortDirection initialDirection;

  ListSort get initialSort => ListSort(key: key, direction: initialDirection);

  @override
  List<Object?> get props => [key, labelKey, initialDirection];
}
