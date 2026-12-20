(* Canonical scope sets for Flatt sets-of-scopes hygiene
   (docs/plans/language/scheme.md, D5 and M5).

   Represents a set of integer scope identifiers as a canonical strictly
   increasing `int vector` with deterministic comparison, symmetric-difference
   flipping, subset testing, and lossless serialization for `ScmIface`.

   Area: Compiler and languages *)
signature SCM_SCOPES =
sig
  (* ---- Types and generators ---- *)

  (* Individual non-negative integer scope identifier. *)
  type scope = int

  (* Canonical immutable set of scope identifiers stored in ascending order. *)
  type t

  (* Deterministic monotonic generator for allocating fresh scope identifiers. *)
  type gen

  (* `newGen start` creates a scope generator beginning at identifier `start`. *)
  val newGen : scope -> gen

  (* `fresh g` allocates and returns the next distinct scope identifier from `g`. *)
  val fresh : gen -> scope

  (* `peekNext g` returns the next scope identifier `g` will allocate without advancing it. *)
  val peekNext : gen -> scope

  (* ---- Construction and set operations ---- *)

  (* Empty scope set. *)
  val empty : t

  (* `singleton s` returns the scope set containing only `s`. *)
  val singleton : scope -> t

  (* `add (ss, s)` returns the scope set `ss` with scope `s` inserted. *)
  val add : t * scope -> t

  (* `remove (ss, s)` returns the scope set `ss` with scope `s` removed. *)
  val remove : t * scope -> t

  (* `flip (ss, s)` toggles membership of `s` in `ss` (symmetric difference). *)
  val flip : t * scope -> t

  (* `union (a, b)` returns the union of scope sets `a` and `b`. *)
  val union : t * t -> t

  (* `symDiff (a, b)` returns the symmetric difference of scope sets `a` and `b`. *)
  val symDiff : t * t -> t

  (* `subtract (a, b)` returns `a` with every scope in `b` removed. *)
  val subtract : t * t -> t

  (* ---- Queries, ordering, and serialization ---- *)

  (* `member (ss, s)` returns `true` iff scope `s` belongs to `ss`. *)
  val member : t * scope -> bool

  (* `isSubset (a, b)` returns `true` iff every scope in `a` is also in `b`. *)
  val isSubset : t * t -> bool

  (* `equal (a, b)` returns `true` iff `a` and `b` contain the exact same scopes. *)
  val equal : t * t -> bool

  (* `compare (a, b)` defines a deterministic total order on scope sets. *)
  val compare : t * t -> order

  (* `size ss` returns the number of scopes in `ss`. *)
  val size : t -> int

  (* `toList ss` returns the scopes of `ss` in ascending order. *)
  val toList : t -> scope list

  (* `fromList xs` constructs a canonical scope set from arbitrary list `xs`. *)
  val fromList : scope list -> t

  (* `toVector ss` returns the canonical sorted `scope vector` backing `ss`. *)
  val toVector : t -> scope vector

  (* `fromVector v` constructs a canonical scope set from vector `v`. *)
  val fromVector : scope vector -> t

  (* `shift (ss, delta)` adds `delta` to every scope identifier in `ss`. *)
  val shift : t * int -> t

  (* `maxScope ss` returns `SOME s` for the greatest scope in `ss`, or `NONE` if empty. *)
  val maxScope : t -> scope option

  (* `hash ss` computes a deterministic hash word for `ss`. *)
  val hash : t -> word

  (* `toString ss` formats `ss` as `"{s1,s2,...}"` for diagnostics. *)
  val toString : t -> string

  (* `encode ss` serializes `ss` deterministically for `ScmIface`. *)
  val encode : t -> string

  (* `decode s` deserializes a scope set encoded by `encode`, returning `NONE` if malformed. *)
  val decode : string -> t option
end
