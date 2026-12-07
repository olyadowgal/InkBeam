# Getting Started

> **Status:** the Flutter project has not been created yet. To run today's Kotlin app, see the [README](../README.md).

## Prerequisites

| Tool | Version |
|---|---|
| Flutter | 3.41.4 or newer (Dart 3.11) |
| JDK | 17 |
| Android SDK | compile and target 36, min 24 |
| Phone | Android with NFC (emulators cannot test NFC) |

Run `flutter doctor` and fix what it reports.

## Project Creation (once)

```bash
flutter create --org io.github.olyadowgal --project-name inkbeam --platforms android .
```

| Dependencies | Dev dependencies |
|---|---|
| `flutter_bloc`, `equatable`, `image_picker`, `shared_preferences` | `flutter_test`, `flutter_lints`, `bloc_test`, `mocktail` |

`analysis_options.yaml`:

```yaml
include: package:flutter_lints/flutter.yaml

formatter:
  trailing_commas: preserve
  page_width: 120

analyzer:
  exclude: [build/**]
  language:
    strict-raw-types: true

linter:
  rules:
    always_declare_return_types: true
    avoid_catching_errors: true
    avoid_dynamic_calls: true
    cancel_subscriptions: true
    close_sinks: true
    directives_ordering: true
    only_throw_errors: true
    prefer_expression_function_bodies: true
    prefer_final_in_for_each: true
    prefer_final_locals: true
    prefer_single_quotes: true
    require_trailing_commas: true
    sort_pub_dependencies: true
    unnecessary_await_in_return: true
    unnecessary_lambdas: true
    use_super_parameters: true
```

## Everyday Commands

```bash
flutter pub get
```

```bash
flutter analyze
```

```bash
flutter test
```

```bash
flutter run
```
