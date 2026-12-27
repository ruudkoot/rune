# signature ASTRO_REPL

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/astro/astro\_repl\_sig.sml](../../../../lib/astro/astro_repl_sig.sml) |

## Synopsis

```sml
signature ASTRO_REPL
structure AstroRepl :> ASTRO_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroRepl`](../str/AstroRepl.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for core `lib/astro` opaque types. | [lib/astro/astro\_repl.sml](../../../../lib/astro/astro_repl.sml) |

REPL display options and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for core
`lib/astro` opaque types ([`AstroConst.angle`](../sig/ASTRO_CONST.md#type-angle), [`AstroTime.t`](../sig/ASTRO_TIME.md#type-t),
[`AstroTime.eop_table`](../sig/ASTRO_TIME.md#type-eop_table), [`AstroOrbit.sgp4_sat`](../sig/ASTRO_ORBIT.md#type-sgp4_sat), [`Wcs.t`](../sig/WCS.md#type-t), [`AstroMoc.smoc`](../sig/ASTRO_MOC.md#type-smoc),
[`AstroMoc.tmoc`](../sig/ASTRO_MOC.md#type-tmoc), [`AstroMoc.stmoc`](../sig/ASTRO_MOC.md#type-stmoc), [`AstroCosmo.t`](../sig/ASTRO_COSMO.md#type-t), [`AstroPhot.epsf`](../sig/ASTRO_PHOT.md#type-epsf), and
[`AstroSolve.quad_index`](../sig/ASTRO_SOLVE.md#type-quad_index)).

When `lib/astro` is loaded in `rune-repl`, [`AstroRepl`](../str/AstroRepl.md) automatically installs
custom pretty-printers. In batch programs compiled by `rune`, printer
registration is a zero-cost no-op.

**Equivalents** Astropy `astropy.coordinates.SkyCoord` / `astropy.time.Time`
`__repr__` formatters; Poly/ML `PolyML.addPrettyPrinter`.

## Interface

<pre>
signature ASTRO_REPL =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.ascii">ascii</a> : bool,
    <a href="#fld-print_options.maxitems">maxItems</a> : int,
    <a href="#fld-print_options.precision">precision</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-reploptions">replOptions</a> : print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; print_options
  val <a href="#val-prettyangle">prettyAngle</a> : int -&gt; unit -&gt; AstroConst.angle -&gt; Compiler.pretty
  val <a href="#val-prettytime">prettyTime</a> : int -&gt; unit -&gt; AstroTime.t -&gt; Compiler.pretty
  val <a href="#val-prettyeoptable">prettyEopTable</a> : int -&gt; unit -&gt; AstroTime.eop_table -&gt; Compiler.pretty
  val <a href="#val-prettysgp4sat">prettySgp4Sat</a> : int -&gt; unit -&gt; AstroOrbit.sgp4_sat -&gt; Compiler.pretty
  val <a href="#val-prettywcs">prettyWcs</a> : int -&gt; unit -&gt; Wcs.t -&gt; Compiler.pretty
  val <a href="#val-prettysmoc">prettySmoc</a> : int -&gt; unit -&gt; AstroMoc.smoc -&gt; Compiler.pretty
  val <a href="#val-prettytmoc">prettyTmoc</a> : int -&gt; unit -&gt; AstroMoc.tmoc -&gt; Compiler.pretty
  val <a href="#val-prettystmoc">prettyStmoc</a> : int -&gt; unit -&gt; AstroMoc.stmoc -&gt; Compiler.pretty
  val <a href="#val-prettycosmo">prettyCosmo</a> : int -&gt; unit -&gt; AstroCosmo.t -&gt; Compiler.pretty
  val <a href="#val-prettyepsf">prettyEpsf</a> : int -&gt; unit -&gt; AstroPhot.epsf -&gt; Compiler.pretty
  val <a href="#val-prettyquadindex">prettyQuadIndex</a> : int -&gt; unit -&gt; AstroSolve.quad_index -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  ascii : bool,
  maxItems : int,
  precision : int
}
```

Display options governing `lib/astro` REPL pretty-printers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.ascii"></a>`ascii` | `bool` | Render 7-bit ASCII units instead of UTF-8 symbols (default `false`). |
| <a name="fld-print_options.maxitems"></a>`maxItems` | `int` | Maximum preview items or characters in summary previews (default `12`). |
| <a name="fld-print_options.precision"></a>`precision` | `int` | Decimal places used for angles, coordinates, and cosmological parameters (default `3`). |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default REPL print options (`ascii = false`, `maxItems = 12`, `precision = 3`).

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : print_options ref
```

Global mutable reference holding the active REPL display options for `lib/astro`.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> print_options
```

`getPrintOptions ()` returns the current `!replOptions`.

### <a name="val-prettyangle"></a>`prettyAngle`

```sml
val prettyAngle : int -> unit -> AstroConst.angle -> Compiler.pretty
```

`prettyAngle depth args a` formats [`AstroConst.angle`](../sig/ASTRO_CONST.md#type-angle) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettytime"></a>`prettyTime`

```sml
val prettyTime : int -> unit -> AstroTime.t -> Compiler.pretty
```

`prettyTime depth args tm` formats [`AstroTime.t`](../sig/ASTRO_TIME.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyeoptable"></a>`prettyEopTable`

```sml
val prettyEopTable : int -> unit -> AstroTime.eop_table -> Compiler.pretty
```

`prettyEopTable depth args tab` formats [`AstroTime.eop_table`](../sig/ASTRO_TIME.md#type-eop_table) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettysgp4sat"></a>`prettySgp4Sat`

```sml
val prettySgp4Sat : int -> unit -> AstroOrbit.sgp4_sat -> Compiler.pretty
```

`prettySgp4Sat depth args sat` formats [`AstroOrbit.sgp4_sat`](../sig/ASTRO_ORBIT.md#type-sgp4_sat) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettywcs"></a>`prettyWcs`

```sml
val prettyWcs : int -> unit -> Wcs.t -> Compiler.pretty
```

`prettyWcs depth args w` formats [`Wcs.t`](../sig/WCS.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettysmoc"></a>`prettySmoc`

```sml
val prettySmoc : int -> unit -> AstroMoc.smoc -> Compiler.pretty
```

`prettySmoc depth args m` formats [`AstroMoc.smoc`](../sig/ASTRO_MOC.md#type-smoc) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettytmoc"></a>`prettyTmoc`

```sml
val prettyTmoc : int -> unit -> AstroMoc.tmoc -> Compiler.pretty
```

`prettyTmoc depth args m` formats [`AstroMoc.tmoc`](../sig/ASTRO_MOC.md#type-tmoc) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettystmoc"></a>`prettyStmoc`

```sml
val prettyStmoc : int -> unit -> AstroMoc.stmoc -> Compiler.pretty
```

`prettyStmoc depth args m` formats [`AstroMoc.stmoc`](../sig/ASTRO_MOC.md#type-stmoc) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettycosmo"></a>`prettyCosmo`

```sml
val prettyCosmo : int -> unit -> AstroCosmo.t -> Compiler.pretty
```

`prettyCosmo depth args c` formats [`AstroCosmo.t`](../sig/ASTRO_COSMO.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyepsf"></a>`prettyEpsf`

```sml
val prettyEpsf : int -> unit -> AstroPhot.epsf -> Compiler.pretty
```

`prettyEpsf depth args e` formats [`AstroPhot.epsf`](../sig/ASTRO_PHOT.md#type-epsf) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyquadindex"></a>`prettyQuadIndex`

```sml
val prettyQuadIndex : int -> unit -> AstroSolve.quad_index -> Compiler.pretty
```

`prettyQuadIndex depth args idx` formats [`AstroSolve.quad_index`](../sig/ASTRO_SOLVE.md#type-quad_index) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` registers all eleven [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks.

---

<sub>Generated by runedoc from lib/astro/astro\_repl\_sig.sml; do not edit.</sub>
