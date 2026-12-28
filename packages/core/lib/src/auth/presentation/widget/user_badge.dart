import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../access/domain/usecase/get_access_usecase.dart';
import '../../../shared/http/api_client.dart';
import '../../../shared/storage/local_prefs.dart';
import '../../../theme/presentation/cubit/theme_cubit.dart';
import '../../domain/entity/session_user.dart';
import '../../domain/usecase/get_me_usecase.dart';
import '../content/profile_label.dart';

/// Item a mais no menu do usuário (ex.: idioma e tema no celular, onde a
/// barra não tem espaço para os ícones — onda D da densidade).
class UserBadgeEntry {
  const UserBadgeEntry({
    required this.label,
    required this.onSelected,
    this.icon,
    this.checked,
  });

  final String label;
  final VoidCallback onSelected;
  final IconData? icon;

  /// Não nulo = item marcável (ex.: o idioma corrente).
  final bool? checked;
}

/// Identificação do usuário logado (GET /api/core/me do setes-api) e o perfil
/// do veredito da auth-api (GET /v1/access, AUTH.E3.P2), + menu com "Sair".
///
/// Logout ATIVO revoga o "Manter conectado" (pedido do Valdo): limpa o
/// token persistido E a flag keep_connected, zera o tema para o padrão
/// Setes e volta ao login.
class UserBadge extends StatefulWidget {
  const UserBadge({
    super.key,
    this.usecase,
    this.accessUsecase,
    this.compact = false,
    this.entriesBuilder,
    this.onMyPassword,
  });

  /// Optional usecase for tests; when null, uses `Modular.get<GetMeUsecase>()`.
  final GetMeUsecase? usecase;

  /// O perfil do subtítulo (veredito da auth-api). Opcional para teste; nulo
  /// usa `Modular.get<GetAccessUsecase>()`.
  final GetAccessUsecase? accessUsecase;

  /// Só o ícone (barra do celular): o nome vai para o topo do menu.
  final bool compact;

  /// Itens a mais no menu, entre a identificação e o "Sair". Montados ao
  /// abrir o menu, com o contexto do PRÓPRIO badge — o do popup morre quando
  /// ele fecha, antes de o item ser executado.
  final List<UserBadgeEntry> Function(BuildContext context)? entriesBuilder;

  /// O item "Minha senha" (CONV.E1.P2). Nulo = abre `/home/my-password`; o teste passa o seu.
  final VoidCallback? onMyPassword;

  @override
  State<UserBadge> createState() => _UserBadgeState();
}

class _UserBadgeState extends State<UserBadge> {
  SessionUser? _user;
  String _profile = '';
  List<UserBadgeEntry> _entries = const [];

  @override
  void initState() {
    super.initState();
    final usecase = widget.usecase ?? Modular.get<GetMeUsecase>();
    usecase().then((result) {
      if (!mounted) return;
      result.fold((_) {}, (user) => setState(() => _user = user));
    });
    // Leitura que falha deixa o selo sem o perfil (só nome e institution).
    final accessUsecase = widget.accessUsecase ?? Modular.get<GetAccessUsecase>();
    accessUsecase().then((result) {
      if (!mounted) return;
      result.fold((_) {}, (access) => setState(() => _profile = access.profile));
    });
  }

  Future<void> _logout() async {
    final prefs = Modular.get<LocalPrefs>();
    Modular.get<ApiClient>().token = null;
    await prefs.setSessionToken(null);
    await prefs.setKeepConnected(false); // logout ativo revoga o "Manter conectado"
    Modular.get<ThemeCubit>().reset();   // volta ao tema padrão Setes no login
    Modular.to.navigate('/login');
  }

  void _onSelected(String value) {
    if (value == 'logout') {
      _logout();
      return;
    }
    if (value == 'my-password') {
      // CONV.E1.P2 (D-UC8): a "Minha senha" do titular logado, página da casa
      (widget.onMyPassword ?? () => Modular.to.pushNamed('/home/my-password'))();
      return;
    }
    final index = int.tryParse(value.replaceFirst('entry:', ''));
    if (index != null && index < _entries.length) _entries[index].onSelected();
  }

  /// Ícone + nome + seta. Nome: até 160 px na barra (largura livre); numa
  /// coluna (largura limitada — o pé do menu lateral) encolhe com reticências.
  Widget _full(String name) => LayoutBuilder(
        builder: (context, constraints) {
          final text = SetesText(name, overflow: TextOverflow.ellipsis);
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SetesIcon(Icons.account_circle_outlined),
              const SizedBox(width: 6),
              if (constraints.hasBoundedWidth)
                Flexible(child: text)
              else
                ConstrainedBox(constraints: const BoxConstraints(maxWidth: 160), child: text),
              const SetesIcon(Icons.arrow_drop_down),
            ],
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final name = _user?.name ?? '';
    final profile = profileLabel(_profile);
    final subtitle = [
      if (_user?.institutionName != null) _user!.institutionName!,
      if (profile.isNotEmpty) profile,
    ].join(' · ');

    return SetesPopupMenuButton<String>(
      // CONV.E1.P2: o botão abre um menu (Minha senha, Sair…) — sem o nome, o nome dele é "Menu do usuário", nunca "Sair" (UX-NOM-01)
      tooltip: name.isEmpty ? 'home.userMenu'.tr() : name,
      onSelected: _onSelected,
      itemBuilder: (popupContext) {
        _entries = widget.entriesBuilder?.call(context) ?? const [];
        return [
          if (widget.compact && name.isNotEmpty)
            SetesPopupMenuItem<String>(
              enabled: false,
              child: SetesText(name, style: Theme.of(popupContext).textTheme.titleSmall),
            ),
          if (subtitle.isNotEmpty)
            SetesPopupMenuItem<String>(
              enabled: false,
              child: SetesText(subtitle, style: Theme.of(popupContext).textTheme.bodySmall),
            ),
          if (_entries.isNotEmpty) const SetesPopupMenuDivider(),
          for (final (index, entry) in _entries.indexed)
            if (entry.checked != null)
              SetesCheckedPopupMenuItem<String>(
                value: 'entry:$index',
                checked: entry.checked!,
                child: SetesText(entry.label),
              )
            else
              SetesPopupMenuItem<String>(
                value: 'entry:$index',
                child: Row(
                  children: [
                    SetesIcon(entry.icon, size: 18),
                    const SizedBox(width: 8),
                    SetesText(entry.label),
                  ],
                ),
              ),
          // o divisor separa a identificação (ou os itens a mais) das ações da conta, sempre
          if (_entries.isNotEmpty || subtitle.isNotEmpty || (widget.compact && name.isNotEmpty)) const SetesPopupMenuDivider(),
          SetesPopupMenuItem<String>(
            value: 'my-password',
            child: Row(
              children: [
                const SetesIcon(Icons.lock_outline, size: 18),
                const SizedBox(width: 8),
                SetesText('auth.myPassword.title'.tr()),
              ],
            ),
          ),
          SetesPopupMenuItem<String>(
            value: 'logout',
            child: Row(
              children: [
                const SetesIcon(Icons.logout, size: 18),
                const SizedBox(width: 8),
                SetesText('home.logout'.tr()),
              ],
            ),
          ),
        ];
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: widget.compact
            ? const Row(
                mainAxisSize: MainAxisSize.min,
                children: [SetesIcon(Icons.account_circle_outlined), SetesIcon(Icons.arrow_drop_down)],
              )
            : _full(name),
      ),
    );
  }
}
