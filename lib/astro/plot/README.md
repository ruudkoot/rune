# Astronomical image rendering and plotting

<!-- Area: Science and engineering -->

FITS-to-image intensity stretches (`ZScale`, percentile, `Asinh`, `Log`,
`Sqrt`, `HistEq`), Lupton (2004) RGB composites, WCS-annotated finder charts,
all-sky HEALPix/MOC projections, and astrophysical scientific charts built over
`lib/astro`, `lib/image`, `lib/draw`, `lib/viz`, and `lib/plot`.

`lib/astro/plot` is 100% pure Standard ML '97 with zero C FFI (`no _prim`),
and is `RuneOnly` per `docs/plans/lib/astro.md` (`D9`, `D10`).
