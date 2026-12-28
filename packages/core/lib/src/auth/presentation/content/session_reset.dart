import 'package:flutter_modular/flutter_modular.dart';

import '../../../shared/http/product_token.dart';
import '../../../shared/storage/local_prefs.dart';
import '../../../theme/presentation/cubit/theme_cubit.dart';

/// A limpeza da sessão depois da "Minha senha" (CONV.E1.P2): a auth-api já derrubou as sessões abertas, esta inclusive (D-EA7).
/// No molde do ouvinte de expiração do app (`apps/web/lib/app/app_widget.dart`): o token desta aba vira nulo; a sessão SALVA só é
/// apagada se for a desta aba (outra aba pode ter entrado depois — F2B-ADV-11); o tema volta ao padrão. O "Manter conectado" NÃO
/// muda: como na expiração (D-F138), só o "Sair" ativo o revoga (decidido com a ficha do passo, 2026-12-28).
/// Os parâmetros são para o teste; nulos, vêm do Modular.
Future<void> resetSessionAfterPasswordChange({
  ProductToken? session,
  LocalPrefs? prefs,
  void Function()? resetTheme,
}) async {
  final token = session ?? Modular.get<ProductToken>();
  final mine = token.value;
  token.value = null;
  final store = prefs ?? Modular.get<LocalPrefs>();
  final stored = await store.getSessionTokenFresh();
  if (stored == null || stored == mine) await store.setSessionToken(null);
  (resetTheme ?? Modular.get<ThemeCubit>().reset)();
}
