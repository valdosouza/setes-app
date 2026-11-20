import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';

/// 409 `GTIN_TAKEN` (D-PR19) na língua da tela: com `fields[1] = { field:
/// 'id', message: id }` (o GTIN é de OUTRO produto) a frase nomeia esse
/// produto; sem ele, o GTIN se repete na própria grade. O campo ancorado é
/// o `fields[0]` da API (`baseUnit.gtin` na ficha, `levels.N.gtin` na
/// sub-rota "Unidades e GTIN"). Outras falhas passam intactas.
Failure gtinTakenFailure(Failure failure) {
  if (failure.code != 'GTIN_TAKEN' || failure.fields.isEmpty) return failure;
  final other = failure.fieldMessage('id');
  final message = other == null
      ? 'forms.merchandise.tradeUnits.gtinRepeated'.tr()
      : 'forms.merchandise.gtinTaken'.tr(args: [other]);
  return Failure(
    message: message,
    statusCode: failure.statusCode,
    code: failure.code,
    supportRef: failure.supportRef,
    fields: [FailureField(field: failure.fields.first.field, message: message)],
  );
}
