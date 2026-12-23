# PARI/GP Plotting Compatibility Bridge

<!-- Area: Mathematics, time, and finance -->

Shallow PARI/GP 2.19.1 `graphic` compatibility facade (`PariPlot`) over Rune's
`lib/plot`, `lib/draw`, `lib/svg/draw`, `lib/png`, and `lib/pdf/draw`.

## Isolation Boundary

`lib/compat/pari/plot` is strictly an end-user / differential-testing
compatibility facade. Zero libraries under `lib/` outside `lib/compat/*` may
depend on `lib/compat/pari/plot`.

## Modules

- `PariPlot` (`PARI_PLOT`): All 33 PARI/GP 2.19.1 `graphic` functions covering
  ASCII terminal plots (`plot`), high-level function and data plotting (`ploth`,
  `plothraw`, `plothexport`, `plothrawexport`, `plothsizes`, `psploth`,
  `psplothraw`), immutable rectwindow buffers (`plotinit`, `plotkill`,
  `plotscale`, `plotmove`, `plotrmove`, `plotcursor`, `plotlines`, `plotrline`,
  `plotpoints`, `plotrpoint`, `plotbox`, `plotrbox`, `plotarc`, `plotstring`,
  `plotcolor`, `plotlinetype`, `plotpointsize`, `plotpointtype`, `plotclip`,
  `plotcopy`, `plotrecth`, `plotrecthraw`), and multi-format scene/byte export
  (`plotdraw`, `plotexport`, `psdraw` for SVG, PostScript/EPS, PNG, and PDF).
