(* Functional Dependency algebra: Beeri-Bernstein closure, canonical cover,
   Lucchesi-Osborn candidate keys, BCNF/3NF checks, and Darwen propagation. *)
signature FD_SET =
sig
  type attr = string
  type attr_set                     (* canonical sorted deduplicated set *)
  type fd = {lhs : attr_set, rhs : attr_set}
  type t                            (* canonical FD set *)

  val maxExactProjectAttrs : int    (* 24: guarantees bounded projection cover *)

  val setFromList : attr list -> attr_set
  val setToList : attr_set -> attr list
  val setUnion : attr_set * attr_set -> attr_set
  val setInter : attr_set * attr_set -> attr_set
  val setDiff : attr_set * attr_set -> attr_set
  val setSubset : attr_set * attr_set -> bool
  val setEqual : attr_set * attr_set -> bool

  val empty : t
  val fromList : fd list -> t
  val toList : t -> fd list
  val fromKeys : {universe : attr_set, keys : attr_set list} -> t

  (* Beeri-Bernstein O(|F| + |U|) attribute closure X^+ under F *)
  val closure : t * attr_set -> attr_set
  val implies : t * fd -> bool
  val impliesAll : t * t -> bool
  val equivalent : t * t -> bool
  val canonicalCover : t -> t

  (* Candidate keys & normal-form checks *)
  val isSuperkey : {universe : attr_set, fds : t} * attr_set -> bool
  val candidateKeys : {universe : attr_set, fds : t, maxKeys : int} -> attr_set list
  val isBcnf : {universe : attr_set, fds : t} -> bool
  val is3nf : {universe : attr_set, fds : t} -> bool

  (* Darwen (1998) algebraic FD propagation *)
  datatype select_hint =
      ConstEq of attr               (* A = c  ==>  {} -> {A} *)
    | AttrEq of attr * attr         (* A = B  ==>  {A} <-> {B} *)

  val propagateSelect : t * select_hint list -> t
  val propagateProject : {universe : attr_set, keep : attr_set, fds : t} -> t
  val propagateExtend : {fds : t, deps : attr_set, newAttr : attr} -> t
  val propagateRename : {fds : t, mapping : (attr * attr) list} -> t
  val propagateJoin : {left : t, right : t, eqPairs : (attr * attr) list} -> t
  val propagateUnion : {universe : attr_set, left : t, right : t} -> t
  val propagateGroup : {universe : attr_set, by : attr_set, aggs : attr_set, fds : t} -> t
  val propagateLeftJoin : {left : t, leftAttrs : attr_set} -> t

  (* Empirical verification against actual rows (returns first counterexample pair) *)
  val verifyOnRows :
    {fds : t, get : 'r * attr -> string} -> 'r list -> (fd * 'r * 'r) option
end
