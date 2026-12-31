import 'dart:async';

class AgendaChanges {
  static final _changes = StreamController<void>.broadcast();
  static Stream<void> get updates => _changes.stream;
  static void notify() => _changes.add(null);
}
