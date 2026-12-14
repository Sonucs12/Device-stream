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

  @override
  void dispose() {
    _text.dispose();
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
      suffixIcon: ValueListenableBuilder(
        valueListenable: _text,
        builder: (_, value, _) => value.text.isEmpty
            ? const SizedBox.shrink()
            : IconButton(
                onPressed: _clear,
                icon: const Icon(Icons.close),
                tooltip: 'Clear',
              ),
      ),
    );
  }
}
