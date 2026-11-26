import 'federal_id.dart';
import 'mask.dart';
import 'password_policy.dart';

/// Assinatura padrão do Flutter Form (`TextFormField.validator`).
typedef SetesValidator = String? Function(String? value);

/// Validadores componíveis do setes-app (decisões 18 e 22 da Fase 2).
///
/// CONVENÇÕES (decisões 18/19 + skill internacionalizar-form.md):
/// - O retorno de erro é uma CHAVE i18n (`forms.validation.*`) — a fábrica de
///   cadastros traduz com `.tr()`. O parâmetro [message] permite override
///   manual (aceita outra chave i18n ou texto já traduzido).
/// - Exceto `required`, todo validador PASSA em valor vazio — "válido SE
///   preenchido"; obrigatoriedade é sempre explícita via `required()`.
/// - CPF/CNPJ/CEP/fone esperam somente dígitos (dados nunca gravam máscara).
/// - As regras espelham setes-api/src/shared/validation/validators.ts —
///   mudar aqui exige mudar lá.
class SetesValidators {
  const SetesValidators._();

  /// Encadeia validadores: devolve o primeiro erro encontrado.
  static SetesValidator compose(List<SetesValidator> validators) =>
      (value) {
        for (final validator in validators) {
          final error = validator(value);
          if (error != null) return error;
        }
        return null;
      };

  /// Campo não pode estar em branco.
  static SetesValidator required({String? message}) => (value) =>
      (value == null || value.trim().isEmpty)
          ? (message ?? 'forms.validation.required')
          : null;

  /// Senha NOVA pela política única (D-EA5 — [PasswordPolicy], espelho da API): vazio passa (obrigatoriedade é do `required()`).
  /// [loginEmail] lê o e-mail de login da MESMA tela na hora de validar (D-EA16 — a senha não pode conter o trecho antes do @).
  static SetesValidator password({String? Function()? loginEmail}) =>
      (value) => PasswordPolicy.validate(value, loginEmail: loginEmail?.call());

  static SetesValidator minLength(int length, {String? message}) =>
      _ifFilled((value) => value.trim().length < length
          ? (message ?? 'forms.validation.minLength')
          : null);

  static SetesValidator maxLength(int length, {String? message}) =>
      _ifFilled((value) => value.trim().length > length
          ? (message ?? 'forms.validation.maxLength')
          : null);

  /// Somente números (sem máscara).
  static SetesValidator onlyDigits({String? message}) =>
      _ifFilled((value) => RegExp(r'^\d+$').hasMatch(value)
          ? null
          : (message ?? 'forms.validation.onlyDigits'));

  /// Somente letras (inclui acentuadas e espaço).
  static SetesValidator onlyLetters({String? message}) =>
      _ifFilled((value) => RegExp(r'^[a-zA-ZÀ-ÿ ]+$').hasMatch(value)
          ? null
          : (message ?? 'forms.validation.onlyLetters'));

  /// CPF com dígito verificador (11 dígitos, sem máscara) — SE preenchido.
  static SetesValidator cpf({String? message}) =>
      _ifFilled((value) => isValidCpf(unmask(value))
          ? null
          : (message ?? 'forms.validation.cpf'));

  /// CNPJ com dígito verificador (14 dígitos, sem máscara) — SE preenchido.
  static SetesValidator cnpj({String? message}) =>
      _ifFilled((value) => isValidCnpj(unmask(value))
          ? null
          : (message ?? 'forms.validation.cnpj'));

  /// CEP brasileiro: 8 dígitos — SE preenchido.
  static SetesValidator cep({String? message}) =>
      _ifFilled((value) => RegExp(r'^\d{8}$').hasMatch(unmask(value))
          ? null
          : (message ?? 'forms.validation.cep'));

  /// Fone brasileiro: 10 (fixo) ou 11 (celular) dígitos — SE preenchido.
  /// Máscara de digitação: `(##) #-####-####` (decisão 16).
  static SetesValidator phoneBr({String? message}) =>
      _ifFilled((value) => RegExp(r'^\d{10,11}$').hasMatch(unmask(value))
          ? null
          : (message ?? 'forms.validation.phone'));

