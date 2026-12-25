# Math Data

<!-- Area: Mathematics, time, and finance -->

Bounded pure-SML loader (`MathData`) and consolidated lookup hooks
(`MathTables`) for optional external PARI/GP mathematical data packages
(`elldata`, `seadata`, `galdata`, `galpol`, `nflistdata`, `nftables`), supporting
plain-text and pre-allocation bounded `.gz` files with zero hardcoded host
paths.

Extracted from `lib/math/algebra` and `lib/math/curve` so core `lib/math/*`
libraries stay free of `lib/io` and `lib/compress` dependencies.

## Modules

- `MathData` (`MATH_DATA`): Budgeted pure-SML GP literal parser (`parseDatum`),
  package directory resolution (`RUNE_MATH_DATA`, then `PARI_DATADIR`), and
  pre-allocation bounded plain/gzip package text readers (`readPackageText`,
  `loadPackageFile`, `loadPackageLines`).
- `MathTables` (`MATH_TABLES`): Consolidated external table hooks (`seaHook`,
  `ellHook`, `galHook`, `nfHook`) bridging `MathData` to `SpecialPoly`,
  `Galois`, `NfTables`, `Ell`, and `EllDb`.

## Quick start

    (* Load via `rune --library binary --library io --library compress --library unicode --library rational --library math/algebra --library math/data` *)
    val d = MathData.parseDatum (MathBudget.default, "[[0, -1, 1, -10, -20], 11]")
