# Relational bridges for astronomy

<!-- Area: Science and engineering -->

Bidirectional relational DataFrame conversions between `lib/astro` catalogs
(`FitsTable.t`, `AstroVo.votable_table`, `AstroPhot.source`) and `lib/relation`
(`Rel.t`), plus spherical spatial cross-match joins (`skyJoin`) powered by
`AstroVo` 3D unit-sphere KD-trees.

`lib/astro/relation` is 100% pure Standard ML '97 with zero C FFI (`no _prim`),
and is `RuneOnly` per `docs/plans/lib/astro.md` (`D9`, `D10`).
