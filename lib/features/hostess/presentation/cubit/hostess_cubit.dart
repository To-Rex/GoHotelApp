import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/bloc/safe_emit.dart';
import '../../data/hostess_repository.dart';
import '../../domain/hostess_board.dart';

class HostessState extends Equatable {
  const HostessState({
    this.loading = true,
    this.board,
    this.error,
    this.busyId,
  });

  final bool loading;
  final HostessBoard? board;
  final Object? error;

  /// Hozir tasdiqlanayotgan qator (bron yoki xona id). Shu payt boshqa
  /// tugmalar ham o'chadi — ikki amal ustma-ust ketmaydi.
  final String? busyId;

  HostessState copyWith({
    bool? loading,
    HostessBoard? board,
    Object? error,
    bool clearError = false,
    String? busyId,
    bool clearBusy = false,
  }) => HostessState(
    loading: loading ?? this.loading,
    board: board ?? this.board,
    error: clearError ? null : (error ?? this.error),
    busyId: clearBusy ? null : (busyId ?? this.busyId),
  );

  @override
  List<Object?> get props => [loading, board, error, busyId];
}

class HostessCubit extends Cubit<HostessState> with SafeEmit<HostessState> {
  HostessCubit(this._repository) : super(const HostessState());

  final HostessRepository _repository;
  Timer? _poller;

  /// Faqat oxirgi so'rov javobi qabul qilinadi: amal tugagach kelgan yangi
  /// ro'yxat ustidan sekinroq kelgan eski so'rov yozilmasin.
  int _loadSeq = 0;

  /// Qabulxona va farroshlar holatni boshqa qurilmalardan o'zgartiradi —
  /// ro'yxat jim yangilanib turadi.
  void startPolling() {
    _poller?.cancel();
    _poller = Timer.periodic(
      const Duration(seconds: 30),
      (_) => load(silent: true),
    );
  }

  Future<void> load({bool silent = false}) async {
    final seq = ++_loadSeq;
    if (!silent) emit(state.copyWith(loading: true, clearError: true));
    try {
      final board = await _repository.getBoard();
      if (seq != _loadSeq) return;
      emit(state.copyWith(loading: false, board: board, clearError: true));
    } catch (e) {
      if (seq != _loadSeq) return;
      emit(state.copyWith(loading: false, error: silent ? null : e));
    }
  }

  Future<void> arrived(HostessStay stay) =>
      _act(stay.reservationId, () => _repository.arrived(stay.reservationId));

  /// `true` — mehmonning to'lanmagan hisobi bor.
  Future<bool> departed(HostessStay stay) =>
      _act(stay.reservationId, () => _repository.departed(stay.reservationId));

  Future<void> cleaned(HostessRoom room) =>
      _act(room.roomId, () => _repository.cleaned(room.roomId));

  /// Xato chaqiruvchiga qaytadi (matnini ekran ko'rsatadi), ro'yxat esa
  /// baribir yangilanadi: rad etilishning odatiy sababi — holat boshqa
  /// qurilmadan o'zgarib ulgurgani.
  Future<T> _act<T>(String id, Future<T> Function() run) async {
    emit(state.copyWith(busyId: id));
    try {
      return await run();
    } finally {
      await load(silent: true);
      emit(state.copyWith(clearBusy: true));
    }
  }

  @override
  Future<void> close() {
    _poller?.cancel();
    return super.close();
  }
}
