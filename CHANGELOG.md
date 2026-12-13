# Changelog

## Unreleased

### M01.02 · World state and entity identity

- Added a campaign-local registry that assigns stable IDs and rejects duplicate IDs and invalid references.
- Separated legal ownership, operational control and territorial sovereignty. A ship can belong to at most one fleet.
- Added 45 headless checks to the existing suite and a `--core-only` option that skips the menu.

### M01.01 · Project scaffold

- Added a Godot 4.7.2 standard project, a keyboard-accessible title menu and an Exit action.
- Established module boundaries, development rules, setup instructions and milestone tracking.
- Added a GDScript smoke suite, a headless verification command and a GitHub Actions workflow.
- Moved the five unchanged V1.0 documents into `docs/design/originals/`. Added checksums, linked Markdown editions, four reference diagrams and a review log.
- Updated Git exclusions and line endings. Excluded documentation and tooling from editor import.
