# signature FINANCE_PRETTY

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **FINANCE_PRETTY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/finance/finance\_pretty\_sig.sml](../../../../lib/finance/finance_pretty_sig.sml) |

## Synopsis

```sml
signature FINANCE_PRETTY
structure FinancePretty :> FINANCE_PRETTY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FinancePretty`](../str/FinancePretty.md) | Pretty-printing documents and summaries for monetary values, term structures, volatility surfaces, market environments, contracts, instruments, and Monte Carlo scenario cubes in `lib/finance`. | [lib/finance/finance\_pretty.sml](../../../../lib/finance/finance_pretty.sml) |

Pretty-printing documents and summaries for monetary values, term structures,
volatility surfaces, market environments, contracts, instruments, and Monte Carlo
scenario cubes in `lib/finance`.

**Equivalents** `QuantLib` stream formatters; `OpenGamma Strata` value printers.

## Interface

<pre>
signature FINANCE_PRETTY =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.precision">precision</a> : int,
    <a href="#fld-print_options.maxrows">maxRows</a> : int,
    <a href="#fld-print_options.maxwidth">maxWidth</a> : int,
    <a href="#fld-print_options.showdetails">showDetails</a> : bool,
    <a href="#fld-print_options.ascii">ascii</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-doccurrency">docCurrency</a> : print_options -&gt; Money.currency -&gt; unit Pretty.doc
  val <a href="#val-docamount">docAmount</a> : print_options -&gt; Money.amount -&gt; unit Pretty.doc
  val <a href="#val-docbag">docBag</a> : print_options -&gt; Money.bag -&gt; unit Pretty.doc
  val <a href="#val-docyieldcurve">docYieldCurve</a> : print_options -&gt; YieldCurve.t -&gt; unit Pretty.doc
  val <a href="#val-doccreditcurve">docCreditCurve</a> : print_options -&gt; CreditCurve.t -&gt; unit Pretty.doc
  val <a href="#val-docvolsurface">docVolSurface</a> : print_options -&gt; VolSurface.t -&gt; unit Pretty.doc
  val <a href="#val-docmarket">docMarket</a> : print_options -&gt; Market.t -&gt; unit Pretty.doc
  val <a href="#val-doclegalbook">docLegalBook</a> : print_options -&gt; Legal.book -&gt; unit Pretty.doc
  val <a href="#val-doccontract">docContract</a> : print_options -&gt; Contract.t -&gt; unit Pretty.doc
  val <a href="#val-docinstrument">docInstrument</a> : print_options -&gt; Instrument.t -&gt; unit Pretty.doc
  val <a href="#val-docscenariocube">docScenarioCube</a> : print_options -&gt; MonteCarlo.scenario_cube -&gt; unit Pretty.doc
  val <a href="#val-render">render</a> : int -&gt; unit Pretty.doc -&gt; string
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  precision : int,
  maxRows : int,
  maxWidth : int,
  showDetails : bool,
  ascii : bool
}
```

Formatting options controlling numeric precision, row truncation, width, and ASCII vs Unicode separators.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.precision"></a>`precision` | `int` |  |
| <a name="fld-print_options.maxrows"></a>`maxRows` | `int` |  |
| <a name="fld-print_options.maxwidth"></a>`maxWidth` | `int` |  |
| <a name="fld-print_options.showdetails"></a>`showDetails` | `bool` |  |
| <a name="fld-print_options.ascii"></a>`ascii` | `bool` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default print options (`precision = 4`, `maxRows = 12`, `maxWidth = 80`, `showDetails = true`, `ascii = false`).

### <a name="val-doccurrency"></a>`docCurrency`

```sml
val docCurrency : print_options -> Money.currency -> unit Pretty.doc
```

`docCurrency opts c` formats ISO 4217 currency `c` as a `unit Pretty.doc`.

**Example** `render 80 (docCurrency defaultOptions Money.usd) = "USD"`

### <a name="val-docamount"></a>`docAmount`

```sml
val docAmount : print_options -> Money.amount -> unit Pretty.doc
```

`docAmount opts a` formats currency-tagged monetary amount `a` as a `unit Pretty.doc`.

### <a name="val-docbag"></a>`docBag`

```sml
val docBag : print_options -> Money.bag -> unit Pretty.doc
```

`docBag opts b` formats multi-currency cash bag `b` as a `unit Pretty.doc`.

### <a name="val-docyieldcurve"></a>`docYieldCurve`

```sml
val docYieldCurve : print_options -> YieldCurve.t -> unit Pretty.doc
```

`docYieldCurve opts yc` formats yield term structure `yc` summary and pillar preview as a `unit Pretty.doc`.

### <a name="val-doccreditcurve"></a>`docCreditCurve`

```sml
val docCreditCurve : print_options -> CreditCurve.t -> unit Pretty.doc
```

`docCreditCurve opts cc` formats credit survival curve `cc` summary and hazard knots as a `unit Pretty.doc`.

### <a name="val-docvolsurface"></a>`docVolSurface`

```sml
val docVolSurface : print_options -> VolSurface.t -> unit Pretty.doc
```

`docVolSurface opts vs` formats implied volatility surface `vs` summary as a `unit Pretty.doc`.

### <a name="val-docmarket"></a>`docMarket`

```sml
val docMarket : print_options -> Market.t -> unit Pretty.doc
```

`docMarket opts m` formats point-in-time market snapshot `m` summary as a `unit Pretty.doc`.

### <a name="val-doclegalbook"></a>`docLegalBook`

```sml
val docLegalBook : print_options -> Legal.book -> unit Pretty.doc
```

`docLegalBook opts b` formats legal agreement repository `b` as a `unit Pretty.doc`.

### <a name="val-doccontract"></a>`docContract`

```sml
val docContract : print_options -> Contract.t -> unit Pretty.doc
```

`docContract opts c` formats contract combinator `c` depth, node count, currencies, and horizon as a `unit Pretty.doc`.

### <a name="val-docinstrument"></a>`docInstrument`

```sml
val docInstrument : print_options -> Instrument.t -> unit Pretty.doc
```

`docInstrument opts inst` formats financial instrument `inst` summary as a `unit Pretty.doc`.

### <a name="val-docscenariocube"></a>`docScenarioCube`

```sml
val docScenarioCube : print_options -> MonteCarlo.scenario_cube -> unit Pretty.doc
```

`docScenarioCube opts cube` formats simulated Monte Carlo `scenario_cube` dimensions as a `unit Pretty.doc`.

### <a name="val-render"></a>`render`

```sml
val render : int -> unit Pretty.doc -> string
```

`render width doc` renders `doc` to a string wrapped at `width` columns (minimum 20).

**Example** `render 80 (Pretty.text "finance") = "finance"`

---

<sub>Generated by runedoc from lib/finance/finance\_pretty\_sig.sml; do not edit.</sub>
