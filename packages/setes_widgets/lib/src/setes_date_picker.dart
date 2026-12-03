import 'package:flutter/material.dart';

/// Encapsula [showDatePicker] (decisão 11): abre o seletor de data e devolve a
/// data escolhida, ou null se o usuário cancelar.
Future<DateTime?> showSetesDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) =>
    showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
    );
