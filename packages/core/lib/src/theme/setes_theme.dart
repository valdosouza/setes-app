import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'tokens/setes_tokens.dart';

/// Marcadores estáticos da marca (decisão 27 — estilo AppColors do
/// THEME_EXAMPLE.md). Identidade extraída do material oficial Setes
/// (logomarca/flyer) + neutros do weberpsetes (theme.dart).
class SetesColors {
  const SetesColors._();

  // Identidade Setes
  static const Color blue       = Color(0xFF2E6DA4); // azul do "7" da logomarca redonda — PRIMÁRIA padrão
  static const Color green      = Color(0xFF3E9B4F); // verde da marca (círculo/faixas) — apoio/destaques
  static const Color greenDark  = Color(0xFF2E7D32); // gradientes/hover
  static const Color navy       = Color(0xFF1B3A5F); // títulos e faixa institucional

  // Tons de texto (UX-CTR-01, passo UX.E2.P1): a mesma cor, mais escura, até
  // 4,5:1 parado, com o mouse em cima e com o foco do teclado (cada estado
  // sozinho; o toque fica de fora, Q-UX-E2P1-5).
  static const Color blueText    = Color(0xFF296293); // o azul padrão quando é texto: 5,25:1 parado no diálogo
  static const Color greenStrong = Color(0xFF2F743B); // fundo do ENTRAR: branco sobre ele 5,70:1 parado

  // Neutros estruturais (weberpsetes: kBgLightColor/kSecondaryColor/k*TextColor)
  static const Color bgLight    = Color(0xFFF2F4FC); // fundo geral
  static const Color bgDark     = Color(0xFFEBEDFA);
  static const Color surface    = Color(0xFFF5F6FC); // cartões/menus
  static const Color gray       = Color(0xFF566385); // texto pequeno (bodySmall): 4,61:1 na superfície mais escura (UX-CTR-01)
  static const Color titleText  = Color(0xFF30384D);
  static const Color bodyText   = Color(0xFF4D5875);

  // Semânticas: servem também como texto, 4,5:1 em toda superfície clara do
  // tema (UX-CTR-01). O danger é o erro do campo (branco sobre ele 5,98:1).
  static const Color success    = Color(0xFF317033);
  static const Color warning    = Color(0xFF7E5F00);
  static const Color danger     = Color(0xFFC31D19);
  static const Color info       = Color(0xFF0965AE);
}

class SetesMetrics {
  const SetesMetrics._();
  static const double padding = 16.0; // kDefaultPadding do weberpsetes
}

/// Densidade do sistema (onda A — 2026-10-17, Valdo: "densidade fixa no
/// tema"). FIXA por plataforma, não por largura: mouse e teclado (Windows,
/// macOS, Linux — inclusive no navegador) = COMPACTA; toque (Android, iOS)
/// = padrão do Material. Janela estreita no desktop continua compacta —
/// quem decide a largura dos campos é a grade (SetesFormGrid), não o tema.
class SetesDensity {
  const SetesDensity._();

  static bool get compactByPlatform => switch (defaultTargetPlatform) {
        TargetPlatform.windows ||
        TargetPlatform.macOS ||
        TargetPlatform.linux =>
          true,
        _ => false,
      };

  /// Campo de texto: 14 px com respiro vertical menor (~41 px de altura;
  /// era 48 com a densidade compacta do Material e 56 no padrão).
  static const double fieldFontSize = 14;
  static const EdgeInsets fieldPadding =
      EdgeInsets.symmetric(horizontal: 12, vertical: 14);

  /// Rótulo que sobe para a borda do campo: o Material o reduz a 75 % — com
  /// a base em 16 ele fica nos 12 px de antes (com a base em 14 ficaria em
  /// 10,5 px, pequeno demais — visto no passeio de 2026-10-17). A cor do erro
  /// continua vindo do Material; a do foco é o tom de texto (UX.E2.P1).
  static const double floatingLabelFontSize = 16;

  /// Barras (AppBar do sistema e das telas).
  static const double toolbarHeight = 48;

  /// Linhas de lista e itens de menu: uma linha 40 px, duas linhas 56 px.
  static const VisualDensity listDensity =
      VisualDensity(horizontal: -2, vertical: -4);
}

/// Fábrica de tema (decisão 27): a WEB usa UM estilo para todos os módulos.
/// Padrão = identidade Setes; o cliente sobrepõe primary/secondary via
/// tb_institution_theme (decisão 16). Todo o resto deriva dos marcadores —
/// nenhuma tela define cor. (Cores por módulo/app — THEME_EXAMPLE — ficam
/// para os apps Android, fases futuras.)
class SetesTheme {
  const SetesTheme._();

