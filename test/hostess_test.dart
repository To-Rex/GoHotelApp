import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gohotels/app/theme/app_theme.dart';
import 'package:gohotels/core/network/api_exception.dart';
import 'package:gohotels/features/hostess/data/hostess_repository.dart';
import 'package:gohotels/features/hostess/domain/hostess_board.dart';
import 'package:gohotels/features/hostess/presentation/cubit/hostess_cubit.dart';
import 'package:gohotels/features/hostess/presentation/pages/hostess_board_view.dart';
import 'package:gohotels/l10n/gen/app_localizations.dart';

/// Hostes ekrani: server javobi qanday o'qiladi, uch tasdiq qanday ketadi va
/// sahifa KICHIK telefonda (360×740) uch tilda sig'adimi — RenderFlex
/// toshishi testni yiqitadi (shuning uchun haqiqiy Inter shrifti yuklanadi).

Map<String, dynamic> _stay(
  String id,
  String room, {
  String? guest,
  String status = 'OCCUPIED',
  Map<String, dynamic> extra = const {},
}) => {
  'reservation_id': id,
  'reservation_number': 'RES-$id',
  'room_id': 'r$room',
  'room_number': room,
  'room_status': status,
  'guest_name': guest,
  'guests': 2,
  'booking_type': 'DAILY',
  'check_in_date': '2026-12-26',
  'check_out_date': '2026-12-28',
  'check_in_datetime': null,
  'check_out_datetime': null,
  ...extra,
};

/// `GET /hostess/board` javobi — server qaytaradigan ko'rinishda.
Map<String, dynamic> _json({
  bool checkIn = true,
  bool checkOut = true,
  bool clean = true,
}) => {
  'can': {'check_in': checkIn, 'check_out': checkOut, 'room_clean': clean},
  'arrivals': [
    _stay(
      'a1',
      '101',
      guest: 'Ali Valiyev',
      status: 'RESERVED',
      extra: {'ready': true},
    ),
    _stay(
      'a2',
      '1204A',
      guest: 'Abdurahmon Abdurahmonov-Toshpoʻlatov',
      status: 'CLEANING',
      extra: {'ready': false},
    ),
  ],
  'in_house': [
    _stay(
      'h1',
      '103',
      guest: 'Sardor Valiyev',
      extra: {
        'expected_checkout': '2026-12-25T12:00:00',
        'minutes_until_checkout': -1500,
        'is_overdue': true,
        'has_debt': true,
      },
    ),
    _stay(
      'h2',
      '107',
      extra: {
        'expected_checkout': '2026-12-28T12:00:00',
        'minutes_until_checkout': 2900,
        'is_overdue': false,
        'has_debt': false,
      },
    ),
  ],
  'cleaning': [
    {
      'room_id': 'r104',
      'room_number': '104',
      'room_status': 'CLEANING',
      'task_status': 'IN_PROGRESS',
      'progress': 40,
      'cleaner_name': 'Dilnoza Karimova',
      'started_at': '2026-12-26T09:00:00',
    },
    {
      'room_id': 'r106',
      'room_number': '106',
      'room_status': 'CLEANING',
      'task_status': null,
      'progress': null,
      'cleaner_name': null,
      'started_at': null,
    },
  ],
};

class _Repo extends Fake implements HostessRepository {
  _Repo([Map<String, dynamic>? json])
    : board = HostessBoard.fromJson(json ?? _json());

  HostessBoard board;
  final calls = <String>[];
  int boardLoads = 0;
  Object? failWith;

  Future<void> _call(String name) async {
    calls.add(name);
    if (failWith != null) throw failWith!;
  }

  @override
  Future<HostessBoard> getBoard() async {
    boardLoads++;
    return board;
  }

  @override
  Future<void> arrived(String reservationId) => _call('arrived:$reservationId');

  @override
  Future<bool> departed(String reservationId) async {
    await _call('departed:$reservationId');
    return board.inHouse.any(
      (s) => s.reservationId == reservationId && s.hasDebt,
    );
  }

  @override
  Future<void> cleaned(String roomId) => _call('cleaned:$roomId');
}

