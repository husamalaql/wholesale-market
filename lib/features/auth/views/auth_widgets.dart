import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_input_styles.dart';
import '../../../core/theme/app_control_spacing.dart';
import '../models/auth_models.dart';

/// مربع نص موحد يستخدم عنواناً عائماً داخل الإطار.
class AuthTextField extends StatelessWidget {
  const AuthTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.validator,
    this.maxLines = 1,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String?)? validator;
  final int maxLines;

  @override
  Widget build(BuildContext context) => AppControlSpacing.wrap(TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        textCapitalization: textCapitalization,
        inputFormatters: inputFormatters,
        validator: validator,
        maxLines: maxLines,
        style: AppInputStyles.inputText,
        decoration: AppInputStyles.decoration(label: label, hint: hint),
      ));
}

/// مربع كلمة مرور يدعم النص والأرقام ويهتز عند فشل التحقق.
class AuthPasswordField extends StatefulWidget {
  const AuthPasswordField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.type,
    required this.label,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final PasswordType type;
  final String label;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  @override
  State<AuthPasswordField> createState() => AuthPasswordFieldState();
}

class AuthPasswordFieldState extends State<AuthPasswordField>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _shake;
  Timer? _errorTimer;
  bool _invalid = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _shake = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: -8), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -8, end: 8), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 8, end: -6), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -6, end: 6), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 6, end: 0), weight: 1),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  /// يلوّن الإطار بالأحمر ويهز مربع الإدخال لمدة ثانية واحدة.
  void showInvalid() {
    _errorTimer?.cancel();
    setState(() => _invalid = true);
    _controller.forward(from: 0);
    _errorTimer = Timer(const Duration(seconds: 1), () {
      if (mounted) setState(() => _invalid = false);
    });
  }

  @override
  void dispose() {
    _errorTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.type.digitCount;
    final isNumeric = count != null;
    final hint = isNumeric
        ? List<String>.filled(count, '●').join('  ')
        : 'أدخل كلمة المرور';

    return AppControlSpacing.wrap(AnimatedBuilder(
      animation: _shake,
      builder: (context, child) => Transform.translate(
        offset: Offset(_shake.value, 0),
        child: child,
      ),
      child: TextField(
        controller: widget.controller,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        obscureText: true,
        obscuringCharacter: '●',
        keyboardType:
            isNumeric ? TextInputType.number : TextInputType.visiblePassword,
        textDirection: isNumeric ? TextDirection.ltr : TextDirection.rtl,
        textAlign: isNumeric ? TextAlign.center : TextAlign.start,
        maxLength: count,
        inputFormatters: [
          if (isNumeric) FilteringTextInputFormatter.digitsOnly,
          if (count != null) LengthLimitingTextInputFormatter(count),
        ],
        style: AppInputStyles.inputText.copyWith(
          fontSize: isNumeric ? 25 : AppInputStyles.inputText.fontSize,
          letterSpacing: isNumeric ? 8 : 0,
        ),
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        decoration: AppInputStyles.decoration(
          label: widget.label,
          hint: hint,
          error: _invalid,
        ).copyWith(
          counterText: '',
          hintStyle: isNumeric
              ? const TextStyle(
                  color: Color(0xFFB8C2BC),
                  fontSize: 23,
                  letterSpacing: 8,
                )
              : null,
        ),
      ),
    ));
  }
}
