# Working on Veyrspan

## Before editing

- Inspect the checkout, active branch, existing changes, [development status](DEVELOPMENT_STATUS.md) and relevant [V1.0 documents](docs/design/README.md). Preserve unrelated edits.
- Follow the [implementation plan](docs/design/Veyrspan_Development_Implementation_Plan_V1.0.md). Identify one task, prerequisites, scope exclusions, affected modules, fixtures and acceptance checks. Stop at the requested review boundary. Do not advance an unaccepted milestone.
- The master design governs confirmed gameplay. Distinguish proposals from approved requirements. Record conflicting sections and proposed resolutions in the design index before implementing a disputed choice. Preserve source documents and add revisions separately.
- Branch from accepted main using `feat/Mxx-task` or `fix/Mxx-task`. Never force-push main or merge without human review and successful required checks.

## Engineering rules

- Use the [pinned engine and commands](README.md) and typed GDScript. Keep dependencies minimal. Document version, purpose and licensing before adding one. Require approval for paid services or engine upgrades.
- Keep state and simulation independent of scenes, rendering, input and wall time. Views read observer-scoped projections and submit commands. Validate rights and revisions before committing changes atomically. Reject invalid or repeated requests without duplicating effects.
- Use persistent opaque string IDs for instances and namespaced IDs for immutable definitions. Never use node paths, object IDs, array positions or display names as permanent identity. Keep legal ownership, operational control, fleet membership and sovereignty distinct.
- Preserve deterministic ordering, explicit units and named random streams. Record schema versions and migration fixtures for persistent changes. Never load executable objects from saves or mods. Keep future extension points data-driven.
- Use original or appropriately licensed materials. Record source, creator, terms, commercial rights and attribution before shipping. Never copy another game's code, artwork or audio. Keep credentials, exports, private logs and generated caches out of Git. Track Godot source sidecars such as `.uid` and `.svg.import`.

## Before review

- Run the README checks from a clean checkout where practical. Add regression tests for changed behaviour, including failures. Check UI changes with keyboard and mouse. Review save compatibility, visibility of private state and content references when applicable.
- Inspect the diff and run `git diff --check`. Update status, changelog and any affected decisions. Report exact commands, engine, results, skipped checks, risks and remaining work. Unexecuted checks never count as passes.
- Keep the review branch focused. A successful smoke test alone cannot close an entire milestone. Tag playable gates only after their acceptance criteria and review are complete.
