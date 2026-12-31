# signature SAT_MAX

[Propositional SAT, Pseudo-Boolean, and MaxSAT](../README.md) &rsaquo; Logic and solvers &rsaquo; **SAT_MAX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/logic/sat/sat\_max\_sig.sml](../../../../lib/logic/sat/sat_max_sig.sml) |

## Synopsis

```sml
signature SAT_MAX
structure SatMax :> SAT_MAX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SatMax`](../str/SatMax.md) | Core-guided Weighted Partial MaxSAT solver with exact `IntInf.int` weights. | [lib/logic/sat/sat\_max.sml](../../../../lib/logic/sat/sat_max.sml) |

Core-guided Weighted Partial MaxSAT solver with exact [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) weights.

Implements OLL, Fu-Malik, and model-guided linear descent over [`SatCore`](../str/SatCore.md)
with weight stratification, core minimization, and bounded WCNF codecs.

**Equivalents** Google OR-Tools v10.0 `ortools/sat/optimization.h`,
`ortools/sat/max_hs.h`; RC2 / Open-WBO / MaxHS.

## Interface

<pre>
signature SAT_MAX =
sig
  type <a href="#type-lit">lit</a> = SatCore.lit
  type <a href="#type-clause">clause</a> = SatCore.clause
  datatype <a href="#type-method">method</a> =
      <a href="#con-oll">Oll</a>
    | <a href="#con-fumalik">FuMalik</a>
    | <a href="#con-lineardown">LinearDown</a>
  type <a href="#type-soft_clause">soft_clause</a> = {
    <a href="#fld-soft_clause.weight">weight</a> : IntInf.int,
    <a href="#fld-soft_clause.clause">clause</a> : clause
  }
  type <a href="#type-wcnf">wcnf</a> = {
    <a href="#fld-wcnf.numvars">numVars</a> : int,
    <a href="#fld-wcnf.hard">hard</a> : clause vector,
    <a href="#fld-wcnf.soft">soft</a> : soft_clause vector
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.method">method</a> : method,
    <a href="#fld-options.stratify">stratify</a> : bool,
    <a href="#fld-options.minimizecores">minimizeCores</a> : bool,
    <a href="#fld-options.satoptions">satOptions</a> : SatCore.options
  }
  datatype <a href="#type-result">result</a> =
      <a href="#con-optimal">Optimal</a> of {
        <a href="#fld-optimal.model">model</a> : SatCore.model,
        <a href="#fld-optimal.cost">cost</a> : IntInf.int,
        <a href="#fld-optimal.coresfound">coresFound</a> : int,
        <a href="#fld-optimal.satcalls">satCalls</a> : int
      }
    | <a href="#con-feasible">Feasible</a> of {
        <a href="#fld-feasible.model">model</a> : SatCore.model,
        <a href="#fld-feasible.cost">cost</a> : IntInf.int,
        <a href="#fld-feasible.lowerbound">lowerBound</a> : IntInf.int,
        <a href="#fld-feasible.coresfound">coresFound</a> : int,
        <a href="#fld-feasible.satcalls">satCalls</a> : int
      }
    | <a href="#con-unsat">Unsat</a> of {
        <a href="#fld-unsat.satcalls">satCalls</a> : int
      }
    | <a href="#con-unknown">Unknown</a> of {
        <a href="#fld-unknown.reason">reason</a> : string,
        <a href="#fld-unknown.lowerbound">lowerBound</a> : IntInf.int,
        <a href="#fld-unknown.coresfound">coresFound</a> : int,
        <a href="#fld-unknown.satcalls">satCalls</a> : int
      }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-solve">solve</a> : options -&gt; wcnf -&gt; result
  val <a href="#val-evaluatecost">evaluateCost</a> : wcnf * SatCore.model -&gt; IntInf.int option
  val <a href="#val-parsewcnf">parseWcnf</a> : SatCore.limits -&gt; string -&gt; wcnf
  val <a href="#val-formatwcnf">formatWcnf</a> : wcnf -&gt; string
end
</pre>

### <a name="type-lit"></a>`lit`

```sml
type lit = SatCore.lit
```

