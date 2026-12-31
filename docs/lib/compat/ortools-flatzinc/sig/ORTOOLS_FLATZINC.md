# signature ORTOOLS_FLATZINC

[Google OR-Tools FlatZinc Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ORTOOLS_FLATZINC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/flatzinc/ortools\_flatzinc\_sig.sml](../../../../../lib/compat/ortools/flatzinc/ortools_flatzinc_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_FLATZINC
structure OrToolsFlatZinc :> ORTOOLS_FLATZINC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsFlatZinc`](../str/OrToolsFlatZinc.md) | Shallow vendor-isolated Google OR-Tools v10.0 FlatZinc 2.0 facade. | [lib/compat/ortools/flatzinc/ortools\_flatzinc.sml](../../../../../lib/compat/ortools/flatzinc/ortools_flatzinc.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 FlatZinc 2.0 facade.

Delegates FlatZinc 2.0 string and file parsing, mznlib predicate flattening,
CP-SAT solving, AST solution verification, and MiniZinc formatting 100% to
[`FlatZinc`](../../../math/cpsat/str/FlatZinc.md) and [`CpSatIo`](../../../math/cpsat-io/str/CpSatIo.md).

**Equivalents** Google OR-Tools v10.0 `ortools/flatzinc` (`ParseFlatzincString`,
`ParseFlatzincFile`, `SolveFzWithCpModelProto`, `CheckSolution`).

## Interface

<pre>
signature ORTOOLS_FLATZINC =
sig
  type <a href="#type-model">model</a> = FlatZinc.model
  type <a href="#type-solution">solution</a> = FlatZinc.solution
  datatype <a href="#type-sol_val">sol_val</a> = datatype FlatZinc.sol_val
  type <a href="#type-options">options</a> = CpSolver.options
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-parse">parse</a> : CpSatLimits.t -&gt; string -&gt; model
  val <a href="#val-parsefile">parseFile</a> : CpSatLimits.t -&gt; string -&gt; model
  val <a href="#val-solve">solve</a> : options -&gt; model -&gt; solution
  val <a href="#val-solvestring">solveString</a> : options -&gt; string -&gt; solution
  val <a href="#val-solvefile">solveFile</a> : options -&gt; string -&gt; solution
  val <a href="#val-checksolution">checkSolution</a> : model * (string * sol_val) list -&gt; string option
  val <a href="#val-formatsolution">formatSolution</a> : model * solution -&gt; string
end
</pre>

### <a name="type-model"></a>`model`

```sml
type model = FlatZinc.model
```

Parsed FlatZinc 2.0 AST model aliasing [`FlatZinc.model`](../../../math/cpsat/sig/FLATZINC.md#type-model).

### <a name="type-solution"></a>`solution`

```sml
type solution = FlatZinc.solution
```

FlatZinc solve result aliasing [`FlatZinc.solution`](../../../math/cpsat/sig/FLATZINC.md#type-solution).

### <a name="type-sol_val"></a>`sol_val`

```sml
datatype sol_val = datatype FlatZinc.sol_val
```

Assigned scalar or set value replicated from [`FlatZinc.sol_val`](../../../math/cpsat/sig/FLATZINC.md#type-sol_val).

### <a name="type-options"></a>`options`

```sml
type options = CpSolver.options
```

CP-SAT solver configuration options aliasing [`CpSolver.options`](../../../math/cpsat/sig/CP_SOLVER.md#type-options).

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default solver options ([`CpSolver.defaultOptions`](../../../math/cpsat/sig/CP_SOLVER.md#val-defaultoptions)).

### <a name="val-parse"></a>`parse`

```sml
val parse : CpSatLimits.t -> string -> model
```

`parse lim text` parses FlatZinc 2.0 source string `text` enforcing `lim`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) (`CodecError` or `LimitExceeded`) on syntax errors or exceeded limits.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : CpSatLimits.t -> string -> model
```

`parseFile lim path` reads and parses a plain or `.gz` FlatZinc 2.0 file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) on syntax, gzip, or resource limit failures.

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> model -> solution
```

`solve opts model` flattens and solves `model` under `opts` via [`FlatZinc.solve`](../../../math/cpsat/sig/FLATZINC.md#val-solve).

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) on flattening, option, or limit failures.

### <a name="val-solvestring"></a>`solveString`

```sml
val solveString : options -> string -> solution
```

`solveString opts text` parses and solves FlatZinc 2.0 string `text` under `opts`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) on parse, flattening, option, or limit failures.

### <a name="val-solvefile"></a>`solveFile`

```sml
val solveFile : options -> string -> solution
```

`solveFile opts path` reads, parses, and solves a plain or `.gz` FlatZinc 2.0 file under `opts`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) on parse, gzip, flattening, option, or limit failures.

### <a name="val-checksolution"></a>`checkSolution`

```sml
val checkSolution : model * (string * sol_val) list -> string option
```

`checkSolution (model, values)` independently verifies `values` against `model`'s AST.

### <a name="val-formatsolution"></a>`formatSolution`

```sml
val formatSolution : model * solution -> string
```

`formatSolution (model, sol)` formats `sol` in standard MiniZinc output syntax.

## See also

`FLATZINC`, `CPSAT_IO`, `CP_SOLVER`

---

<sub>Generated by runedoc from lib/compat/ortools/flatzinc/ortools\_flatzinc\_sig.sml; do not edit.</sub>
