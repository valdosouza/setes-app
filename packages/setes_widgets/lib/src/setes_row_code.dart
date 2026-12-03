import 'dart:math' as math;

import 'package:flutter/material.dart';

/// O código do registro na frente da linha de uma lista (`SETES-APP#2` e
/// `#3`): texto numa linha só, alinhado à direita, numa coluna com a largura
/// do maior código em tela — nunca um círculo de tamanho fixo. Vale para
/// código, número de documento, número de evento, parcela e posição da
/// linha. O [SetesAvatar] fica só para a inicial de um tipo.
///
/// A tela entrega o código e, numa lista, o mais comprido dela ([widest],
/// tirado com [widestOf]); cor, fonte e largura são da peça.
class SetesRowCode extends StatelessWidget {
  const SetesRowCode(this.code, {this.widest, super.key});

  /// O código como a tela o mostra (id, número, código oficial).
  final String code;

  /// O código mais comprido da lista em tela: todas as linhas reservam a
  /// largura dele, e os nomes ficam alinhados. null = a do próprio [code].
  final String? widest;

  /// A coluna nunca é mais estreita que a largura deste número de algarismos.
  static const minDigits = 4;

  /// Teto da coluna, na largura de algarismos; acima disso o código ganha
  /// reticências no fim.
  static const maxDigits = 12;

  /// O código de mais caracteres de [codes] ('' quando não há nenhum).
  static String widestOf(Iterable<String> codes) => codes.fold(
      '', (longest, code) => code.length > longest.length ? code : longest);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w500,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);

    double widthOf(String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    final floor = widthOf('0' * minDigits);
    final ceiling = widthOf('0' * maxDigits);
    // Nunca menor que o próprio código, mesmo que a tela tenha entregue um
    // [widest] mais curto: código cortado é pior que coluna desalinhada.
    final wanted = math.max(widthOf(widest ?? code), widthOf(code));
    final width = wanted.clamp(floor, ceiling).ceilToDouble();

    return SizedBox(
      width: width,
      child: Text(
        code,
        style: style,
        textAlign: TextAlign.end,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
