import 'package:flutter_test/flutter_test.dart';
import 'package:gohotels/app/roles/role_registry.dart';
import 'package:gohotels/features/auth/domain/staff_user.dart';

StaffUser _user({
  String userType = 'EMPLOYEE',
  List<String> permissions = const [],
}) => StaffUser(
  id: 'u1',
  userType: userType,
  username: 'test',
  firstName: 'Test',
  lastName: 'User',
  permissions: permissions,
);

void main() {
  group('StaffUser.hasPermission', () {
    test('aniq kod mos keladi', () {
      final user = _user(permissions: ['room.view']);
      expect(user.hasPermission('room.view'), isTrue);
      expect(user.hasPermission('room.manage'), isFalse);
    });

    test('yulduzchali naqsh xodim kodlariga mos keladi', () {
      final user = _user(permissions: ['housekeeping.task.update']);
      expect(user.hasPermission('housekeeping.*'), isTrue);
      expect(user.hasPermission('reservation.*'), isFalse);
    });

    test('admin hamma narsaga ruxsatli', () {
      final admin = _user(userType: 'ADMIN');
      expect(admin.hasPermission('istalgan.kod'), isTrue);
    });
  });

  group('RoleRegistry.resolve', () {
    test('farrosh: housekeeping ruxsatlari bilan', () {
      // Frontend'dagi "Farrosh" shabloni bilan bir xil to'plam.
      final user = _user(
        permissions: [
          'room.view',
          'room.status.update',
          'housekeeping.task.update',
        ],
      );
      expect(RoleRegistry.resolve(user).id, 'housekeeper');
    });

    test('menejer farrosh emas (housekeeping.* bo\'lsa ham)', () {
      final user = _user(
        permissions: [
          'housekeeping.task.update',
          'housekeeping.task.assign',
          'shift.view',
          'employee.create',
        ],
      );
      expect(RoleRegistry.resolve(user).id, 'manager');
    });

    test('resepshn: reservation.create bilan', () {
      final user = _user(
        permissions: [
          'reservation.create',
          'reservation.view',
          'guest.create',
          'room.view',
          'room.status.update',
        ],
      );
      expect(RoleRegistry.resolve(user).id, 'reception');
    });

    test('usta: task.create bor, assign yo\'q', () {
      final user = _user(
        permissions: [
          'room.view',
          'room.status.update',
          'housekeeping.task.create',
          'housekeeping.task.update',
        ],
      );
      expect(RoleRegistry.resolve(user).id, 'maintenance');
    });

    test('hostes: faqat hostess.* ruxsatlari bilan', () {
      // Frontend'dagi "Hostes" shabloni bilan bir xil to'plam.
      final user = _user(
        permissions: [
          'hostess.check_in',
          'hostess.check_out',
          'hostess.room_clean',
        ],
      );
      expect(RoleRegistry.resolve(user).id, 'hostess');
      // Uch ruxsatdan bittasi ham yetarli
      expect(
        RoleRegistry.resolve(_user(permissions: ['hostess.room_clean'])).id,
        'hostess',
      );
    });

    test('hostes ruxsati qo\'shimcha berilsa, o\'z bo\'limi o\'zgarmaydi', () {
      expect(
        RoleRegistry.resolve(
          _user(
            permissions: [
              'room.status.update',
              'housekeeping.task.update',
              'hostess.room_clean',
            ],
          ),
        ).id,
        'housekeeper',
      );
      expect(
        RoleRegistry.resolve(
          _user(permissions: ['reservation.create', 'hostess.check_in']),
        ).id,
        'reception',
      );
    });

    test('admin har doim admin', () {
      expect(RoleRegistry.resolve(_user(userType: 'ADMIN')).id, 'admin');
      expect(RoleRegistry.resolve(_user(userType: 'SUPER_ADMIN')).id, 'admin');
    });

    test('ruxsatsiz xodim zaxira bo\'limga tushadi', () {
      expect(RoleRegistry.resolve(_user()).id, 'staff');
    });

    test('sozlovchi — alohida yo\'riqnoma sahifasi, admin ham, xodim ham emas', () {
      final user = _user(userType: 'CONFIGURATOR');
      expect(user.isConfigurator, isTrue);
      expect(user.isAdmin, isFalse);
      expect(RoleRegistry.resolve(user).id, 'configurator');
      // Ruxsat kodlari kelib qolsa ham — baribir sozlovchi sahifasi
      expect(
        RoleRegistry.resolve(
          _user(userType: 'CONFIGURATOR', permissions: ['reservation.create']),
        ).id,
        'configurator',
      );
    });
  });
}
