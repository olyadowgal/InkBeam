import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'side_effect.dart';

/// Passes each side effect of [B]'s state to the listener once and removes it from the state.
class BlocSideEffectHandler<B extends Cubit<S>, S extends WithSideEffects<S, E>, E extends SideEffect>
    extends StatefulWidget {
  const BlocSideEffectHandler({
    required this.listener,
    this.child,
    super.key,
  });

  final void Function(BuildContext context, E sideEffect) listener;
  final Widget? child;

  @override
  State<BlocSideEffectHandler<B, S, E>> createState() => _BlocSideEffectHandlerState<B, S, E>();
}

class _BlocSideEffectHandlerState<B extends Cubit<S>, S extends WithSideEffects<S, E>, E extends SideEffect>
    extends State<BlocSideEffectHandler<B, S, E>> {
  @override
  void initState() {
    super.initState();
    // The stream does not replay, so effects emitted before the subscription need their own pass.
    WidgetsBinding.instance.addPostFrameCallback((_) => _handlePending());
  }

  @override
  Widget build(BuildContext context) => BlocListener<B, S>(
    listener: (_, _) => _handlePending(),
    child: widget.child ?? const SizedBox.shrink(),
  );

  /// Reads the Cubit's latest state, not a notified one: notifications arrive late, so a notified state may
  /// still hold effects that were already handled.
  void _handlePending() {
    while (mounted) {
      final cubit = context.read<B>();
      final state = cubit.state;
      final sideEffect = state.sideEffects.firstOrNull;
      if (cubit.isClosed || sideEffect == null) return;
      // Removing a handled effect is the one state change made from outside the Cubit.
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      cubit.emit(state - sideEffect);
      if (cubit.state == state) {
        assert(false, '$S did not change when $sideEffect was removed. Check withSideEffects and props.');
        return;
      }
      widget.listener(context, sideEffect);
    }
  }
}
