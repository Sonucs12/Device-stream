import 'package:flutter/material.dart';

import 'app_text_field.dart';

/// A rounded search box with a button that clears it.
class SearchField extends StatefulWidget {
  const SearchField({super.key, required this.hint, required this.onChanged});

  final String hint;
  final ValueChanged<String> onChanged;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final _text = TextEditingController();
  final _hasText = ValueNotifier(false);
  @override
  void initState() { super.initState(); _text.addListener(_changed); }
  void _changed() => _hasText.value = _text.text.isNotEmpty;

  @override
  void dispose() {
    _text.removeListener(_changed);
    _text.dispose();
    _hasText.dispose();
    super.dispose();
  }

  void _clear() {
    _text.clear();
    widget.onChanged('');
  }

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      controller: _text,
      hint: widget.hint,
      radius: 30,
      textInputAction: TextInputAction.search,
      onChanged: widget.onChanged,
      prefixIcon: const Padding(
        padding: EdgeInsets.only(left: 8),
        child: Icon(Icons.search),
      ),
      suffixIcon: ValueListenableBuilder<bool>(
        valueListenable: _hasText,
        builder: (context, hasText, child) => !hasText
            ? const SizedBox.square(dimension: 48)
            : IconButton(
                onPressed: _clear,
                icon: const Icon(Icons.close),
                tooltip: 'Clear',
              ),
      ),
    );
  }
}
