(* Canonical total ordering, deterministic 64-bit mixing hashes, and
   string formatting witnesses for relational keys, indexes, and sorts.

   Area: Databases *)
signature ORD_HASH =
sig
  (* ---- Witness Type & Exceptions ---- *)

  (* Total ordering, congruent hash, and display witness for values of type `'a`. *)
  type 'a t = {
    compare : 'a * 'a -> order, (* Total strict weak order congruent with `hash`. *)
    hash : 'a -> word,          (* Deterministic hash satisfying `compare (x, y) = EQUAL => hash x = hash y`. *)
    show : 'a -> string         (* Human-readable formatting used in diagnostics and tables. *)
  }

  (* Raised by `realStrict` when comparing or hashing an IEEE-754 `NaN` key. *)
  exception NaNKey of string

  (* ---- Equality & Built-In Witnesses ---- *)

  (* `equal w (x, y)` is `true` iff `#compare w (x, y) = EQUAL`. *)
  val equal : 'a t -> 'a * 'a -> bool

  (* Witness for `unit`. *)
  val unit : unit t

  (* Witness for `bool` (`false < true`). *)
  val bool : bool t

  (* Witness for 63-bit immediate `int`. *)
  val int : int t

  (* Witness for 64-bit signed `Int64.int`. *)
  val int64 : Int64.int t

  (* Witness for 63-bit `word`. *)
  val word : word t

  (* Witness for `char`. *)
  val char : char t

  (* Witness for `string`. *)
  val string : string t

  (* Canonical IEEE-754 `totalOrder` witness for `real` (`-0.0 = +0.0`, `~inf < finite < +inf < NaN`, all `NaN` payloads equal). *)
  val realTotal : real t

  (* Strict witness for `real` that raises `NaNKey` on any `NaN` operand while unifying `-0.0 = +0.0`. *)
  val realStrict : real t

  (* Witness for `CivilDate.t` ordered chronologically by Rata Die. *)
  val civilDate : CivilDate.t t

  (* Witness for `DateTime.instant` ordered chronologically in UTC. *)
  val instant : DateTime.instant t

  (* Witness for exact `Rational.t`. *)
  val rational : Rational.t t

  (* ---- Witness Combinators ---- *)

  (* `option w` lifts `w` to `'a option` with `NONE < SOME x` and `NONE = NONE`. *)
  val option : 'a t -> 'a option t

  (* `list w` lifts `w` lexicographically to `'a list`. *)
  val list : 'a t -> 'a list t

  (* `vector w` lifts `w` lexicographically to `'a vector`. *)
  val vector : 'a t -> 'a vector t

  (* `pair (wa, wb)` builds a lexicographic witness over `'a * 'b`. *)
  val pair : 'a t * 'b t -> ('a * 'b) t

  (* `triple (wa, wb, wc)` builds a lexicographic witness over `'a * 'b * 'c`. *)
  val triple : 'a t * 'b t * 'c t -> ('a * 'b * 'c) t

  (* `contramap (f, show) w` pulls `w` back along projection `f`. *)
  val contramap : ('b -> 'a) * ('b -> string) -> 'a t -> 'b t

  (* `desc w` reverses the ordering of `w` while preserving its hash and printer. *)
  val desc : 'a t -> 'a t

  (* `chain cmps (x, y)` evaluates comparators `cmps` in order, returning the first non-`EQUAL` result. *)
  val chain : ('a * 'a -> order) list -> 'a * 'a -> order
end
