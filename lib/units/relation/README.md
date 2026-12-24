# Unit-Tagged Columnar DataFrames

<!-- Area: Science and engineering -->

Pure Standard ML '97 unit-tagged columnar DataFrames and unit-aligned
relational queries bridging `lib/units` with `lib/relation` (`Rel.t`,
`RelCol.col`). Tracks per-column `Unit.t` metadata in immutable schemas,
preserves nulls across unit-checked column conversions and derived arithmetic
columns (`+`, `-`, `*`, `/`), aligns join keys across compatible units before
performing equi-joins, computes unit-checked reductions (`sumCol`, `meanCol`),
round-trips CF/UDUNITS metadata attributes, and renders `Pretty.doc` tables
with unit-annotated column headers.

`lib/units/relation` is 100% pure Standard ML '97 with zero C FFI (`no _prim`),
and is `RuneOnly` per `docs/plans/lib/units.md` (`D6`, `D10`).

## Modules

- `UnitRel` -- unit-tagged columnar DataFrames, schema management, null-preserving unit conversions and derived arithmetic columns, unit-aligned joins, CF/UDUNITS metadata round-trip, and `Pretty` table rendering.
