# Adding a Feature

```
lib/features/<name>/
├── cubit/
│   ├── <name>_cubit.dart
│   ├── <name>_state.dart        # part of the cubit
│   └── <name>_side_effect.dart  # part of the cubit
├── resources/<name>_strings.dart  # part of the view
├── view/
│   ├── <name>_page.dart         # provides the Cubit, no UI
│   └── <name>_view.dart         # UI only
└── widgets/
```

1. **SideEffects:** a sealed `<Name>SideEffect` (see [state-management.md](state-management.md)).
2. **State:**

```dart
part of 'about_cubit.dart';

final class AboutState extends Equatable
    with WithSideEffects<AboutState, AboutSideEffect> {
  const AboutState({this.version = '', this.sideEffects = const []});

  final String version;

  @override
  final List<AboutSideEffect> sideEffects;

  AboutState copyWith({String? version, List<AboutSideEffect>? sideEffects}) =>
      AboutState(
        version: version ?? this.version,
        sideEffects: sideEffects ?? this.sideEffects,
      );

  @override
  AboutState withSideEffects(List<AboutSideEffect> sideEffects) =>
      copyWith(sideEffects: sideEffects);

  @override
  List<Object?> get props => [version, sideEffects];
}
```

3. **Repository** in `lib/data/`, only if the feature needs new data.
4. **Cubit:** dependencies through the constructor, public methods `onSomethingHappened`.
5. **Page:** a `BlocProvider` around the view.
6. **View:** `BlocSideEffectHandler` + `BlocBuilder`; strings from `_Strings`; colours and text styles from the Theme.
7. **Route:** add it to `lib/router.dart` (create it with `go_router` for the second screen).
8. **Tests:** written first, under `test/` mirroring `lib/`. Cubits with `bloc_test` and `mocktail`.