  static SetesValidator email({String? message}) =>
      _ifFilled((value) => RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$').hasMatch(value.trim())
          ? null
          : (message ?? 'forms.validation.email'));

  /// NCM PLENO (exatamente 8 dígitos, sem máscara) — SE preenchido. D-PR13
  /// (frente do cadastro de produtos, 2026-10-17): o motor casa por igualdade
  /// exata (D36); NCM parcial nunca casaria. Espelho de `isNcm` da API.
  static SetesValidator ncm({String? message}) =>
      _ifFilled((value) => isNcm(value.trim())
          ? null
          : (message ?? 'forms.validation.ncm'));

  /// Valor completo casa com a máscara `#`/`A` (decisão 16) — SE preenchido.
  static SetesValidator mask(String mask, {String? message}) =>
      _ifFilled((value) => matchesMask(mask, value)
          ? null
          : (message ?? 'forms.validation.mask'));

  /// "Válido SE preenchido": vazio passa (obrigatoriedade é do required()).
  static SetesValidator _ifFilled(String? Function(String value) check) =>
      (value) {
        if (value == null || value.trim().isEmpty) return null;
        return check(value);
      };

  // -------------------------------------------------------------------
  // Funções puras (mesmos algoritmos do validators.ts da API)
  // -------------------------------------------------------------------

  /// CEST: exatamente 7 dígitos ASCII — mesma regra do `isCest` de
  /// setes-api/src/shared/validation/validators.ts (D-PR6; RF-NFE-08: só a
  /// FORMA — o CEST indica mercadoria PASSÍVEL de ST, não a operação com ST).
  static bool isCest(String value) => RegExp(r'^\d{7}$').hasMatch(value);

  /// CPF com DV — a regra é a da inscrição federal (D-CJ2: espelho da peça `fiscal-api/federal-id`, mesmo vetor de casos).
  static bool isValidCpf(String cpf) => FederalIdRules.isValidCpf(cpf);

  /// CNPJ com DV — forma canônica `[0-9A-Z]{12}[0-9]{2}` (letras MAIÚSCULAS; DV ASCII − 48). Delega à regra única (D-CJ2).
  static bool isValidCnpj(String cnpj) => FederalIdRules.isValidCnpj(cnpj);

  /// NCM pleno: exatamente 8 dígitos ASCII — mesma regra do `isNcm` de
  /// setes-api/src/shared/validation/validators.ts (sem canonizar aqui).
  static bool isNcm(String value) => RegExp(r'^\d{8}$').hasMatch(value);

  /// GTIN GS1 (cEAN/cEANTrib — RF-NFE-10; D-PR15/D-PR19): 8, 12, 13 ou 14
  /// dígitos ASCII com o dígito verificador do módulo 10 da GS1 (pesos 3 e
  /// 1 alternados a partir do dígito à esquerda do DV); todo zero é
  /// recusado (fecha o DV mas não é GTIN de ninguém). Só forma + DV: o
  /// prefixo GS1 é dado versionado da emissão (D-NE116). Espelho do
  /// `isGtin` de setes-api/src/shared/validation/validators.ts — o MESMO
  /// vetor de casos (`gtin.vector.json`) prova os dois lados.
  static bool isGtin(String value) {
    if (!RegExp(r'^(\d{8}|\d{12}|\d{13}|\d{14})$').hasMatch(value)) {
      return false;
    }
    if (RegExp(r'^0+$').hasMatch(value)) return false;
    final digits = value.codeUnits.map((c) => c - 48).toList();
    final check = digits.removeLast();
    var sum = 0;
    var weight = 3;
    for (var i = digits.length - 1; i >= 0; i--) {
      sum += digits[i] * weight;
      weight = weight == 3 ? 1 : 3;
    }
    return (10 - (sum % 10)) % 10 == check;
  }

  /// IDENTIDADE GS1 do GTIN: a forma de 14 dígitos com zeros à esquerda
  /// (A-PR3 — o GTIN-13 7891234567895 e o GTIN-14 07891234567895 são o
  /// mesmo código). Espelho do `gtinIdentity` da API.
  static String gtinIdentity(String gtin) => gtin.padLeft(14, '0');
}
