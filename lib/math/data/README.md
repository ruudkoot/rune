# Math Data

<!-- Area: Mathematics -->

Bounded pure-SML loader (`MathData`) and consolidated pure lookup hooks
(`MathTables`) for optional external mathematical data packages covering both
PARI/GP packages (`elldata`, `seadata`, `galdata`, `galpol`, `nflistdata`,
`nftables`) and Magma-domain open datasets (`conway`, `smallgrp`, `transgrp`,
`primgrp`, `perfgrp`, `bklc`, `polytopes`, `lmfdb`, plus custom packages),
supporting plain-text, raw binary, TSV, and pre-allocation bounded `.gz` files
with zero hardcoded host paths.

Extracted from `lib/math/algebra` and `lib/math/curve` so all other Layer 1
`lib/math/*` libraries remain 100% free of `lib/io` and `lib/compress`
dependencies.

## Modules

- `MathData` (`MATH_DATA`): Budgeted pure-SML GP/GAP literal parser
  (`parseDatum`), bounded TSV line parser (`parseTsvLines`), package directory
  resolution (`RUNE_MATH_DATA`, then `PARI_DATADIR`), and pre-allocation
  bounded plain/gzip text and binary package readers (`readPackageText`,
  `readPackageBytes`, `loadPackageFile`, `loadPackageLines`).
- `MathTables` (`MATH_TABLES`): Consolidated PARI/GP hooks (`seaHook`,
  `ellHook`, `galHook`, `nfHook`) and Magma-domain open-dataset hooks
  (`conwayHook` for `conway/conway_<p>.txt` or `conway/conway.txt`,
  `smallGroupHook` for `smallgrp/order_<n>.txt`, `transGroupHook` and
  `primGroupHook` for `transgrp/deg_<d>.txt` and `primgrp/deg_<d>.txt`,
  `bklcHook` for `bklc/q_<q>.tsv`, `polytopeHook` for `polytopes/dim_<d>.txt`,
  and `lmfdbHook` for `lmfdb/<collection>.tsv`).

## Quick start

    (* Load via `rune --library binary --library io --library compress --library unicode --library rational --library math/algebra --library math/data` *)
    val d = MathData.parseDatum (MathBudget.default, "[2, 3, [1, 1, 0, 1]]")
    val rows = MathData.parseTsvLines (MathBudget.default, "# header\n7\t4\t3\t3\n")
