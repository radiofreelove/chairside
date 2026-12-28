# A2UI surface architecture

`ChairsideSurfaceCompiler` compiles validated 16-component A2UI v1.0 `createSurface` envelopes (over `a2ui_core: ^0.12.0`) into `/edition/v1/latest.json` and publishes the static schema at `/a2ui/v1/catalog.json`. `chairside_site` renders zero-JS static HTML via Jaspr and `chairside_app` renders native Flutter 3.50 Cupertino views directly from the verified `EditionPayload` models.
