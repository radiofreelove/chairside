/// Loads something from the desk and shows it, with a retry on failure.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../auth/auth.dart';
import '../desk/desk.dart';
import 'scope.dart';

typedef Load<T> = Future<T> Function(EditorDesk desk);

class DeskLoader<T> extends StatefulWidget {
  const DeskLoader({required this.load, required this.builder, super.key});

  final Load<T> load;

  /// Builds the loaded value. [reload] fetches it again.
  final Widget Function(BuildContext context, T value, VoidCallback reload)
  builder;

  @override
  State<DeskLoader<T>> createState() => _DeskLoaderState<T>();
}

class _DeskLoaderState<T> extends State<DeskLoader<T>> {
  Future<T>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _start();
  }

  Future<T> _start() {
    final scope = DeskScope.of(context);
    final future = widget.load(scope.desk);
    unawaited(
      future.then<void>(
        (_) {},
        onError: (Object error) {
          if (error is DeskException && error.failure == DeskFailure.signIn) {
            scope.auth.sessionRefused(error.message);
          }
        },
      ),
    );
    return future;
  }

  void _reload() {
    if (!mounted) return;
    if (DeskScope.of(context).auth.step is! SignedIn) return;
    final future = _start();
    setState(() {
      _future = future;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: _future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'The desk did not answer: ${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _reload,
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      return widget.builder(context, snapshot.requireData, _reload);
    },
  );
}
