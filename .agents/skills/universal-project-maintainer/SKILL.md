---
name: universal-project-maintainer
description: Use when maintaining, modifying, reviewing, or planning changes in any existing software project, especially when an AI agent must decide which files to inspect before editing, avoid touching unrelated/generated files, and preserve project invariants. This is a universal maintenance workflow for codebases with local docs, tests, generated files, services, UI, state, models, or platform folders.
---

# Universal Project Maintainer

This skill is a portable workflow for safe maintenance in any software
project. It tells the agent how to learn the local codebase before editing and
how to choose a minimal, coherent touch set.

## Operating Contract

Do not edit first. Map first.

Before changing files, identify:

- The user's requested behavior or bug in one sentence.
- The source of truth for that behavior.
- The directly affected callers, UI, services, state, models, and tests.
- Files that are generated, vendored, cached, or platform-specific.
- The validation command that proves the change.

If the task is urgent, still do a small map: owner file, dependent file, test.
Skipping that map is how agents break unrelated behavior.

## Local Context Order

Read local instructions before generalizing:

1. `AGENTS.md`, `.agents/**/SKILL.md`, or equivalent repo agent docs.
2. `README.md`, `docs/`, `CONTRIBUTING.md`, roadmap/planning docs.
3. Package manifests such as `pubspec.yaml`, `package.json`,
   `pyproject.toml`, `go.mod`, `Cargo.toml`, or similar.
4. Existing tests around the requested area.
5. Owner files and direct callers found with search.

If repo-specific docs conflict with this skill, follow the repo-specific docs
unless they are clearly stale or unsafe.

## Touch Map Workflow

Create a mental touch map before editing:

1. Classify the task: data model, state, UI, service/I/O, renderer/runtime,
   generated output, config/dependency, platform, docs, or tests.
2. Find the owner file for the source of truth.
3. Search for references with a fast tool such as `rg`.
4. Read tests that already cover the behavior.
5. Edit the owner and every required dependent layer, but avoid unrelated
   cleanup.
6. Add or update tests when behavior, data shape, generated output, or public
   API changes.

Use this dependency rule: if a source-of-truth layer changes, inspect every
consumer layer before finishing. For example, a model change may require state,
UI, serialization, tests, and generated output changes.

## Source-Of-Truth Patterns

Look for these common owner files:

- Data shape: models, schemas, migrations, DTOs, generated types.
- State mutation: reducers, notifiers, stores, controllers, services.
- Runtime behavior: renderer, domain service, handler, worker, engine.
- User controls: page, widget, component, panel, route, form.
- File/network side effects: services, adapters, repositories, clients.
- Generated output: generator source, templates, codegen config.
- Validation: unit tests, integration tests, golden/snapshot tests, fixtures.

Never assume the UI is the source of truth if a state/service/model layer
exists underneath it.

## Change Recipes

For data model changes:

- Update constructor/defaults, clone/copy helpers, serialization, validation,
  tests, and every UI/API/exporter that reads the field.
- Preserve backwards-compatible defaults for existing persisted data.

For state changes:

- Use the existing mutation API.
- Preserve history/undo/dirty/loading/error semantics.
- Avoid direct mutation of immutable state or shared lists.

For UI changes:

- Keep business logic in state/services where the repo already does that.
- Check accessibility, responsive behavior, and theme compatibility.
- Reuse existing components before inventing new styling.

For service/I/O changes:

- Keep side effects isolated.
- Preserve existing error handling and user-facing messages.
- Use temp directories or mocks in tests where possible.

For generated output changes:

- Edit the generator/template, not generated files, unless generated files are
  committed artifacts that must be refreshed.
- Compare generated behavior with runtime/source behavior.
- Add tests that assert representative generated output.

For dependency/config changes:

- Read the manifest and lockfile policy.
- Run the package manager command expected by the repo.
- Do not hand-edit lockfiles unless that is the repo convention.

## Universal Boundaries

Treat these as "do not touch" by default:

- Build outputs: `build/`, `dist/`, `out/`, `coverage/`.
- Dependency caches: `.dart_tool/`, `node_modules/`, `.venv/`, `.gradle/`,
  `.pub-cache/`, `target/`.
- IDE metadata: `.idea/`, `.vscode/` unless the task is editor setup.
- Generated files, unless the task is about the generator or the generated
  artifact is committed and must be refreshed.
- Platform folders, unless the issue is platform-specific.
- Lockfiles, unless dependency versions changed or the package manager updates
  them as part of the requested work.

If a required fix crosses one of these boundaries, mention why in the handoff.

## Framework Hints

When the project is Flutter/Dart:

- Read `pubspec.yaml`, `lib/main.dart`, root app file, state layer, models,
  services, renderer/widgets, and related tests.
- Prefer immutable models, `copyWith`, `toJson`, and `fromJson` consistency.
- Keep file I/O in services rather than widgets.
- Validate with `dart format`, `flutter analyze`, and `flutter test` when
  code changes.

When the project is web/Node:

- Read `package.json`, app entry, routing/state/data layers, and tests.
- Check generated routes/types/build artifacts before editing them.
- Validate with the repo's lint, typecheck, and test scripts.

When the project is backend/API:

- Read schema/migrations, handlers/controllers, services, auth boundaries,
  and integration tests.
- Preserve API compatibility unless the task asks for a breaking change.
- Validate unit tests plus relevant integration or contract tests.

## Validation Ladder

Prefer the smallest meaningful validation first, then broaden:

- Format only the files you changed when possible.
- Run targeted tests for the touched behavior.
- Run full tests when the change affects shared contracts or public behavior.
- Run static analysis/typecheck for code changes.
- Run manual checks for visual, platform, file-picker, or device-specific
  behavior that tests cannot cover.

If validation cannot run, record the exact reason and the risk.

## Before Editing Checklist

- I know the smallest file set that can satisfy the request.
- I know which files are intentionally not being touched.
- I know whether the change affects serialization, public API, generated
  output, or persistent data.
- I know which tests or commands should run.
- I know whether existing uncommitted user changes exist in files I will edit.

If any item is unknown, gather more context before editing.

## Handoff

Keep the final handoff short:

- What changed.
- What validation ran.
- Any unresolved risk, skipped validation, or follow-up.
