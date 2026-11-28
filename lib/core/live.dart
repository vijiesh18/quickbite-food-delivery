import 'package:flutter/material.dart';

import 'theme.dart';

/// Subscribes to a stream once (in initState) and rebuilds on every event.
/// Give it a [Key] that changes when the stream's inputs change.
class Live<T> extends StatefulWidget {
  const Live({super.key, required this.stream, required this.builder, this.loading});

  final Stream<T> Function() stream;
  final Widget Function(BuildContext context, T data) builder;
  final Widget? loading;

  @override
  State<Live<T>> createState() => _LiveState<T>();
}

class _LiveState<T> extends State<Live<T>> {
  late final Stream<T> _stream = widget.stream();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<T>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Could not load data.\n${snap.error}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted),
              ),
            ),
          );
        }
        if (snap.connectionState == ConnectionState.waiting) {
          return widget.loading ?? const Center(child: CircularProgressIndicator());
        }
        return widget.builder(context, snap.data as T);
      },
    );
  }
}
