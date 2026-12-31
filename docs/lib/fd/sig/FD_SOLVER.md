# signature FD_SOLVER

[Finite-domain constraint solver](../README.md) &rsaquo; Logic and solvers &rsaquo; **FD_SOLVER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 52 of 52 entries documented |
| Tests | not listed |
| Source | [lib/fd/fd\_solver\_sig.sml](../../../../lib/fd/fd_solver_sig.sml) |

## Synopsis

```sml
signature FD_SOLVER
structure FdSolver :> FD_SOLVER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FdSolver`](../str/FdSolver.md) |  | [lib/fd/fd\_solver.sml](../../../../lib/fd/fd_solver.sml) |

Finite-domain constraint satisfaction and optimization solver over
arbitrary-precision integers ([`IntInf.int`](../../basis/sig/INTEGER.md#type-int)).

[`FdSolver`](../str/FdSolver.md) maintains a trail-reversible constraint store with event-driven
propagation. Constraints cover linear and non-linear arithmetic, general
and specialized reification, Boolean connectives, and global constraints
([`allDifferent`](#val-alldifferent), Regin domain-consistent [`allDistinct`](#val-alldistinct), [`allDifferentExcept0`](#val-alldifferentexcept0),
flow-based [`globalCardinality`](#val-globalcardinality), [`count`](#val-count), [`element`](#val-element), [`inverse`](#val-inverse), [`tuplesIn`](#val-tuplesin),
[`tableNegated`](#val-tablenegated), [`cumulative`](#val-cumulative), [`diffn`](#val-diffn), [`pack`](#val-pack), [`reservoir`](#val-reservoir), [`deviation`](#val-deviation),
[`circuit`](#val-circuit), [`automaton`](#val-automaton), and [`lexChain`](#val-lexchain)), together with backtracking search
([`label`](#val-label)) and deterministic local search ([`localSearch`](#val-localsearch)).

**Equivalents** Google OR-Tools v10.0 `ortools/constraint_solver`; Gecode;
SICStus / SWI-Prolog `clpfd`.

## Contents

[Types](#types) &middot;
[Store lifecycle and backtracking](#store-lifecycle-and-backtracking) &middot;
[Variables and propagation](#variables-and-propagation) &middot;
[Arithmetic constraints](#arithmetic-constraints) &middot;
[Reification and Boolean constraints](#reification-and-boolean-constraints) &middot;
[Global constraints](#global-constraints) &middot;
[Search and branch-and-bound](#search-and-branch-and-bound)

## Interface

<pre>
signature FD_SOLVER =
sig
  type <a href="#type-store">store</a>
  type <a href="#type-var">var</a> = int
  datatype <a href="#type-rel">rel</a> =
      <a href="#con-eq">Eq</a>
    | <a href="#con-neq">Neq</a>
    | <a href="#con-lt">Lt</a>
    | <a href="#con-le">Le</a>
    | <a href="#con-gt">Gt</a>
    | <a href="#con-ge">Ge</a>
  datatype <a href="#type-var_sel">var_sel</a> =
      <a href="#con-leftmost">Leftmost</a>
    | <a href="#con-firstfail">FirstFail</a>
    | <a href="#con-firstfailconstrained">FirstFailConstrained</a>
    | <a href="#con-minbound">MinBound</a>
    | <a href="#con-maxbound">MaxBound</a>
  datatype <a href="#type-val_ord">val_ord</a> =
      <a href="#con-up">Up</a>
    | <a href="#con-down">Down</a>
    | <a href="#con-bisect">Bisect</a>
  datatype <a href="#type-obj">obj</a> =
      <a href="#con-noobj">NoObj</a>
    | <a href="#con-minimize">Minimize</a> of var
    | <a href="#con-maximize">Maximize</a> of var
  type <a href="#type-budget">budget</a> = {<a href="#fld-budget.maxpropsteps">maxPropSteps</a> : int, <a href="#fld-budget.maxsearchnodes">maxSearchNodes</a> : int}
  val <a href="#val-defaultbudget">defaultBudget</a> : budget
  exception <a href="#exn-budgetexceeded">BudgetExceeded</a> of string
  val <a href="#val-create">create</a> : unit -&gt; store
  val <a href="#val-checkpoint">checkpoint</a> : store -&gt; int
  val <a href="#val-restore">restore</a> : store * int -&gt; unit
  val <a href="#val-freshvar">freshVar</a> : store * FdDomain.t -&gt; var
  val <a href="#val-domain">domain</a> : store * var -&gt; FdDomain.t
  val <a href="#val-degree">degree</a> : store * var -&gt; int
  val <a href="#val-constraindomain">constrainDomain</a> : store * var * FdDomain.t -&gt; bool
  val <a href="#val-propagate">propagate</a> : store -&gt; bool
  val <a href="#val-propagatewithbudget">propagateWithBudget</a> : budget -&gt; store -&gt; bool
  val <a href="#val-linear">linear</a> : store * (IntInf.int * var) list * rel * IntInf.int -&gt; bool
  val <a href="#val-mul">mul</a> : store * var * var * var -&gt; bool
  val <a href="#val-divmod">divMod</a> : store * var * var * var * var -&gt; bool
  val <a href="#val-quotrem">quotRem</a> : store * var * var * var * var -&gt; bool
  val <a href="#val-absval">absVal</a> : store * var * var -&gt; bool
  val <a href="#val-reify">reify</a> : store * var * (store -&gt; bool) * (store -&gt; bool) -&gt; bool
  val <a href="#val-reifylinear">reifyLinear</a> : store * var * (IntInf.int * var) list * rel * IntInf.int -&gt; bool
  val <a href="#val-reifydomain">reifyDomain</a> : store * var * var * FdDomain.t -&gt; bool
  val <a href="#val-boolnot">boolNot</a> : store * var * var -&gt; bool
  val <a href="#val-booland">boolAnd</a> : store * var * var * var -&gt; bool
  val <a href="#val-boolor">boolOr</a> : store * var * var * var -&gt; bool
  val <a href="#val-boolxor">boolXor</a> : store * var * var * var -&gt; bool
  val <a href="#val-boolimp">boolImp</a> : store * var * var * var -&gt; bool
  val <a href="#val-boolequiv">boolEquiv</a> : store * var * var * var -&gt; bool
  val <a href="#val-alldifferent">allDifferent</a> : store * var list -&gt; bool
  val <a href="#val-alldistinct">allDistinct</a> : store * var list -&gt; bool
  val <a href="#val-globalcardinality">globalCardinality</a> : store * var list * (IntInf.int * var) list * bool -&gt; bool
  val <a href="#val-element">element</a> : store * var * var vector * var -&gt; bool
  val <a href="#val-tuplesin">tuplesIn</a> : store * var list list * IntInf.int list list -&gt; bool
  val <a href="#val-cumulative">cumulative</a> : store * {<a href="#fld-cumulative.start">start</a> : var, <a href="#fld-cumulative.dur">dur</a> : var, <a href="#fld-cumulative.end_">end_</a> : var, <a href="#fld-cumulative.height">height</a> : var} list * var -&gt; bool
  val <a href="#val-circuit">circuit</a> : store * var vector -&gt; bool
  val <a href="#val-automaton">automaton</a> : store * var list * int * int list * (int * IntInf.int * int) list -&gt; bool
  val <a href="#val-lexchain">lexChain</a> : store * var list list -&gt; bool
  val <a href="#val-inverse">inverse</a> : store * var vector * var vector -&gt; bool
  val <a href="#val-tablenegated">tableNegated</a> : store * var list * IntInf.int list list -&gt; bool
  val <a href="#val-diffn">diffn</a> : store * {<a href="#fld-diffn.x">x</a> : var, <a href="#fld-diffn.dx">dx</a> : var, <a href="#fld-diffn.y">y</a> : var, <a href="#fld-diffn.dy">dy</a> : var} list -&gt; bool
  val <a href="#val-pack">pack</a> : store * {<a href="#fld-pack.bins">bins</a> : var vector, <a href="#fld-pack.weights">weights</a> : IntInf.int vector, <a href="#fld-pack.loads">loads</a> : var vector} -&gt; bool
  val <a href="#val-reservoir">reservoir</a> : store * {<a href="#fld-reservoir.minlevel">minLevel</a> : IntInf.int, <a href="#fld-reservoir.maxlevel">maxLevel</a> : IntInf.int,
                           <a href="#fld-reservoir.events">events</a> : {time : var, change : IntInf.int, active : var option} list} -&gt; bool
  val <a href="#val-count">count</a> : store * var list * IntInf.int * var -&gt; bool
  val <a href="#val-deviation">deviation</a> : store * var list * var * var -&gt; bool
  val <a href="#val-alldifferentexcept0">allDifferentExcept0</a> : store * var list -&gt; bool
  val <a href="#val-label">label</a> : store * {<a href="#fld-label.vars">vars</a> : var list, <a href="#fld-label.sel">sel</a> : var_sel, <a href="#fld-label.ord">ord</a> : val_ord, <a href="#fld-label.obj">obj</a> : obj}
              -&gt; ((var * IntInf.int) list -&gt; bool) -&gt; unit
  val <a href="#val-labelwithbudget">labelWithBudget</a> : budget -&gt; store * {<a href="#fld-labelwithbudget.vars">vars</a> : var list, <a href="#fld-labelwithbudget.sel">sel</a> : var_sel, <a href="#fld-labelwithbudget.ord">ord</a> : val_ord, <a href="#fld-labelwithbudget.obj">obj</a> : obj}
                        -&gt; ((var * IntInf.int) list -&gt; bool) -&gt; unit
  val <a href="#val-localsearch">localSearch</a> : store * {<a href="#fld-localsearch.vars">vars</a> : var list, <a href="#fld-localsearch.initial">initial</a> : IntInf.int vector, <a href="#fld-localsearch.obj">obj</a> : var,
                             <a href="#fld-localsearch.neighbors">neighbors</a> : IntInf.int vector -&gt; IntInf.int vector list,
                             <a href="#fld-localsearch.maxsteps">maxSteps</a> : int} -&gt; (IntInf.int vector * IntInf.int) option
end
</pre>

## Types

### <a name="type-store"></a>`store`

```sml
type store
```

A mutable, trail-reversible finite-domain constraint store.

### <a name="type-var"></a>`var`

```sml
type var = int
```

A zero-based integer identifier for a finite-domain variable in a store.

### <a name="type-rel"></a>`rel`

```sml
datatype rel =
    Eq
  | Neq
  | Lt
  | Le
  | Gt
  | Ge
```

Relational operator for linear arithmetic constraints.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-eq"></a>`Eq` |  | equality (`=`) |
| <a name="con-neq"></a>`Neq` |  | disequality (`<>`) |
| <a name="con-lt"></a>`Lt` |  | strict less-than (`<`) |
| <a name="con-le"></a>`Le` |  | less-than-or-equal (`<=`) |
| <a name="con-gt"></a>`Gt` |  | strict greater-than (`>`) |
| <a name="con-ge"></a>`Ge` |  | greater-than-or-equal (`>=`) |

### <a name="type-var_sel"></a>`var_sel`

```sml
datatype var_sel =
    Leftmost
  | FirstFail
  | FirstFailConstrained
  | MinBound
  | MaxBound
```

Variable-selection heuristic for [`label`](#val-label).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-leftmost"></a>`Leftmost` |  | first unfixed variable in list order |
| <a name="con-firstfail"></a>`FirstFail` |  | unfixed variable with smallest domain size |
| <a name="con-firstfailconstrained"></a>`FirstFailConstrained` |  | smallest domain size, breaking ties by largest [`degree`](#val-degree) |
| <a name="con-minbound"></a>`MinBound` |  | unfixed variable with smallest lower bound |
| <a name="con-maxbound"></a>`MaxBound` |  | unfixed variable with largest upper bound |

### <a name="type-val_ord"></a>`val_ord`

```sml
datatype val_ord =
    Up
  | Down
  | Bisect
```

Value-ordering strategy for branching on a selected variable in [`label`](#val-label).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-up"></a>`Up` |  | try values from smallest to largest |
| <a name="con-down"></a>`Down` |  | try values from largest to smallest |
| <a name="con-bisect"></a>`Bisect` |  | recursively bisect `[lo, mid]` then `[mid + 1, hi]` |

### <a name="type-obj"></a>`obj`

```sml
datatype obj =
    NoObj
  | Minimize of var
  | Maximize of var
```

Optimization objective for branch-and-bound search in [`label`](#val-label).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-noobj"></a>`NoObj` |  | satisfaction only, enumerate solutions |
| <a name="con-minimize"></a>`Minimize` | `var` | branch-and-bound minimizing the given variable |
| <a name="con-maximize"></a>`Maximize` | `var` | branch-and-bound maximizing the given variable |

### <a name="type-budget"></a>`budget`

```sml
type budget = {maxPropSteps : int, maxSearchNodes : int}
```

Resource limits on propagation steps and search nodes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.maxpropsteps"></a>`maxPropSteps` | `int` |  |
| <a name="fld-budget.maxsearchnodes"></a>`maxSearchNodes` | `int` |  |

### <a name="val-defaultbudget"></a>`defaultBudget`

```sml
val defaultBudget : budget
```

Default resource limits `(1000000, 1000000)`.

### <a name="exn-budgetexceeded"></a>`BudgetExceeded`

```sml
exception BudgetExceeded of string
```

Raised when propagation or search exceeds a configured resource budget.

## Store lifecycle and backtracking

### <a name="val-create"></a>`create`

```sml
val create : unit -> store
```

`create ()` creates a fresh, empty constraint store.

### <a name="val-checkpoint"></a>`checkpoint`

```sml
val checkpoint : store -> int
```

`checkpoint st` records a reversible trail mark for `st`.

### <a name="val-restore"></a>`restore`

```sml
val restore : store * int -> unit
```

`restore (st, mark)` restores `st` to the exact state at `mark`.

Undoes domain narrowings, newly allocated variables, posted propagators,
entailment deactivations, failure flags, and internal propagator state.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `mark` is negative or past the current trail top.

## Variables and propagation

### <a name="val-freshvar"></a>`freshVar`

```sml
val freshVar : store * FdDomain.t -> var
```

`freshVar (st, dom)` allocates a new variable in `st` with initial domain `dom`.

### <a name="val-domain"></a>`domain`

```sml
val domain : store * var -> FdDomain.t
```

`domain (st, v)` is the current domain of variable `v` in `st`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `v` is not a live variable in `st`.

### <a name="val-degree"></a>`degree`

```sml
val degree : store * var -> int
```

`degree (st, v)` is the number of active propagators attached to `v` in `st`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `v` is not a live variable in `st`.

### <a name="val-constraindomain"></a>`constrainDomain`

```sml
val constrainDomain : store * var * FdDomain.t -> bool
```

`constrainDomain (st, v, dom)` intersects `v`'s domain with `dom` and propagates.

Returns `true` if `st` remains consistent, or `false` on failure.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `v` is not a live variable in `st`.

### <a name="val-propagate"></a>`propagate`

```sml
val propagate : store -> bool
```

`propagate st` runs all queued propagators in `st` to a fixpoint.

Returns `true` if `st` is consistent, or `false` if a failure was detected.

**Raises** [`BudgetExceeded`](#exn-budgetexceeded) if [`defaultBudget`](#val-defaultbudget) propagation steps are exceeded.

### <a name="val-propagatewithbudget"></a>`propagateWithBudget`

```sml
val propagateWithBudget : budget -> store -> bool
```

`propagateWithBudget budget st` runs queued propagators in `st` under `budget`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `budget` has negative fields, or [`BudgetExceeded`](#exn-budgetexceeded) if
`maxPropSteps` is exceeded.

## Arithmetic constraints

### <a name="val-linear"></a>`linear`

```sml
val linear : store * (IntInf.int * var) list * rel * IntInf.int -> bool
```

`linear (st, terms, rel, rhs)` posts `sum (c * v) rel rhs` and propagates.

Enforces bounds consistency over arbitrary-precision [`IntInf.int`](../../basis/sig/INTEGER.md#type-int)
coefficients, plus domain consistency for unit-coefficient binary
equalities and GCD divisibility checks.

### <a name="val-mul"></a>`mul`

```sml
val mul : store * var * var * var -> bool
```

`mul (st, x, y, z)` posts `x * y = z` and propagates.

### <a name="val-divmod"></a>`divMod`

```sml
val divMod : store * var * var * var * var -> bool
```

`divMod (st, x, y, q, r)` posts floored division `(q, r) = IntInf.divMod (x, y)` with `y <> 0`.

### <a name="val-quotrem"></a>`quotRem`

```sml
val quotRem : store * var * var * var * var -> bool
```

`quotRem (st, x, y, q, r)` posts truncated division `(q, r) = IntInf.quotRem (x, y)` with `y <> 0`.

### <a name="val-absval"></a>`absVal`

```sml
val absVal : store * var * var -> bool
```

`absVal (st, x, y)` posts `|x| = y` with domain consistency and propagates.

## Reification and Boolean constraints

### <a name="val-reify"></a>`reify`

```sml
val reify : store * var * (store -> bool) * (store -> bool) -> bool
```

`reify (st, b, postPos, postNeg)` reifies `b = 1 <=> postPos` and `b = 0 <=> postNeg`.

Constrains `b` to `0..1`, discovers referenced variables automatically,
and propagates in both directions via speculative probing.

### <a name="val-reifylinear"></a>`reifyLinear`

```sml
val reifyLinear : store * var * (IntInf.int * var) list * rel * IntInf.int -> bool
```

`reifyLinear (st, b, terms, rel, rhs)` reifies `b = 1 <=> sum (c * v) rel rhs`.

### <a name="val-reifydomain"></a>`reifyDomain`

```sml
val reifyDomain : store * var * var * FdDomain.t -> bool
```

`reifyDomain (st, b, x, dom)` reifies `b = 1 <=> x in dom`.

### <a name="val-boolnot"></a>`boolNot`

```sml
val boolNot : store * var * var -> bool
```

`boolNot (st, x, y)` constrains Boolean variables `x, y in 0..1` with `y = not x`.

### <a name="val-booland"></a>`boolAnd`

```sml
val boolAnd : store * var * var * var -> bool
```

`boolAnd (st, r, x, y)` constrains Boolean variables with `r <=> (x and y)`.

### <a name="val-boolor"></a>`boolOr`

```sml
val boolOr : store * var * var * var -> bool
```

`boolOr (st, r, x, y)` constrains Boolean variables with `r <=> (x or y)`.

### <a name="val-boolxor"></a>`boolXor`

```sml
val boolXor : store * var * var * var -> bool
```

`boolXor (st, r, x, y)` constrains Boolean variables with `r <=> (x xor y)`.

### <a name="val-boolimp"></a>`boolImp`

```sml
val boolImp : store * var * var * var -> bool
```

`boolImp (st, r, x, y)` constrains Boolean variables with `r <=> (x => y)`.

### <a name="val-boolequiv"></a>`boolEquiv`

```sml
val boolEquiv : store * var * var * var -> bool
```

`boolEquiv (st, r, x, y)` constrains Boolean variables with `r <=> (x <=> y)`.

## Global constraints

### <a name="val-alldifferent"></a>`allDifferent`

```sml
val allDifferent : store * var list -> bool
```

`allDifferent (st, vars)` constrains all variables in `vars` to be pairwise distinct.

Performs singleton value-removal propagation.

### <a name="val-alldistinct"></a>`allDistinct`

```sml
val allDistinct : store * var list -> bool
```

`allDistinct (st, vars)` constrains all variables in `vars` to be pairwise distinct.

Uses Regin's (1994) domain-consistent filtering via Hopcroft-Karp
maximum bipartite matching and Tarjan SCCs on the residual graph, with
Hall-interval bounds fallback when variables are unbounded or very wide.

### <a name="val-globalcardinality"></a>`globalCardinality`

```sml
val globalCardinality : store * var list * (IntInf.int * var) list * bool -> bool
```

`globalCardinality (st, vars, counts, closed)` constrains value occurrence counts in `vars`.

Each pair `(k, c)` in `counts` constrains `c` to equal the number of
variables in `vars` assigned `k`. When `closed` is `true`, every
variable in `vars` must take one of the keys in `counts`. Uses counting
bounds plus network-flow and residual-SCC filtering.

### <a name="val-element"></a>`element`

```sml
val element : store * var * var vector * var -> bool
```

`element (st, idx, arr, valVar)` constrains 1-based lookup `arr[idx] = valVar`.

Constrains `idx` to `1..Vector.length arr` and maintains bidirectional
domain consistency.

### <a name="val-tuplesin"></a>`tuplesIn`

```sml
val tuplesIn : store * var list list * IntInf.int list list -> bool
```

`tuplesIn (st, rows, tuples)` constrains every row in `rows` to belong to `tuples`.

Maintains domain consistency via trail-reversible STR2 active-tuple
filtering.

### <a name="val-cumulative"></a>`cumulative`

```sml
val cumulative : store * {start : var, dur : var, end_ : var, height : var} list * var -> bool
```

`cumulative (st, tasks, limit)` constrains cumulative resource usage to at most `limit`.

Enforces `dur >= 0`, `height >= 0`, `limit >= 0`, `start + dur = end_`,
compulsory-part time-table pruning, and energetic overload checks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cumulative.start"></a>`start` | `var` |  |
| <a name="fld-cumulative.dur"></a>`dur` | `var` |  |
| <a name="fld-cumulative.end_"></a>`end_` | `var` |  |
| <a name="fld-cumulative.height"></a>`height` | `var` |  |

### <a name="val-circuit"></a>`circuit`

```sml
val circuit : store * var vector -> bool
```

`circuit (st, succs)` constrains `succs` to form a single 1-based Hamiltonian cycle.

Enforces [`allDistinct`](#val-alldistinct), no self-loops (for length at least 2), subtour
elimination on fixed chains, and strong connectivity of the domain graph.

### <a name="val-automaton"></a>`automaton`

```sml
val automaton : store * var list * int * int list * (int * IntInf.int * int) list -> bool
```

`automaton (st, vars, startState, acceptStates, transitions)` constrains `vars` to an automaton language.

Each transition `(fromState, sym, toState)` allows moving from
`fromState` to `toState` on symbol `sym`. Uses layered forward/backward
reachability for full domain consistency on both DFAs and NFAs.

### <a name="val-lexchain"></a>`lexChain`

```sml
val lexChain : store * var list list -> bool
```

`lexChain (st, rows)` constrains consecutive rows in `rows` to be lexicographically non-decreasing.

Uses linear-time domain-consistent lexicographic propagation for each
adjacent pair of rows.

### <a name="val-inverse"></a>`inverse`

```sml
val inverse : store * var vector * var vector -> bool
```

`inverse (st, f, inv)` enforces 0-based bijection channeling `f[i] = j <=> inv[j] = i`.

Constrains both vectors to equal length and domain `0..n - 1`, posts
domain-consistent [`allDistinct`](#val-alldistinct), and maintains bidirectional value
channeling.

**Equivalents** OR-Tools `AddInverse`; MiniZinc [`inverse`](#val-inverse).

### <a name="val-tablenegated"></a>`tableNegated`

```sml
val tableNegated : store * var list * IntInf.int list list -> bool
```

`tableNegated (st, vars, forbidden)` forbids every tuple listed in `forbidden` for `vars`.

Maintains domain consistency via trail-reversible active-tuple support
counting.

**Equivalents** OR-Tools `AddForbiddenAssignments` / negated `Table`.

### <a name="val-diffn"></a>`diffn`

```sml
val diffn : store * {x : var, dx : var, y : var, dy : var} list -> bool
```

`diffn (st, rects)` constrains 2D rectangles `[x, x + dx) x [y, y + dy)` to be pairwise disjoint.

Enforces `dx >= 0` and `dy >= 0`, ignores empty zero-width or zero-height
rectangles, and performs pairwise mandatory-overlap pruning, compulsory-part
carving, and 2D bounding-box / slice overload checks.

**Equivalents** OR-Tools `MakeNonOverlappingBoxesConstraint` ([`diffn`](#val-diffn)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diffn.x"></a>`x` | `var` |  |
| <a name="fld-diffn.dx"></a>`dx` | `var` |  |
| <a name="fld-diffn.y"></a>`y` | `var` |  |
| <a name="fld-diffn.dy"></a>`dy` | `var` |  |

### <a name="val-pack"></a>`pack`

```sml
val pack : store * {bins : var vector, weights : IntInf.int vector, loads : var vector} -> bool
```

`pack (st, {bins, weights, loads})` enforces 1D bin packing across `loads` bins.

Constrains every `bins[i]` to `0..numBins - 1` and every `loads[b]` to the
sum of `weights[i]` assigned to bin `b`, with total load conservation,
min/max load bounds, item elimination, and bounded subset-sum pruning.

**Equivalents** OR-Tools `MakePack` (`ortools/constraint_solver/pack.cc`).

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `Vector.length weights <> Vector.length bins`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pack.bins"></a>`bins` | `var vector` |  |
| <a name="fld-pack.weights"></a>`weights` | `IntInf.int vector` |  |
| <a name="fld-pack.loads"></a>`loads` | `var vector` |  |

### <a name="val-reservoir"></a>`reservoir`

```sml
val reservoir : store * {minLevel : IntInf.int, maxLevel : IntInf.int,
                         events : {time : var, change : IntInf.int, active : var option} list} -> bool
```

`reservoir (st, {minLevel, maxLevel, events})` maintains cumulative reservoir levels in `[minLevel, maxLevel]`.

Starting from level `0`, at every time `t` the sum of `change` over all
active events with `time <= t` must remain in `[minLevel, maxLevel]`.
Performs time-indexed min/max envelope propagation on event times and
optional activity flags.

**Equivalents** OR-Tools `AddReservoirConstraint`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reservoir.minlevel"></a>`minLevel` | `IntInf.int` |  |
| <a name="fld-reservoir.maxlevel"></a>`maxLevel` | `IntInf.int` |  |
| <a name="fld-reservoir.events"></a>`events` | `{time : var, change : IntInf.int, active : var option} list` |  |

### <a name="val-count"></a>`count`

```sml
val count : store * var list * IntInf.int * var -> bool
```

`count (st, vars, target, cnt)` constrains `cnt` to the number of variables in `vars` equal to `target`.

Maintains exact mandatory and possible occurrence bounds with domain
consistency.

**Equivalents** OR-Tools `MakeCount`; MiniZinc `count_eq`.

### <a name="val-deviation"></a>`deviation`

```sml
val deviation : store * var list * var * var -> bool
```

`deviation (st, vars, sumVar, devVar)` enforces `sum vars = sumVar` and `sum |n * x_i - sumVar| <= devVar`.

Enforces `devVar >= 0`, exact sum conservation, general interval bounds,
and Schaus minimal-deviation / variable-bound propagation whenever
`sumVar` is fixed.

**Equivalents** OR-Tools `MakeDeviation` (`ortools/constraint_solver/deviation.cc`).

### <a name="val-alldifferentexcept0"></a>`allDifferentExcept0`

```sml
val allDifferentExcept0 : store * var list -> bool
```

`allDifferentExcept0 (st, vars)` constrains all non-zero variables in `vars` to be pairwise distinct.

Zero may repeat arbitrarily; uses singleton removal plus sentinel-expanded
bipartite matching and residual SCCs for domain consistency on bounded
domains.

**Equivalents** OR-Tools `MakeAllDifferentExcept` (value `0`); MiniZinc `alldifferent_except_0`.

## Search and branch-and-bound

### <a name="val-label"></a>`label`

```sml
val label : store * {vars : var list, sel : var_sel, ord : val_ord, obj : obj}
            -> ((var * IntInf.int) list -> bool) -> unit
```

`label (st, {vars, sel, ord, obj}) onSolution` searches for solutions over `vars`.

Invokes `onSolution` with `(var * IntInf.int)` bindings in `vars` order
for each solution (or each strictly improving incumbent under [`Minimize`](#con-minimize)
or [`Maximize`](#con-maximize)). Search continues while `onSolution` returns `true` and
stops when it returns `false`. Restores `st` to its entry state before
returning.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if branching encounters an unbounded variable for `ord`,
or [`BudgetExceeded`](#exn-budgetexceeded) if [`defaultBudget`](#val-defaultbudget) is exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-label.vars"></a>`vars` | `var list` |  |
| <a name="fld-label.sel"></a>`sel` | `var_sel` |  |
| <a name="fld-label.ord"></a>`ord` | `val_ord` |  |
| <a name="fld-label.obj"></a>`obj` | `obj` |  |

### <a name="val-labelwithbudget"></a>`labelWithBudget`

```sml
val labelWithBudget : budget -> store * {vars : var list, sel : var_sel, ord : val_ord, obj : obj}
                      -> ((var * IntInf.int) list -> bool) -> unit
```

`labelWithBudget budget (st, opts) onSolution` searches under `budget`.

Restores `st` to its entry state before returning or raising
[`BudgetExceeded`](#exn-budgetexceeded).

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `budget` has negative fields or branching encounters
an unbounded variable for [`ord`](../../basis/sig/CHAR.md#val-ord), or [`BudgetExceeded`](#exn-budgetexceeded) if `maxPropSteps` or
`maxSearchNodes` is exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-labelwithbudget.vars"></a>`vars` | `var list` |  |
| <a name="fld-labelwithbudget.sel"></a>`sel` | `var_sel` |  |
| <a name="fld-labelwithbudget.ord"></a>`ord` | `val_ord` |  |
| <a name="fld-labelwithbudget.obj"></a>`obj` | `obj` |  |

### <a name="val-localsearch"></a>`localSearch`

```sml
val localSearch : store * {vars : var list, initial : IntInf.int vector, obj : var,
                           neighbors : IntInf.int vector -> IntInf.int vector list,
                           maxSteps : int} -> (IntInf.int vector * IntInf.int) option
```

`localSearch (st, {vars, initial, obj, neighbors, maxSteps})` runs deterministic hill-climbing minimizing `obj`.

Verifies full store feasibility of `initial` and each candidate from
`neighbors` via [`checkpoint`](#val-checkpoint), domain fixing, [`propagate`](#val-propagate), and [`restore`](#val-restore),
leaving `st` unchanged on return. Returns `NONE` if `initial` is
infeasible, or `SOME (bestAssignment, bestObj)` after at most `maxSteps`
strictly improving steepest-descent moves.

**Equivalents** OR-Tools `LocalSearchPhase` (`ortools/constraint_solver/local_search.cc`).

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `Vector.length initial <> List.length vars` or `maxSteps < 0`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `obj` or any variable in `vars` is not live in `st`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-localsearch.vars"></a>`vars` | `var list` |  |
| <a name="fld-localsearch.initial"></a>`initial` | `IntInf.int vector` |  |
| <a name="fld-localsearch.obj"></a>`obj` | `var` |  |
| <a name="fld-localsearch.neighbors"></a>`neighbors` | `IntInf.int vector -> IntInf.int vector list` |  |
| <a name="fld-localsearch.maxsteps"></a>`maxSteps` | `int` |  |

---

<sub>Generated by runedoc from lib/fd/fd\_solver\_sig.sml; do not edit.</sub>
