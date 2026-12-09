(* Reduced Ordered Binary Decision Diagrams (ROBDDs) for canonical boolean
   functions over non-negative integer variables.

   A `manager` owns a per-variable hash-consed unique table and memoization
   caches so that equivalent boolean functions under the manager share one
   canonical `node` handle. Terminal nodes represent false (`zero`) and true
   (`one`); every internal node strictly orders its variable above both
   children and eliminates redundant tests (`low = high`). Dynamic variable
   reordering (`reorderSift`) uses Rudell's adjacent level swaps while
   updating nodes in place, preserving the identity and boolean semantics of
   every live handle.

   Area: Binary decision diagrams *)
signature BDD =
sig
  (* ---- Types ---- *)

  (* A mutable ROBDD manager holding the unique tables, variable ordering, and
     operation caches. *)
  type manager

  (* A canonical handle to a boolean function managed by a `manager`.

     Handles belonging to the same manager represent the same boolean function
     if and only if `=` (or `same`) returns `true`. Handles remain valid with
     identical semantics across `reorderSift`. *)
  eqtype node

  (* A 0-indexed boolean variable identifier (must be non-negative). *)
  type var = int

  (* Raised when node allocation would exceed a manager's configured `maxNodes` limit. *)
  exception NodeLimit

  (* ---- Construction and identity ---- *)

  (* `create ()` is a fresh empty ROBDD manager. *)
  val create : unit -> manager

  (* `createWithLimit {maxNodes}` allocates a manager capped at `maxNodes` live nodes (`maxNodes >= 2`).

     Raises: `Domain` if `maxNodes < 2`.

     Example: `let val m = createWithLimit {maxNodes = 16} in nodeCount m = 2 end` *)
  val createWithLimit : {maxNodes : int} -> manager

  (* `nodeCount mgr` returns the count of live nodes in `mgr` (including terminals `zero` and `one`). *)
  val nodeCount : manager -> int

  (* `isValid (mgr, f)` reports whether `f` is a live node handle belonging to `mgr`.

     Example: `let val m = create () in isValid (m, zero m) andalso isValid (m, var (m, 0)) end` *)
  val isValid : manager * node -> bool

  (* `inspect (mgr, f)` returns `NONE` for terminals or `SOME (v, lo, hi)` in O(1) for internal nodes.

     Raises: `Domain` if `f` is not a valid live node of `mgr`.

     Example: `let val m = create () val x = var (m, 3) in inspect (m, x) = SOME (3, zero m, one m) end` *)
  val inspect : manager * node -> (var * node * node) option

  (* `zero mgr` is the constant false function of `mgr`.

     Example: `let val m = create () in isZero (m, zero m) end` *)
  val zero : manager -> node

  (* `one mgr` is the constant true function of `mgr`.

     Example: `let val m = create () in isOne (m, one m) end` *)
  val one : manager -> node

  (* `var (mgr, v)` is the projection function of variable `v`.

     Raises: `Domain` if `v < 0`.

     Example: `let val m = create () in same (var (m, 0), var (m, 0)) end` *)
  val var : manager * var -> node

  (* `same (a, b)` is `true` if `a` and `b` denote the same canonical node.

     Comparing handles from the same manager tests exact semantic equivalence
     of their boolean functions in constant time. *)
  val same : node * node -> bool

  (* `compare (a, b)` defines a deterministic total order on canonical node handles.

     Handles keep their relative order across `reorderSift`. *)
  val compare : node * node -> order

  (* `hash f` returns a deterministic 32-bit hash of node handle `f` stable across `reorderSift`. *)
  val hash : node -> Word32.word

  (* `isZero (mgr, f)` is `true` if `f` is the constant false function.

     Example: `let val m = create () val x = var (m, 0) in isZero (m, conj (m, x, neg (m, x))) end` *)
  val isZero : manager * node -> bool

  (* `isOne (mgr, f)` is `true` if `f` is the constant true function.

     Example: `let val m = create () val x = var (m, 0) in isOne (m, disj (m, x, neg (m, x))) end` *)
  val isOne : manager * node -> bool

  (* ---- Boolean connectives and cardinality ---- *)

  (* `neg (mgr, f)` is the logical negation of `f`.

     Example: `let val m = create () val x = var (m, 0) in same (neg (m, neg (m, x)), x) end` *)
  val neg : manager * node -> node

  (* `conj (mgr, f, g)` is the logical conjunction of `f` and `g`. *)
  val conj : manager * node * node -> node

  (* `disj (mgr, f, g)` is the logical disjunction of `f` and `g`. *)
  val disj : manager * node * node -> node

  (* `xor (mgr, f, g)` is the exclusive disjunction of `f` and `g`. *)
  val xor : manager * node * node -> node

  (* `iff (mgr, f, g)` is the biconditional (equivalence) of `f` and `g`. *)
  val iff : manager * node * node -> node

  (* `imp (mgr, f, g)` is the material implication from `f` to `g`. *)
  val imp : manager * node * node -> node

  (* `ite (mgr, f, g, h)` is the if-then-else function: if `f` then `g` else `h`.

     Equivalent to `(f /\ g) \/ (~f /\ h)` and memoized over node triples. *)
  val ite : manager * node * node * node -> node

  (* `card (mgr, ranges, nodes)` is the cardinality constraint that the count of
     true expressions in `nodes` lies in at least one closed interval of `ranges`.

     Each `(lo, hi)` in `ranges` accepts integer sums `k` with `lo <= k` and
     `k <= hi`; an interval with `lo > hi` is empty. Built by dynamic
     programming over the expressions, so arbitrary boolean formulas in `nodes`
     are supported.

     Example: `let val m = create () val xs = [var (m, 0), var (m, 1)] in same (card (m, [(1, 1)], xs), xor (m, var (m, 0), var (m, 1))) end` *)
  val card : manager * (int * int) list * node list -> node

  (* ---- Restriction, quantification, and analysis ---- *)

  (* `restrict (mgr, f, v, b)` is the cofactor of `f` with variable `v` fixed to `b`.

     Raises: `Domain` if `v < 0`. *)
  val restrict : manager * node * var * bool -> node

  (* `exists (mgr, vars, f)` existentially quantifies every variable in `vars` out of `f`.

     Duplicate variables and variables absent from `f` are handled cleanly.

     Raises: `Domain` if any variable in `vars` is negative. *)
  val exists : manager * var list * node -> node

  (* `forall (mgr, vars, f)` universally quantifies every variable in `vars` out of `f`.

     Duplicate variables and variables absent from `f` are handled cleanly.

     Raises: `Domain` if any variable in `vars` is negative. *)
  val forall : manager * var list * node -> node

  (* `support (mgr, f)` is the sorted, duplicate-free list of variables on which `f` depends.

     Because ROBDDs are reduced, a variable appears in `support (mgr, f)` if and
     only if its positive and negative cofactors of `f` differ. *)
  val support : manager * node -> var list

  (* `impliedUnits (mgr, f)` is the sorted list of `(v, b)` pairs forced in every
     satisfying assignment of `f`.

     Runs in linear time in the size of the BDD and registered variables by
     scanning non-zero edges and skipped levels. Returns `[]` if `f` is `zero`
     or `one`. *)
  val impliedUnits : manager * node -> (var * bool) list

  (* ---- Satisfiability, counting, and optimization ---- *)

  (* `satOne (mgr, f)` is `NONE` if `f` is unsatisfiable, or `SOME a` for a
     deterministic satisfying partial assignment `a` sorted by variable.

     Every extension of `a` to unassigned variables satisfies `f`. Returns
     `SOME []` when `f` is `one`. *)
  val satOne : manager * node -> (var * bool) list option

  (* `satCount (mgr, vars, f)` is the exact `IntInf.int` count of satisfying
     assignments over the unique variables in `vars`.

     Variables in `vars` absent from `support (mgr, f)` act as don't-care bits
     and double the count; any variable in `support (mgr, f)` outside `vars` is
     existentially projected out before counting.

     Raises: `Domain` if any variable in `vars` is negative.

     Example: `let val m = create () val f = disj (m, var (m, 0), var (m, 1)) in satCount (m, [0, 1, 2], f) = IntInf.fromInt 6 end` *)
  val satCount : manager * var list * node -> IntInf.int

  (* `weightedMax (mgr, weights, f)` maximizes the linear weight sum over
     satisfying assignments of `f`, returning `NONE` if `f` is unsatisfiable.

     Each `(v, w)` contributes `w` when `v` is `true` and `0` when `v` is
     `false`; duplicate entries for a variable have their weights summed.
     Handles negative, zero, and positive `IntInf.int` weights as well as
     weighted variables absent from `support (mgr, f)`. The returned assignment
     covers every unique variable of `weights` in ascending variable order.

     Raises: `Domain` if any variable in `weights` is negative. *)
  val weightedMax : manager * (var * IntInf.int) list * node -> (IntInf.int * (var * bool) list) option

  (* `foldModels (mgr, vars, f) step init` folds `step` over every satisfying
     assignment to the unique variables in `vars`, starting from `init`.

     Each yielded assignment lists the unique variables of `vars` in ascending
     order. Any variable in `support (mgr, f)` outside `vars` is existentially
     projected out so the number of yielded models always equals
     `satCount (mgr, vars, f)`.

     Raises: `Domain` if any variable in `vars` is negative. *)
  val foldModels : manager * var list * node -> ((var * bool) list * 'a -> 'a) -> 'a -> 'a

  (* ---- Dynamic variable reordering ---- *)

  (* `reorderSift (mgr, roots)` reduces the BDD size reachable from `roots` using
     Rudell's dynamic variable sifting.

     Adjacent levels are swapped in place so every existing `node` handle in
     `mgr` remains valid and preserves its exact boolean semantics. *)
  val reorderSift : manager * node list -> unit
end
