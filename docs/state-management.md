# State Management

`flutter_bloc` with **Cubit**: no event classes.

- UI calls a method (`cubit.onPhotoChosen()`); the Cubit emits a new state.
- Cubits have no `BuildContext` and import no widgets.
- Cubits get dependencies through the constructor, never a service locator.
- States are immutable, `Equatable`, with `copyWith`.

## SideEffects

One-time events (snackbar, dialog, navigation) are not lasting state. The state carries a list of them; `BlocSideEffectHandler` handles each once and removes it.

`lib/arch/`:

| File | Contents |
|---|---|
| `side_effect.dart` | `SideEffect` and `WithSideEffects` mixins |
| `bloc_side_effect_handler.dart` | `BlocSideEffectHandler` widget |
| `list_extensions.dart` | List `-` operator used above |

```dart
// upload_side_effect.dart
part of 'upload_cubit.dart';

sealed class UploadSideEffect extends Equatable implements SideEffect {
  const UploadSideEffect();

  @override
  List<Object?> get props => [];
}

final class ShowPhotoError extends UploadSideEffect {
  const ShowPhotoError();
}
```

```dart
// in the Cubit
emit(state + const ShowPhotoError());

// in the view
BlocSideEffectHandler<UploadCubit, UploadState, UploadSideEffect>(
  listener: (context, sideEffect) => switch (sideEffect) {
    ShowPhotoError() => ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text(_Strings.photoError))),
  },
  child: ...,
)
```

## State or SideEffect?

The upload status line ("Hold the display...", "Sending...", "Done") and progress are **state**: they stay on screen and must survive a rebuild. A snackbar or dialog is a **SideEffect**.

The Cubit exposes a status value (an enum or sealed class), not display text. The view maps it to a string.
