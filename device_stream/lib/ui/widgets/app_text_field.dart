import 'package:flutter/material.dart';

/// The app's text box. Its border glows in smoothly when focused, and tapping
/// anywhere else takes the cursor away.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    this.controller,
    this.initialValue,
    this.label,
    this.hint,
    this.prefixIcon,
    this.suffixIcon,
    this.radius = 12,
    this.autofocus = false,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController? controller;

  /// Used when there is no [controller].
  final String? initialValue;
  final String? label;
  final String? hint;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final double radius;
  final bool autofocus;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late final TextEditingController? _own = widget.controller == null
      ? TextEditingController(text: widget.initialValue)
      : null;
  final _focused = ValueNotifier(false);

  @override
  void dispose() {
    _own?.dispose();
    _focused.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final input = TextField(
          controller: widget.controller ?? _own,
          autofocus: widget.autofocus,
          textInputAction: widget.textInputAction,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hint,
            prefixIcon: widget.prefixIcon,
            suffixIcon: widget.suffixIcon,
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
          ),
    );

    return RepaintBoundary(child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) => _focused.value = focused,
      child: ValueListenableBuilder<bool>(
        valueListenable: _focused, child: input,
        builder: (context, focused, child) => AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(widget.radius),
            border: Border.all(color: focused ? colors.primary : colors.outlineVariant, width: 1.5),
            boxShadow: [BoxShadow(color: colors.primary.withValues(alpha: focused ? .3 : 0), blurRadius: focused ? 10 : 0)],
          ),
          child: child,
        ),
      ),
    ));
  }
}