  /// [compact] = densidade compacta (SetesDensity); null = pela plataforma.
  static ThemeData build({Color? primary, Color? secondary, bool? compact}) {
    final Color brandPrimary   = primary ?? SetesColors.blue;   // azul do "7" da logo
    final Color brandSecondary = secondary ?? SetesColors.navy;
    final bool dense = compact ?? SetesDensity.compactByPlatform;

    var scheme = ColorScheme.fromSeed(seedColor: brandPrimary).copyWith(
      primary: brandPrimary,
      secondary: brandSecondary,
      surface: SetesColors.surface,
      error: SetesColors.danger,
    );

    final tokens = SetesTokens(
      brandPrimary: brandPrimary,
      brandSecondary: brandSecondary,
      success: SetesColors.success,
      warning: SetesColors.warning,
      danger: SetesColors.danger,
      info: SetesColors.info,
      menuBackground: SetesColors.surface,
      menuSelected: scheme.primaryContainer,
    );

    // Tom de texto (UX-CTR-01; Q-UX-E2P1-2, "só no texto"): o azul padrão,
    // onde é texto, vai a SetesColors.blueText. A primária do esquema não muda:
    // a barra, as caixas de marcar, a borda de foco e o botão preenchido ficam
    // no azul da logomarca. Outra cor de cliente segue como veio (UX.E3.P4).
    final Color textPrimary =
        brandPrimary == SetesColors.blue ? SetesColors.blueText : brandPrimary;
    // Rótulo desabilitado dos botões: o mesmo do Material.
    final Color disabledText = scheme.onSurface.withValues(alpha: 0.38);

    // Rótulo que sobe para a borda do campo: 16 px no compacto
    // (SetesDensity) e, com foco e sem erro, o tom de texto; nos outros
    // estados a cor é a do Material.
    final floatingLabelStyle = WidgetStateTextStyle.resolveWith((states) {
      final bool focusedOk = states.contains(WidgetState.focused) &&
          !states.contains(WidgetState.error);
      return TextStyle(
        fontSize: dense ? SetesDensity.floatingLabelFontSize : null,
        color: focusedOk ? textPrimary : null,
      );
    });

    const baseText = TextTheme();
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: [tokens],
      scaffoldBackgroundColor: SetesColors.bgLight,
      // Densidade (SetesDensity): compacta no desktop, padrão no toque.
      visualDensity: dense ? VisualDensity.compact : VisualDensity.standard,
      inputDecorationTheme: dense
          ? InputDecorationTheme(
              isDense: true,
              contentPadding: SetesDensity.fieldPadding,
              floatingLabelStyle: floatingLabelStyle,
            )
          : InputDecorationTheme(floatingLabelStyle: floatingLabelStyle),
      // Item selecionado de lista e de menu: texto e ícone no tom de texto.
      listTileTheme: ListTileThemeData(
        visualDensity: dense ? SetesDensity.listDensity : null,
        selectedColor: textPrimary,
      ),
      // Onde o azul é texto: os rótulos dos botões (a camada do mouse e do
      // foco sai da mesma cor) e o da aba selecionada (o indicador segue na
      // primária).
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
            foregroundColor: textPrimary, disabledForegroundColor: disabledText),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            foregroundColor: textPrimary, disabledForegroundColor: disabledText),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
            foregroundColor: textPrimary, disabledForegroundColor: disabledText),
      ),
      tabBarTheme: TabBarThemeData(labelColor: textPrimary),
      // Calendário (Q-UX-E2P1-6): o "hoje" e o ano corrente, quando não
      // selecionados, no tom de texto; o mês e ano do topo no cinza escuro do
      // tema (o Material usa onSurface a 60%). O fundo do selecionado e a
      // borda do "hoje" seguem na primária.
      datePickerTheme: DatePickerThemeData(
        todayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return scheme.onPrimary;
          if (states.contains(WidgetState.disabled)) {
            return scheme.primary.withValues(alpha: 0.38);
          }
          return textPrimary;
        }),
        subHeaderForegroundColor: scheme.onSurfaceVariant,
      ),
      // Faixa da marca: primária com texto branco (flyer Setes)
      appBarTheme: AppBarTheme(
        backgroundColor: brandPrimary,
        foregroundColor: Colors.white,
        toolbarHeight: dense ? SetesDensity.toolbarHeight : null,
      ),
      textTheme: baseText.copyWith(
        // Texto digitado nos campos e título das linhas de lista (M3).
        bodyLarge: dense
            ? const TextStyle(fontSize: SetesDensity.fieldFontSize)
            : null,
        titleLarge: const TextStyle(
            fontSize: 20, fontWeight: FontWeight.w600, color: SetesColors.titleText),
        titleMedium: const TextStyle(
            fontSize: 16, fontWeight: FontWeight.w600, color: SetesColors.titleText),
        bodyMedium: const TextStyle(fontSize: 14, color: SetesColors.bodyText),
        bodySmall: const TextStyle(fontSize: 12, color: SetesColors.gray),
      ),
    );
  }

  // ------------------------------------------------------------------
  // Conversão hex ↔ Color (formato da API: #RRGGBB)
  // ------------------------------------------------------------------

  static Color? colorFromHex(String? hex) {
    if (hex == null || hex.isEmpty) return null;
    var value = hex.replaceFirst('#', '');
    if (value.length == 6) value = 'FF$value';
    final parsed = int.tryParse(value, radix: 16);
    return parsed == null ? null : Color(parsed);
  }

  static String colorToHex(Color color) {
    String two(double v) =>
        (v * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0').toUpperCase();
    return '#${two(color.r)}${two(color.g)}${two(color.b)}';
  }
}
