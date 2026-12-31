# signature CP_PRESOLVE

[Constraint Programming SAT Solver](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **CP_PRESOLVE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/math/cpsat/cp\_presolve\_sig.sml](../../../../../lib/math/cpsat/cp_presolve_sig.sml) |

## Synopsis

```sml
signature CP_PRESOLVE
structure CpPresolve :> CP_PRESOLVE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CpPresolve`](../str/CpPresolve.md) | CP-SAT presolve, probing, nauty symmetry breaking, and exact postsolve. | [lib/math/cpsat/cp\_presolve.sml](../../../../../lib/math/cpsat/cp_presolve.sml) |

CP-SAT presolve, probing, nauty symmetry breaking, and exact postsolve.

Performs fixed-variable substitution, exact domain tightening, affine
equivalence collapsing via AffineRelation, 2-SAT implication SCC
collapsing, dominated and unused variable elimination, root probing and
bound shaving, GraphIso.canonicalNauty symmetry and orbitope breaking,
and immutable [`postsolve`](#val-postsolve) solution reconstruction.

**Equivalents** Google OR-Tools v10.0 `ortools/sat/cp_model_presolve.h`,
`cp_model_postsolve.h`, `cp_model_symmetries.h`, `probing.h`.

## Interface

<pre>
signature CP_PRESOLVE =
sig
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.enableaffine">enableAffine</a> : bool,
    <a href="#fld-options.enabletwosat">enableTwoSat</a> : bool,
    <a href="#fld-options.enabledomination">enableDomination</a> : bool,
    <a href="#fld-options.enableprobing">enableProbing</a> : bool,
    <a href="#fld-options.enablesymmetry">enableSymmetry</a> : bool,
    <a href="#fld-options.keepallsolutions">keepAllSolutions</a> : bool,
    <a href="#fld-options.maxpasses">maxPasses</a> : int,
    <a href="#fld-options.limits">limits</a> : CpSatLimits.t
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  type <a href="#type-postsolve_stack">postsolve_stack</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.passes">passes</a> : int,
    <a href="#fld-stats.fixedvars">fixedVars</a> : int,
    <a href="#fld-stats.substitutedvars">substitutedVars</a> : int,
    <a href="#fld-stats.eliminatedvars">eliminatedVars</a> : int,
    <a href="#fld-stats.removedconstraints">removedConstraints</a> : int,
    <a href="#fld-stats.probedtightenings">probedTightenings</a> : int,
    <a href="#fld-stats.symmetrygenerators">symmetryGenerators</a> : int,
    <a href="#fld-stats.symmetryorbitopes">symmetryOrbitopes</a> : int,
    <a href="#fld-stats.symmetryclausesadded">symmetryClausesAdded</a> : int
  }
  datatype <a href="#type-status">status</a> =
      <a href="#con-reduced">Reduced</a>
    | <a href="#con-trivialinfeasible">TrivialInfeasible</a> of string
  type <a href="#type-result">result</a> = {
    <a href="#fld-result.status">status</a> : status,
    <a href="#fld-result.model">model</a> : CpModel.t,
    <a href="#fld-result.postsolve">postsolve</a> : postsolve_stack,
    <a href="#fld-result.symmetry">symmetry</a> : CpModel.symmetry_info option,
    <a href="#fld-result.stats">stats</a> : stats
  }
  val <a href="#val-presolve">presolve</a> : options -&gt; CpModel.t -&gt; result
  val <a href="#val-postsolve">postsolve</a> : postsolve_stack * IntInf.int vector -&gt; IntInf.int vector
  val <a href="#val-detectsymmetry">detectSymmetry</a> : CpSatLimits.t -&gt; CpModel.t -&gt; CpModel.symmetry_info
end
</pre>

### <a name="type-options"></a>`options`

```sml
type options = {
  enableAffine : bool,
  enableTwoSat : bool,
  enableDomination : bool,
  enableProbing : bool,
  enableSymmetry : bool,
  keepAllSolutions : bool,
  maxPasses : int,
  limits : CpSatLimits.t
}
```

Configuration flags and budgets for the presolve pipeline.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.enableaffine"></a>`enableAffine` | `bool` | Enable exact affine variable substitution via AffineRelation. |
| <a name="fld-options.enabletwosat"></a>`enableTwoSat` | `bool` | Enable 2-SAT implication-graph SCC collapsing. |
| <a name="fld-options.enabledomination"></a>`enableDomination` | `bool` | Enable unused and monotone dominated variable elimination. |
| <a name="fld-options.enableprobing"></a>`enableProbing` | `bool` | Enable root literal probing and integer bound shaving. |
| <a name="fld-options.enablesymmetry"></a>`enableSymmetry` | `bool` | Enable GraphIso.canonicalNauty symmetry and orbitope breaking. |
| <a name="fld-options.keepallsolutions"></a>`keepAllSolutions` | `bool` | Preserve every feasible solution (disables domination and symmetry breaking). |
| <a name="fld-options.maxpasses"></a>`maxPasses` | `int` | Maximum fixpoint presolve iterations (`>= 0`). |
| <a name="fld-options.limits"></a>`limits` | `CpSatLimits.t` | Resource bounds enforced during presolve. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default presolve options enabling all solution-preserving reductions and symmetry breaking.

