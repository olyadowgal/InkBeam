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
  });
}
