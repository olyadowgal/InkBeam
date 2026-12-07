import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'side_effect.dart';

/// Passes each side effect of [B]'s state to the listener once and removes it from the state.
class BlocSideEffectHandler<B extends Cubit<S>, S extends WithSideEffects<S, E>, E extends SideEffect>
    extends BlocListener<B, S> {
  BlocSideEffectHandler({
    required void Function(BuildContext context, E sideEffect) listener,
    super.child,
    super.key,
  }) : super(listener: (context, _) => _handlePending<B, S, E>(context, listener));

  /// Reads the Cubit's latest state, not the notified one: notifications arrive late, so a notified state may
  /// still hold effects that were already handled.
  static void _handlePending<B extends Cubit<S>, S extends WithSideEffects<S, E>, E extends SideEffect>(
    BuildContext context,
    void Function(BuildContext context, E sideEffect) listener,
  ) {
    final cubit = context.read<B>();
    while (context.mounted && !cubit.isClosed) {
      final sideEffect = cubit.state.sideEffects.firstOrNull;
      if (sideEffect == null) return;
      // Removing a handled effect is the one state change made from outside the Cubit.
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      cubit.emit(cubit.state - sideEffect);
      listener(context, sideEffect);
    }
  }
}