Future<void> _loadInter() async {
  final loader = FontLoader('Inter');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    final bytes = await File('assets/fonts/Inter-$weight.ttf').readAsBytes();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

Future<_Repo> _pump(
  WidgetTester tester,
  String locale, {
  Map<String, dynamic>? json,
}) async {
  tester.view.physicalSize = const Size(360 * 3, 740 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final repo = _Repo(json);
  final cubit = HostessCubit(repo);
  addTearDown(cubit.close);
  await cubit.load();

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      locale: Locale(locale),
      supportedLocales: S.supportedLocales,
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: BlocProvider.value(value: cubit, child: const HostessBoardView()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

/// Birinchi mos tugmani ko'rinadigan qilib bosadi: pastki bo'limlar ekrandan
/// tashqarida, ro'yxat esa ularni kerak bo'lgandagina chizadi.
Future<void> _tap(WidgetTester tester, Finder buttons) async {
  for (var i = 0; i < 20 && buttons.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(ListView), const Offset(0, -150));
    await tester.pump();
  }
  await tester.ensureVisible(buttons.first);
  await tester.pumpAndSettle();
  await tester.tap(buttons.first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_loadInter);

  group('HostessBoard.fromJson', () {
    test('uch ro\'yxat va ruxsatlar o\'qiladi', () {
      final board = HostessBoard.fromJson(_json(clean: false));
      expect(board.canCheckIn, isTrue);
      expect(board.canCheckOut, isTrue);
      expect(board.canRoomClean, isFalse);

      expect(board.arrivals.map((s) => s.ready), [true, false]);
      expect(board.arrivals.first.period, '26.12 → 28.12');

      final debtor = board.inHouse.first;
      expect(debtor.hasDebt, isTrue);
      expect(debtor.isOverdue, isTrue);
      expect(debtor.expectedCheckout, DateTime(2026, 12, 25, 12));
      // Ism kiritilmagan mehmon ham ro'yxatni buzmaydi
      expect(board.inHouse.last.guestName, '');

      expect(board.cleaning.first.progress, 40);
      expect(board.cleaning.last.taskStatus, isNull);
      expect(board.cleaning.last.progress, 0);
    });

    test('`can` kelmasa hech bir bo\'lim ochilmaydi', () {
      final board = HostessBoard.fromJson(const {});
      expect(
        [board.canCheckIn, board.canCheckOut, board.canRoomClean],
        everyElement(isFalse),
      );
      expect(board.arrivals, isEmpty);
    });
  });

  group('HostessCubit', () {
    test('amal bajarilgach ro\'yxat qayta yuklanadi', () async {
      final repo = _Repo();
      final cubit = HostessCubit(repo);
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state.loading, isFalse);
      expect(repo.boardLoads, 1);

      final hasDebt = await cubit.departed(cubit.state.board!.inHouse.first);
      expect(hasDebt, isTrue);
      expect(repo.calls, ['departed:h1']);
      expect(repo.boardLoads, 2);
      expect(cubit.state.busyId, isNull);

      await cubit.cleaned(cubit.state.board!.cleaning.first);
      expect(repo.calls.last, 'cleaned:r104');
    });

    test('rad etilgan amal xatoni qaytaradi, ro\'yxat baribir yangilanadi', () async {
      final repo = _Repo()
        ..failWith = const ApiException(
          message: 'x',
          code: 'INVALID_STATUS',
          statusCode: 422,
        );
      final cubit = HostessCubit(repo);
      addTearDown(cubit.close);
      await cubit.load();

      await expectLater(
        cubit.arrived(cubit.state.board!.arrivals.first),
        throwsA(isA<ApiException>()),
      );
      expect(repo.boardLoads, 2);
      expect(cubit.state.busyId, isNull);
      // Eski ro'yxat ekranda qoladi — xato matnini sahifa ko'rsatadi
      expect(cubit.state.board, isNotNull);
      expect(cubit.state.error, isNull);
    });
  });

  for (final locale in ['uz', 'ru', 'en']) {
    final l10n = lookupS(Locale(locale));

    group('Hostes sahifasi ($locale)', () {
      testWidgets('uch bo\'lim sig\'adi, tayyor bo\'lmagan xona tasdiqlanmaydi', (
        tester,
      ) async {
        await _pump(tester, locale);

        expect(find.text(l10n.hostessArrivalsTitle), findsOneWidget);
        expect(find.text(l10n.hostessInHouseTitle), findsOneWidget);
        expect(find.text(l10n.hostessDebtBadge), findsOneWidget);

        final arrive = tester
            .widgetList<FilledButton>(
              find.widgetWithText(FilledButton, l10n.hostessArrivedAction),
            )
            .toList();
        expect(arrive.map((b) => b.onPressed != null), [true, false]);

        // Pastki bo'lim ham toshmasdan chiziladi
        await tester.dragUntilVisible(
          find.text(l10n.hostessNoCleaningTask),
          find.byType(ListView),
          const Offset(0, -150),
        );
        await tester.pumpAndSettle();
        expect(find.text(l10n.hostessCleaningTitle), findsOneWidget);
        expect(
          find.text(l10n.hostessCleanerWorking('Dilnoza Karimova', 40)),
          findsOneWidget,
        );
      });

      testWidgets('qarzdor mehmon chiqishi: ogohlantirish va tasdiq', (
        tester,
      ) async {
        final repo = await _pump(tester, locale);

        await _tap(
          tester,
          find.widgetWithText(OutlinedButton, l10n.hostessDepartedAction),
        );
        expect(find.text(l10n.hostessDepartedConfirm('103')), findsOneWidget);
        expect(find.textContaining(l10n.hostessDebtWarning), findsOneWidget);
        expect(repo.calls, isEmpty);

        await tester.tap(find.widgetWithText(FilledButton, l10n.confirm));
        await tester.pumpAndSettle();
        expect(repo.calls, ['departed:h1']);
        expect(find.text(l10n.hostessDepartedDebtDone('103')), findsOneWidget);
      });
    });
  }

  group('Hostes sahifasi: amallar', () {
    final l10n = lookupS(const Locale('uz'));

    testWidgets('bekor qilinsa serverga hech narsa ketmaydi', (tester) async {
      final repo = await _pump(tester, 'uz');
      await _tap(
        tester,
        find.widgetWithText(FilledButton, l10n.hostessArrivedAction),
      );
      expect(find.textContaining('Ali Valiyev'), findsNWidgets(2));
      await tester.tap(find.widgetWithText(OutlinedButton, l10n.cancel));
      await tester.pumpAndSettle();
      expect(repo.calls, isEmpty);
    });

    testWidgets('mijoz kirdi tasdiqlanadi', (tester) async {
      final repo = await _pump(tester, 'uz');
      await _tap(
        tester,
        find.widgetWithText(FilledButton, l10n.hostessArrivedAction),
      );
      await tester.tap(find.widgetWithText(FilledButton, l10n.confirm));
      await tester.pumpAndSettle();
      expect(repo.calls, ['arrived:a1']);
      expect(find.text(l10n.hostessArrivedDone('101')), findsOneWidget);
    });

    testWidgets('xona tozalandi tasdiqlanadi (qidiruvdan topib)', (
      tester,
    ) async {
      final repo = await _pump(tester, 'uz');
      // Qidiruv kerakli xonani yagona qator qilib qoldiradi
      await tester.enterText(find.byType(TextField), '106');
      await tester.pumpAndSettle();
      await _tap(
        tester,
        find.widgetWithText(OutlinedButton, l10n.hostessCleanedAction),
      );
      expect(find.text(l10n.hostessCleanedConfirm('106')), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, l10n.confirm));
      await tester.pumpAndSettle();
      expect(repo.calls, ['cleaned:r106']);
      expect(find.text(l10n.hostessCleanedDone('106')), findsOneWidget);
    });

    testWidgets('server rad etsa — tushunarli matn, server matni emas', (
      tester,
    ) async {
      final repo = await _pump(tester, 'uz');
      repo.failWith = const ApiException(
        message: 'Room is not in CLEANING status',
        code: 'ROOM_NOT_CLEANING',
        statusCode: 409,
      );
      await _tap(
        tester,
        find.widgetWithText(OutlinedButton, l10n.hostessCleanedAction),
      );
      await tester.tap(find.widgetWithText(FilledButton, l10n.confirm));
      await tester.pumpAndSettle();
      expect(find.text(l10n.hostessErrStale), findsOneWidget);
      expect(find.textContaining('CLEANING status'), findsNothing);
    });

    testWidgets('ruxsat berilmagan bo\'limlar chizilmaydi', (tester) async {
      await _pump(tester, 'uz', json: _json(checkOut: false, clean: false));
      expect(find.text(l10n.hostessArrivalsTitle), findsOneWidget);
      expect(find.text(l10n.hostessInHouseTitle), findsNothing);
      expect(find.text(l10n.hostessCleaningTitle), findsNothing);
      expect(find.text(l10n.hostessDepartedAction), findsNothing);
      expect(find.text(l10n.hostessCleanedAction), findsNothing);
    });

    testWidgets('qidiruv: xona raqami va mehmon ismi bo\'yicha', (tester) async {
      await _pump(tester, 'uz');

      await tester.enterText(find.byType(TextField), '104');
      await tester.pumpAndSettle();
      expect(find.text(l10n.roomTitle('104')), findsOneWidget);
      expect(find.text(l10n.hostessArrivalsTitle), findsNothing);
      expect(find.text('Sardor Valiyev'), findsNothing);

      await tester.enterText(find.byType(TextField), 'sardor');
      await tester.pumpAndSettle();
      expect(find.text('Sardor Valiyev'), findsOneWidget);
      expect(find.text(l10n.hostessCleaningTitle), findsNothing);

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text(l10n.hostessNothingFound), findsOneWidget);
    });
  });
}
