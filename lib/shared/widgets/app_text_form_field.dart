import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_control_spacing.dart';
import '../../core/theme/app_input_styles.dart';
import '../../core/theme/app_styles.dart';
import '../../core/theme/app_toast_styles.dart';
import 'app_toast.dart';

/// حقل نص موحد يخفي رسالة الخطأ أسفل الحقل ويعرضها عبر Toast مع اهتزاز مؤقت.
class AppTextFormField extends StatefulWidget {
  const AppTextFormField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.validator,
    this.onChanged,
    this.focusNode,
    this.textInputAction = TextInputAction.next,
    this.onFieldSubmitted,
    this.maxLines = 1,
    this.maxLength,
    this.obscureText = false,
    this.obscuringCharacter = '•',
    this.textDirection,
    this.textAlign = TextAlign.start,
    this.style = AppInputStyles.inputText,
    this.decoration,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final FocusNode? focusNode;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onFieldSubmitted;
  final int maxLines;
  final int? maxLength;
  final bool obscureText;
  final String obscuringCharacter;
  final TextDirection? textDirection;
  final TextAlign textAlign;
  final TextStyle style;
  final InputDecoration? decoration;
  final bool enabled;

  @override
  State<AppTextFormField> createState() => AppTextFormFieldState();
}

class AppTextFormFieldState extends State<AppTextFormField>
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
      duration: const Duration(milliseconds: 420),
    );
    _shake = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: -7), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -7, end: 7), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 7, end: -5), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -5, end: 5), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 5, end: 0), weight: 1),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  /// يهز الحقل ويعرض رسالة الخطأ عبر Toast عند فشل التحقق.
  void showInvalid(String message) {
    _errorTimer?.cancel();
    if (mounted) setState(() => _invalid = true);
    _controller.forward(from: 0);
    AppToast.show(context, message: message, type: ToastType.error);
    _errorTimer = Timer(const Duration(milliseconds: 900), () {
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
  Widget build(BuildContext context) => AppControlSpacing.wrap(
        AnimatedBuilder(
          animation: _shake,
          builder: (context, child) => Transform.translate(
            offset: Offset(_shake.value, 0),
            child: child,
          ),
          child: TextFormField(
            controller: widget.controller,
          enabled: widget.enabled,
            keyboardType: widget.keyboardType,
            textCapitalization: widget.textCapitalization,
            inputFormatters: widget.inputFormatters,
            focusNode: widget.focusNode,
            textInputAction: widget.textInputAction,
            maxLines: widget.maxLines,
            maxLength: widget.maxLength,
            obscureText: widget.obscureText,
            obscuringCharacter: widget.obscuringCharacter,
            textDirection: widget.textDirection,
            textAlign: widget.textAlign,
            style: widget.style,
            decoration: (widget.decoration ??
                    AppInputStyles.decoration(label: widget.label, hint: widget.hint))
                .copyWith(
              errorStyle: const TextStyle(
                color: Colors.transparent,
                fontSize: 0,
                height: 0,
              ),
              errorMaxLines: 1,
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
                borderSide: BorderSide(
                  color: _invalid ? AppColors.error : AppStyles.inputBorder,
                  width: _invalid
                      ? AppStyles.inputErrorBorderWidth
                      : AppStyles.inputBorderWidth,
                ),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppInputStyles.borderRadius),
                borderSide: BorderSide(
                  color: _invalid ? AppColors.error : AppColors.primary,
                  width: _invalid
                      ? AppStyles.inputErrorBorderWidth
                      : AppStyles.inputFocusBorderWidth,
                ),
              ),
            ),
            validator: (value) {
              final error = widget.validator?.call(value);
              if (error != null && error.isNotEmpty) showInvalid(error);
              return error;
            },
            onChanged: (value) {
              if (_invalid) {
                _errorTimer?.cancel();
                setState(() => _invalid = false);
              }
              widget.onChanged?.call(value);
            },
            onFieldSubmitted: (value) {
              if (widget.onFieldSubmitted != null) {
                widget.onFieldSubmitted!(value);
                return;
              }
              if (!FocusScope.of(context).nextFocus()) {
                FocusScope.of(context).unfocus();
              }
            },
          ),
        ),
      );
}
