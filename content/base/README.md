# Base content

Reserve the `base:` namespace for immutable authored definitions. Keep IDs stable across display name changes. The [schema 1 registry](../../docs/content-schema.md) validates [test fixtures](../../tests/fixtures/content/) independently of the menu. [ships.json](ships.json) holds the [M04.01 prototype hulls, equipment and fitting budgets](../../docs/ship-catalogue.md). The smoke export includes this catalogue. Values are provisional.

[commodities.json](commodities.json) contains the eight [M05.01 commodity definitions](../../docs/commodity-markets.md) with provisional base prices and half-spreads. The smoke check validates and exports the catalogue.

[production.json](production.json) defines eight [daily batches](../../docs/daily-economy.md) from Content Bible §07. Input and output IDs reference the commodity catalogue. Worker requirements and operating costs are provisional.

[contracts.json](contracts.json) contains five [M07.01 contract templates](../../docs/contracts.md). Fees and deadlines are provisional. The smoke check validates the catalogue and the Windows preset includes it.

[starter.json](starter.json) is the M02.01 test scenario. It uses the [scenario loader](../../docs/starter-scenario.md) and ships as data in the smoke export.

## Asset provenance

The temporary menu mark (`src/ui/main_menu/mark.svg`) and procedural backdrop (`horizon.gdshader`) were authored for Veyrspan in M01.01. No external game assets are used. The title and button use Godot's built-in font. Review the [engine and bundled asset notices](https://godotengine.org/license/) and clear branding before distribution. Design wireframes remain documentation only.

The [shipyard portraits](../../src/ui/shipyard/hull_portrait.gd) are original procedural drawings authored for Veyrspan in M04.02. They use the existing project backdrop and mark. No third-party art or attribution requirements were added.
