import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/di.dart';
import '../../core/extensions/context_x.dart';
import '../../core/widgets/role_scaffold.dart';
import 'presentation/cubit/hostess_cubit.dart';
import 'presentation/pages/hostess_board_view.dart';

/// Hostes bo'limi: mijoz kirdi, mijoz chiqdi, xona tozalandi.
///
/// Umumiy skelet (chat + bildirishnoma + profil) saqlanadi, birinchi tab —
/// hostesning uch ro'yxati.
class HostessHomePage extends StatelessWidget {
  const HostessHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => HostessCubit(getIt())
        ..load()
        ..startPolling(),
      // Builder — appbar'dagi "yangilash" kubitga shu kontekstdan yetadi
      child: Builder(
        builder: (context) => RoleScaffold(
          roleLabel: (context) => context.l10n.roleHostess,
          roleIcon: Icons.fact_check_outlined,
          onRefresh: () => context.read<HostessCubit>().load(),
          body: const HostessBoardView(),
        ),
      ),
    );
  }
}
