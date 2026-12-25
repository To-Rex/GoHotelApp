import 'package:equatable/equatable.dart';

/// Hostes ro'yxatidagi bron qatori (`GET /hostess/board`).
///
/// Pul maydonlari yo'q: server bu yerga summalarni umuman bermaydi, qarz —
/// faqat ha/yo'q belgisi.
class HostessStay extends Equatable {
  const HostessStay({
    required this.reservationId,
    required this.roomNumber,
    required this.roomStatus,
    required this.guestName,
    required this.guests,
    required this.checkInDate,
    required this.checkOutDate,
    this.ready = true,
    this.expectedCheckout,
    this.isOverdue = false,
    this.hasDebt = false,
  });

  final String reservationId;
  final String roomNumber;
  final String roomStatus; // RESERVED, OCCUPIED, CLEANING, ...
  final String guestName; // bo'sh bo'lishi mumkin
  final int guests;
  final String checkInDate; // YYYY-MM-DD
  final String checkOutDate;

  /// Kelishi kutilayotganlarda: xona mehmonga tayyormi (aks holda kirishni
  /// tasdiqlab bo'lmaydi).
  final bool ready;

  /// Mehmonxonadagilarda: kutilayotgan chiqish vaqti (mehmonxona soati).
  final DateTime? expectedCheckout;
  final bool isOverdue;
  final bool hasDebt;

  /// "26.12 → 28.12" — uch tilda ham bir xil o'qiladigan raqamli ko'rinish.
  String get period => '${_dayMonth(checkInDate)} → ${_dayMonth(checkOutDate)}';

  static String _dayMonth(String iso) =>
      iso.length >= 10 ? '${iso.substring(8, 10)}.${iso.substring(5, 7)}' : iso;

  factory HostessStay.fromJson(Map<String, dynamic> json) => HostessStay(
    reservationId: json['reservation_id'] as String,
    roomNumber: json['room_number'] as String? ?? '—',
    roomStatus: json['room_status'] as String? ?? '',
    guestName: json['guest_name'] as String? ?? '',
    guests: (json['guests'] as num?)?.toInt() ?? 0,
    checkInDate: json['check_in_date'] as String? ?? '',
    checkOutDate: json['check_out_date'] as String? ?? '',
    ready: json['ready'] as bool? ?? true,
    expectedCheckout: json['expected_checkout'] == null
        ? null
        : DateTime.tryParse(json['expected_checkout'] as String),
    isOverdue: json['is_overdue'] as bool? ?? false,
    hasDebt: json['has_debt'] as bool? ?? false,
  );

  @override
  List<Object?> get props => [
    reservationId,
    roomNumber,
    roomStatus,
    guestName,
    guests,
    checkInDate,
    checkOutDate,
    ready,
    expectedCheckout,
    isOverdue,
    hasDebt,
  ];
}

/// Tozalanayotgan xona va uni tozalayotgan farroshning holati.
class HostessRoom extends Equatable {
  const HostessRoom({
    required this.roomId,
    required this.roomNumber,
    this.taskStatus,
    this.progress = 0,
    this.cleanerName,
  });

  final String roomId;
  final String roomNumber;

  /// OPEN / IN_PROGRESS; null — tozalash vazifasi yo'q.
  final String? taskStatus;
  final int progress;
  final String? cleanerName;

  factory HostessRoom.fromJson(Map<String, dynamic> json) => HostessRoom(
    roomId: json['room_id'] as String,
    roomNumber: json['room_number'] as String? ?? '—',
    taskStatus: json['task_status'] as String?,
    progress: (json['progress'] as num?)?.toInt() ?? 0,
    cleanerName: json['cleaner_name'] as String?,
  );

  @override
  List<Object?> get props => [
    roomId,
    roomNumber,
    taskStatus,
    progress,
    cleanerName,
  ];
}

/// Hostes ekrani: uch ro'yxat va qaysi amallar shu xodimga ochiqligi.
class HostessBoard extends Equatable {
  const HostessBoard({
    required this.canCheckIn,
    required this.canCheckOut,
    required this.canRoomClean,
    this.arrivals = const [],
    this.inHouse = const [],
    this.cleaning = const [],
  });

  final bool canCheckIn;
  final bool canCheckOut;
  final bool canRoomClean;
  final List<HostessStay> arrivals;
  final List<HostessStay> inHouse;
  final List<HostessRoom> cleaning;

  factory HostessBoard.fromJson(Map<String, dynamic> json) {
    final can = json['can'] as Map<String, dynamic>? ?? const {};
    List<T> rows<T>(String key, T Function(Map<String, dynamic>) parse) =>
        (json[key] as List<dynamic>? ?? const [])
            .map((e) => parse(e as Map<String, dynamic>))
            .toList();
    return HostessBoard(
      canCheckIn: can['check_in'] as bool? ?? false,
      canCheckOut: can['check_out'] as bool? ?? false,
      canRoomClean: can['room_clean'] as bool? ?? false,
      arrivals: rows('arrivals', HostessStay.fromJson),
      inHouse: rows('in_house', HostessStay.fromJson),
      cleaning: rows('cleaning', HostessRoom.fromJson),
    );
  }

  @override
  List<Object?> get props => [
    canCheckIn,
    canCheckOut,
    canRoomClean,
    arrivals,
    inHouse,
    cleaning,
  ];
}
