/// Presence counts for the quiet co-presence line.
abstract class PresenceService {
  Future<int> activeReaders();
}

/// Deterministic mock used offline and in tests.
class MockPresenceService implements PresenceService {
  const MockPresenceService([this.count = 14]);

  final int count;

  @override
  Future<int> activeReaders() async => count;
}

/// Enforces the co-presence privacy floor.
///
/// The exact count appears only when at least 3 people are reading.
/// Below that floor the header shows a general line with no count.
class RealtimePresenceWrapper {
  const RealtimePresenceWrapper(this._service);

  final PresenceService _service;

  static const int privacyFloor = 3;

  static String lineForCount(int activeReaders) {
    if (activeReaders >= privacyFloor) {
      return '$activeReaders others reading quietly right now';
    }
    return 'Curated for quiet company in the chair';
  }

  Future<String> presenceLine() async {
    final count = await _service.activeReaders();
    return lineForCount(count);
  }
}
