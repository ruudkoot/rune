# structure PlSolvers

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Languages &rsaquo; [Structures](../structures.md) &rsaquo; **PlSolvers**

|  |  |
| --- | --- |
| Signature | [`PL_SOLVERS`](../sig/PL_SOLVERS.md) |
| Status | required |
| Members | 74 |
| Tests | not listed |
| Source | [lib/language/prolog/runtime/pl\_solvers.sml](../../../../../lib/language/prolog/runtime/pl_solvers.sml) |

## Synopsis

```sml
structure PlSolvers : PL_SOLVERS
```

Trail-synchronized constraint solver manager for CLP(B), CLP(Q), CLP(R),
CLP(FD), and CHR (pl\_solvers\_sig.sml).

## Members

What each means is on [`PL_SOLVERS`](../sig/PL_SOLVERS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`fd_bool_op`](../sig/PL_SOLVERS.md#type-fd_bool_op) | `FdNot` &#124; `FdAnd` &#124; `FdOr` &#124; `FdXor` &#124; `FdImp` &#124; `FdEquiv` |
| type | [`fd_info`](../sig/PL_SOLVERS.md#type-fd_info) | `{degree : int, domain : FdDomain.t, max : FdDomain.bound, min : FdDomain.bound, size : IntInf.int option}` |
| datatype | [`fdset_op`](../sig/PL_SOLVERS.md#type-fdset_op) | `FdSetUnion` &#124; `FdSetInter` &#124; `FdSetDiff` &#124; `FdSetComplement` &#124; `FdSetAddElem` &#124; `FdSetDelElem` &#124; `FdSetInterval` &#124; `FdSetFromList` |
| type | [`mark`](../sig/PL_SOLVERS.md#type-mark) | `{chr : int, clpb : int, clpfd : int, clpq : int, clpr : int}` |
| type | [`state`](../sig/PL_SOLVERS.md#type-state) | `{active : bool ref, bddMgr : Bdd.manager, chrEntries : {alive : bool ref, args : PlTerm.term vector, functorId : int, id : int} option array ref, chrHistory : string list array, chrNextId : int ref, chrTrail : chr_undo list ref, chrTrailLen : int ref, clpbBddToTerm : PlTerm.term option array ref, clpbNextVar : int ref, clpbStore : Bdd.node ref, clpbTrail : Bdd.node list ref, clpbTrailLen : int ref, clpbVidToBdd : (int * int) list ref, clpfd : FdSolver.store, clpq : RationalSimplex.state, clpr : FloatSimplex.state, markCount : int ref, marks : mark option array ref}` |
| exception | [`SolverError`](../sig/PL_SOLVERS.md#exn-solvererror) | `of PlTerm.term` |
| val | [`checkpointAll`](../sig/PL_SOLVERS.md#val-checkpointall) | `state -> mark` |
| val | [`checkpointMark`](../sig/PL_SOLVERS.md#val-checkpointmark) | `state -> int` |
| val | [`chrHistoryCheckAdd`](../sig/PL_SOLVERS.md#val-chrhistorycheckadd) | `state * string * int list -> bool` |
| val | [`chrStoreAdd`](../sig/PL_SOLVERS.md#val-chrstoreadd) | `state * int * PlTerm.term vector -> int` |
| val | [`chrStoreAlive`](../sig/PL_SOLVERS.md#val-chrstorealive) | `state * int -> bool` |
| val | [`chrStoreAll`](../sig/PL_SOLVERS.md#val-chrstoreall) | `state -> (int * int * PlTerm.term vector) list` |
| val | [`chrStoreGet`](../sig/PL_SOLVERS.md#val-chrstoreget) | `state * int -> (int * PlTerm.term vector) option` |
| val | [`chrStoreKill`](../sig/PL_SOLVERS.md#val-chrstorekill) | `state * int -> bool` |
| val | [`chrStoreLookup`](../sig/PL_SOLVERS.md#val-chrstorelookup) | `state * int -> (int * PlTerm.term vector) list` |
| val | [`clpbCompileFormula`](../sig/PL_SOLVERS.md#val-clpbcompileformula) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * PlTerm.term -> Bdd.node` |
| val | [`clpbImpliedUnits`](../sig/PL_SOLVERS.md#val-clpbimpliedunits) | `state -> (int * bool) list` |
| val | [`clpbLabelOne`](../sig/PL_SOLVERS.md#val-clpblabelone) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * PlTerm.term option -> (int * bool) list option` |
| val | [`clpbModels`](../sig/PL_SOLVERS.md#val-clpbmodels) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * int list * PlTerm.term option * int option -> (int * bool) list list` |
| val | [`clpbSat`](../sig/PL_SOLVERS.md#val-clpbsat) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * PlTerm.term -> (int * bool) list option` |
| val | [`clpbSatCount`](../sig/PL_SOLVERS.md#val-clpbsatcount) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * int list * PlTerm.term option -> IntInf.int` |
| val | [`clpbTaut`](../sig/PL_SOLVERS.md#val-clpbtaut) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * PlTerm.term -> bool option` |
| val | [`clpbVarId`](../sig/PL_SOLVERS.md#val-clpbvarid) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * PlTerm.term -> int` |
| val | [`clpbVarTerm`](../sig/PL_SOLVERS.md#val-clpbvarterm) | `state * int -> PlTerm.term option` |
| val | [`clpbWeightedMax`](../sig/PL_SOLVERS.md#val-clpbweightedmax) | `state * {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * (int * IntInf.int) list * PlTerm.term option -> (IntInf.int * (int * bool) list) option` |
| val | [`clpfdAbs`](../sig/PL_SOLVERS.md#val-clpfdabs) | `state * int * int -> bool` |
| val | [`clpfdAllDifferent`](../sig/PL_SOLVERS.md#val-clpfdalldifferent) | `state * int list -> bool` |
| val | [`clpfdAllDistinct`](../sig/PL_SOLVERS.md#val-clpfdalldistinct) | `state * int list -> bool` |
| val | [`clpfdAutomaton`](../sig/PL_SOLVERS.md#val-clpfdautomaton) | `state * int list * int * int list * (int * IntInf.int * int) list -> bool` |
| val | [`clpfdBool`](../sig/PL_SOLVERS.md#val-clpfdbool) | `state * fd_bool_op * int list -> bool` |
| val | [`clpfdCircuit`](../sig/PL_SOLVERS.md#val-clpfdcircuit) | `state * int vector -> bool` |
| val | [`clpfdCumulative`](../sig/PL_SOLVERS.md#val-clpfdcumulative) | `state * {dur : int, end_ : int, height : int, start : int} list * int -> bool` |
| val | [`clpfdDivMod`](../sig/PL_SOLVERS.md#val-clpfddivmod) | `state * int * int * int * int -> bool` |
| val | [`clpfdDomain`](../sig/PL_SOLVERS.md#val-clpfddomain) | `state * int -> FdDomain.t` |
| val | [`clpfdElement`](../sig/PL_SOLVERS.md#val-clpfdelement) | `state * int * int vector * int -> bool` |
| val | [`clpfdFdSetOp`](../sig/PL_SOLVERS.md#val-clpfdfdsetop) | `fdset_op -> FdDomain.t` |
| val | [`clpfdGcc`](../sig/PL_SOLVERS.md#val-clpfdgcc) | `state * int list * (IntInf.int * int) list * bool -> bool` |
| val | [`clpfdIn`](../sig/PL_SOLVERS.md#val-clpfdin) | `state * int * FdDomain.t -> bool` |
| val | [`clpfdInfo`](../sig/PL_SOLVERS.md#val-clpfdinfo) | `state * int -> fd_info` |
| val | [`clpfdLabelAll`](../sig/PL_SOLVERS.md#val-clpfdlabelall) | `state * {obj : FdSolver.obj, ord : FdSolver.val_ord, sel : FdSolver.var_sel, vars : int list} * int option -> (int * IntInf.int) list list` |
| val | [`clpfdLabelNext`](../sig/PL_SOLVERS.md#val-clpfdlabelnext) | `state * {obj : FdSolver.obj, ord : FdSolver.val_ord, sel : FdSolver.var_sel, vars : int list} -> (int * IntInf.int) list option` |
| val | [`clpfdLexChain`](../sig/PL_SOLVERS.md#val-clpfdlexchain) | `state * int list list -> bool` |
| val | [`clpfdLinear`](../sig/PL_SOLVERS.md#val-clpfdlinear) | `state * (IntInf.int * int) list * FdSolver.rel * IntInf.int -> bool` |
| val | [`clpfdMul`](../sig/PL_SOLVERS.md#val-clpfdmul) | `state * int * int * int -> bool` |
| val | [`clpfdNewVar`](../sig/PL_SOLVERS.md#val-clpfdnewvar) | `state * FdDomain.t -> int` |
| val | [`clpfdQuotRem`](../sig/PL_SOLVERS.md#val-clpfdquotrem) | `state * int * int * int * int -> bool` |
| val | [`clpfdReify`](../sig/PL_SOLVERS.md#val-clpfdreify) | `state * int * (FdSolver.store -> bool) * (FdSolver.store -> bool) -> bool` |
| val | [`clpfdReifyDomain`](../sig/PL_SOLVERS.md#val-clpfdreifydomain) | `state * int * int * FdDomain.t -> bool` |
| val | [`clpfdReifyLinear`](../sig/PL_SOLVERS.md#val-clpfdreifylinear) | `state * int * (IntInf.int * int) list * FdSolver.rel * IntInf.int -> bool` |
| val | [`clpfdTuplesIn`](../sig/PL_SOLVERS.md#val-clpfdtuplesin) | `state * int list list * IntInf.int list list -> bool` |
| val | [`clpqAdd`](../sig/PL_SOLVERS.md#val-clpqadd) | `state * ((int * Rational.t) list * Rational.t) * RationalSimplex.rel -> bool` |
| val | [`clpqBbInf`](../sig/PL_SOLVERS.md#val-clpqbbinf) | `state * int list * ((int * Rational.t) list * Rational.t) * Rational.t -> (Rational.t * (int * Rational.t) list) option` |
| val | [`clpqEntailed`](../sig/PL_SOLVERS.md#val-clpqentailed) | `state * ((int * Rational.t) list * Rational.t) * RationalSimplex.rel -> bool` |
| val | [`clpqFixed`](../sig/PL_SOLVERS.md#val-clpqfixed) | `state * int -> Rational.t option` |
| val | [`clpqFreshVar`](../sig/PL_SOLVERS.md#val-clpqfreshvar) | `state -> int` |
| val | [`clpqInf`](../sig/PL_SOLVERS.md#val-clpqinf) | `state * ((int * Rational.t) list * Rational.t) -> RationalSimplex.opt_result` |
| val | [`clpqMaximize`](../sig/PL_SOLVERS.md#val-clpqmaximize) | `state * ((int * Rational.t) list * Rational.t) -> bool` |
| val | [`clpqMinimize`](../sig/PL_SOLVERS.md#val-clpqminimize) | `state * ((int * Rational.t) list * Rational.t) -> bool` |
| val | [`clpqProject`](../sig/PL_SOLVERS.md#val-clpqproject) | `state * int list -> (((int * Rational.t) list * Rational.t) * RationalSimplex.rel) list` |
| val | [`clpqSup`](../sig/PL_SOLVERS.md#val-clpqsup) | `state * ((int * Rational.t) list * Rational.t) -> RationalSimplex.opt_result` |
| val | [`clprAdd`](../sig/PL_SOLVERS.md#val-clpradd) | `state * ((int * real) list * real) * FloatSimplex.rel -> bool` |
| val | [`clprBbInf`](../sig/PL_SOLVERS.md#val-clprbbinf) | `state * int list * ((int * real) list * real) * real -> (real * (int * real) list) option` |
| val | [`clprEntailed`](../sig/PL_SOLVERS.md#val-clprentailed) | `state * ((int * real) list * real) * FloatSimplex.rel -> bool` |
| val | [`clprFixed`](../sig/PL_SOLVERS.md#val-clprfixed) | `state * int -> real option` |
| val | [`clprFreshVar`](../sig/PL_SOLVERS.md#val-clprfreshvar) | `state -> int` |
| val | [`clprInf`](../sig/PL_SOLVERS.md#val-clprinf) | `state * ((int * real) list * real) -> FloatSimplex.opt_result` |
| val | [`clprMaximize`](../sig/PL_SOLVERS.md#val-clprmaximize) | `state * ((int * real) list * real) -> bool` |
| val | [`clprMinimize`](../sig/PL_SOLVERS.md#val-clprminimize) | `state * ((int * real) list * real) -> bool` |
| val | [`clprProject`](../sig/PL_SOLVERS.md#val-clprproject) | `state * int list -> (((int * real) list * real) * FloatSimplex.rel) list` |
| val | [`clprSup`](../sig/PL_SOLVERS.md#val-clprsup) | `state * ((int * real) list * real) -> FloatSimplex.opt_result` |
| val | [`create`](../sig/PL_SOLVERS.md#val-create) | `unit -> state` |
| val | [`isActive`](../sig/PL_SOLVERS.md#val-isactive) | `state -> bool` |
| val | [`restoreAll`](../sig/PL_SOLVERS.md#val-restoreall) | `state * mark -> unit` |
| val | [`restoreMark`](../sig/PL_SOLVERS.md#val-restoremark) | `state * int -> unit` |

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_solvers.sml; do not edit.</sub>
