# A2UI v1.0 Catalog

`config/chairside_a2ui_catalog.json` defines 16 declarative components over `a2ui_core: ^0.12.0` (`protocolVersion: "1.0"`):
`EditionMasthead`, `PerspectiveLensBar`, `EvidenceStageMeter`, `StorySurface`, `DisclosurePanel`, `GlossaryChipRow`, `LifelineFilterBar`, `LifelineSurface`, `StatusPill`, `SituationPicker`, `BreathHorizonSurface`, `SpokenResetPlayer`, `VisitPrepSurface`, `TwoThingsTriageSurface`, `BoundaryScriptCard`, and `StillUsCard` (supporting `still_us`, `resting_end`, and `crisis_banner` variants).

Only 5 safe `BasicCatalog.v1_0` functions are bound: `formatString`, `pluralize`, `and`, `or`, `not`. Unallowlisted components or URL schemes fail closed with `RuleId.a2uiCatalogSchemaViolation`.
