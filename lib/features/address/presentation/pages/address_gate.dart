import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../shell/presentation/pages/main_shell_page.dart';
import '../cubit/address_setup_cubit.dart';
import '../cubit/address_setup_state.dart';
import 'address_setup_page.dart';

/// Post-authentication gate that ensures an address exists before exposing Home.
/// While loading, Home is NOT shown. Errors are surfaced with retry; failures
/// are never treated as empty. Duplicate loads are prevented by the cubit.
class AuthenticatedAddressGate extends StatelessWidget {
  const AuthenticatedAddressGate({this.preparedAddress, this.shell, super.key});

  final AddressSetupCubit? preparedAddress;
  final Widget? shell;

  @override
  Widget build(BuildContext context) {
    final gate = _GateView(shell: shell ?? const MainShellPage());
    if (preparedAddress case final prepared?) {
      return BlocProvider<AddressSetupCubit>.value(
          value: prepared, child: gate);
    }
    return BlocProvider<AddressSetupCubit>(
      create: (_) => sl<AddressSetupCubit>()..load(),
      child: gate,
    );
  }
}

class _GateView extends StatelessWidget {
  const _GateView({required this.shell});

  final Widget shell;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AddressSetupCubit, AddressSetupState>(
      builder: (context, state) {
        switch (state.status) {
          case AddressSetupStatus.initial:
            return const _GateLoading();
          case AddressSetupStatus.loading:
            // A refresh with a known address must not dismantle the nested
            // navigators and their active dialogs/sheets while it is in flight.
            return state.addresses.isNotEmpty ? shell : const _GateLoading();
          case AddressSetupStatus.error:
            // Show the same AddressSetupPage error UI but gate-owned retry.
            return const AddressSetupPage();
          case AddressSetupStatus.empty:
            return const AddressSetupPage();
          case AddressSetupStatus.populated:
            return shell;
        }
      },
    );
  }
}

class _GateLoading extends StatelessWidget {
  const _GateLoading();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return Scaffold(
      key: const Key('address_gate_loading'),
      backgroundColor: colors.background,
      body: const Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}
