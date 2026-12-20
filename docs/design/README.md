# Veyrspan design baseline · V1.0

The five Word documents below came from [the original upload](https://github.com/Isolatar/Veyrspan/commit/7457107f7abceb0d0152345ff1f40a7950ecb6c4). Use the originals to resolve transcription or layout questions. The Markdown editions have linked sections. Page numbers refer to Word.

| Read online | Original | Authority |
| --- | --- | --- |
| [Master Game Design Document](Veyrspan_Master_Game_Design_V1.0.md) | [DOCX](originals/Veyrspan_Master_Game_Design_V1.0.docx) | Confirmed product requirements take precedence. |
| [Technical Design Document](Veyrspan_Technical_Design_V1.0.md) | [DOCX](originals/Veyrspan_Technical_Design_V1.0.docx) | Engineering contracts and proposals |
| [Game Content Bible](Veyrspan_Game_Content_Bible_V1.0.md) | [DOCX](originals/Veyrspan_Game_Content_Bible_V1.0.docx) | Proposed lore, catalogues and test fixtures |
| [UI and UX Specification](Veyrspan_UI_UX_Specification_V1.0.md) | [DOCX](originals/Veyrspan_UI_UX_Specification_V1.0.docx) | Interface behaviour, accessibility and wireframes |
| [Development Implementation Plan](Veyrspan_Development_Implementation_Plan_V1.0.md) | [DOCX](originals/Veyrspan_Development_Implementation_Plan_V1.0.docx) | Task dependencies, delivery sequence and gates |

Pandoc 3.1.11.1 converted the originals to GitHub Flavored Markdown with
`--to=gfm --wrap=none`. Formatting changes include heading levels, section
numbers, linked contents, line breaks and relative image links. The four
[wireframes](media/) were extracted from the UI document unchanged. They
are design references only. Godot skips this directory via `docs/.gdignore`.

Check the originals with `sha256sum -c SHA256SUMS` from this directory.
Preserve each version and its checksums when adding later revisions.

## Differences requiring review

The following resolutions are proposals. No gameplay choice has been changed.

| References | Difference | Proposed resolution |
| --- | --- | --- |
| Plan §02 and current repository | The plan suggests private development. Isolatar/Veyrspan is public. | Keep the owner's visibility choice. Review commercial disclosure before adding restricted material. |
| Plan §§03, 14 and M01.01 brief | The general menu, session and CI work is in 01.07. The first handoff calls for a launch check and this assignment requests a menu and runner. | Include the title and Exit, smoke runner and import checks now. Leave session wiring, broader CI and export in 01.07. |
| TDD §12 and Plan 06.03 | The technical design describes Ironman as a future option. The plan schedules its policy in M06.03. | Implement opt-in single-slot checkpoints at the campaign boundary now. Leave the setup controls for a later UI review. |
| Bible §09, UI §09 and Plan 06.01 | The prototype skill list covers Warfare and Commerce. The plan selects nodes from all six branches. | For [M06.04 review](../character.md), show the two existing nodes in each of the six branches as specified in UI §09. |
| GDD §12, TDD §15 and Plan §§01, 09–10 | The plan closes the first playable gate at M09 yet mentions the colony proof at M11. Broader roadmaps group industry, colonies and research differently. | Treat M09 as the personal sandbox and technology gate. Keep the colony proof at M11 and track its acceptance separately. |
| GDD §12, TDD §15 and Plan §§10–11 | The broad roadmaps place expanded civil wars and espionage later. The plan specifies concrete work before Early Access. | Limit M12–13 to the listed proofs and tests. Review expansion and shipping scope separately. |
| Bible §§05, 14 and Plan 02.01, 04.01 | The opening calls for a fitted Kestrel before hull and fit validation exists. | Use the Kestrel ID and starting capacities in M02.01. Apply and validate the default fit in M04.01. |
| Bible §14 and Plan 02.01, 07.01–02 | Hearth starts with an escrowed escort offer, but funded contracts arrive after navigation. | Reserve the fixture requirement for the M07 integration test. Verify a reachable safe market at M02 without a simulated payout. |
| GDD §05 and TDD §06 | Auto-resolution mentions estimated enemy strength in the GDD and actual participant data in the TDD. | Use estimates for the observer's preview and locked participant data inside resolution only. Review before M03. |
