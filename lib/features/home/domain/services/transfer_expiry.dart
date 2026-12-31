import 'dart:async';
import '../repositories/animal_transfer_repository.dart';

class TransferExpiry {
  static final _instances = Expando<TransferExpiry>();
  static TransferExpiry of(AnimalTransferRepository repository) =>
      _instances[repository] ??= TransferExpiry._();
  TransferExpiry._();
  final _updates = StreamController<void>.broadcast();
  Stream<void> get updates => _updates.stream;
  void refresh() => _updates.add(null);

  static Future<DateTime?> nearest(
    AnimalTransferRepository repository,
    String direction,
  ) async {
    DateTime? next;
    String? cursor;
    final seen = <String?>{};
    while (seen.add(cursor)) {
      final page = await repository.listRequests(
        direction: direction,
        status: 'PENDING',
        cursor: cursor,
      );
      for (final request in page.items) {
        final date = request.expiresAt;
        if (request.status == 'PENDING' &&
            date != null &&
            (next == null || date.isBefore(next))) {
          next = date;
        }
      }
      cursor = page.nextCursor;
      if (cursor == null || cursor.isEmpty) break;
    }
    return next;
  }
}
