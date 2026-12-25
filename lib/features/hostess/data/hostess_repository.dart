import '../../../core/network/api_client.dart';
import '../domain/hostess_board.dart';

/// Hostes amallari: uch tasdiq va ular uchun ro'yxat (`/hostess/*`).
///
/// Bron va xona API'lariga tegilmaydi — hostesning ruxsatlari faqat shu
/// yo'llarga yetadi.
class HostessRepository {
  HostessRepository(this._api);

  final ApiClient _api;

  Future<HostessBoard> getBoard() async => HostessBoard.fromJson(
    await _api.get<Map<String, dynamic>>('/hostess/board'),
  );

  Future<void> arrived(String reservationId) =>
      _api.post<dynamic>('/hostess/reservations/$reservationId/arrived');

  /// `true` — mehmonning to'lanmagan hisobi bor (qabulxonaga xabar ketdi).
  Future<bool> departed(String reservationId) async {
    final data = await _api.post<Map<String, dynamic>>(
      '/hostess/reservations/$reservationId/departed',
    );
    return data['has_debt'] as bool? ?? false;
  }

  Future<void> cleaned(String roomId) =>
      _api.post<dynamic>('/hostess/rooms/$roomId/cleaned');
}
