import 'package:animal_record/features/home/domain/entities/animal_transfer_data.dart';
import 'package:animal_record/core/network/transfer_error_diagnostics.dart';
import 'package:animal_record/features/home/domain/repositories/animal_transfer_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'dart:async';
import 'package:animal_record/features/home/domain/repositories/incoming_transfer_preview_repository.dart';

class TransferHomeNoticeCubit extends Cubit<TransferRequest?> {
  final AnimalTransferRepository repository;
  final IncomingTransferPreviewRepository? previewCache;
  bool _loading = false;
  bool _refreshAgain = false;

  TransferHomeNoticeCubit(this.repository, {this.previewCache})
    : super(_firstPending(previewCache?.pendingRequests));

  static TransferRequest? _firstPending(TransferPage<TransferRequest>? page) =>
      page?.items.where((request) => request.status == 'PENDING').firstOrNull;

  Future<void> refresh({bool afterCurrent = false}) async {
    if (isClosed) return;
    if (previewCache?.pendingRequests case final cached?) {
      emit(_firstPending(cached));
    }
    if (_loading) {
      if (afterCurrent) _refreshAgain = true;
      return;
    }
    _loading = true;
    try {
      final page = previewCache != null
          ? await previewCache!.refreshPending()
          : await repository.listRequests(
              direction: 'INCOMING',
              status: 'PENDING',
            );
      if (!isClosed && previewCache != null) {
        unawaited(previewCache!.prefetchPending());
      }
      if (!isClosed) {
        emit(_firstPending(previewCache?.pendingRequests ?? page));
      }
    } catch (error) {
      TransferErrorDiagnostics.record(error);
      // Keep the last confirmed value if this refresh cannot reach the server.
    } finally {
      _loading = false;
    }
    if (_refreshAgain && !isClosed) {
      _refreshAgain = false;
      await refresh();
    }
  }
}
