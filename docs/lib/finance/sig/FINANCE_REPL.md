# signature FINANCE_REPL

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **FINANCE_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/finance/finance\_repl\_sig.sml](../../../../lib/finance/finance_repl_sig.sml) |

## Synopsis

```sml
signature FINANCE_REPL
structure FinanceRepl :> FINANCE_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FinanceRepl`](../str/FinanceRepl.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for [`Money.currency`](../sig/MONEY.md#type-currency), [`Money.bag`](../sig/MONEY.md#type-bag), [`YieldCurve.t`](../sig/YIELD_CURVE.md#type-t), [`CreditCurve.t`](../sig/CREDIT_CURVE.md#type-t), [`VolSurface.t`](../sig/VOL_SURFACE.md#type-t), [`Market.t`](../sig/MARKET.md#type-t), [`Legal.book`](../sig/LEGAL.md#type-book), [`Contract.t`](../sig/CONTRACT.md#type-t), [`Instrument.t`](../sig/INSTRUMENT.md#type-t), and [`MonteCarlo.scenario_cube`](../sig/MONTE_CARLO.md#type-scenario_cube). | [lib/finance/finance\_repl.sml](../../../../lib/finance/finance_repl.sml) |

REPL display options and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for
[`Money.currency`](../sig/MONEY.md#type-currency), [`Money.bag`](../sig/MONEY.md#type-bag), [`YieldCurve.t`](../sig/YIELD_CURVE.md#type-t), [`CreditCurve.t`](../sig/CREDIT_CURVE.md#type-t),
[`VolSurface.t`](../sig/VOL_SURFACE.md#type-t), [`Market.t`](../sig/MARKET.md#type-t), [`Legal.book`](../sig/LEGAL.md#type-book), [`Contract.t`](../sig/CONTRACT.md#type-t), [`Instrument.t`](../sig/INSTRUMENT.md#type-t),
and [`MonteCarlo.scenario_cube`](../sig/MONTE_CARLO.md#type-scenario_cube).

When `lib/finance` is loaded in `rune-repl`, [`FinanceRepl`](../str/FinanceRepl.md) automatically
installs custom pretty-printers. In batch programs compiled by `rune`,
printer registration is a zero-cost no-op.

**Equivalents** `QuantLib` IPython/Jupyter display hooks; `OpenGamma Strata` REPL printers.

## Interface

<pre>
signature FINANCE_REPL =
sig
  val <a href="#val-reploptions">replOptions</a> : FinancePretty.print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : FinancePretty.print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; FinancePretty.print_options
  val <a href="#val-prettycurrency">prettyCurrency</a> : int -&gt; unit -&gt; Money.currency -&gt; Compiler.pretty
  val <a href="#val-prettyamount">prettyAmount</a> : int -&gt; unit -&gt; Money.amount -&gt; Compiler.pretty
  val <a href="#val-prettybag">prettyBag</a> : int -&gt; unit -&gt; Money.bag -&gt; Compiler.pretty
  val <a href="#val-prettyyieldcurve">prettyYieldCurve</a> : int -&gt; unit -&gt; YieldCurve.t -&gt; Compiler.pretty
  val <a href="#val-prettycreditcurve">prettyCreditCurve</a> : int -&gt; unit -&gt; CreditCurve.t -&gt; Compiler.pretty
  val <a href="#val-prettyvolsurface">prettyVolSurface</a> : int -&gt; unit -&gt; VolSurface.t -&gt; Compiler.pretty
  val <a href="#val-prettymarket">prettyMarket</a> : int -&gt; unit -&gt; Market.t -&gt; Compiler.pretty
  val <a href="#val-prettylegalbook">prettyLegalBook</a> : int -&gt; unit -&gt; Legal.book -&gt; Compiler.pretty
  val <a href="#val-prettycontract">prettyContract</a> : int -&gt; unit -&gt; Contract.t -&gt; Compiler.pretty
  val <a href="#val-prettyinstrument">prettyInstrument</a> : int -&gt; unit -&gt; Instrument.t -&gt; Compiler.pretty
  val <a href="#val-prettyscenariocube">prettyScenarioCube</a> : int -&gt; unit -&gt; MonteCarlo.scenario_cube -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : FinancePretty.print_options ref
```

Global mutable reference holding the active REPL finance print options.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : FinancePretty.print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> FinancePretty.print_options
```

`getPrintOptions ()` returns the current `!replOptions`.

### <a name="val-prettycurrency"></a>`prettyCurrency`

```sml
val prettyCurrency : int -> unit -> Money.currency -> Compiler.pretty
```

`prettyCurrency depth args c` formats [`Money.currency`](../sig/MONEY.md#type-currency) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyamount"></a>`prettyAmount`

```sml
val prettyAmount : int -> unit -> Money.amount -> Compiler.pretty
```

`prettyAmount depth args a` formats [`Money.amount`](../sig/MONEY.md#type-amount) as a [`Compiler.pretty`](../../basis/sig/COMPILER.md#type-pretty) tree.

### <a name="val-prettybag"></a>`prettyBag`

```sml
val prettyBag : int -> unit -> Money.bag -> Compiler.pretty
```

`prettyBag depth args b` formats [`Money.bag`](../sig/MONEY.md#type-bag) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyyieldcurve"></a>`prettyYieldCurve`

```sml
val prettyYieldCurve : int -> unit -> YieldCurve.t -> Compiler.pretty
```

`prettyYieldCurve depth args yc` formats [`YieldCurve.t`](../sig/YIELD_CURVE.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettycreditcurve"></a>`prettyCreditCurve`

```sml
val prettyCreditCurve : int -> unit -> CreditCurve.t -> Compiler.pretty
```

`prettyCreditCurve depth args cc` formats [`CreditCurve.t`](../sig/CREDIT_CURVE.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyvolsurface"></a>`prettyVolSurface`

```sml
val prettyVolSurface : int -> unit -> VolSurface.t -> Compiler.pretty
```

`prettyVolSurface depth args vs` formats [`VolSurface.t`](../sig/VOL_SURFACE.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettymarket"></a>`prettyMarket`

```sml
val prettyMarket : int -> unit -> Market.t -> Compiler.pretty
```

`prettyMarket depth args m` formats [`Market.t`](../sig/MARKET.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettylegalbook"></a>`prettyLegalBook`

```sml
val prettyLegalBook : int -> unit -> Legal.book -> Compiler.pretty
```

`prettyLegalBook depth args b` formats [`Legal.book`](../sig/LEGAL.md#type-book) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettycontract"></a>`prettyContract`

```sml
val prettyContract : int -> unit -> Contract.t -> Compiler.pretty
```

`prettyContract depth args c` formats [`Contract.t`](../sig/CONTRACT.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyinstrument"></a>`prettyInstrument`

```sml
val prettyInstrument : int -> unit -> Instrument.t -> Compiler.pretty
```

`prettyInstrument depth args inst` formats [`Instrument.t`](../sig/INSTRUMENT.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyscenariocube"></a>`prettyScenarioCube`

```sml
val prettyScenarioCube : int -> unit -> MonteCarlo.scenario_cube -> Compiler.pretty
```

`prettyScenarioCube depth args cube` formats [`MonteCarlo.scenario_cube`](../sig/MONTE_CARLO.md#type-scenario_cube) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` re-installs all [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for `lib/finance`.

---

<sub>Generated by runedoc from lib/finance/finance\_repl\_sig.sml; do not edit.</sub>
