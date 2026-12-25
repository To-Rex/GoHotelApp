import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/extensions/context_x.dart';
import '../../../../core/extensions/datetime_x.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/confirm_sheet.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/loading_state.dart';
import '../../../../l10n/gen/app_localizations.dart';
import '../../../management/domain/room_tile.dart';
import '../../../management/presentation/widgets/state_palette.dart';
import '../../domain/hostess_board.dart';
import '../cubit/hostess_cubit.dart';

/// Hostes ish joyi: kelishi kutilayotganlar, mehmonxonadagilar va
/// tozalanayotgan xonalar — har qatorda bitta tasdiq tugmasi.
///
/// Narx, to'lov va bron tahriri bu yerda yo'q: server ularni bermaydi ham.
/// Xodimga ochiq bo'lmagan bo'lim (`board.can*`) umuman chizilmaydi.
class HostessBoardView extends StatefulWidget {
  const HostessBoardView({super.key});

  @override
  State<HostessBoardView> createState() => _HostessBoardViewState();
}

class _HostessBoardViewState extends State<HostessBoardView>
    with WidgetsBindingObserver {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    super.dispose();
  }

  // Ilova fonda turganda davriy yangilash to'xtaydi — qaytganda ro'yxat
  // eskirgan bo'ladi (push bu ekranni o'zi yangilamaydi)
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<HostessCubit>().load(silent: true);
    }
  }

  bool _matches(String room, String guest) {
    final query = _search.text.trim().toLowerCase();
    return query.isEmpty ||
        room.toLowerCase().contains(query) ||
        guest.toLowerCase().contains(query);
  }

  /// Tasdiq oynasi → amal → natija matni. Amal muvaffaqiyat matnini qaytaradi.
  Future<void> _confirm({
    required String title,
    required String body,
    required IconData icon,
    required Future<String> Function(HostessCubit cubit) action,
  }) async {
    final cubit = context.read<HostessCubit>();
    final ok = await showConfirmSheet(
      context,
      title: title,
      body: body,
      confirmLabel: context.l10n.confirm,
      icon: icon,
    );
    if (!ok || !mounted) return;
    try {
      final message = await action(cubit);
      if (!mounted) return;
      context.showSnack(message);
    } catch (e) {
      if (!mounted) return;
      context.showSnack(_errorText(context, e), isError: true);
    }
  }

  String _withGuest(S l10n, HostessStay stay, String body) =>
      stay.guestName.isEmpty
      ? body
      : '${l10n.guestLabel}: ${stay.guestName}\n\n$body';

  void _arrived(HostessStay stay) {
    final l10n = context.l10n;
    _confirm(
      title: l10n.hostessArrivedConfirm(stay.roomNumber),
      body: _withGuest(l10n, stay, l10n.hostessArrivedBody),
      icon: Icons.login_rounded,
      action: (cubit) async {
        await cubit.arrived(stay);
        return l10n.hostessArrivedDone(stay.roomNumber);
      },
    );
  }

  void _departed(HostessStay stay) {
    final l10n = context.l10n;
    _confirm(
      title: l10n.hostessDepartedConfirm(stay.roomNumber),
      // Qarz hostesni to'xtatmaydi (u pul olmaydi), lekin tasdiqdan oldin
      // mehmonni qabulxonaga yo'naltirish imkonini beradi
      body: _withGuest(
        l10n,
        stay,
        stay.hasDebt ? l10n.hostessDebtWarning : l10n.hostessDepartedBody,
      ),
      icon: stay.hasDebt ? Icons.warning_amber_rounded : Icons.logout_rounded,
      action: (cubit) async {
        final hasDebt = await cubit.departed(stay);
        return hasDebt
            ? l10n.hostessDepartedDebtDone(stay.roomNumber)
            : l10n.hostessDepartedDone(stay.roomNumber);
      },
    );
  }

  void _cleaned(HostessRoom room) {
    final l10n = context.l10n;
    _confirm(
      title: l10n.hostessCleanedConfirm(room.roomNumber),
      body: l10n.hostessCleanedBody,
      icon: Icons.cleaning_services_rounded,
      action: (cubit) async {
        await cubit.cleaned(room);
        return l10n.hostessCleanedDone(room.roomNumber);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final pad = MediaQuery.paddingOf(context);

    return BlocBuilder<HostessCubit, HostessState>(
      builder: (context, state) {
        final board = state.board;
        if (state.loading || board == null) {
          // Shisha appbar va pastki panel ostida qolmasin
          return Padding(
            padding: EdgeInsets.only(top: pad.top, bottom: pad.bottom),
            child: state.loading
                ? const ListSkeleton(count: 4)
                : ErrorState(
                    error: state.error ?? StateError('board'),
                    onRetry: () => context.read<HostessCubit>().load(),
                  ),
          );
        }

        final busy = state.busyId != null;
        final searching = _search.text.trim().isNotEmpty;
        final arrivals = board.arrivals
            .where((s) => _matches(s.roomNumber, s.guestName))
            .toList();
        final inHouse = board.inHouse
            .where((s) => _matches(s.roomNumber, s.guestName))
            .toList();
        final cleaning = board.cleaning
            .where((r) => _matches(r.roomNumber, r.cleanerName ?? ''))
            .toList();

        // Qidiruvda mos qatori yo'q bo'lim yashiriladi; qidiruvsiz — bo'sh
        // bo'lim ham ko'rinadi ("hozir yo'q" — bu ham ma'lumot)
        final sections = <Widget>[
          if (board.canCheckIn && !(searching && arrivals.isEmpty))
            _Section(
              title: l10n.hostessArrivalsTitle,
              icon: Icons.login_rounded,
              empty: l10n.hostessArrivalsEmpty,
              children: [
                for (final stay in arrivals)
                  _RowCard(
                    roomNumber: stay.roomNumber,
                    badge: (c.brandSoft, c.brand),
                    title: stay.guestName.isEmpty
                        ? l10n.guestLabel
                        : stay.guestName,
                    lines: [
                      (Icons.group_outlined, '${stay.guests} · ${stay.period}', null),
                      if (!stay.ready)
                        (
                          Icons.error_outline_rounded,
                          l10n.hostessRoomNotReady(
                            RoomStatePalette.label(
                              l10n,
                              RoomState.fromApi(stay.roomStatus),
                            ),
                          ),
                          c.warning,
                        ),
                    ],
                    actionLabel: l10n.hostessArrivedAction,
                    filled: true,
                    busy: state.busyId == stay.reservationId,
                    onAction: busy || !stay.ready ? null : () => _arrived(stay),
                  ),
              ],
            ),
          if (board.canCheckOut && !(searching && inHouse.isEmpty))
            _Section(
              title: l10n.hostessInHouseTitle,
              icon: Icons.meeting_room_outlined,
              empty: l10n.hostessInHouseEmpty,
              children: [
                for (final stay in inHouse)
                  _RowCard(
                    roomNumber: stay.roomNumber,
                    badge: stay.isOverdue
                        ? (c.dangerSoft, c.danger)
                        : (c.violetSoft, c.violet),
                    title: stay.guestName.isEmpty
                        ? l10n.guestLabel
                        : stay.guestName,
                    lines: [
                      (Icons.group_outlined, '${stay.guests} · ${stay.period}', null),
                      if (stay.expectedCheckout != null)
                        (
                          Icons.logout_rounded,
                          l10n.hostessCheckoutAt(
                                stay.expectedCheckout!.shortWhen(
                                  todayLabel: l10n.today,
                                ),
                              ) +
                              (stay.isOverdue ? ' · ${l10n.overdueBadge}' : ''),
                          stay.isOverdue ? c.danger : null,
                        ),
                      if (stay.hasDebt)
                        (
                          Icons.account_balance_wallet_outlined,
                          l10n.hostessDebtBadge,
                          c.warning,
                        ),
                    ],
                    actionLabel: l10n.hostessDepartedAction,
                    busy: state.busyId == stay.reservationId,
                    onAction: busy ? null : () => _departed(stay),
                  ),
              ],
            ),
          if (board.canRoomClean && !(searching && cleaning.isEmpty))
            _Section(
              title: l10n.hostessCleaningTitle,
              icon: Icons.cleaning_services_outlined,
              empty: l10n.hostessCleaningEmpty,
              children: [
                for (final room in cleaning)
                  _RowCard(
                    roomNumber: room.roomNumber,
                    badge: (c.infoSoft, c.info),
                    title: l10n.roomTitle(room.roomNumber),
                    lines: [
                      (
                        Icons.cleaning_services_outlined,
                        _cleaningText(l10n, room),
                        null,
                      ),
                    ],
                    actionLabel: l10n.hostessCleanedAction,
                    busy: state.busyId == room.roomId,
                    onAction: busy ? null : () => _cleaned(room),
                  ),
              ],
            ),
        ];

        return RefreshIndicator(
          onRefresh: () => context.read<HostessCubit>().load(silent: true),
          edgeOffset: pad.top,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(20, pad.top + 8, 20, pad.bottom + 24),
            children: [
              TextField(
                controller: _search,
                // Ro'yxat ham, tozalash tugmasi ham matnga qarab qayta chiziladi
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l10n.hostessSearchHint,
                  prefixIcon: const Icon(CupertinoIcons.search, size: 20),
                  filled: true,
                  fillColor: c.surfaceAlt,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  suffixIcon: searching
                      ? IconButton(
                          onPressed: () => setState(_search.clear),
                          icon: const Icon(CupertinoIcons.clear_circled_solid),
                          tooltip: l10n.cancel,
                        )
                      : null,
                ),
              ),
              ...sections,
              if (sections.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: Text(
                    l10n.hostessNothingFound,
                    style: context.textStyles.bodyLarge!.copyWith(
                      color: c.textMuted,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

String _cleaningText(S l10n, HostessRoom room) {
  if (room.taskStatus == null) return l10n.hostessNoCleaningTask;
  final name = room.cleanerName ?? '';
  final who = name.isEmpty ? l10n.hostessNoCleaner : name;
  return room.taskStatus == 'IN_PROGRESS'
      ? l10n.hostessCleanerWorking(who, room.progress)
      : l10n.hostessCleanerWaiting(who);
}

/// Server rad etgan amal uchun xodim tilidagi matn. Aksariyat rad etishlar —
/// ro'yxat eskirgani (boshqa xodim ulgurgan): ro'yxat allaqachon yangilangan.
String _errorText(BuildContext context, Object error) {
  final l10n = context.l10n;
  if (error is ApiException) {
    switch (error.code) {
      case 'ROOM_NOT_READY':
        return l10n.hostessErrNotReady;
      case 'NOT_CHECK_IN_DATE':
        return l10n.hostessErrNotYet;
      case 'INVALID_STATUS' ||
          'NOT_CHECKED_IN' ||
          'CHECKOUT_ALREADY_REQUESTED' ||
          'ROOM_NOT_CLEANING' ||
          'RESERVATION_NOT_FOUND' ||
          'ROOM_NOT_FOUND':
        return l10n.hostessErrStale;
    }
  }
  return friendlyError(context, error);
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.icon,
    required this.empty,
    required this.children,
  });

  final String title;
  final IconData icon;
  final String empty;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 22),
        Row(
          children: [
            Icon(icon, size: 20, color: c.textMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: context.textStyles.titleMedium,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${children.length}',
              style: context.textStyles.titleSmall!.copyWith(
                color: c.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (children.isEmpty)
          AppCard(
            child: Text(
              empty,
              style: context.textStyles.bodyMedium!.copyWith(
                color: c.textMuted,
              ),
            ),
          ),
        for (final (index, child) in children.indexed) ...[
          if (index > 0) const SizedBox(height: 10),
          child,
        ],
      ],
    );
  }
}

/// Bitta qator: xona raqami, kim/nima, holat satrlari va tasdiq tugmasi.
class _RowCard extends StatelessWidget {
  const _RowCard({
    required this.roomNumber,
    required this.badge,
    required this.title,
    required this.lines,
    required this.actionLabel,
    required this.onAction,
    this.busy = false,
    this.filled = false,
  });

  final String roomNumber;

  /// Xona raqami belgisining (fon, matn) ranglari.
  final (Color, Color) badge;
  final String title;

  /// (ikonka, matn, rang) — rang berilsa satr urg'u bilan chiziladi.
  final List<(IconData, String, Color?)> lines;
  final String actionLabel;

  /// null — tugma o'chiq (xona tayyor emas yoki boshqa amal ketmoqda).
  final VoidCallback? onAction;
  final bool busy;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final label = busy
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          )
        : Text(actionLabel);
    // Mavzudagi tugma 54 baland — ro'yxatda ixchamroq
    const size = Size.fromHeight(46);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: badge.$1,
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      roomNumber,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: badge.$2,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.textStyles.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    for (final (icon, text, color) in lines) ...[
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(icon, size: 16, color: color ?? c.textMuted),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              text,
                              style: context.textStyles.labelMedium!.copyWith(
                                color: color ?? c.textMuted,
                                fontWeight: color == null
                                    ? null
                                    : FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (filled)
            FilledButton(
              onPressed: onAction,
              style: FilledButton.styleFrom(minimumSize: size),
              child: label,
            )
          else
            OutlinedButton(
              onPressed: onAction,
              style: OutlinedButton.styleFrom(minimumSize: size),
              child: label,
            ),
        ],
      ),
    );
  }
}
