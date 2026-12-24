# Unit-Aware Scientific Plotting

<!-- Area: Science and engineering -->

Pure Standard ML '97 unit-checked 2D scientific plotting over `lib/units`,
`lib/plot`, and `lib/viz`. Automatically converts `QuantityVec.t`,
`UncertainQuantity.t`, and `Quantity.t -> Quantity.t` layers onto target
display axis units, formats axis labels with `UnitFormat`, renders vertical
and horizontal `k`-sigma uncertainty error bars and confidence ribbons, and
exports directly to `Plot.plot2d` and `VizFigure.panel`.

`lib/units/plot` is 100% pure Standard ML '97 with zero C FFI (`no _prim`),
and is `RuneOnly` per `docs/plans/lib/units.md` (`D6`, `D10`).

## Modules

- `UnitPlot` -- unit-checked 2D line, scatter, uncertainty error-bar, confidence-band, adaptive function, and histogram layers lowered to `Plot.plot2d` and `VizFigure.panel`.
