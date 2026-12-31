(* Finite-domain constraint satisfaction and optimization solver over
   arbitrary-precision integers (`IntInf.int`).

   `FdSolver` maintains a trail-reversible constraint store with event-driven
   propagation. Constraints cover linear and non-linear arithmetic, general
   and specialized reification, Boolean connectives, and global constraints
   (`allDifferent`, Regin domain-consistent `allDistinct`, `allDifferentExcept0`,
   flow-based `globalCardinality`, `count`, `element`, `inverse`, `tuplesIn`,
   `tableNegated`, `cumulative`, `diffn`, `pack`, `reservoir`, `deviation`,
   `circuit`, `automaton`, and `lexChain`), together with backtracking search
   (`label`) and deterministic local search (`localSearch`).

   Area: Logic and solvers

   Equivalents: Google OR-Tools v10.0 `ortools/constraint_solver`; Gecode;
   SICStus / SWI-Prolog `clpfd`. *)
signature FD_SOLVER =
sig
  (* ---- Types ---- *)

  (* A mutable, trail-reversible finite-domain constraint store. *)
  type store

  (* A zero-based integer identifier for a finite-domain variable in a store. *)
  type var = int

  (* Relational operator for linear arithmetic constraints. *)
  datatype rel =
      Eq                        (* equality (`=`) *)
    | Neq                       (* disequality (`<>`) *)
    | Lt                        (* strict less-than (`<`) *)
    | Le                        (* less-than-or-equal (`<=`) *)
    | Gt                        (* strict greater-than (`>`) *)
    | Ge                        (* greater-than-or-equal (`>=`) *)

  (* Variable-selection heuristic for `label`. *)
  datatype var_sel =
      Leftmost                  (* first unfixed variable in list order *)
    | FirstFail                 (* unfixed variable with smallest domain size *)
    | FirstFailConstrained      (* smallest domain size, breaking ties by largest `degree` *)
    | MinBound                  (* unfixed variable with smallest lower bound *)
    | MaxBound                  (* unfixed variable with largest upper bound *)

  (* Value-ordering strategy for branching on a selected variable in `label`. *)
  datatype val_ord =
      Up                        (* try values from smallest to largest *)
    | Down                      (* try values from largest to smallest *)
    | Bisect                    (* recursively bisect `[lo, mid]` then `[mid + 1, hi]` *)

  (* Optimization objective for branch-and-bound search in `label`. *)
  datatype obj =
      NoObj                     (* satisfaction only, enumerate solutions *)
    | Minimize of var           (* branch-and-bound minimizing the given variable *)
    | Maximize of var           (* branch-and-bound maximizing the given variable *)

  (* Resource limits on propagation steps and search nodes. *)
  type budget = {maxPropSteps : int, maxSearchNodes : int}

  (* Default resource limits `(1000000, 1000000)`. *)
  val defaultBudget : budget

  (* Raised when propagation or search exceeds a configured resource budget. *)
  exception BudgetExceeded of string

  (* ---- Store lifecycle and backtracking ---- *)

  (* `create ()` creates a fresh, empty constraint store. *)
  val create : unit -> store

  (* `checkpoint st` records a reversible trail mark for `st`. *)
  val checkpoint : store -> int

  (* `restore (st, mark)` restores `st` to the exact state at `mark`.

     Undoes domain narrowings, newly allocated variables, posted propagators,
     entailment deactivations, failure flags, and internal propagator state.

     Raises: `Domain` if `mark` is negative or past the current trail top. *)
  val restore : store * int -> unit

  (* ---- Variables and propagation ---- *)

  (* `freshVar (st, dom)` allocates a new variable in `st` with initial domain `dom`. *)
  val freshVar : store * FdDomain.t -> var

  (* `domain (st, v)` is the current domain of variable `v` in `st`.

     Raises: `Subscript` if `v` is not a live variable in `st`. *)
  val domain : store * var -> FdDomain.t

  (* `degree (st, v)` is the number of active propagators attached to `v` in `st`.

     Raises: `Subscript` if `v` is not a live variable in `st`. *)
  val degree : store * var -> int

  (* `constrainDomain (st, v, dom)` intersects `v`'s domain with `dom` and propagates.

     Returns `true` if `st` remains consistent, or `false` on failure.

     Raises: `Subscript` if `v` is not a live variable in `st`. *)
  val constrainDomain : store * var * FdDomain.t -> bool

  (* `propagate st` runs all queued propagators in `st` to a fixpoint.

     Returns `true` if `st` is consistent, or `false` if a failure was detected.

     Raises: `BudgetExceeded` if `defaultBudget` propagation steps are exceeded. *)
  val propagate : store -> bool

  (* `propagateWithBudget budget st` runs queued propagators in `st` under `budget`.

     Raises: `Domain` if `budget` has negative fields, or `BudgetExceeded` if
     `maxPropSteps` is exceeded. *)
  val propagateWithBudget : budget -> store -> bool

  (* ---- Arithmetic constraints ---- *)

  (* `linear (st, terms, rel, rhs)` posts `sum (c * v) rel rhs` and propagates.

     Enforces bounds consistency over arbitrary-precision `IntInf.int`
     coefficients, plus domain consistency for unit-coefficient binary
     equalities and GCD divisibility checks. *)
  val linear : store * (IntInf.int * var) list * rel * IntInf.int -> bool

  (* `mul (st, x, y, z)` posts `x * y = z` and propagates. *)
  val mul : store * var * var * var -> bool

  (* `divMod (st, x, y, q, r)` posts floored division `(q, r) = IntInf.divMod (x, y)` with `y <> 0`. *)
  val divMod : store * var * var * var * var -> bool

  (* `quotRem (st, x, y, q, r)` posts truncated division `(q, r) = IntInf.quotRem (x, y)` with `y <> 0`. *)
  val quotRem : store * var * var * var * var -> bool

  (* `absVal (st, x, y)` posts `|x| = y` with domain consistency and propagates. *)
  val absVal : store * var * var -> bool

  (* ---- Reification and Boolean constraints ---- *)

  (* `reify (st, b, postPos, postNeg)` reifies `b = 1 <=> postPos` and `b = 0 <=> postNeg`.

     Constrains `b` to `0..1`, discovers referenced variables automatically,
     and propagates in both directions via speculative probing. *)
  val reify : store * var * (store -> bool) * (store -> bool) -> bool

  (* `reifyLinear (st, b, terms, rel, rhs)` reifies `b = 1 <=> sum (c * v) rel rhs`. *)
  val reifyLinear : store * var * (IntInf.int * var) list * rel * IntInf.int -> bool

  (* `reifyDomain (st, b, x, dom)` reifies `b = 1 <=> x in dom`. *)
  val reifyDomain : store * var * var * FdDomain.t -> bool

  (* `boolNot (st, x, y)` constrains Boolean variables `x, y in 0..1` with `y = not x`. *)
  val boolNot : store * var * var -> bool

  (* `boolAnd (st, r, x, y)` constrains Boolean variables with `r <=> (x and y)`. *)
  val boolAnd : store * var * var * var -> bool

  (* `boolOr (st, r, x, y)` constrains Boolean variables with `r <=> (x or y)`. *)
  val boolOr : store * var * var * var -> bool

  (* `boolXor (st, r, x, y)` constrains Boolean variables with `r <=> (x xor y)`. *)
  val boolXor : store * var * var * var -> bool

  (* `boolImp (st, r, x, y)` constrains Boolean variables with `r <=> (x => y)`. *)
  val boolImp : store * var * var * var -> bool

  (* `boolEquiv (st, r, x, y)` constrains Boolean variables with `r <=> (x <=> y)`. *)
  val boolEquiv : store * var * var * var -> bool

  (* ---- Global constraints ---- *)

  (* `allDifferent (st, vars)` constrains all variables in `vars` to be pairwise distinct.

     Performs singleton value-removal propagation. *)
  val allDifferent : store * var list -> bool

  (* `allDistinct (st, vars)` constrains all variables in `vars` to be pairwise distinct.

     Uses Regin's (1994) domain-consistent filtering via Hopcroft-Karp
     maximum bipartite matching and Tarjan SCCs on the residual graph, with
     Hall-interval bounds fallback when variables are unbounded or very wide. *)
  val allDistinct : store * var list -> bool

  (* `globalCardinality (st, vars, counts, closed)` constrains value occurrence counts in `vars`.

     Each pair `(k, c)` in `counts` constrains `c` to equal the number of
     variables in `vars` assigned `k`. When `closed` is `true`, every
     variable in `vars` must take one of the keys in `counts`. Uses counting
     bounds plus network-flow and residual-SCC filtering. *)
  val globalCardinality : store * var list * (IntInf.int * var) list * bool -> bool

  (* `element (st, idx, arr, valVar)` constrains 1-based lookup `arr[idx] = valVar`.

     Constrains `idx` to `1..Vector.length arr` and maintains bidirectional
     domain consistency. *)
  val element : store * var * var vector * var -> bool

  (* `tuplesIn (st, rows, tuples)` constrains every row in `rows` to belong to `tuples`.

     Maintains domain consistency via trail-reversible STR2 active-tuple
     filtering. *)
  val tuplesIn : store * var list list * IntInf.int list list -> bool

  (* `cumulative (st, tasks, limit)` constrains cumulative resource usage to at most `limit`.

     Enforces `dur >= 0`, `height >= 0`, `limit >= 0`, `start + dur = end_`,
     compulsory-part time-table pruning, and energetic overload checks. *)
  val cumulative : store * {start : var, dur : var, end_ : var, height : var} list * var -> bool

  (* `circuit (st, succs)` constrains `succs` to form a single 1-based Hamiltonian cycle.

     Enforces `allDistinct`, no self-loops (for length at least 2), subtour
     elimination on fixed chains, and strong connectivity of the domain graph. *)
  val circuit : store * var vector -> bool

  (* `automaton (st, vars, startState, acceptStates, transitions)` constrains `vars` to an automaton language.

     Each transition `(fromState, sym, toState)` allows moving from
     `fromState` to `toState` on symbol `sym`. Uses layered forward/backward
     reachability for full domain consistency on both DFAs and NFAs. *)
  val automaton : store * var list * int * int list * (int * IntInf.int * int) list -> bool

  (* `lexChain (st, rows)` constrains consecutive rows in `rows` to be lexicographically non-decreasing.

     Uses linear-time domain-consistent lexicographic propagation for each
     adjacent pair of rows. *)
  val lexChain : store * var list list -> bool

  (* `inverse (st, f, inv)` enforces 0-based bijection channeling `f[i] = j <=> inv[j] = i`.

     Constrains both vectors to equal length and domain `0..n - 1`, posts
     domain-consistent `allDistinct`, and maintains bidirectional value
     channeling.

     Equivalents: OR-Tools `AddInverse`; MiniZinc `inverse`. *)
  val inverse : store * var vector * var vector -> bool

  (* `tableNegated (st, vars, forbidden)` forbids every tuple listed in `forbidden` for `vars`.

     Maintains domain consistency via trail-reversible active-tuple support
     counting.

     Equivalents: OR-Tools `AddForbiddenAssignments` / negated `Table`. *)
  val tableNegated : store * var list * IntInf.int list list -> bool

  (* `diffn (st, rects)` constrains 2D rectangles `[x, x + dx) x [y, y + dy)` to be pairwise disjoint.

     Enforces `dx >= 0` and `dy >= 0`, ignores empty zero-width or zero-height
     rectangles, and performs pairwise mandatory-overlap pruning, compulsory-part
     carving, and 2D bounding-box / slice overload checks.

     Equivalents: OR-Tools `MakeNonOverlappingBoxesConstraint` (`diffn`). *)
  val diffn : store * {x : var, dx : var, y : var, dy : var} list -> bool

  (* `pack (st, {bins, weights, loads})` enforces 1D bin packing across `loads` bins.

     Constrains every `bins[i]` to `0..numBins - 1` and every `loads[b]` to the
     sum of `weights[i]` assigned to bin `b`, with total load conservation,
     min/max load bounds, item elimination, and bounded subset-sum pruning.

     Equivalents: OR-Tools `MakePack` (`ortools/constraint_solver/pack.cc`).

     Raises: `Domain` if `Vector.length weights <> Vector.length bins`. *)
  val pack : store * {bins : var vector, weights : IntInf.int vector, loads : var vector} -> bool

  (* `reservoir (st, {minLevel, maxLevel, events})` maintains cumulative reservoir levels in `[minLevel, maxLevel]`.

     Starting from level `0`, at every time `t` the sum of `change` over all
     active events with `time <= t` must remain in `[minLevel, maxLevel]`.
     Performs time-indexed min/max envelope propagation on event times and
     optional activity flags.

     Equivalents: OR-Tools `AddReservoirConstraint`. *)
  val reservoir : store * {minLevel : IntInf.int, maxLevel : IntInf.int,
                           events : {time : var, change : IntInf.int, active : var option} list} -> bool

  (* `count (st, vars, target, cnt)` constrains `cnt` to the number of variables in `vars` equal to `target`.

     Maintains exact mandatory and possible occurrence bounds with domain
     consistency.

     Equivalents: OR-Tools `MakeCount`; MiniZinc `count_eq`. *)
  val count : store * var list * IntInf.int * var -> bool

  (* `deviation (st, vars, sumVar, devVar)` enforces `sum vars = sumVar` and `sum |n * x_i - sumVar| <= devVar`.

     Enforces `devVar >= 0`, exact sum conservation, general interval bounds,
     and Schaus minimal-deviation / variable-bound propagation whenever
     `sumVar` is fixed.

     Equivalents: OR-Tools `MakeDeviation` (`ortools/constraint_solver/deviation.cc`). *)
  val deviation : store * var list * var * var -> bool

  (* `allDifferentExcept0 (st, vars)` constrains all non-zero variables in `vars` to be pairwise distinct.

     Zero may repeat arbitrarily; uses singleton removal plus sentinel-expanded
     bipartite matching and residual SCCs for domain consistency on bounded
     domains.

     Equivalents: OR-Tools `MakeAllDifferentExcept` (value `0`); MiniZinc `alldifferent_except_0`. *)
  val allDifferentExcept0 : store * var list -> bool

  (* ---- Search and branch-and-bound ---- *)

  (* `label (st, {vars, sel, ord, obj}) onSolution` searches for solutions over `vars`.

     Invokes `onSolution` with `(var * IntInf.int)` bindings in `vars` order
     for each solution (or each strictly improving incumbent under `Minimize`
     or `Maximize`). Search continues while `onSolution` returns `true` and
     stops when it returns `false`. Restores `st` to its entry state before
     returning.

     Raises: `Domain` if branching encounters an unbounded variable for `ord`,
     or `BudgetExceeded` if `defaultBudget` is exceeded. *)
  val label : store * {vars : var list, sel : var_sel, ord : val_ord, obj : obj}
              -> ((var * IntInf.int) list -> bool) -> unit

  (* `labelWithBudget budget (st, opts) onSolution` searches under `budget`.

     Restores `st` to its entry state before returning or raising
     `BudgetExceeded`.

     Raises: `Domain` if `budget` has negative fields or branching encounters
     an unbounded variable for `ord`, or `BudgetExceeded` if `maxPropSteps` or
     `maxSearchNodes` is exceeded. *)
  val labelWithBudget : budget -> store * {vars : var list, sel : var_sel, ord : val_ord, obj : obj}
                        -> ((var * IntInf.int) list -> bool) -> unit

  (* `localSearch (st, {vars, initial, obj, neighbors, maxSteps})` runs deterministic hill-climbing minimizing `obj`.

     Verifies full store feasibility of `initial` and each candidate from
     `neighbors` via `checkpoint`, domain fixing, `propagate`, and `restore`,
     leaving `st` unchanged on return. Returns `NONE` if `initial` is
     infeasible, or `SOME (bestAssignment, bestObj)` after at most `maxSteps`
     strictly improving steepest-descent moves.

     Equivalents: OR-Tools `LocalSearchPhase` (`ortools/constraint_solver/local_search.cc`).

     Raises: `Domain` if `Vector.length initial <> List.length vars` or `maxSteps < 0`.

     Raises: `Subscript` if `obj` or any variable in `vars` is not live in `st`. *)
  val localSearch : store * {vars : var list, initial : IntInf.int vector, obj : var,
                             neighbors : IntInf.int vector -> IntInf.int vector list,
                             maxSteps : int} -> (IntInf.int vector * IntInf.int) option
end
