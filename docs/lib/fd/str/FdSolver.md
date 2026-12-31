# structure FdSolver

[Finite-domain constraint solver](../README.md) &rsaquo; Logic and solvers &rsaquo; [Structures](../structures.md) &rsaquo; **FdSolver**

|  |  |
| --- | --- |
| Signature | [`FD_SOLVER`](../sig/FD_SOLVER.md) |
| Status | required |
| Members | 52 |
| Tests | not listed |
| Source | [lib/fd/fd\_solver.sml](../../../../lib/fd/fd_solver.sml) |

## Synopsis

```sml
structure FdSolver :> FD_SOLVER
```

## Members

What each means is on [`FD_SOLVER`](../sig/FD_SOLVER.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/FD_SOLVER.md#type-budget) | `{maxPropSteps : int, maxSearchNodes : int}` |
| datatype | [`obj`](../sig/FD_SOLVER.md#type-obj) | `NoObj` &#124; `Minimize` &#124; `Maximize` |
| datatype | [`rel`](../sig/FD_SOLVER.md#type-rel) | `Eq` &#124; `Neq` &#124; `Lt` &#124; `Le` &#124; `Gt` &#124; `Ge` |
| type | [`store`](../sig/FD_SOLVER.md#type-store) | *a type of its own* |
| datatype | [`val_ord`](../sig/FD_SOLVER.md#type-val_ord) | `Up` &#124; `Down` &#124; `Bisect` |
| type | [`var`](../sig/FD_SOLVER.md#type-var) | `int` |
| datatype | [`var_sel`](../sig/FD_SOLVER.md#type-var_sel) | `Leftmost` &#124; `FirstFail` &#124; `FirstFailConstrained` &#124; `MinBound` &#124; `MaxBound` |
| exception | [`BudgetExceeded`](../sig/FD_SOLVER.md#exn-budgetexceeded) | `of string` |
| val | [`absVal`](../sig/FD_SOLVER.md#val-absval) | `store * int * int -> bool` |
| val | [`allDifferent`](../sig/FD_SOLVER.md#val-alldifferent) | `store * int list -> bool` |
| val | [`allDifferentExcept0`](../sig/FD_SOLVER.md#val-alldifferentexcept0) | `store * int list -> bool` |
| val | [`allDistinct`](../sig/FD_SOLVER.md#val-alldistinct) | `store * int list -> bool` |
| val | [`automaton`](../sig/FD_SOLVER.md#val-automaton) | `store * int list * int * int list * (int * IntInf.int * int) list -> bool` |
| val | [`boolAnd`](../sig/FD_SOLVER.md#val-booland) | `store * int * int * int -> bool` |
| val | [`boolEquiv`](../sig/FD_SOLVER.md#val-boolequiv) | `store * int * int * int -> bool` |
| val | [`boolImp`](../sig/FD_SOLVER.md#val-boolimp) | `store * int * int * int -> bool` |
| val | [`boolNot`](../sig/FD_SOLVER.md#val-boolnot) | `store * int * int -> bool` |
| val | [`boolOr`](../sig/FD_SOLVER.md#val-boolor) | `store * int * int * int -> bool` |
| val | [`boolXor`](../sig/FD_SOLVER.md#val-boolxor) | `store * int * int * int -> bool` |
| val | [`checkpoint`](../sig/FD_SOLVER.md#val-checkpoint) | `store -> int` |
| val | [`circuit`](../sig/FD_SOLVER.md#val-circuit) | `store * int vector -> bool` |
| val | [`constrainDomain`](../sig/FD_SOLVER.md#val-constraindomain) | `store * int * FdDomain.t -> bool` |
| val | [`count`](../sig/FD_SOLVER.md#val-count) | `store * int list * IntInf.int * int -> bool` |
| val | [`create`](../sig/FD_SOLVER.md#val-create) | `unit -> store` |
| val | [`cumulative`](../sig/FD_SOLVER.md#val-cumulative) | `store * {dur : int, end_ : int, height : int, start : int} list * int -> bool` |
| val | [`defaultBudget`](../sig/FD_SOLVER.md#val-defaultbudget) | `budget` |
| val | [`degree`](../sig/FD_SOLVER.md#val-degree) | `store * int -> int` |
| val | [`deviation`](../sig/FD_SOLVER.md#val-deviation) | `store * int list * int * int -> bool` |
| val | [`diffn`](../sig/FD_SOLVER.md#val-diffn) | `store * {dx : int, dy : int, x : int, y : int} list -> bool` |
| val | [`divMod`](../sig/FD_SOLVER.md#val-divmod) | `store * int * int * int * int -> bool` |
| val | [`domain`](../sig/FD_SOLVER.md#val-domain) | `store * int -> FdDomain.t` |
| val | [`element`](../sig/FD_SOLVER.md#val-element) | `store * int * int vector * int -> bool` |
| val | [`freshVar`](../sig/FD_SOLVER.md#val-freshvar) | `store * FdDomain.t -> int` |
| val | [`globalCardinality`](../sig/FD_SOLVER.md#val-globalcardinality) | `store * int list * (IntInf.int * int) list * bool -> bool` |
| val | [`inverse`](../sig/FD_SOLVER.md#val-inverse) | `store * int vector * int vector -> bool` |
| val | [`label`](../sig/FD_SOLVER.md#val-label) | `store * {obj : obj, ord : val_ord, sel : var_sel, vars : int list} -> ((int * IntInf.int) list -> bool) -> unit` |
| val | [`labelWithBudget`](../sig/FD_SOLVER.md#val-labelwithbudget) | `budget -> store * {obj : obj, ord : val_ord, sel : var_sel, vars : int list} -> ((int * IntInf.int) list -> bool) -> unit` |
| val | [`lexChain`](../sig/FD_SOLVER.md#val-lexchain) | `store * int list list -> bool` |
| val | [`linear`](../sig/FD_SOLVER.md#val-linear) | `store * (IntInf.int * int) list * rel * IntInf.int -> bool` |
| val | [`localSearch`](../sig/FD_SOLVER.md#val-localsearch) | `store * {initial : IntInf.int vector, maxSteps : int, neighbors : IntInf.int vector -> IntInf.int vector list, obj : int, vars : int list} -> (IntInf.int vector * IntInf.int) option` |
| val | [`mul`](../sig/FD_SOLVER.md#val-mul) | `store * int * int * int -> bool` |
| val | [`pack`](../sig/FD_SOLVER.md#val-pack) | `store * {bins : int vector, loads : int vector, weights : IntInf.int vector} -> bool` |
| val | [`propagate`](../sig/FD_SOLVER.md#val-propagate) | `store -> bool` |
| val | [`propagateWithBudget`](../sig/FD_SOLVER.md#val-propagatewithbudget) | `budget -> store -> bool` |
| val | [`quotRem`](../sig/FD_SOLVER.md#val-quotrem) | `store * int * int * int * int -> bool` |
| val | [`reify`](../sig/FD_SOLVER.md#val-reify) | `store * int * (store -> bool) * (store -> bool) -> bool` |
| val | [`reifyDomain`](../sig/FD_SOLVER.md#val-reifydomain) | `store * int * int * FdDomain.t -> bool` |
| val | [`reifyLinear`](../sig/FD_SOLVER.md#val-reifylinear) | `store * int * (IntInf.int * int) list * rel * IntInf.int -> bool` |
| val | [`reservoir`](../sig/FD_SOLVER.md#val-reservoir) | `store * {events : {active : int option, change : IntInf.int, time : int} list, maxLevel : IntInf.int, minLevel : IntInf.int} -> bool` |
| val | [`restore`](../sig/FD_SOLVER.md#val-restore) | `store * int -> unit` |
| val | [`tableNegated`](../sig/FD_SOLVER.md#val-tablenegated) | `store * int list * IntInf.int list list -> bool` |
| val | [`tuplesIn`](../sig/FD_SOLVER.md#val-tuplesin) | `store * int list list * IntInf.int list list -> bool` |

---

<sub>Generated by runedoc from lib/fd/fd\_solver.sml; do not edit.</sub>
