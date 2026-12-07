import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkbeam/arch/bloc_side_effect_handler.dart';
import 'package:inkbeam/arch/side_effect.dart';

class _Effect extends Equatable implements SideEffect {
  const _Effect(this.name);

  final String name;

  @override
  List<Object?> get props => [name];
}

class _State extends Equatable with WithSideEffects<_State, _Effect> {
  const _State({this.count = 0, this.sideEffects = const []});

  final int count;

  @override
  final List<_Effect> sideEffects;

  @override
  _State withSideEffects(List<_Effect> sideEffects) => _State(count: count, sideEffects: sideEffects);

  @override
  List<Object?> get props => [count, sideEffects];
}

class _Cubit extends Cubit<_State> {
  _Cubit() : super(const _State());

  void onEffect(_Effect effect) => emit(state + effect);

  void onCounted() => emit(_State(count: state.count + 1, sideEffects: state.sideEffects));
}

/// Breaks the contract: removing an effect leaves the state as it was.
class _StuckState with WithSideEffects<_StuckState, _Effect> {
  const _StuckState();

  @override
  List<_Effect> get sideEffects => const [_a];

  @override
  _StuckState withSideEffects(List<_Effect> sideEffects) => this;
}

class _StuckCubit extends Cubit<_StuckState> {
  _StuckCubit() : super(const _StuckState());

  /// A Cubit's first emit goes through even when the state is equal; later ones are dropped.
  void onStarted() => emit(state);
}

const _a = _Effect('a');
const _b = _Effect('b');

void main() {
  group('WithSideEffects', () {
    test('`+` appends the effect', () {
      expect((const _State(sideEffects: [_a]) + _b).sideEffects, [_a, _b]);
    });

    test('`-` removes only that effect', () {
      expect((const _State(sideEffects: [_a, _b, _a]) - _b).sideEffects, [_a, _a]);
      expect((const _State(sideEffects: [_a, _b, _a]) - _a).sideEffects, [_b, _a]);
    });

    test('`withSideEffects` replaces the effects and keeps the rest', () {
      expect(
        const _State(count: 2, sideEffects: [_a]).withSideEffects([_b]),
        const _State(count: 2, sideEffects: [_b]),
      );
    });
  });

  group('BlocSideEffectHandler', () {
    late _Cubit cubit;
    late List<_Effect> handled;

    setUp(() {
      cubit = _Cubit();
      handled = [];
    });

    tearDown(() => cubit.close());

    Future<void> pump(WidgetTester tester) => tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: BlocSideEffectHandler<_Cubit, _State, _Effect>(
          listener: (context, sideEffect) => handled.add(sideEffect),
          child: const SizedBox(),
        ),
      ),
    );

    testWidgets('calls the listener once and removes the effect from the state', (tester) async {
      await pump(tester);

      cubit.onEffect(_a);
      await tester.pumpAndSettle();
      cubit.onCounted();
      await tester.pumpAndSettle();

      expect(handled, [_a]);
      expect(cubit.state.sideEffects, isEmpty);
    });

    testWidgets('handles two effects emitted back to back once each, in order', (tester) async {
      await pump(tester);

      cubit
        ..onEffect(_a)
        ..onEffect(_b);
      await tester.pumpAndSettle();

      expect(handled, [_a, _b]);
      expect(cubit.state.sideEffects, isEmpty);
    });

    testWidgets('handles two equal effects emitted back to back once each', (tester) async {
      await pump(tester);

      cubit
        ..onEffect(_a)
        ..onEffect(_a);
      await tester.pumpAndSettle();

      expect(handled, [_a, _a]);
      expect(cubit.state.sideEffects, isEmpty);
    });

    testWidgets('handles effects emitted before it subscribes once each, with no later state change', (tester) async {
      cubit
        ..onEffect(_a)
        ..onEffect(_b);

      await pump(tester);
      await tester.pumpAndSettle();

      expect(handled, [_a, _b]);
      expect(cubit.state.sideEffects, isEmpty);
    });

    testWidgets('handles an effect emitted while the provider creates the Cubit', (tester) async {
      await tester.pumpWidget(
        BlocProvider(
          create: (_) => _Cubit()..onEffect(_a),
          child: BlocSideEffectHandler<_Cubit, _State, _Effect>(
            listener: (context, sideEffect) => handled.add(sideEffect),
            child: const SizedBox(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(handled, [_a]);
    });

    testWidgets('asserts instead of looping when removing an effect does not change the state', (tester) async {
      final stuck = _StuckCubit()..onStarted();
      addTearDown(stuck.close);

      await tester.pumpWidget(
        BlocProvider.value(
          value: stuck,
          child: BlocSideEffectHandler<_StuckCubit, _StuckState, _Effect>(
            listener: (context, sideEffect) {
              handled.add(sideEffect);
              // Keeps this test finite if the guard is missing.
              if (handled.length > 3) throw StateError('looping');
            },
            child: const SizedBox(),
          ),
        ),
      );

      expect(tester.takeException(), isAssertionError);
      expect(handled, isEmpty);
    });
  });
}
