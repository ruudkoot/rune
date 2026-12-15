(* Commutative semirings, K-relations (Bool sets, Nat bags, Z DBSP Z-sets,
   Tropical min-plus, Why provenance), and specialized unboxed integer-keyed
   DBSP incremental view maintenance views (`B10`, plus incremental cube
   refresh substrate for future `lib/cube`).

   Area: Databases *)
signature SEMIRING =
sig
  (* Semiring carrier / tuple weight type. *)
  type w

  (* Additive identity `0` (absent tuple). *)
  val zero : w

  (* Multiplicative identity `1` (unit tuple). *)
  val one : w

  (* `isZero x` is `true` iff `x = zero`. *)
  val isZero : w -> bool

  (* `add (x, y)` computes semiring union/projection sum `x + y`. *)
  val add : w * w -> w

  (* `mul (x, y)` computes semiring join product `x * y`. *)
  val mul : w * w -> w

  (* `equal (x, y)` tests semiring element equality. *)
  val equal : w * w -> bool

  (* `show x` formats `x` for diagnostics and provenance inspection. *)
  val show : w -> string
end

(* Functorized K-relation signature instantiated by `KRelFn`.

   Area: Databases *)
signature K_REL =
sig
  (* Tuple weight type from the parameter `SEMIRING`. *)
  type w

  (* Persistent weighted relation mapping tuples `'a` to non-zero weights `w`. *)
  type 'a rel

  (* `empty ord` creates an empty K-relation ordered by `ord`. *)
  val empty : 'a OrdHash.t -> 'a rel

  (* `fromList ord xs` builds a K-relation assigning weight `one` per occurrence in `xs`. *)
  val fromList : 'a OrdHash.t -> 'a list -> 'a rel

  (* `fromWeightedList ord kws` builds a K-relation from `(tuple, weight)` pairs, summing duplicates and pruning zeros. *)
  val fromWeightedList : 'a OrdHash.t -> ('a * w) list -> 'a rel

  (* `toWeightedList r` lists all non-zero `(tuple, weight)` entries in ascending order. *)
  val toWeightedList : 'a rel -> ('a * w) list

  (* `support r` lists all tuples with non-zero weight in `r`. *)
  val support : 'a rel -> 'a list

  (* `weight r x` returns the weight of `x` in `r` (or `zero` if absent). *)
  val weight : 'a rel -> 'a -> w

  (* `size r` returns the cardinality of `support r`. *)
  val size : 'a rel -> int

  (* `add (a, b)` computes pointwise K-relation sum `a + b`. *)
  val add : 'a rel * 'a rel -> 'a rel

  (* `select pred r` keeps tuples satisfying `pred` with unchanged weights. *)
  val select : ('a -> bool) -> 'a rel -> 'a rel

  (* `project outOrd f r` maps each tuple via `f` and sums weights of colliding projections. *)
  val project : 'b OrdHash.t -> ('a -> 'b) -> 'a rel -> 'b rel

  (* `equijoin spec (a, b)` joins `a` and `b` on `leftKey = rightKey`, multiplying matched tuple weights. *)
  val equijoin : {leftKey : 'a -> 'k, rightKey : 'b -> 'k, keyOrd : 'k OrdHash.t,
                  combine : 'a * 'b -> 'c, outOrd : 'c OrdHash.t} -> 'a rel * 'b rel -> 'c rel
end

(* Top-level IVM and semiring bundle exporting built-in semirings, generic DBSP
   Z-sets, and specialized unboxed integer-keyed incremental views (`B10`).

   Area: Databases *)
signature REL_IVM =
sig
  (* ---- Built-In Semirings ---- *)

  (* Boolean semiring `(bool, false, true, orelse, andalso)` recovering strict relational sets. *)
  structure BoolSemiring : SEMIRING where type w = bool

  (* Natural-number semiring over `int` with `+` and `op *` recovering SQL/DataFrame bags. *)
  structure NatSemiring : SEMIRING where type w = int

  (* Signed integer ring over `int` with `+` and `op *` powering DBSP Z-sets and incremental deltas. *)
  structure ZSemiring : SEMIRING where type w = int

  (* Min-plus tropical semiring for shortest-path and minimum-cost provenance. *)
  structure TropicalSemiring : SEMIRING

  (* Why-provenance witness-set semiring tracking lineage sets of source tuple tags. *)
  structure WhySemiring : SEMIRING

  (* ---- Generic DBSP Z-Set Incremental Operators ---- *)

  (* Signed Z-set relation (`int` weights). *)
  type 'a zrel

  (* Stateful indexed incremental join state maintaining `R` and `S` across delta streams. *)
  type ('a, 'b, 'k, 'c) join_state

  (* Stateful incremental integer group-sum state. *)
  type ('a, 'k, 'c) group_sum_state

  (* Stateful incremental real group-sum state. *)
  type ('a, 'k, 'c) group_sum_real_state

  (* Stateful incremental distinct threshold state. *)
  type 'a distinct_state

  (* `empty ord` creates an empty Z-set. *)
  val empty : 'a OrdHash.t -> 'a zrel

  (* `fromList ord xs` builds a Z-set with weight `+1` per element of `xs`. *)
  val fromList : 'a OrdHash.t -> 'a list -> 'a zrel

  (* `fromWeightedList ord kws` builds a Z-set from signed `(tuple, weight)` pairs. *)
  val fromWeightedList : 'a OrdHash.t -> ('a * int) list -> 'a zrel

  (* `toWeightedList r` returns all non-zero `(tuple, weight)` pairs in ascending order. *)
  val toWeightedList : 'a zrel -> ('a * int) list

  (* `support r` returns tuples with weight `> 0`. *)
  val support : 'a zrel -> 'a list

  (* `weight r x` returns the signed integer weight of `x` in `r`. *)
  val weight : 'a zrel -> 'a -> int

  (* `add (a, b)` computes `a + b`. *)
  val add : 'a zrel * 'a zrel -> 'a zrel

  (* `sub (a, b)` computes `a - b`. *)
  val sub : 'a zrel * 'a zrel -> 'a zrel

  (* `neg r` negates every weight in `r`. *)
  val neg : 'a zrel -> 'a zrel

  (* `select pred r` filters `r` linearly (`select (a + b) = select a + select b`). *)
  val select : ('a -> bool) -> 'a zrel -> 'a zrel

  (* `project outOrd f r` maps and sums colliding weights linearly. *)
  val project : 'b OrdHash.t -> ('a -> 'b) -> 'a zrel -> 'b zrel

  (* `distinct r` applies the threshold operator `w > 0 -> 1 | _ -> 0`. *)
  val distinct : 'a zrel -> 'a zrel

  (* `initJoin spec (r0, s0)` initializes stateful DBSP join maintenance and returns `(state, r0 |><| s0)`. *)
  val initJoin : {leftKey : 'a -> 'k, rightKey : 'b -> 'k, keyOrd : 'k OrdHash.t,
                  combine : 'a * 'b -> 'c, outOrd : 'c OrdHash.t}
                 -> 'a zrel * 'b zrel -> ('a, 'b, 'k, 'c) join_state * 'c zrel

  (* `stepJoin (st, dR, dS)` advances the join state by deltas `(dR, dS)` in `O(|dR| + |dS|)` probes, returning `(st', dOut)`. *)
  val stepJoin : ('a, 'b, 'k, 'c) join_state * 'a zrel * 'b zrel -> ('a, 'b, 'k, 'c) join_state * 'c zrel

  (* `initGroupSum spec r0` initializes incremental integer group-sum maintenance. *)
  val initGroupSum : {key : 'a -> 'k, keyOrd : 'k OrdHash.t, value : 'a -> int,
                      combine : 'k * int -> 'c, outOrd : 'c OrdHash.t}
                     -> 'a zrel -> ('a, 'k, 'c) group_sum_state * 'c zrel

  (* `stepGroupSum (st, dR)` updates the group-sum state with delta `dR` and emits output delta `dOut`. *)
  val stepGroupSum : ('a, 'k, 'c) group_sum_state * 'a zrel -> ('a, 'k, 'c) group_sum_state * 'c zrel

  (* `initGroupSumReal spec r0` initializes incremental `real` group-sum maintenance. *)
  val initGroupSumReal : {key : 'a -> 'k, keyOrd : 'k OrdHash.t, value : 'a -> real,
                          combine : 'k * real -> 'c, outOrd : 'c OrdHash.t}
                         -> 'a zrel -> ('a, 'k, 'c) group_sum_real_state * 'c zrel

  (* `stepGroupSumReal (st, dR)` updates the `real` group-sum state with delta `dR`. *)
  val stepGroupSumReal : ('a, 'k, 'c) group_sum_real_state * 'a zrel -> ('a, 'k, 'c) group_sum_real_state * 'c zrel

  (* `initDistinct ord r0` initializes incremental distinct threshold maintenance. *)
  val initDistinct : 'a OrdHash.t -> 'a zrel -> 'a distinct_state * 'a zrel

  (* `stepDistinct (st, dR)` computes the exact output delta of `distinct` under input delta `dR`. *)
  val stepDistinct : 'a distinct_state * 'a zrel -> 'a distinct_state * 'a zrel

  (* ---- Unboxed Integer-Keyed Columnar DBSP Fast Views (`B10` & `lib/cube` Refresh) ---- *)

  (* Specialized hash-bucketed integer-keyed incremental join + real-sum view (`B10 <500 ms` at 50k rows). *)
  type int_join_sum_view

  (* `initIntJoinSum spec (leftRel, rightRel)` initializes an unboxed integer-keyed incremental join-and-sum view directly from `Rel.t`. *)
  val initIntJoinSum : {leftKey : int RelCol.col, leftVal : real RelCol.col,
                        rightKey : int RelCol.col, rightGroup : int RelCol.col}
                       -> Rel.t * Rel.t -> int_join_sum_view * (int * real) list

  (* `stepIntJoinSum (view, leftIns, leftDel, rightIns, rightDel)` applies signed delta batches and returns updated `(groupKey, deltaSum)` pairs. *)
  val stepIntJoinSum : int_join_sum_view * Rel.t * Rel.t * Rel.t * Rel.t
                       -> int_join_sum_view * (int * real) list

  (* `snapshotIntJoinSum view` returns the current materialized `(groupKey, totalSum)` relation of `view`. *)
  val snapshotIntJoinSum : {groupCol : int RelCol.col, sumCol : real RelCol.col} -> int_join_sum_view -> Rel.t
end