Signed 1-based Boolean literal shared with [`SatCore.lit`](../sig/SAT_CORE.md#type-lit).

### <a name="type-clause"></a>`clause`

```sml
type clause = SatCore.clause
```

Propositional clause shared with [`SatCore.clause`](../sig/SAT_CORE.md#type-clause).

### <a name="type-method"></a>`method`

```sml
datatype method =
    Oll
  | FuMalik
  | LinearDown
```

Core-guided MaxSAT algorithm selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-oll"></a>`Oll` |  | OLL core-guided relaxation with cardinality totalizers (default). |
| <a name="con-fumalik"></a>`FuMalik` |  | Classic Fu-Malik / MSU1 core-guided weight stratification. |
| <a name="con-lineardown"></a>`LinearDown` |  | Model-guided linear upper-bound descent via PB objective bounds. |

### <a name="type-soft_clause"></a>`soft_clause`

```sml
type soft_clause = {
  weight : IntInf.int,
  clause : clause
}
```

Weighted soft clause whose falsification incurs exact positive penalty `weight`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-soft_clause.weight"></a>`weight` | `IntInf.int` | Strictly positive violation penalty (`> 0`). |
| <a name="fld-soft_clause.clause"></a>`clause` | `clause` | Soft disjunction to satisfy if possible. |

### <a name="type-wcnf"></a>`wcnf`

```sml
type wcnf = {
  numVars : int,
  hard : clause vector,
  soft : soft_clause vector
}
```

Weighted Partial MaxSAT instance combining mandatory hard clauses and weighted soft clauses.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wcnf.numvars"></a>`numVars` | `int` | Total Boolean variables `1..numVars`. |
| <a name="fld-wcnf.hard"></a>`hard` | `clause vector` | Mandatory hard clauses that must all be satisfied. |
| <a name="fld-wcnf.soft"></a>`soft` | `soft_clause vector` | Weighted soft clauses minimizing total falsified weight. |

### <a name="type-options"></a>`options`

```sml
type options = {
  method : method,
  stratify : bool,
  minimizeCores : bool,
  satOptions : SatCore.options
}
```

Configuration options for MaxSAT optimization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.method"></a>`method` | `method` | Core-guided or linear optimization strategy. |
| <a name="fld-options.stratify"></a>`stratify` | `bool` | Stratify soft clauses by descending weight order. |
| <a name="fld-options.minimizecores"></a>`minimizeCores` | `bool` | Shrink extracted UNSAT cores before relaxing. |
| <a name="fld-options.satoptions"></a>`satOptions` | `SatCore.options` | Underlying CDCL solver options and limits. |

### <a name="type-result"></a>`result`

```sml
datatype result =
    Optimal of {
      model : SatCore.model,
      cost : IntInf.int,
      coresFound : int,
      satCalls : int
    }
  | Feasible of {
      model : SatCore.model,
      cost : IntInf.int,
      lowerBound : IntInf.int,
      coresFound : int,
      satCalls : int
    }
  | Unsat of {
      satCalls : int
    }
  | Unknown of {
      reason : string,
      lowerBound : IntInf.int,
      coresFound : int,
      satCalls : int
    }
```

Weighted Partial MaxSAT termination result.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-optimal"></a>`Optimal` | `{ model : SatCore.model, cost : IntInf.int, coresFound : int, satCalls : int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-optimal.model"></a>`model` | `SatCore.model` | Optimal Boolean assignment satisfying all hard clauses. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-optimal.cost"></a>`cost` | `IntInf.int` | Exact minimum sum of falsified soft-clause weights. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-optimal.coresfound"></a>`coresFound` | `int` | Number of UNSAT cores extracted during search. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-optimal.satcalls"></a>`satCalls` | `int` | Number of incremental CDCL solver invocations. |
| <a name="con-feasible"></a>`Feasible` | `{ model : SatCore.model, cost : IntInf.int, lowerBound : IntInf.int, coresFound : int, satCalls : int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feasible.model"></a>`model` | `SatCore.model` | Best incumbent assignment found before limit. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feasible.cost"></a>`cost` | `IntInf.int` | Upper bound (incumbent falsified soft weight). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feasible.lowerbound"></a>`lowerBound` | `IntInf.int` | Proven dual lower bound from disjoint/stratified cores. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feasible.coresfound"></a>`coresFound` | `int` | Number of UNSAT cores extracted. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feasible.satcalls"></a>`satCalls` | `int` | Number of incremental CDCL invocations. |
| <a name="con-unsat"></a>`Unsat` | `{ satCalls : int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unsat.satcalls"></a>`satCalls` | `int` | Hard clauses alone are unsatisfiable. |
| <a name="con-unknown"></a>`Unknown` | `{ reason : string, lowerBound : IntInf.int, coresFound : int, satCalls : int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unknown.reason"></a>`reason` | `string` | Resource limit reached before finding any feasible model. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unknown.lowerbound"></a>`lowerBound` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unknown.coresfound"></a>`coresFound` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unknown.satcalls"></a>`satCalls` | `int` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default MaxSAT options ([`Oll`](#con-oll), stratification and core minimization enabled).

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> wcnf -> result
```

`solve opts inst` solves Weighted Partial MaxSAT instance `inst` under `opts`.

**Equivalents** OR-Tools `MinimizeCoreWithPropagation` / `MaxHs`; RC2.

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) (`InvalidLiteral`, `InvalidFormula`, `InvalidConfig`, or `LimitExceeded`).

### <a name="val-evaluatecost"></a>`evaluateCost`

```sml
val evaluateCost : wcnf * SatCore.model -> IntInf.int option
```

`evaluateCost (inst, m)` returns `SOME cost` if `m` satisfies all hard clauses of `inst`, else `NONE`.

### <a name="val-parsewcnf"></a>`parseWcnf`

```sml
val parseWcnf : SatCore.limits -> string -> wcnf
```

`parseWcnf lim text` parses legacy or post-2022 DIMACS WCNF text bounded by `lim`.

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) (`CodecError`, `InvalidLiteral`, or `LimitExceeded`).

### <a name="val-formatwcnf"></a>`formatWcnf`

```sml
val formatWcnf : wcnf -> string
```

`formatWcnf inst` formats `inst` in canonical post-2022 WCNF text syntax.

## See also

[`SAT_ERROR`](../sig/SAT_ERROR.md), [`SAT_CORE`](../sig/SAT_CORE.md), [`SAT_PB`](../sig/SAT_PB.md)

---

<sub>Generated by runedoc from lib/logic/sat/sat\_max\_sig.sml; do not edit.</sub>
