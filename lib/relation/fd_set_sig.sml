(* Functional dependency algebra: Armstrong axioms, O(|F| + |U|) Beeri-Bernstein
   attribute closure, canonical cover, Lucchesi-Osborn candidate-key synthesis,
   BCNF/3NF verification, and Darwen (1998) algebraic FD propagation.

   Area: Databases *)
signature FD_SET =
sig
  (* ---- Types ---- *)

  (* Attribute (column) name. *)
  type attr = string

  (* Canonical sorted, deduplicated set of attribute names. *)
  type attr_set

  (* Single functional dependency `lhs -> rhs`. *)
  type fd = {
    lhs : attr_set, (* Determinant attribute set. *)
    rhs : attr_set  (* Dependent attribute set. *)
  }

  (* Canonical set of functional dependencies. *)
  type t

  (* Selection equality hint feeding Darwen FD strengthening during `select`. *)
  datatype select_hint =
      ConstEq of attr         (* `A = c` strengthens FDs with `{} -> {A}`. *)
    | AttrEq of attr * attr   (* `A = B` strengthens FDs with `{A} -> {B}` and `{B} -> {A}`. *)

  (* Upper bound on schema width (`24`) for exact exponential projection cover before sound bounded fallback. *)
  val maxExactProjectAttrs : int

  (* ---- Attribute Sets ---- *)

  (* `setEmpty` is the empty attribute set. *)
  val setEmpty : attr_set

  (* `setFromList xs` builds a canonical `attr_set` from attribute names `xs`. *)
  val setFromList : attr list -> attr_set

  (* `setToList s` returns the attributes of `s` in sorted ascending order. *)
  val setToList : attr_set -> attr list

  (* `setMember (s, a)` is `true` iff `a` belongs to `s`. *)
  val setMember : attr_set * attr -> bool

  (* `setUnion (a, b)` is the union of `a` and `b`. *)
  val setUnion : attr_set * attr_set -> attr_set

  (* `setInter (a, b)` is the intersection of `a` and `b`. *)
  val setInter : attr_set * attr_set -> attr_set

  (* `setDiff (a, b)` is the set difference `a \ b`. *)
  val setDiff : attr_set * attr_set -> attr_set

  (* `setSubset (a, b)` is `true` iff every attribute in `a` is in `b`. *)
  val setSubset : attr_set * attr_set -> bool

  (* `setEqual (a, b)` is `true` iff `a` and `b` contain the exact same attributes. *)
  val setEqual : attr_set * attr_set -> bool

  (* ---- FD Construction & Armstrong Inference ---- *)

  (* The empty FD set (only trivial reflexive dependencies hold). *)
  val empty : t

  (* `isEmpty fds` is `true` iff `fds` holds no non-trivial functional dependencies. *)
  val isEmpty : t -> bool

  (* `fromList fds` canonicalizes `fds` by splitting trivial elements and merging duplicates. *)
  val fromList : fd list -> t

  (* `toList fds` lists the dependencies in `fds` in deterministic canonical order. *)
  val toList : t -> fd list

  (* `fromKeys {universe, keys}` builds the FD set stating each key `k` in `keys` determines `universe`. *)
  val fromKeys : {universe : attr_set, keys : attr_set list} -> t

  (* `closure (fds, xs)` computes the Armstrong attribute closure `xs^+` under `fds` in `O(|F| + |U|)` time. *)
  val closure : t * attr_set -> attr_set

  (* `implies (fds, fd)` is `true` iff `fds |= fd` (`#rhs fd` is a subset of `closure (fds, #lhs fd)`). *)
  val implies : t * fd -> bool

  (* `impliesAll (f1, f2)` is `true` iff `f1` entails every dependency in `f2`. *)
  val impliesAll : t * t -> bool

  (* `equivalent (f1, f2)` is `true` iff `f1` and `f2` have identical closures. *)
  val equivalent : t * t -> bool

  (* `canonicalCover fds` computes a minimal equivalent cover free of extraneous attributes and redundant rules. *)
  val canonicalCover : t -> t

  (* ---- Candidate Keys & Normal Forms ---- *)

  (* `isSuperkey ({universe, fds}, xs)` is `true` iff `universe` is a subset of `closure (fds, xs)`. *)
  val isSuperkey : {universe : attr_set, fds : t} * attr_set -> bool

  (* `candidateKeys {universe, fds, maxKeys}` synthesizes up to `maxKeys` minimal candidate keys via Lucchesi-Osborn search. *)
  val candidateKeys : {universe : attr_set, fds : t, maxKeys : int} -> attr_set list

  (* `isBcnf {universe, fds}` is `true` iff every non-trivial FD in `fds` has a superkey determinant. *)
  val isBcnf : {universe : attr_set, fds : t} -> bool

  (* `is3nf {universe, fds}` is `true` iff every non-trivial FD has either a superkey determinant or prime dependents. *)
  val is3nf : {universe : attr_set, fds : t} -> bool

  (* ---- Darwen (1998) Algebraic Propagation ---- *)

  (* `propagateSelect (fds, hints)` strengthens `fds` with constant and attribute equality hints from a filter predicate. *)
  val propagateSelect : t * select_hint list -> t

  (* `propagateProject {universe, keep, fds}` computes the sound projected FD cover `fds^+[keep]`. *)
  val propagateProject : {universe : attr_set, keep : attr_set, fds : t} -> t

  (* `propagateExtend {fds, deps, newAttr}` extends `fds` with `deps -> {newAttr}`. *)
  val propagateExtend : {fds : t, deps : attr_set, newAttr : attr} -> t

  (* `propagateRename {fds, mapping}` applies bijective attribute renamings `mapping` across `fds`. *)
  val propagateRename : {fds : t, mapping : (attr * attr) list} -> t

  (* `propagateJoin {left, right, eqPairs}` combines `left` and `right` FDs plus equijoin equivalences `eqPairs`. *)
  val propagateJoin : {left : t, right : t, eqPairs : (attr * attr) list} -> t

  (* `propagateUnion {universe, left, right}` returns the unconditionally sound FD set surviving set union (`empty`). *)
  val propagateUnion : {universe : attr_set, left : t, right : t} -> t

  (* `propagateGroup {universe, by, aggs, fds}` projects `fds` onto `by` and adds `by -> aggs`. *)
  val propagateGroup : {universe : attr_set, by : attr_set, aggs : attr_set, fds : t} -> t

  (* `propagateLeftJoin {left, leftAttrs}` returns the sound FDs preserved on the left side of a left outer join. *)
  val propagateLeftJoin : {left : t, leftAttrs : attr_set} -> t

  (* ---- Empirical Row Verification ---- *)

  (* `verifyOnRows {fds, get} rows` checks every FD in `fds` against `rows`, returning `SOME (fd, r1, r2)` for the first violating pair or `NONE`. *)
  val verifyOnRows : {fds : t, get : 'r * attr -> string} -> 'r list -> (fd * 'r * 'r) option
end
