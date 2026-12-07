# Coding Style

For people and AI assistants. Structure is in [architecture.md](architecture.md).

## Bloc
- Use Cubit. State management is State plus SideEffect.
- Every SideEffect `extends Equatable implements SideEffect`; base class `<Feature>SideEffect`.
- Cubits only emit state, never call UI code.
- Public Cubit methods are `onSomethingHappened`.

## Files
- Relative imports within a feature, absolute imports across features.
- State and SideEffect files are `part of` their Cubit.
- One public widget per file. Private widgets in separate files with `part of`.

## Code
- Entities: final fields, const constructors, `copyWith`.
- Prefer private members and `const`.
- Avoid `as` and `!`; use `is` and `case final`.
- `debugPrint()`, not `print()`.
- Trailing commas.
- Member order: fields, constructors, factories, getters, methods.

## Widgets
- `BlocProvider` and `BlocBuilder` only in pages and views.
- Input through the constructor, output through callbacks. Large constructors take an `Args` object.
- Expression bodies where possible. `SizedBox` for spacing.
- Colours and text styles from the Theme. Strings in `_Strings`. Standard Material widgets and vector icons.

## Layers
- No Flutter imports in `lib/domain/`; no widget imports in Cubits.
- Constructor injection only.

## Tests
- Write the failing test first.
- A separate `setUp` block per mock; prefer `verifyZeroInteractions` over `verifyNever`.
- Wrap member names in backticks in test descriptions; order groups like the class members.

## Documents
- Do not add summary-of-changes `.md` files unless asked.
