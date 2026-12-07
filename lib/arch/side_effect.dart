import 'list_extensions.dart';

/// A one-time event for the UI: a snackbar, a dialog, a navigation.
mixin SideEffect {}

/// A state that carries the side effects the UI has not handled yet.
mixin WithSideEffects<S, E extends SideEffect> {
  List<E> get sideEffects;

  /// A copy of this state with [sideEffects] in place of its own.
  S withSideEffects(List<E> sideEffects);

  S operator +(E sideEffect) => withSideEffects([...sideEffects, sideEffect]);

  S operator -(E sideEffect) => withSideEffects(sideEffects - sideEffect);
}
