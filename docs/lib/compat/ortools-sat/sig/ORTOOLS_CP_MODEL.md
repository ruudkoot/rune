# signature ORTOOLS_CP_MODEL

[Google OR-Tools CP-SAT and BOP Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ORTOOLS_CP_MODEL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 55 of 55 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/sat/ortools\_cp\_model\_sig.sml](../../../../../lib/compat/ortools/sat/ortools_cp_model_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_CP_MODEL
structure OrToolsCpModel :> ORTOOLS_CP_MODEL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsCpModel`](../str/OrToolsCpModel.md) | Shallow vendor-isolated Google OR-Tools v10.0 `CpModelBuilder` facade. | [lib/compat/ortools/sat/ortools\_cp\_model.sml](../../../../../lib/compat/ortools/sat/ortools_cp_model.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 `CpModelBuilder` facade.

Provides a pure immutable handle-passing CP-SAT model builder mirroring
Google OR-Tools `CpModelBuilder` (variables, intervals, linear/Boolean/
global/scheduling/routing/arithmetic constraints, objectives, hints,
assumptions, and [`onlyEnforceIf`](#val-onlyenforceif)) delegating 100% to [`CpModel`](../../../math/cpsat/str/CpModel.md).

**Equivalents** Google OR-Tools v10.0 `ortools/sat/cp_model.h`
(`CpModelBuilder`, `IntVar`, `BoolVar`, `IntervalVar`, `LinearExpr`).

## Contents

[Handle and Expression Types](#handle-and-expression-types) &middot;
[Linear Expression Helpers](#linear-expression-helpers) &middot;
[Model &amp; Variable Construction](#model--variable-construction) &middot;
[Constraint Builders](#constraint-builders) &middot;
[Objective, Strategy, Hint, Assumptions, Reification &amp; Conversions](#objective-strategy-hint-assumptions-reification--conversions)

## Interface

<pre>
signature ORTOOLS_CP_MODEL =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-int_var">int_var</a> = CpModel.var_id
  type <a href="#type-bool_var">bool_var</a> = CpModel.lit
  type <a href="#type-interval_var">interval_var</a> = CpModel.interval_id
  type <a href="#type-constraint_ref">constraint_ref</a> = int
  type <a href="#type-linear_expr">linear_expr</a> = CpModel.linear_expr
  val <a href="#val-constexpr">constExpr</a> : IntInf.int -&gt; linear_expr
  val <a href="#val-varexpr">varExpr</a> : int_var -&gt; linear_expr
  val <a href="#val-termexpr">termExpr</a> : IntInf.int * int_var -&gt; linear_expr
  val <a href="#val-affineexpr">affineExpr</a> : IntInf.int * int_var * IntInf.int -&gt; linear_expr
  val <a href="#val-linearexpr">linearExpr</a> : (IntInf.int * int_var) list * IntInf.int -&gt; linear_expr
  val <a href="#val-addexpr">addExpr</a> : linear_expr * linear_expr -&gt; linear_expr
  val <a href="#val-negexpr">negExpr</a> : linear_expr -&gt; linear_expr
  val <a href="#val-scaleexpr">scaleExpr</a> : IntInf.int * linear_expr -&gt; linear_expr
  val <a href="#val-notbool">notBool</a> : bool_var -&gt; bool_var
  val <a href="#val-newmodel">newModel</a> : unit -&gt; t
  val <a href="#val-withname">withName</a> : string * t -&gt; t
  val <a href="#val-newintvar">newIntVar</a> : {<a href="#fld-newintvar.name">name</a> : string, <a href="#fld-newintvar.lb">lb</a> : IntInf.int, <a href="#fld-newintvar.ub">ub</a> : IntInf.int} -&gt; t -&gt; int_var * t
  val <a href="#val-newintvarfromdomain">newIntVarFromDomain</a> : {<a href="#fld-newintvarfromdomain.name">name</a> : string, <a href="#fld-newintvarfromdomain.domain">domain</a> : FdDomain.t} -&gt; t -&gt; int_var * t
  val <a href="#val-newboolvar">newBoolVar</a> : string -&gt; t -&gt; bool_var * t
  val <a href="#val-newconstant">newConstant</a> : IntInf.int -&gt; t -&gt; int_var * t
  val <a href="#val-newintervalvar">newIntervalVar</a> : {
    <a href="#fld-newintervalvar.name">name</a> : string,
    <a href="#fld-newintervalvar.start">start</a> : linear_expr,
    <a href="#fld-newintervalvar.size">size</a> : linear_expr,
    <a href="#fld-newintervalvar.endexpr">endExpr</a> : linear_expr
  } -&gt; t -&gt; interval_var * t
  val <a href="#val-newoptionalintervalvar">newOptionalIntervalVar</a> : {
    <a href="#fld-newoptionalintervalvar.name">name</a> : string,
    <a href="#fld-newoptionalintervalvar.start">start</a> : linear_expr,
    <a href="#fld-newoptionalintervalvar.size">size</a> : linear_expr,
    <a href="#fld-newoptionalintervalvar.endexpr">endExpr</a> : linear_expr,
    <a href="#fld-newoptionalintervalvar.ispresent">isPresent</a> : bool_var
  } -&gt; t -&gt; interval_var * t
  val <a href="#val-addlinearconstraint">addLinearConstraint</a> : {<a href="#fld-addlinearconstraint.expr">expr</a> : linear_expr, <a href="#fld-addlinearconstraint.lb">lb</a> : IntInf.int, <a href="#fld-addlinearconstraint.ub">ub</a> : IntInf.int} -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addlinearconstraintindomain">addLinearConstraintInDomain</a> : {<a href="#fld-addlinearconstraintindomain.expr">expr</a> : linear_expr, <a href="#fld-addlinearconstraintindomain.domain">domain</a> : FdDomain.t} -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addboolor">addBoolOr</a> : bool_var list -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addbooland">addBoolAnd</a> : bool_var list -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addatmostone">addAtMostOne</a> : bool_var list -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addexactlyone">addExactlyOne</a> : bool_var list -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addboolxor">addBoolXor</a> : bool_var list -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addalldifferent">addAllDifferent</a> : linear_expr list -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addelement">addElement</a> : {<a href="#fld-addelement.index">index</a> : linear_expr, <a href="#fld-addelement.exprs">exprs</a> : linear_expr list, <a href="#fld-addelement.target">target</a> : linear_expr} -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addallowedassignments">addAllowedAssignments</a> : {<a href="#fld-addallowedassignments.exprs">exprs</a> : linear_expr list, <a href="#fld-addallowedassignments.tuples">tuples</a> : IntInf.int list list} -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addforbiddenassignments">addForbiddenAssignments</a> : {<a href="#fld-addforbiddenassignments.exprs">exprs</a> : linear_expr list, <a href="#fld-addforbiddenassignments.tuples">tuples</a> : IntInf.int list list} -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addautomaton">addAutomaton</a> : {
    <a href="#fld-addautomaton.exprs">exprs</a> : linear_expr list,
    <a href="#fld-addautomaton.startingstate">startingState</a> : IntInf.int,
    <a href="#fld-addautomaton.finalstates">finalStates</a> : IntInf.int list,
    <a href="#fld-addautomaton.transitions">transitions</a> : (IntInf.int * IntInf.int * IntInf.int) list
  } -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addinverse">addInverse</a> : {<a href="#fld-addinverse.direct">direct</a> : linear_expr list, <a href="#fld-addinverse.inverse">inverse</a> : linear_expr list} -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addcircuit">addCircuit</a> : (int * int * bool_var) list -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addmultiplecircuit">addMultipleCircuit</a> : {
    <a href="#fld-addmultiplecircuit.arcs">arcs</a> : (int * int * bool_var) list,
    <a href="#fld-addmultiplecircuit.dimensions">dimensions</a> : linear_expr list list
  } -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addnooverlap">addNoOverlap</a> : interval_var list -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addnooverlap2d">addNoOverlap2D</a> : (interval_var * interval_var) list -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addcumulative">addCumulative</a> : {
    <a href="#fld-addcumulative.intervals">intervals</a> : interval_var list,
    <a href="#fld-addcumulative.demands">demands</a> : linear_expr list,
    <a href="#fld-addcumulative.capacity">capacity</a> : linear_expr
  } -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addreservoirconstraint">addReservoirConstraint</a> : {
    <a href="#fld-addreservoirconstraint.times">times</a> : linear_expr list,
    <a href="#fld-addreservoirconstraint.levelchanges">levelChanges</a> : linear_expr list,
    <a href="#fld-addreservoirconstraint.activeliterals">activeLiterals</a> : bool_var list,
    <a href="#fld-addreservoirconstraint.minlevel">minLevel</a> : IntInf.int,
    <a href="#fld-addreservoirconstraint.maxlevel">maxLevel</a> : IntInf.int
  } -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addmultiplicationequality">addMultiplicationEquality</a> : {<a href="#fld-addmultiplicationequality.target">target</a> : linear_expr, <a href="#fld-addmultiplicationequality.exprs">exprs</a> : linear_expr list} -&gt; t -&gt; constraint_ref * t
  val <a href="#val-adddivisionequality">addDivisionEquality</a> : {
    <a href="#fld-adddivisionequality.target">target</a> : linear_expr,
    <a href="#fld-adddivisionequality.numerator">numerator</a> : linear_expr,
    <a href="#fld-adddivisionequality.denominator">denominator</a> : linear_expr
  } -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addmoduloequality">addModuloEquality</a> : {
    <a href="#fld-addmoduloequality.target">target</a> : linear_expr,
    <a href="#fld-addmoduloequality.dividend">dividend</a> : linear_expr,
    <a href="#fld-addmoduloequality.modulus">modulus</a> : linear_expr
  } -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addmaxequality">addMaxEquality</a> : {<a href="#fld-addmaxequality.target">target</a> : linear_expr, <a href="#fld-addmaxequality.exprs">exprs</a> : linear_expr list} -&gt; t -&gt; constraint_ref * t
  val <a href="#val-addminequality">addMinEquality</a> : {<a href="#fld-addminequality.target">target</a> : linear_expr, <a href="#fld-addminequality.exprs">exprs</a> : linear_expr list} -&gt; t -&gt; constraint_ref * t
  val <a href="#val-minimize">minimize</a> : linear_expr -&gt; t -&gt; t
  val <a href="#val-maximize">maximize</a> : linear_expr -&gt; t -&gt; t
  val <a href="#val-adddecisionstrategy">addDecisionStrategy</a> : {
    <a href="#fld-adddecisionstrategy.variables">variables</a> : int_var list,
    <a href="#fld-adddecisionstrategy.varselection">varSelection</a> : CpModel.var_selection,
    <a href="#fld-adddecisionstrategy.domainreduction">domainReduction</a> : CpModel.domain_reduction
  } -&gt; t -&gt; t
  val <a href="#val-addhint">addHint</a> : (int_var * IntInf.int) -&gt; t -&gt; t
  val <a href="#val-addassumptions">addAssumptions</a> : bool_var list -&gt; t -&gt; t
  val <a href="#val-onlyenforceif">onlyEnforceIf</a> : (constraint_ref * bool_var list) -&gt; t -&gt; t
  val <a href="#val-tocpmodel">toCpModel</a> : t -&gt; CpModel.t
  val <a href="#val-fromcpmodel">fromCpModel</a> : CpModel.t -&gt; t
end
</pre>

## Handle and Expression Types

### <a name="type-t"></a>`t`

```sml
type t
```

Pure immutable OR-Tools CP-SAT model builder handle.

### <a name="type-int_var"></a>`int_var`

```sml
type int_var = CpModel.var_id
```

Integer variable reference aliasing [`CpModel.var_id`](../../../math/cpsat/sig/CP_MODEL.md#type-var_id).

### <a name="type-bool_var"></a>`bool_var`

```sml
type bool_var = CpModel.lit
```

Boolean literal reference aliasing [`CpModel.lit`](../../../math/cpsat/sig/CP_MODEL.md#type-lit).

### <a name="type-interval_var"></a>`interval_var`

```sml
type interval_var = CpModel.interval_id
```

Scheduling interval handle aliasing [`CpModel.interval_id`](../../../math/cpsat/sig/CP_MODEL.md#type-interval_id).

### <a name="type-constraint_ref"></a>`constraint_ref`

```sml
type constraint_ref = int
```

0-based constraint reference handle used with [`onlyEnforceIf`](#val-onlyenforceif).

### <a name="type-linear_expr"></a>`linear_expr`

```sml
type linear_expr = CpModel.linear_expr
```

Exact arbitrary-precision linear expression aliasing [`CpModel.linear_expr`](../../../math/cpsat/sig/CP_MODEL.md#type-linear_expr).

## Linear Expression Helpers

### <a name="val-constexpr"></a>`constExpr`

```sml
val constExpr : IntInf.int -> linear_expr
```

`constExpr c` builds the constant linear expression `c`.

### <a name="val-varexpr"></a>`varExpr`

```sml
val varExpr : int_var -> linear_expr
```

`varExpr v` builds the unit linear expression `1 * v`.

### <a name="val-termexpr"></a>`termExpr`

```sml
val termExpr : IntInf.int * int_var -> linear_expr
```

`termExpr (c, v)` builds the single-term linear expression `c * v`.

### <a name="val-affineexpr"></a>`affineExpr`

```sml
val affineExpr : IntInf.int * int_var * IntInf.int -> linear_expr
```

`affineExpr (c, v, off)` builds the affine expression `c * v + off`.

### <a name="val-linearexpr"></a>`linearExpr`

```sml
val linearExpr : (IntInf.int * int_var) list * IntInf.int -> linear_expr
```

`linearExpr (terms, off)` builds `sum c_i * v_i + off`.

### <a name="val-addexpr"></a>`addExpr`

```sml
val addExpr : linear_expr * linear_expr -> linear_expr
```

`addExpr (e1, e2)` returns the linear sum `e1 + e2`.

### <a name="val-negexpr"></a>`negExpr`

```sml
val negExpr : linear_expr -> linear_expr
```

`negExpr e` negates every term and offset of `e`.

### <a name="val-scaleexpr"></a>`scaleExpr`

```sml
val scaleExpr : IntInf.int * linear_expr -> linear_expr
```

`scaleExpr (k, e)` multiplies `e` by exact integer scalar `k`.

### <a name="val-notbool"></a>`notBool`

```sml
val notBool : bool_var -> bool_var
```

`notBool b` returns the negated Boolean literal of `b`.

## Model &amp; Variable Construction

### <a name="val-newmodel"></a>`newModel`

```sml
val newModel : unit -> t
```

`newModel ()` creates an empty immutable OR-Tools CP-SAT model builder.

### <a name="val-withname"></a>`withName`

```sml
val withName : string * t -> t
```

`withName (name, m)` returns a copy of `m` with model name `name`.

### <a name="val-newintvar"></a>`newIntVar`

```sml
val newIntVar : {name : string, lb : IntInf.int, ub : IntInf.int} -> t -> int_var * t
```

`newIntVar {name, lb, ub} m` adds an integer variable over `[lb, ub]` and returns `(v, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if variable limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newintvar.name"></a>`name` | `string` |  |
| <a name="fld-newintvar.lb"></a>`lb` | `IntInf.int` |  |
| <a name="fld-newintvar.ub"></a>`ub` | `IntInf.int` |  |

### <a name="val-newintvarfromdomain"></a>`newIntVarFromDomain`

```sml
val newIntVarFromDomain : {name : string, domain : FdDomain.t} -> t -> int_var * t
```

`newIntVarFromDomain {name, domain} m` adds an integer variable with `domain` and returns `(v, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if variable or domain limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newintvarfromdomain.name"></a>`name` | `string` |  |
| <a name="fld-newintvarfromdomain.domain"></a>`domain` | `FdDomain.t` |  |

### <a name="val-newboolvar"></a>`newBoolVar`

```sml
val newBoolVar : string -> t -> bool_var * t
```

`newBoolVar name m` adds a Boolean variable `[0, 1]` named `name` and returns `(b, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if variable limits are exceeded.

### <a name="val-newconstant"></a>`newConstant`

```sml
val newConstant : IntInf.int -> t -> int_var * t
```

`newConstant c m` adds a fixed constant variable `{c}` and returns `(v, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if variable limits are exceeded.

### <a name="val-newintervalvar"></a>`newIntervalVar`

```sml
val newIntervalVar : {
  name : string,
  start : linear_expr,
  size : linear_expr,
  endExpr : linear_expr
} -> t -> interval_var * t
```

`newIntervalVar spec m` adds a mandatory scheduling interval and returns `(iv, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newintervalvar.name"></a>`name` | `string` |  |
| <a name="fld-newintervalvar.start"></a>`start` | `linear_expr` |  |
| <a name="fld-newintervalvar.size"></a>`size` | `linear_expr` |  |
| <a name="fld-newintervalvar.endexpr"></a>`endExpr` | `linear_expr` |  |

### <a name="val-newoptionalintervalvar"></a>`newOptionalIntervalVar`

```sml
val newOptionalIntervalVar : {
  name : string,
  start : linear_expr,
  size : linear_expr,
  endExpr : linear_expr,
  isPresent : bool_var
} -> t -> interval_var * t
```

`newOptionalIntervalVar spec m` adds an optional interval gated by `isPresent` and returns `(iv, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newoptionalintervalvar.name"></a>`name` | `string` |  |
| <a name="fld-newoptionalintervalvar.start"></a>`start` | `linear_expr` |  |
| <a name="fld-newoptionalintervalvar.size"></a>`size` | `linear_expr` |  |
| <a name="fld-newoptionalintervalvar.endexpr"></a>`endExpr` | `linear_expr` |  |
| <a name="fld-newoptionalintervalvar.ispresent"></a>`isPresent` | `bool_var` |  |

## Constraint Builders

### <a name="val-addlinearconstraint"></a>`addLinearConstraint`

```sml
val addLinearConstraint : {expr : linear_expr, lb : IntInf.int, ub : IntInf.int} -> t -> constraint_ref * t
```

`addLinearConstraint {expr, lb, ub} m` posts `lb <= expr <= ub` and returns `(cid, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addlinearconstraint.expr"></a>`expr` | `linear_expr` |  |
| <a name="fld-addlinearconstraint.lb"></a>`lb` | `IntInf.int` |  |
| <a name="fld-addlinearconstraint.ub"></a>`ub` | `IntInf.int` |  |

### <a name="val-addlinearconstraintindomain"></a>`addLinearConstraintInDomain`

```sml
val addLinearConstraintInDomain : {expr : linear_expr, domain : FdDomain.t} -> t -> constraint_ref * t
```

`addLinearConstraintInDomain {expr, domain} m` posts `expr in domain` and returns `(cid, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addlinearconstraintindomain.expr"></a>`expr` | `linear_expr` |  |
| <a name="fld-addlinearconstraintindomain.domain"></a>`domain` | `FdDomain.t` |  |

### <a name="val-addboolor"></a>`addBoolOr`

```sml
val addBoolOr : bool_var list -> t -> constraint_ref * t
```

`addBoolOr lits m` posts a Boolean disjunction over `lits` and returns `(cid, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

### <a name="val-addbooland"></a>`addBoolAnd`

```sml
val addBoolAnd : bool_var list -> t -> constraint_ref * t
```

`addBoolAnd lits m` posts a Boolean conjunction over `lits` and returns `(cid, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

### <a name="val-addatmostone"></a>`addAtMostOne`

```sml
val addAtMostOne : bool_var list -> t -> constraint_ref * t
```

`addAtMostOne lits m` posts an at-most-one constraint over `lits` and returns `(cid, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

### <a name="val-addexactlyone"></a>`addExactlyOne`

```sml
val addExactlyOne : bool_var list -> t -> constraint_ref * t
```

`addExactlyOne lits m` posts an exactly-one constraint over `lits` and returns `(cid, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

### <a name="val-addboolxor"></a>`addBoolXor`

```sml
val addBoolXor : bool_var list -> t -> constraint_ref * t
```

`addBoolXor lits m` posts an odd-parity XOR constraint over `lits` and returns `(cid, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

### <a name="val-addalldifferent"></a>`addAllDifferent`

```sml
val addAllDifferent : linear_expr list -> t -> constraint_ref * t
```

`addAllDifferent exprs m` constrains all expressions in `exprs` to be pairwise distinct.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

### <a name="val-addelement"></a>`addElement`

```sml
val addElement : {index : linear_expr, exprs : linear_expr list, target : linear_expr} -> t -> constraint_ref * t
```

`addElement {index, exprs, target} m` posts `target = exprs[index]` (0-based) and returns `(cid, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addelement.index"></a>`index` | `linear_expr` |  |
| <a name="fld-addelement.exprs"></a>`exprs` | `linear_expr list` |  |
| <a name="fld-addelement.target"></a>`target` | `linear_expr` |  |

### <a name="val-addallowedassignments"></a>`addAllowedAssignments`

```sml
val addAllowedAssignments : {exprs : linear_expr list, tuples : IntInf.int list list} -> t -> constraint_ref * t
```

`addAllowedAssignments {exprs, tuples} m` posts a positive table constraint over `tuples`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) (`InvalidConstraint` or `LimitExceeded`) on ragged tuples or limit failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addallowedassignments.exprs"></a>`exprs` | `linear_expr list` |  |
| <a name="fld-addallowedassignments.tuples"></a>`tuples` | `IntInf.int list list` |  |

### <a name="val-addforbiddenassignments"></a>`addForbiddenAssignments`

```sml
val addForbiddenAssignments : {exprs : linear_expr list, tuples : IntInf.int list list} -> t -> constraint_ref * t
```

`addForbiddenAssignments {exprs, tuples} m` posts a negated table constraint forbidding `tuples`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) (`InvalidConstraint` or `LimitExceeded`) on ragged tuples or limit failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addforbiddenassignments.exprs"></a>`exprs` | `linear_expr list` |  |
| <a name="fld-addforbiddenassignments.tuples"></a>`tuples` | `IntInf.int list list` |  |

### <a name="val-addautomaton"></a>`addAutomaton`

```sml
val addAutomaton : {
  exprs : linear_expr list,
  startingState : IntInf.int,
  finalStates : IntInf.int list,
  transitions : (IntInf.int * IntInf.int * IntInf.int) list
} -> t -> constraint_ref * t
```

`addAutomaton spec m` posts a DFA acceptance constraint over `(tail, label, head)` transitions.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addautomaton.exprs"></a>`exprs` | `linear_expr list` |  |
| <a name="fld-addautomaton.startingstate"></a>`startingState` | `IntInf.int` |  |
| <a name="fld-addautomaton.finalstates"></a>`finalStates` | `IntInf.int list` |  |
| <a name="fld-addautomaton.transitions"></a>`transitions` | `(IntInf.int * IntInf.int * IntInf.int) list` |  |

### <a name="val-addinverse"></a>`addInverse`

```sml
val addInverse : {direct : linear_expr list, inverse : linear_expr list} -> t -> constraint_ref * t
```

`addInverse {direct, inverse} m` posts channeling bijection `direct[i] = j <=> inverse[j] = i`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addinverse.direct"></a>`direct` | `linear_expr list` |  |
| <a name="fld-addinverse.inverse"></a>`inverse` | `linear_expr list` |  |

### <a name="val-addcircuit"></a>`addCircuit`

```sml
val addCircuit : (int * int * bool_var) list -> t -> constraint_ref * t
```

`addCircuit arcs m` posts a single Hamiltonian circuit over `(tail, head, lit)` arcs.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

### <a name="val-addmultiplecircuit"></a>`addMultipleCircuit`

```sml
val addMultipleCircuit : {
  arcs : (int * int * bool_var) list,
  dimensions : linear_expr list list
} -> t -> constraint_ref * t
```

`addMultipleCircuit {arcs, dimensions} m` posts multi-route cycles anchored at depot node `0`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addmultiplecircuit.arcs"></a>`arcs` | `(int * int * bool_var) list` |  |
| <a name="fld-addmultiplecircuit.dimensions"></a>`dimensions` | `linear_expr list list` |  |

### <a name="val-addnooverlap"></a>`addNoOverlap`

```sml
val addNoOverlap : interval_var list -> t -> constraint_ref * t
```

`addNoOverlap intervals m` posts a 1D disjunctive no-overlap constraint over `intervals`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

### <a name="val-addnooverlap2d"></a>`addNoOverlap2D`

```sml
val addNoOverlap2D : (interval_var * interval_var) list -> t -> constraint_ref * t
```

`addNoOverlap2D rects m` posts a 2D non-overlapping rectangles constraint over `(xIv, yIv)` pairs.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

### <a name="val-addcumulative"></a>`addCumulative`

```sml
val addCumulative : {
  intervals : interval_var list,
  demands : linear_expr list,
  capacity : linear_expr
} -> t -> constraint_ref * t
```

`addCumulative {intervals, demands, capacity} m` posts a cumulative resource capacity constraint.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addcumulative.intervals"></a>`intervals` | `interval_var list` |  |
| <a name="fld-addcumulative.demands"></a>`demands` | `linear_expr list` |  |
| <a name="fld-addcumulative.capacity"></a>`capacity` | `linear_expr` |  |

### <a name="val-addreservoirconstraint"></a>`addReservoirConstraint`

```sml
val addReservoirConstraint : {
  times : linear_expr list,
  levelChanges : linear_expr list,
  activeLiterals : bool_var list,
  minLevel : IntInf.int,
  maxLevel : IntInf.int
} -> t -> constraint_ref * t
```

`addReservoirConstraint spec m` posts a bounded cumulative reservoir level constraint.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addreservoirconstraint.times"></a>`times` | `linear_expr list` |  |
| <a name="fld-addreservoirconstraint.levelchanges"></a>`levelChanges` | `linear_expr list` |  |
| <a name="fld-addreservoirconstraint.activeliterals"></a>`activeLiterals` | `bool_var list` |  |
| <a name="fld-addreservoirconstraint.minlevel"></a>`minLevel` | `IntInf.int` |  |
| <a name="fld-addreservoirconstraint.maxlevel"></a>`maxLevel` | `IntInf.int` |  |

### <a name="val-addmultiplicationequality"></a>`addMultiplicationEquality`

```sml
val addMultiplicationEquality : {target : linear_expr, exprs : linear_expr list} -> t -> constraint_ref * t
```

`addMultiplicationEquality {target, exprs} m` posts `target = prod exprs` and returns `(cid, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addmultiplicationequality.target"></a>`target` | `linear_expr` |  |
| <a name="fld-addmultiplicationequality.exprs"></a>`exprs` | `linear_expr list` |  |

### <a name="val-adddivisionequality"></a>`addDivisionEquality`

```sml
val addDivisionEquality : {
  target : linear_expr,
  numerator : linear_expr,
  denominator : linear_expr
} -> t -> constraint_ref * t
```

`addDivisionEquality {target, numerator, denominator} m` posts `target = trunc(numerator / denominator)`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adddivisionequality.target"></a>`target` | `linear_expr` |  |
| <a name="fld-adddivisionequality.numerator"></a>`numerator` | `linear_expr` |  |
| <a name="fld-adddivisionequality.denominator"></a>`denominator` | `linear_expr` |  |

### <a name="val-addmoduloequality"></a>`addModuloEquality`

```sml
val addModuloEquality : {
  target : linear_expr,
  dividend : linear_expr,
  modulus : linear_expr
} -> t -> constraint_ref * t
```

`addModuloEquality {target, dividend, modulus} m` posts `target = rem(dividend, modulus)`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addmoduloequality.target"></a>`target` | `linear_expr` |  |
| <a name="fld-addmoduloequality.dividend"></a>`dividend` | `linear_expr` |  |
| <a name="fld-addmoduloequality.modulus"></a>`modulus` | `linear_expr` |  |

### <a name="val-addmaxequality"></a>`addMaxEquality`

```sml
val addMaxEquality : {target : linear_expr, exprs : linear_expr list} -> t -> constraint_ref * t
```

`addMaxEquality {target, exprs} m` posts `target = max exprs` and returns `(cid, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addmaxequality.target"></a>`target` | `linear_expr` |  |
| <a name="fld-addmaxequality.exprs"></a>`exprs` | `linear_expr list` |  |

### <a name="val-addminequality"></a>`addMinEquality`

```sml
val addMinEquality : {target : linear_expr, exprs : linear_expr list} -> t -> constraint_ref * t
```

`addMinEquality {target, exprs} m` posts `target = min exprs` and returns `(cid, m')`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.LimitExceeded`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-limitexceeded) if constraint limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addminequality.target"></a>`target` | `linear_expr` |  |
| <a name="fld-addminequality.exprs"></a>`exprs` | `linear_expr list` |  |

## Objective, Strategy, Hint, Assumptions, Reification &amp; Conversions

### <a name="val-minimize"></a>`minimize`

```sml
val minimize : linear_expr -> t -> t
```

`minimize expr m` sets the exact integer objective to minimize `expr`.

### <a name="val-maximize"></a>`maximize`

```sml
val maximize : linear_expr -> t -> t
```

`maximize expr m` sets the exact integer objective to maximize `expr`.

### <a name="val-adddecisionstrategy"></a>`addDecisionStrategy`

```sml
val addDecisionStrategy : {
  variables : int_var list,
  varSelection : CpModel.var_selection,
  domainReduction : CpModel.domain_reduction
} -> t -> t
```

`addDecisionStrategy spec m` appends an explicit branching strategy over `variables`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adddecisionstrategy.variables"></a>`variables` | `int_var list` |  |
| <a name="fld-adddecisionstrategy.varselection"></a>`varSelection` | `CpModel.var_selection` |  |
| <a name="fld-adddecisionstrategy.domainreduction"></a>`domainReduction` | `CpModel.domain_reduction` |  |

### <a name="val-addhint"></a>`addHint`

```sml
val addHint : (int_var * IntInf.int) -> t -> t
```

`addHint (v, value) m` records or updates a solution hint for variable `v` in `m`.

### <a name="val-addassumptions"></a>`addAssumptions`

```sml
val addAssumptions : bool_var list -> t -> t
```

`addAssumptions lits m` appends unit assumption literals `lits` to `m`.

### <a name="val-onlyenforceif"></a>`onlyEnforceIf`

```sml
val onlyEnforceIf : (constraint_ref * bool_var list) -> t -> t
```

`onlyEnforceIf (cid, lits) m` attaches half-reification enforcement literals `lits` to constraint `cid`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.InvalidConstraint`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-invalidconstraint) if `cid` is out of range.

### <a name="val-tocpmodel"></a>`toCpModel`

```sml
val toCpModel : t -> CpModel.t
```

`toCpModel m` materializes `m` as a Layer 1 [`CpModel.t`](../../../math/cpsat/sig/CP_MODEL.md#type-t).

### <a name="val-fromcpmodel"></a>`fromCpModel`

```sml
val fromCpModel : CpModel.t -> t
```

`fromCpModel model` wraps an existing Layer 1 [`CpModel.t`](../../../math/cpsat/sig/CP_MODEL.md#type-t) into an [`OrToolsCpModel.t`](#type-t).

## See also

`CP_MODEL`, [`ORTOOLS_CP_SOLVER`](../sig/ORTOOLS_CP_SOLVER.md), [`ORTOOLS_CP_PROTO`](../sig/ORTOOLS_CP_PROTO.md)

---

<sub>Generated by runedoc from lib/compat/ortools/sat/ortools\_cp\_model\_sig.sml; do not edit.</sub>
