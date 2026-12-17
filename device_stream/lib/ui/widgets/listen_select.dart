import 'package:flutter/widgets.dart';

/// Rebuilds [builder] only when the value picked by [select] changes, not on
/// every notification from [listenable]. Records compare by their fields;
/// pass [equals] for values that hold lists.
class ListenSelect<T> extends StatefulWidget {
  const ListenSelect({
    super.key,
    required this.listenable,
    required this.select,
    required this.builder,
    this.equals,
  });

  final Listenable listenable;
  final T Function() select;
  final Widget Function(BuildContext context, T value) builder;
  final bool Function(T a, T b)? equals;

  @override
  State<ListenSelect<T>> createState() => _ListenSelectState<T>();
}

class _ListenSelectState<T> extends State<ListenSelect<T>> {
  late T _value = widget.select();

  void _changed() {
    final next = widget.select();
    final same = widget.equals?.call(_value, next) ?? _value == next;
    if (!same && mounted) setState(() => _value = next);
  }

  @override
  void initState() {
    super.initState();
    widget.listenable.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant ListenSelect<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listenable != widget.listenable) {
      oldWidget.listenable.removeListener(_changed);
      widget.listenable.addListener(_changed);
    }
    _value = widget.select();
  }

  @override
  void dispose() {
    widget.listenable.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _value);
}
