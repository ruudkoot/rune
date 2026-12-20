# signature PL_SOLVERS

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_SOLVERS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 74 of 74 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/runtime/pl\_solvers\_sig.sml](../../../../../lib/language/prolog/runtime/pl_solvers_sig.sml) |

## Synopsis

```sml
signature PL_SOLVERS
structure PlSolvers : PL_SOLVERS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlSolvers`](../str/PlSolvers.md) | Trail-synchronized constraint solver manager for CLP(B), CLP(Q), CLP(R), CLP(FD), and CHR (pl\_solvers\_sig.sml). | [lib/language/prolog/runtime/pl\_solvers.sml](../../../../../lib/language/prolog/runtime/pl_solvers.sml) |

Trail-synchronized constraint solver manager for CLP(B), CLP(Q), CLP(R),
CLP(FD), and CHR (docs/plans/language/prolog.md, M20-M23).

Owns active instances of [`Bdd.manager`](../../../bdd/sig/BDD.md#type-manager), [`RationalSimplex.state`](../../../simplex/sig/SIMPLEX.md#type-state),
[`FloatSimplex.state`](../../../simplex/sig/SIMPLEX.md#type-state), [`FdSolver.store`](../../../fd/sig/FD_SOLVER.md#type-store), and a trail-reversible CHR
constraint store and propagation history table. [`checkpointAll`](#val-checkpointall)/[`restoreAll`](#val-restoreall)
and integer handle checkpoints ([`checkpointMark`](#val-checkpointmark)/[`restoreMark`](#val-restoremark)) rewind every
solver state in lockstep with Prolog backtracking.

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Lifecycle and synchronized trail checkpoints](#lifecycle-and-synchronized-trail-checkpoints) &middot;
[CLP(B) over lib/bdd](#clpb-over-libbdd) &middot;
[CLP(Q) over lib/simplex (RationalSimplex)](#clpq-over-libsimplex-rationalsimplex) &middot;
[CLP(R) over lib/simplex (FloatSimplex)](#clpr-over-libsimplex-floatsimplex) &middot;
[CLP(FD) over lib/fd](#clpfd-over-libfd) &middot;
[Trail-reversible CHR store &amp; propagation history](#trail-reversible-chr-store--propagation-history)

## Interface

<pre>
signature PL_SOLVERS =
sig
  type <a href="#type-state">state</a>
  type <a href="#type-mark">mark</a> = {
    <a href="#fld-mark.clpb">clpb</a> : int,
    <a href="#fld-mark.clpq">clpq</a> : int,
    <a href="#fld-mark.clpr">clpr</a> : int,
    <a href="#fld-mark.clpfd">clpfd</a> : int,
    <a href="#fld-mark.chr">chr</a> : int
  }
  datatype <a href="#type-fd_bool_op">fd_bool_op</a> =
      <a href="#con-fdnot">FdNot</a>
    | <a href="#con-fdand">FdAnd</a>
    | <a href="#con-fdor">FdOr</a>
    | <a href="#con-fdxor">FdXor</a>
    | <a href="#con-fdimp">FdImp</a>
    | <a href="#con-fdequiv">FdEquiv</a>
  type <a href="#type-fd_info">fd_info</a> = {
    <a href="#fld-fd_info.domain">domain</a> : FdDomain.t,
    <a href="#fld-fd_info.min">min</a> : FdDomain.bound,
    <a href="#fld-fd_info.max">max</a> : FdDomain.bound,
    <a href="#fld-fd_info.size">size</a> : IntInf.int option,
    <a href="#fld-fd_info.degree">degree</a> : int
  }
  datatype <a href="#type-fdset_op">fdset_op</a> =
      <a href="#con-fdsetunion">FdSetUnion</a> of FdDomain.t * FdDomain.t
    | <a href="#con-fdsetinter">FdSetInter</a> of FdDomain.t * FdDomain.t
    | <a href="#con-fdsetdiff">FdSetDiff</a> of FdDomain.t * FdDomain.t
    | <a href="#con-fdsetcomplement">FdSetComplement</a> of FdDomain.t
    | <a href="#con-fdsetaddelem">FdSetAddElem</a> of FdDomain.t * IntInf.int
    | <a href="#con-fdsetdelelem">FdSetDelElem</a> of FdDomain.t * IntInf.int
    | <a href="#con-fdsetinterval">FdSetInterval</a> of FdDomain.bound * FdDomain.bound
    | <a href="#con-fdsetfromlist">FdSetFromList</a> of IntInf.int list
  exception <a href="#exn-solvererror">SolverError</a> of PlTerm.term
  val <a href="#val-create">create</a> : unit -&gt; state
  val <a href="#val-isactive">isActive</a> : state -&gt; bool
  val <a href="#val-checkpointall">checkpointAll</a> : state -&gt; mark
  val <a href="#val-restoreall">restoreAll</a> : state * mark -&gt; unit
  val <a href="#val-checkpointmark">checkpointMark</a> : state -&gt; int
  val <a href="#val-restoremark">restoreMark</a> : state * int -&gt; unit
  val <a href="#val-clpbvarid">clpbVarId</a> : state * PlTerm.state * PlTerm.term -&gt; Bdd.var
  val <a href="#val-clpbvarterm">clpbVarTerm</a> : state * Bdd.var -&gt; PlTerm.term option
  val <a href="#val-clpbcompileformula">clpbCompileFormula</a> : state * PlTerm.state * PlTerm.term -&gt; Bdd.node
  val <a href="#val-clpbsat">clpbSat</a> : state * PlTerm.state * PlTerm.term -&gt; (Bdd.var * bool) list option
  val <a href="#val-clpbtaut">clpbTaut</a> : state * PlTerm.state * PlTerm.term -&gt; bool option
  val <a href="#val-clpbsatcount">clpbSatCount</a> : state * PlTerm.state * Bdd.var list * PlTerm.term option -&gt; IntInf.int
  val <a href="#val-clpbweightedmax">clpbWeightedMax</a> : state * PlTerm.state * (Bdd.var * IntInf.int) list * PlTerm.term option
                        -&gt; (IntInf.int * (Bdd.var * bool) list) option
  val <a href="#val-clpblabelone">clpbLabelOne</a> : state * PlTerm.state * PlTerm.term option -&gt; (Bdd.var * bool) list option
  val <a href="#val-clpbmodels">clpbModels</a> : state * PlTerm.state * Bdd.var list * PlTerm.term option * int option
                   -&gt; (Bdd.var * bool) list list
  val <a href="#val-clpbimpliedunits">clpbImpliedUnits</a> : state -&gt; (Bdd.var * bool) list
  val <a href="#val-clpqfreshvar">clpqFreshVar</a> : state -&gt; RationalSimplex.var
  val <a href="#val-clpqadd">clpqAdd</a> : state * RationalSimplex.lin * RationalSimplex.rel -&gt; bool
  val <a href="#val-clpqentailed">clpqEntailed</a> : state * RationalSimplex.lin * RationalSimplex.rel -&gt; bool
  val <a href="#val-clpqinf">clpqInf</a> : state * RationalSimplex.lin -&gt; RationalSimplex.opt_result
  val <a href="#val-clpqsup">clpqSup</a> : state * RationalSimplex.lin -&gt; RationalSimplex.opt_result
  val <a href="#val-clpqminimize">clpqMinimize</a> : state * RationalSimplex.lin -&gt; bool
  val <a href="#val-clpqmaximize">clpqMaximize</a> : state * RationalSimplex.lin -&gt; bool
  val <a href="#val-clpqbbinf">clpqBbInf</a> : state * RationalSimplex.var list * RationalSimplex.lin * Rational.t
                  -&gt; (Rational.t * (RationalSimplex.var * Rational.t) list) option
  val <a href="#val-clpqproject">clpqProject</a> : state * RationalSimplex.var list -&gt; (RationalSimplex.lin * RationalSimplex.rel) list
  val <a href="#val-clpqfixed">clpqFixed</a> : state * RationalSimplex.var -&gt; Rational.t option
  val <a href="#val-clprfreshvar">clprFreshVar</a> : state -&gt; FloatSimplex.var
  val <a href="#val-clpradd">clprAdd</a> : state * FloatSimplex.lin * FloatSimplex.rel -&gt; bool
  val <a href="#val-clprentailed">clprEntailed</a> : state * FloatSimplex.lin * FloatSimplex.rel -&gt; bool
  val <a href="#val-clprinf">clprInf</a> : state * FloatSimplex.lin -&gt; FloatSimplex.opt_result
  val <a href="#val-clprsup">clprSup</a> : state * FloatSimplex.lin -&gt; FloatSimplex.opt_result
  val <a href="#val-clprminimize">clprMinimize</a> : state * FloatSimplex.lin -&gt; bool
  val <a href="#val-clprmaximize">clprMaximize</a> : state * FloatSimplex.lin -&gt; bool
  val <a href="#val-clprbbinf">clprBbInf</a> : state * FloatSimplex.var list * FloatSimplex.lin * real
                  -&gt; (real * (FloatSimplex.var * real) list) option
  val <a href="#val-clprproject">clprProject</a> : state * FloatSimplex.var list -&gt; (FloatSimplex.lin * FloatSimplex.rel) list
  val <a href="#val-clprfixed">clprFixed</a> : state * FloatSimplex.var -&gt; real option
  val <a href="#val-clpfdnewvar">clpfdNewVar</a> : state * FdDomain.t -&gt; FdSolver.var
  val <a href="#val-clpfddomain">clpfdDomain</a> : state * FdSolver.var -&gt; FdDomain.t
  val <a href="#val-clpfdin">clpfdIn</a> : state * FdSolver.var * FdDomain.t -&gt; bool
  val <a href="#val-clpfdlinear">clpfdLinear</a> : state * (IntInf.int * FdSolver.var) list * FdSolver.rel * IntInf.int -&gt; bool
  val <a href="#val-clpfdmul">clpfdMul</a> : state * FdSolver.var * FdSolver.var * FdSolver.var -&gt; bool
  val <a href="#val-clpfddivmod">clpfdDivMod</a> : state * FdSolver.var * FdSolver.var * FdSolver.var * FdSolver.var -&gt; bool
  val <a href="#val-clpfdquotrem">clpfdQuotRem</a> : state * FdSolver.var * FdSolver.var * FdSolver.var * FdSolver.var -&gt; bool
  val <a href="#val-clpfdabs">clpfdAbs</a> : state * FdSolver.var * FdSolver.var -&gt; bool
  val <a href="#val-clpfdreify">clpfdReify</a> : state * FdSolver.var * (FdSolver.store -&gt; bool) * (FdSolver.store -&gt; bool) -&gt; bool
  val <a href="#val-clpfdreifylinear">clpfdReifyLinear</a> : state * FdSolver.var * (IntInf.int * FdSolver.var) list * FdSolver.rel * IntInf.int -&gt; bool
  val <a href="#val-clpfdreifydomain">clpfdReifyDomain</a> : state * FdSolver.var * FdSolver.var * FdDomain.t -&gt; bool
  val <a href="#val-clpfdbool">clpfdBool</a> : state * fd_bool_op * FdSolver.var list -&gt; bool
  val <a href="#val-clpfdalldifferent">clpfdAllDifferent</a> : state * FdSolver.var list -&gt; bool
  val <a href="#val-clpfdalldistinct">clpfdAllDistinct</a> : state * FdSolver.var list -&gt; bool
  val <a href="#val-clpfdgcc">clpfdGcc</a> : state * FdSolver.var list * (IntInf.int * FdSolver.var) list * bool -&gt; bool
  val <a href="#val-clpfdelement">clpfdElement</a> : state * FdSolver.var * FdSolver.var vector * FdSolver.var -&gt; bool
  val <a href="#val-clpfdtuplesin">clpfdTuplesIn</a> : state * FdSolver.var list list * IntInf.int list list -&gt; bool
  val <a href="#val-clpfdcumulative">clpfdCumulative</a> : state * {<a href="#fld-clpfdcumulative.start">start</a> : FdSolver.var, <a href="#fld-clpfdcumulative.dur">dur</a> : FdSolver.var, <a href="#fld-clpfdcumulative.end_">end_</a> : FdSolver.var, <a href="#fld-clpfdcumulative.height">height</a> : FdSolver.var} list
                        * FdSolver.var -&gt; bool
  val <a href="#val-clpfdcircuit">clpfdCircuit</a> : state * FdSolver.var vector -&gt; bool
  val <a href="#val-clpfdautomaton">clpfdAutomaton</a> : state * FdSolver.var list * int * int list * (int * IntInf.int * int) list -&gt; bool
  val <a href="#val-clpfdlexchain">clpfdLexChain</a> : state * FdSolver.var list list -&gt; bool
  val <a href="#val-clpfdlabelall">clpfdLabelAll</a> : state * {<a href="#fld-clpfdlabelall.vars">vars</a> : FdSolver.var list, <a href="#fld-clpfdlabelall.sel">sel</a> : FdSolver.var_sel, <a href="#fld-clpfdlabelall.ord">ord</a> : FdSolver.val_ord, <a href="#fld-clpfdlabelall.obj">obj</a> : FdSolver.obj}
                      * int option -&gt; (FdSolver.var * IntInf.int) list list
  val <a href="#val-clpfdlabelnext">clpfdLabelNext</a> : state * {<a href="#fld-clpfdlabelnext.vars">vars</a> : FdSolver.var list, <a href="#fld-clpfdlabelnext.sel">sel</a> : FdSolver.var_sel, <a href="#fld-clpfdlabelnext.ord">ord</a> : FdSolver.val_ord, <a href="#fld-clpfdlabelnext.obj">obj</a> : FdSolver.obj}
                       -&gt; (FdSolver.var * IntInf.int) list option
  val <a href="#val-clpfdfdsetop">clpfdFdSetOp</a> : fdset_op -&gt; FdDomain.t
  val <a href="#val-clpfdinfo">clpfdInfo</a> : state * FdSolver.var -&gt; fd_info
  val <a href="#val-chrstoreadd">chrStoreAdd</a> : state * int * PlTerm.term vector -&gt; int
  val <a href="#val-chrstorekill">chrStoreKill</a> : state * int -&gt; bool
  val <a href="#val-chrstorealive">chrStoreAlive</a> : state * int -&gt; bool
  val <a href="#val-chrstoreget">chrStoreGet</a> : state * int -&gt; (int * PlTerm.term vector) option
  val <a href="#val-chrstorelookup">chrStoreLookup</a> : state * int -&gt; (int * PlTerm.term vector) list
  val <a href="#val-chrstoreall">chrStoreAll</a> : state -&gt; (int * int * PlTerm.term vector) list
  val <a href="#val-chrhistorycheckadd">chrHistoryCheckAdd</a> : state * string * int list -&gt; bool
end
</pre>

## Types and exceptions

### <a name="type-state"></a>`state`

```sml
type state
```

Mutable manager bundling all CLP solver stores and the CHR store.

### <a name="type-mark"></a>`mark`

```sml
type mark = {
  clpb : int,
  clpq : int,
  clpr : int,
  clpfd : int,
  chr : int
}
```

Combined checkpoint mark spanning all solver trails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mark.clpb"></a>`clpb` | `int` |  |
| <a name="fld-mark.clpq"></a>`clpq` | `int` |  |
| <a name="fld-mark.clpr"></a>`clpr` | `int` |  |
| <a name="fld-mark.clpfd"></a>`clpfd` | `int` |  |
| <a name="fld-mark.chr"></a>`chr` | `int` |  |

### <a name="type-fd_bool_op"></a>`fd_bool_op`

```sml
datatype fd_bool_op =
    FdNot
  | FdAnd
  | FdOr
  | FdXor
  | FdImp
  | FdEquiv
```

Boolean gate operator for [`clpfdBool`](#val-clpfdbool).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fdnot"></a>`FdNot` |  | unary negation: `[x, y]` with `y = not x` |
| <a name="con-fdand"></a>`FdAnd` |  | conjunction: `[r, x, y]` with `r <=> (x and y)` |
| <a name="con-fdor"></a>`FdOr` |  | disjunction: `[r, x, y]` with `r <=> (x or y)` |
| <a name="con-fdxor"></a>`FdXor` |  | exclusive-or: `[r, x, y]` with `r <=> (x xor y)` |
| <a name="con-fdimp"></a>`FdImp` |  | implication: `[r, x, y]` with `r <=> (x => y)` |
| <a name="con-fdequiv"></a>`FdEquiv` |  | equivalence: `[r, x, y]` with `r <=> (x <=> y)` |

### <a name="type-fd_info"></a>`fd_info`

```sml
type fd_info = {
  domain : FdDomain.t,
  min : FdDomain.bound,
  max : FdDomain.bound,
  size : IntInf.int option,
  degree : int
}
```

Domain inspection summary returned by [`clpfdInfo`](#val-clpfdinfo).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fd_info.domain"></a>`domain` | `FdDomain.t` |  |
| <a name="fld-fd_info.min"></a>`min` | `FdDomain.bound` |  |
| <a name="fld-fd_info.max"></a>`max` | `FdDomain.bound` |  |
| <a name="fld-fd_info.size"></a>`size` | `IntInf.int option` |  |
| <a name="fld-fd_info.degree"></a>`degree` | `int` |  |

### <a name="type-fdset_op"></a>`fdset_op`

```sml
datatype fdset_op =
    FdSetUnion of FdDomain.t * FdDomain.t
  | FdSetInter of FdDomain.t * FdDomain.t
  | FdSetDiff of FdDomain.t * FdDomain.t
  | FdSetComplement of FdDomain.t
  | FdSetAddElem of FdDomain.t * IntInf.int
  | FdSetDelElem of FdDomain.t * IntInf.int
  | FdSetInterval of FdDomain.bound * FdDomain.bound
  | FdSetFromList of IntInf.int list
```

Operations on [`FdDomain.t`](../../../fd/sig/FD_DOMAIN.md#type-t) sets backing SWI-Prolog's `fdset_*` API.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fdsetunion"></a>`FdSetUnion` | `FdDomain.t * FdDomain.t` |  |
| <a name="con-fdsetinter"></a>`FdSetInter` | `FdDomain.t * FdDomain.t` |  |
| <a name="con-fdsetdiff"></a>`FdSetDiff` | `FdDomain.t * FdDomain.t` |  |
| <a name="con-fdsetcomplement"></a>`FdSetComplement` | `FdDomain.t` |  |
| <a name="con-fdsetaddelem"></a>`FdSetAddElem` | `FdDomain.t * IntInf.int` |  |
| <a name="con-fdsetdelelem"></a>`FdSetDelElem` | `FdDomain.t * IntInf.int` |  |
| <a name="con-fdsetinterval"></a>`FdSetInterval` | `FdDomain.bound * FdDomain.bound` |  |
| <a name="con-fdsetfromlist"></a>`FdSetFromList` | `IntInf.int list` |  |

### <a name="exn-solvererror"></a>`SolverError`

```sml
exception SolverError of PlTerm.term
```

Raised on invalid solver formula terms or malformed arguments, carrying
the ISO `error(ErrorTerm, ImpDef)` term.

## Lifecycle and synchronized trail checkpoints

### <a name="val-create"></a>`create`

```sml
val create : unit -> state
```

`create ()` creates a fresh solver manager with empty CLP(B/Q/R/FD) and CHR stores.

### <a name="val-isactive"></a>`isActive`

```sml
val isActive : state -> bool
```

`isActive st` is `true` once any solver or CHR constraint has been posted in `st`.

### <a name="val-checkpointall"></a>`checkpointAll`

```sml
val checkpointAll : state -> mark
```

`checkpointAll st` captures a synchronized trail mark across all five solvers.

### <a name="val-restoreall"></a>`restoreAll`

```sml
val restoreAll : state * mark -> unit
```

`restoreAll (st, mark)` rewinds CLP(B), CLP(Q), CLP(R), CLP(FD), and CHR to `mark`.

### <a name="val-checkpointmark"></a>`checkpointMark`

```sml
val checkpointMark : state -> int
```

`checkpointMark st` captures a synchronized trail mark and returns its integer handle.

### <a name="val-restoremark"></a>`restoreMark`

```sml
val restoreMark : state * int -> unit
```

`restoreMark (st, h)` rewinds all five solvers to the mark stored at handle `h`.

## CLP(B) over lib/bdd

### <a name="val-clpbvarid"></a>`clpbVarId`

```sml
val clpbVarId : state * PlTerm.state * PlTerm.term -> Bdd.var
```

`clpbVarId (st, plSt, term)` returns the BDD variable id associated with unbound variable `term`.

**Raises** [`SolverError`](#exn-solvererror) if `term` is not an unbound variable.

### <a name="val-clpbvarterm"></a>`clpbVarTerm`

```sml
val clpbVarTerm : state * Bdd.var -> PlTerm.term option
```

`clpbVarTerm (st, v)` returns `SOME varTerm` previously registered for BDD var `v`, or `NONE`.

### <a name="val-clpbcompileformula"></a>`clpbCompileFormula`

```sml
val clpbCompileFormula : state * PlTerm.state * PlTerm.term -> Bdd.node
```

`clpbCompileFormula (st, plSt, formula)` compiles a Prolog CLP(B) boolean formula to a [`Bdd.node`](../../../bdd/sig/BDD.md#type-node).

**Raises** [`SolverError`](#exn-solvererror) on malformed boolean expressions.

### <a name="val-clpbsat"></a>`clpbSat`

```sml
val clpbSat : state * PlTerm.state * PlTerm.term -> (Bdd.var * bool) list option
```

`clpbSat (st, plSt, formula)` conjoins `formula` into the CLP(B) store.

Returns `NONE` if unsatisfiable (leaving the store unchanged), or
`SOME impliedUnits` with forced `(bddVar, bool)` assignments.

**Raises** [`SolverError`](#exn-solvererror) on malformed boolean expressions.

### <a name="val-clpbtaut"></a>`clpbTaut`

```sml
val clpbTaut : state * PlTerm.state * PlTerm.term -> bool option
```

`clpbTaut (st, plSt, formula)` tests whether `formula` is entailed (`SOME true`),
refuted (`SOME false`), or contingent (`NONE`) under the CLP(B) store.

**Raises** [`SolverError`](#exn-solvererror) on malformed boolean expressions.

### <a name="val-clpbsatcount"></a>`clpbSatCount`

```sml
val clpbSatCount : state * PlTerm.state * Bdd.var list * PlTerm.term option -> IntInf.int
```

`clpbSatCount (st, plSt, vars, formulaOpt)` counts satisfying assignments of the store
(optionally conjoined with `formulaOpt`) over `vars`.

**Raises** [`SolverError`](#exn-solvererror) on malformed formulas or non-variable entries.

### <a name="val-clpbweightedmax"></a>`clpbWeightedMax`

```sml
val clpbWeightedMax : state * PlTerm.state * (Bdd.var * IntInf.int) list * PlTerm.term option
                      -> (IntInf.int * (Bdd.var * bool) list) option
```

`clpbWeightedMax (st, plSt, weights, formulaOpt)` maximizes linear `weights` over satisfying
assignments of the store (optionally conjoined with `formulaOpt`).

**Raises** [`SolverError`](#exn-solvererror) on malformed formulas.

### <a name="val-clpblabelone"></a>`clpbLabelOne`

```sml
val clpbLabelOne : state * PlTerm.state * PlTerm.term option -> (Bdd.var * bool) list option
```

`clpbLabelOne (st, plSt, formulaOpt)` finds one deterministic satisfying assignment of
the store (optionally conjoined with `formulaOpt`).

**Raises** [`SolverError`](#exn-solvererror) on malformed formulas.

### <a name="val-clpbmodels"></a>`clpbModels`

```sml
val clpbModels : state * PlTerm.state * Bdd.var list * PlTerm.term option * int option
                 -> (Bdd.var * bool) list list
```

`clpbModels (st, plSt, vars, formulaOpt, limitOpt)` enumerates up to `limitOpt` satisfying
assignments over `vars`.

**Raises** [`SolverError`](#exn-solvererror) on malformed formulas.

### <a name="val-clpbimpliedunits"></a>`clpbImpliedUnits`

```sml
val clpbImpliedUnits : state -> (Bdd.var * bool) list
```

`clpbImpliedUnits st` returns all `(bddVar, bool)` assignments forced by the current CLP(B) store.

## CLP(Q) over lib/simplex (RationalSimplex)

### <a name="val-clpqfreshvar"></a>`clpqFreshVar`

```sml
val clpqFreshVar : state -> RationalSimplex.var
```

`clpqFreshVar st` allocates a fresh unconstrained CLP(Q) variable id.

### <a name="val-clpqadd"></a>`clpqAdd`

```sml
val clpqAdd : state * RationalSimplex.lin * RationalSimplex.rel -> bool
```

`clpqAdd (st, lin, rel)` asserts exact linear constraint `lin rel 0` in CLP(Q).

### <a name="val-clpqentailed"></a>`clpqEntailed`

```sml
val clpqEntailed : state * RationalSimplex.lin * RationalSimplex.rel -> bool
```

`clpqEntailed (st, lin, rel)` is `true` iff the CLP(Q) store entails `lin rel 0`.

### <a name="val-clpqinf"></a>`clpqInf`

```sml
val clpqInf : state * RationalSimplex.lin -> RationalSimplex.opt_result
```

`clpqInf (st, lin)` computes the exact infimum of `lin` in CLP(Q).

### <a name="val-clpqsup"></a>`clpqSup`

```sml
val clpqSup : state * RationalSimplex.lin -> RationalSimplex.opt_result
```

`clpqSup (st, lin)` computes the exact supremum of `lin` in CLP(Q).

### <a name="val-clpqminimize"></a>`clpqMinimize`

```sml
val clpqMinimize : state * RationalSimplex.lin -> bool
```

`clpqMinimize (st, lin)` constrains `lin` to its exact infimum in CLP(Q).

### <a name="val-clpqmaximize"></a>`clpqMaximize`

```sml
val clpqMaximize : state * RationalSimplex.lin -> bool
```

`clpqMaximize (st, lin)` constrains `lin` to its exact supremum in CLP(Q).

### <a name="val-clpqbbinf"></a>`clpqBbInf`

```sml
val clpqBbInf : state * RationalSimplex.var list * RationalSimplex.lin * Rational.t
                -> (Rational.t * (RationalSimplex.var * Rational.t) list) option
```

`clpqBbInf (st, intVars, lin, eps)` solves exact mixed-integer minimization in CLP(Q).

### <a name="val-clpqproject"></a>`clpqProject`

```sml
val clpqProject : state * RationalSimplex.var list -> (RationalSimplex.lin * RationalSimplex.rel) list
```

`clpqProject (st, keepVars)` projects the CLP(Q) store onto `keepVars` for `dump/3`.

### <a name="val-clpqfixed"></a>`clpqFixed`

```sml
val clpqFixed : state * RationalSimplex.var -> Rational.t option
```

`clpqFixed (st, v)` returns `SOME q` iff the CLP(Q) store implies `v = q`.

## CLP(R) over lib/simplex (FloatSimplex)

### <a name="val-clprfreshvar"></a>`clprFreshVar`

```sml
val clprFreshVar : state -> FloatSimplex.var
```

`clprFreshVar st` allocates a fresh unconstrained CLP(R) variable id.

### <a name="val-clpradd"></a>`clprAdd`

```sml
val clprAdd : state * FloatSimplex.lin * FloatSimplex.rel -> bool
```

`clprAdd (st, lin, rel)` asserts linear constraint `lin rel 0` in CLP(R).

### <a name="val-clprentailed"></a>`clprEntailed`

```sml
val clprEntailed : state * FloatSimplex.lin * FloatSimplex.rel -> bool
```

`clprEntailed (st, lin, rel)` is `true` iff the CLP(R) store entails `lin rel 0`.

### <a name="val-clprinf"></a>`clprInf`

```sml
val clprInf : state * FloatSimplex.lin -> FloatSimplex.opt_result
```

`clprInf (st, lin)` computes the infimum of `lin` in CLP(R).

### <a name="val-clprsup"></a>`clprSup`

```sml
val clprSup : state * FloatSimplex.lin -> FloatSimplex.opt_result
```

`clprSup (st, lin)` computes the supremum of `lin` in CLP(R).

### <a name="val-clprminimize"></a>`clprMinimize`

```sml
val clprMinimize : state * FloatSimplex.lin -> bool
```

`clprMinimize (st, lin)` constrains `lin` to its infimum in CLP(R).

### <a name="val-clprmaximize"></a>`clprMaximize`

```sml
val clprMaximize : state * FloatSimplex.lin -> bool
```

`clprMaximize (st, lin)` constrains `lin` to its supremum in CLP(R).

### <a name="val-clprbbinf"></a>`clprBbInf`

```sml
val clprBbInf : state * FloatSimplex.var list * FloatSimplex.lin * real
                -> (real * (FloatSimplex.var * real) list) option
```

`clprBbInf (st, intVars, lin, eps)` solves mixed-integer minimization in CLP(R).

### <a name="val-clprproject"></a>`clprProject`

```sml
val clprProject : state * FloatSimplex.var list -> (FloatSimplex.lin * FloatSimplex.rel) list
```

`clprProject (st, keepVars)` projects the CLP(R) store onto `keepVars` for `dump/3`.

### <a name="val-clprfixed"></a>`clprFixed`

```sml
val clprFixed : state * FloatSimplex.var -> real option
```

`clprFixed (st, v)` returns `SOME r` iff the CLP(R) store implies `v = r`.

## CLP(FD) over lib/fd

### <a name="val-clpfdnewvar"></a>`clpfdNewVar`

```sml
val clpfdNewVar : state * FdDomain.t -> FdSolver.var
```

`clpfdNewVar (st, dom)` allocates a new CLP(FD) variable with initial domain `dom`.

### <a name="val-clpfddomain"></a>`clpfdDomain`

```sml
val clpfdDomain : state * FdSolver.var -> FdDomain.t
```

`clpfdDomain (st, v)` returns the current [`FdDomain.t`](../../../fd/sig/FD_DOMAIN.md#type-t) of CLP(FD) variable `v`.

### <a name="val-clpfdin"></a>`clpfdIn`

```sml
val clpfdIn : state * FdSolver.var * FdDomain.t -> bool
```

`clpfdIn (st, v, dom)` constrains CLP(FD) variable `v` to `dom` and propagates.

### <a name="val-clpfdlinear"></a>`clpfdLinear`

```sml
val clpfdLinear : state * (IntInf.int * FdSolver.var) list * FdSolver.rel * IntInf.int -> bool
```

`clpfdLinear (st, terms, rel, rhs)` posts `sum (c * v) rel rhs` in CLP(FD).

### <a name="val-clpfdmul"></a>`clpfdMul`

```sml
val clpfdMul : state * FdSolver.var * FdSolver.var * FdSolver.var -> bool
```

`clpfdMul (st, x, y, z)` posts `x * y = z` in CLP(FD).

### <a name="val-clpfddivmod"></a>`clpfdDivMod`

```sml
val clpfdDivMod : state * FdSolver.var * FdSolver.var * FdSolver.var * FdSolver.var -> bool
```

`clpfdDivMod (st, x, y, q, r)` posts floored division `(q, r) = divMod(x, y)` in CLP(FD).

### <a name="val-clpfdquotrem"></a>`clpfdQuotRem`

```sml
val clpfdQuotRem : state * FdSolver.var * FdSolver.var * FdSolver.var * FdSolver.var -> bool
```

`clpfdQuotRem (st, x, y, q, r)` posts truncated division `(q, r) = quotRem(x, y)` in CLP(FD).

### <a name="val-clpfdabs"></a>`clpfdAbs`

```sml
val clpfdAbs : state * FdSolver.var * FdSolver.var -> bool
```

`clpfdAbs (st, x, y)` posts `|x| = y` in CLP(FD).

### <a name="val-clpfdreify"></a>`clpfdReify`

```sml
val clpfdReify : state * FdSolver.var * (FdSolver.store -> bool) * (FdSolver.store -> bool) -> bool
```

`clpfdReify (st, b, postPos, postNeg)` posts general reification `b = 1 <=> postPos`.

### <a name="val-clpfdreifylinear"></a>`clpfdReifyLinear`

```sml
val clpfdReifyLinear : state * FdSolver.var * (IntInf.int * FdSolver.var) list * FdSolver.rel * IntInf.int -> bool
```

`clpfdReifyLinear (st, b, terms, rel, rhs)` posts reified linear constraint `b = 1 <=> linear`.

### <a name="val-clpfdreifydomain"></a>`clpfdReifyDomain`

```sml
val clpfdReifyDomain : state * FdSolver.var * FdSolver.var * FdDomain.t -> bool
```

`clpfdReifyDomain (st, b, x, dom)` posts reified membership `b = 1 <=> x in dom`.

### <a name="val-clpfdbool"></a>`clpfdBool`

```sml
val clpfdBool : state * fd_bool_op * FdSolver.var list -> bool
```

`clpfdBool (st, opKind, vars)` posts Boolean gate `opKind` over `vars` in CLP(FD).

### <a name="val-clpfdalldifferent"></a>`clpfdAllDifferent`

```sml
val clpfdAllDifferent : state * FdSolver.var list -> bool
```

`clpfdAllDifferent (st, vars)` posts pairwise `all_different` in CLP(FD).

### <a name="val-clpfdalldistinct"></a>`clpfdAllDistinct`

```sml
val clpfdAllDistinct : state * FdSolver.var list -> bool
```

`clpfdAllDistinct (st, vars)` posts domain-consistent Regin `all_distinct` in CLP(FD).

### <a name="val-clpfdgcc"></a>`clpfdGcc`

```sml
val clpfdGcc : state * FdSolver.var list * (IntInf.int * FdSolver.var) list * bool -> bool
```

`clpfdGcc (st, vars, counts, closed)` posts `global_cardinality` in CLP(FD).

### <a name="val-clpfdelement"></a>`clpfdElement`

```sml
val clpfdElement : state * FdSolver.var * FdSolver.var vector * FdSolver.var -> bool
```

`clpfdElement (st, idx, arr, valVar)` posts 1-based `element(idx, arr, valVar)` in CLP(FD).

### <a name="val-clpfdtuplesin"></a>`clpfdTuplesIn`

```sml
val clpfdTuplesIn : state * FdSolver.var list list * IntInf.int list list -> bool
```

`clpfdTuplesIn (st, rows, tuples)` posts `tuples_in(rows, tuples)` in CLP(FD).

### <a name="val-clpfdcumulative"></a>`clpfdCumulative`

```sml
val clpfdCumulative : state * {start : FdSolver.var, dur : FdSolver.var, end_ : FdSolver.var, height : FdSolver.var} list
                      * FdSolver.var -> bool
```

`clpfdCumulative (st, tasks, limit)` posts `cumulative(tasks, limit)` in CLP(FD).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clpfdcumulative.start"></a>`start` | `FdSolver.var` |  |
| <a name="fld-clpfdcumulative.dur"></a>`dur` | `FdSolver.var` |  |
| <a name="fld-clpfdcumulative.end_"></a>`end_` | `FdSolver.var` |  |
| <a name="fld-clpfdcumulative.height"></a>`height` | `FdSolver.var` |  |

### <a name="val-clpfdcircuit"></a>`clpfdCircuit`

```sml
val clpfdCircuit : state * FdSolver.var vector -> bool
```

`clpfdCircuit (st, succs)` posts Hamiltonian `circuit(succs)` in CLP(FD).

### <a name="val-clpfdautomaton"></a>`clpfdAutomaton`

```sml
val clpfdAutomaton : state * FdSolver.var list * int * int list * (int * IntInf.int * int) list -> bool
```

`clpfdAutomaton (st, vars, startState, acceptStates, transitions)` posts `automaton` in CLP(FD).

### <a name="val-clpfdlexchain"></a>`clpfdLexChain`

```sml
val clpfdLexChain : state * FdSolver.var list list -> bool
```

`clpfdLexChain (st, rows)` posts `lex_chain(rows)` in CLP(FD).

### <a name="val-clpfdlabelall"></a>`clpfdLabelAll`

```sml
val clpfdLabelAll : state * {vars : FdSolver.var list, sel : FdSolver.var_sel, ord : FdSolver.val_ord, obj : FdSolver.obj}
                    * int option -> (FdSolver.var * IntInf.int) list list
```

`clpfdLabelAll (st, opts, limitOpt)` enumerates up to `limitOpt` CLP(FD) labeling solutions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clpfdlabelall.vars"></a>`vars` | `FdSolver.var list` |  |
| <a name="fld-clpfdlabelall.sel"></a>`sel` | `FdSolver.var_sel` |  |
| <a name="fld-clpfdlabelall.ord"></a>`ord` | `FdSolver.val_ord` |  |
| <a name="fld-clpfdlabelall.obj"></a>`obj` | `FdSolver.obj` |  |

### <a name="val-clpfdlabelnext"></a>`clpfdLabelNext`

```sml
val clpfdLabelNext : state * {vars : FdSolver.var list, sel : FdSolver.var_sel, ord : FdSolver.val_ord, obj : FdSolver.obj}
                     -> (FdSolver.var * IntInf.int) list option
```

`clpfdLabelNext (st, opts)` returns the first solution of `opts` (or optimal under `Minimize`/`Maximize`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clpfdlabelnext.vars"></a>`vars` | `FdSolver.var list` |  |
| <a name="fld-clpfdlabelnext.sel"></a>`sel` | `FdSolver.var_sel` |  |
| <a name="fld-clpfdlabelnext.ord"></a>`ord` | `FdSolver.val_ord` |  |
| <a name="fld-clpfdlabelnext.obj"></a>`obj` | `FdSolver.obj` |  |

### <a name="val-clpfdfdsetop"></a>`clpfdFdSetOp`

```sml
val clpfdFdSetOp : fdset_op -> FdDomain.t
```

`clpfdFdSetOp opKind` evaluates an [`FdDomain.t`](../../../fd/sig/FD_DOMAIN.md#type-t) set operation for `fdset_*`.

### <a name="val-clpfdinfo"></a>`clpfdInfo`

```sml
val clpfdInfo : state * FdSolver.var -> fd_info
```

`clpfdInfo (st, v)` returns domain, bounds, size, and propagator degree of CLP(FD) variable `v`.

## Trail-reversible CHR store &amp; propagation history

### <a name="val-chrstoreadd"></a>`chrStoreAdd`

```sml
val chrStoreAdd : state * int * PlTerm.term vector -> int
```

`chrStoreAdd (st, functorId, args)` adds a live CHR constraint, returning its unique id.

### <a name="val-chrstorekill"></a>`chrStoreKill`

```sml
val chrStoreKill : state * int -> bool
```

`chrStoreKill (st, id)` marks CHR constraint `id` dead (reversibly), returning `true` iff it was alive.

### <a name="val-chrstorealive"></a>`chrStoreAlive`

```sml
val chrStoreAlive : state * int -> bool
```

`chrStoreAlive (st, id)` is `true` iff CHR constraint `id` is currently alive in the store.

### <a name="val-chrstoreget"></a>`chrStoreGet`

```sml
val chrStoreGet : state * int -> (int * PlTerm.term vector) option
```

`chrStoreGet (st, id)` returns `SOME (functorId, args)` if CHR constraint `id` is alive, or `NONE`.

### <a name="val-chrstorelookup"></a>`chrStoreLookup`

```sml
val chrStoreLookup : state * int -> (int * PlTerm.term vector) list
```

`chrStoreLookup (st, functorId)` lists all alive CHR constraints with `functorId` in creation order.

### <a name="val-chrstoreall"></a>`chrStoreAll`

```sml
val chrStoreAll : state -> (int * int * PlTerm.term vector) list
```

`chrStoreAll st` lists all alive CHR constraints `(id, functorId, args)` in creation order.

### <a name="val-chrhistorycheckadd"></a>`chrHistoryCheckAdd`

```sml
val chrHistoryCheckAdd : state * string * int list -> bool
```

`chrHistoryCheckAdd (st, ruleName, ids)` records `(ruleName, ids)` in the CHR propagation history.

Returns `true` if the tuple was fresh and newly recorded (trailed for backtracking),
or `false` if this rule already fired on `ids`.

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_solvers\_sig.sml; do not edit.</sub>
