import 'package:equatable/equatable.dart';

/// Árvore de menus (decisão 21): módulos → interfaces → privilégios. O
/// arranjo vem do setes-api e o veredito (que telas, que verbos) da auth-api
/// (AUTH.E3.P2 — `applyAccess`); o app só compõe e renderiza.
class MenuModule extends Equatable {
  const MenuModule({
    this.id,
    required this.description,
    this.icon,
    this.interfaces = const [],
  });

  /// null = pseudo-módulo vindo de tb_interface.group_default
  final int? id;
  final String description;

  /// NOME de ícone Material (tb_module.image_icon — D4 do módulo de Menus,
  /// 2026-08-04: deixou de ser INT do legado). null = ícone padrão do shell.
  final String? icon;
  final List<MenuInterface> interfaces;

  @override
  List<Object?> get props => [id, description, icon, interfaces];
}

class MenuInterface extends Equatable {
  const MenuInterface({
    required this.id,
    required this.description,
    this.i18nKey,
    this.buttonAction,
    this.imgIndex,
    this.privileges = const [],
  });

  final int id;
  final String description;

  /// Decisão 26: chave de tradução do catálogo (menu.interfaces.\<key\>);
  /// null ou sem tradução → mostra [description] do banco.
  final String? i18nKey;
  final String? buttonAction;
  final int? imgIndex;

  /// Descrições de tb_privilege — alimentam os botões da UI (decisão 21).
  final List<String> privileges;

  bool can(String privilege) =>
      privileges.any((p) => p.toLowerCase() == privilege.toLowerCase());

  @override
  List<Object?> get props => [id, description, i18nKey, buttonAction, imgIndex, privileges];
}
