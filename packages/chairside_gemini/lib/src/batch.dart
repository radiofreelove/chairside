import 'response.dart';

/// Where a batch job is. Google's reference names these `BATCH_STATE_*`;
/// its REST guide shows `JOB_STATE_*`. Both are read.
enum BatchState {
  pending,
  running,
  succeeded,
  failed,
  cancelled,
  expired,
  unknown;

  /// Whether the job will not change again.
  bool get finished =>
      this == succeeded ||
      this == failed ||
      this == cancelled ||
      this == expired;

  static BatchState parse(Object? value) {
    if (value is! String) return unknown;
    final word = value.toUpperCase().split('_').last;
    return switch (word) {
      'PENDING' || 'QUEUED' => pending,
      'RUNNING' => running,
      'SUCCEEDED' => succeeded,
      'FAILED' => failed,
      'CANCELLED' || 'CANCELED' => cancelled,
      'EXPIRED' => expired,
      _ => unknown,
    };
  }
}

/// One request's outcome inside a finished batch.
final class BatchItem {
  const BatchItem({required this.key, this.result, this.error});

  /// The key the request was sent with.
  final String key;

  /// The response, when the request succeeded.
  final GenerateResult? result;

  /// The error message, when the request failed.
  final String? error;
}

/// A batch job as the API reports it.
final class BatchJob {
  const BatchJob({
    required this.name,
    required this.state,
    this.items = const [],
    this.error,
  });

  /// Reads a batch operation (`GET batches/{id}` or the create response).
  ///
  /// Results are matched to requests by the `key` in each response's
  /// metadata. When a response carries no key, it is matched by position,
  /// because the API returns responses in request order; [keysInOrder]
  /// gives that order.
  factory BatchJob.fromOperation(
    Map<String, Object?> json, {
    List<String> keysInOrder = const [],
  }) {
    final name = json['name'];
    if (name is! String || !batchNamePattern.hasMatch(name)) {
      throw const FormatException('Batch operation has no valid name');
    }
    final metadata = _map(json['metadata']);
    final state = BatchState.parse(metadata?['state'] ?? json['state']);
    final error = _map(json['error']);
    final output =
        _map(json['response']) ??
        _map(metadata?['output']) ??
        _map(json['output']);
    var responses = output?['inlinedResponses'];
    if (responses is Map<String, Object?>) {
      responses = responses['inlinedResponses'];
    }
    final items = <BatchItem>[];
    if (responses is List<Object?>) {
      var index = 0;
      for (final entry in responses) {
        final position = index++;
        if (entry is! Map<String, Object?>) continue;
        final key = switch (_map(entry['metadata'])?['key']) {
          final String key => key,
          _ when position < keysInOrder.length => keysInOrder[position],
          _ => null,
        };
        if (key == null) continue;
        final response = _map(entry['response']);
        final failure = _map(entry['error']);
        items.add(
          response != null
              ? BatchItem(key: key, result: parseGenerateResponse(response))
              : BatchItem(
                  key: key,
                  error: switch (failure?['message']) {
                    final String message => message,
                    _ => 'No response',
                  },
                ),
        );
      }
    }
    return BatchJob(
      name: name,
      state: state,
      items: items,
      error: switch (error?['message']) {
        final String message => message,
        _ => null,
      },
    );
  }

  /// For example `batches/abc123`.
  final String name;
  final BatchState state;

  /// Per-request outcomes; empty until the job succeeds.
  final List<BatchItem> items;

  /// The job-level error, when the job failed.
  final String? error;

  static final batchNamePattern = RegExp(r'^batches/[A-Za-z0-9_-]{1,128}$');

  static Map<String, Object?>? _map(Object? value) =>
      value is Map<String, Object?> ? value : null;
}
