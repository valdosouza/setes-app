import 'package:flutter/material.dart';
import 'package:setes_widgets/setes_widgets.dart';

import '../../../theme/setes_theme.dart';
import 'auth_styles.dart';

/// Campo padrão das telas de auth: rótulo branco em negrito + caixa
/// translúcida com ícone e hint brancos (visual weberpsetes). Campos de
/// senha ganham o olho de mostrar/ocultar.
class AuthField extends StatefulWidget {
  const AuthField({
    required this.label,
    required this.hint,
    required this.controller,
    this.icon,
    this.obscure = false,
    this.keyboardType,
    this.onSubmitted,
    this.focusNode,
    super.key,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final IconData? icon;
  final bool obscure;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onSubmitted;

  /// Devolver o foco ao campo pendente após o dialog de validação (R3).
  final FocusNode? focusNode;

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SetesText(widget.label, style: AuthStyles.label),
          const SizedBox(height: 10),
          Container(
            alignment: Alignment.centerLeft,
            decoration: AuthStyles.field(context),
            child: SetesTextField.custom(
              controller: widget.controller,
              focusNode: widget.focusNode,
              obscureText: widget.obscure && !_visible,
              keyboardType: widget.keyboardType,
              onSubmitted: widget.onSubmitted,
              style: AuthStyles.input,
              decoration: InputDecoration(
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                prefixIcon: widget.icon != null
                    ? SetesIcon(widget.icon, color: Colors.white)
                    : null,
                hintText: widget.hint,
                hintStyle: AuthStyles.hint,
                suffixIcon: widget.obscure
                    ? SetesIconButton(
                        icon: _visible ? Icons.visibility : Icons.visibility_off,
                        iconColor: Colors.white,
                        onPressed: () => setState(() => _visible = !_visible),
                      )
                    : null,
              ),
            ),
          ),
        ],
      );
}

/// Botão de destaque das telas de auth (ENTRAR do flyer — verde Setes, no tom
/// forte que dá ao rótulo branco 4,5:1 parado, com o mouse e com o foco:
/// UX-CTR-01, passo UX.E2.P1).
class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({
    required this.label,
    required this.onPressed,
    this.loading = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: 52,
        child: SetesButton(
          label: label.toUpperCase(),
          onPressed: onPressed,
          loading: loading,
          backgroundColor: SetesColors.greenStrong,
          foregroundColor: Colors.white,
          borderRadius: 26,
          textStyle: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2),
          loadingColor: Colors.white,
          loadingSize: 22,
        ),
      );
}