### <a name="type-postsolve_stack"></a>`postsolve_stack`

```sml
type postsolve_stack
```

Immutable reconstruction stack lifting presolved assignments to original model variables.

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  passes : int,
  fixedVars : int,
  substitutedVars : int,
  eliminatedVars : int,
  removedConstraints : int,
  probedTightenings : int,
  symmetryGenerators : int,
  symmetryOrbitopes : int,
  symmetryClausesAdded : int
}
```

Summary counters of reductions performed during presolve.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.passes"></a>`passes` | `int` | Fixpoint passes executed. |
| <a name="fld-stats.fixedvars"></a>`fixedVars` | `int` | Variables tightened to a singleton value. |
| <a name="fld-stats.substitutedvars"></a>`substitutedVars` | `int` | Variables eliminated by affine or 2-SAT substitution. |
| <a name="fld-stats.eliminatedvars"></a>`eliminatedVars` | `int` | Unused or dominated variables eliminated. |
| <a name="fld-stats.removedconstraints"></a>`removedConstraints` | `int` | Trivial, satisfied, or duplicate constraints removed. |
| <a name="fld-stats.probedtightenings"></a>`probedTightenings` | `int` | Domain tightenings proven by root probing or shaving. |
| <a name="fld-stats.symmetrygenerators"></a>`symmetryGenerators` | `int` | Verified variable automorphism generators detected. |
| <a name="fld-stats.symmetryorbitopes"></a>`symmetryOrbitopes` | `int` | Column-interchangeable 0-1 orbitopes detected. |
| <a name="fld-stats.symmetryclausesadded"></a>`symmetryClausesAdded` | `int` | Lex-leader symmetry-breaking constraints added. |

### <a name="type-status"></a>`status`

```sml
datatype status =
    Reduced
  | TrivialInfeasible of string
```

Outcome of running the presolve pipeline.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-reduced"></a>`Reduced` |  | Model was simplified into a possibly smaller equivalent model. |
| <a name="con-trivialinfeasible"></a>`TrivialInfeasible` | `string` | Presolve proved unsatisfiability with a diagnostic reason. |

### <a name="type-result"></a>`result`

```sml
type result = {
  status : status,
  model : CpModel.t,
  postsolve : postsolve_stack,
  symmetry : CpModel.symmetry_info option,
  stats : stats
}
```

Output bundle of [`presolve`](#val-presolve), carrying the reduced model and postsolve stack.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result.status"></a>`status` | `status` |  |
| <a name="fld-result.model"></a>`model` | `CpModel.t` |  |
| <a name="fld-result.postsolve"></a>`postsolve` | `postsolve_stack` |  |
| <a name="fld-result.symmetry"></a>`symmetry` | `CpModel.symmetry_info option` |  |
| <a name="fld-result.stats"></a>`stats` | `stats` |  |

### <a name="val-presolve"></a>`presolve`

```sml
val presolve : options -> CpModel.t -> result
```

`presolve opts model` simplifies `model` and returns the reduced model and exact [`postsolve_stack`](#type-postsolve_stack).

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) (`InvalidModel`, `InvalidConfig`, or `LimitExceeded`).

### <a name="val-postsolve"></a>`postsolve`

```sml
val postsolve : postsolve_stack * IntInf.int vector -> IntInf.int vector
```

`postsolve (stack, presolvedSol)` reconstructs an original-model assignment from `presolvedSol`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) (`InvalidModel`) if `presolvedSol` length mismatches `stack`.

### <a name="val-detectsymmetry"></a>`detectSymmetry`

```sml
val detectSymmetry : CpSatLimits.t -> CpModel.t -> CpModel.symmetry_info
```

`detectSymmetry lim model` extracts verified automorphisms and orbitopes via GraphIso.canonicalNauty.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) (`LimitExceeded`) if `lim` is invalid.

## See also

[`CP_MODEL`](../sig/CP_MODEL.md), [`CP_MODEL_CHECKER`](../sig/CP_MODEL_CHECKER.md), [`CP_SOLVER`](../sig/CP_SOLVER.md), [`CPSAT_LIMITS`](../sig/CPSAT_LIMITS.md)

---

<sub>Generated by runedoc from lib/math/cpsat/cp\_presolve\_sig.sml; do not edit.</sub>
