(* R6RS `(rnrs hashtables)` and SRFI-69 hash tables with GC-safe `eq`/`eqv`
   hashing via lazy `obj_id`, structural `equal-hash`, Unicode case-folded
   `string-ci-hash`, and CPS generic hash/equivalence callbacks
   (docs/plans/language/scheme.md, D20, M7).

   Area: Compiler and languages *)
signature SCM_HASHTAB =
sig
  (* Result of a hashtable operation: either a value or an error message. *)
  datatype 'a ht_res =
      HtOk of 'a
    | HtErr of string

  (* ---- Constructors and predicates ---- *)

  (* `makeEqHashtable cap` allocates a mutable `eq?` hashtable. *)
  val makeEqHashtable : int option -> ScmVal.scm_val

  (* `makeEqvHashtable cap` allocates a mutable `eqv?` hashtable. *)
  val makeEqvHashtable : int option -> ScmVal.scm_val

  (* `makeGenericHashtable (hashFn, equivFn, cap)` allocates a custom hashtable. *)
  val makeGenericHashtable : ScmVal.proc_val * ScmVal.proc_val * int option -> ScmVal.scm_val

  (* `isHashtable v` tests whether `v` is a Scheme hashtable. *)
  val isHashtable : ScmVal.scm_val -> bool

  (* `isHashtableMutable ht` tests whether `ht` is mutable. *)
  val isHashtableMutable : ScmVal.scm_val -> bool ht_res

  (* `hashtableSize ht` returns the entry count of `ht`. *)
  val hashtableSize : ScmVal.scm_val -> int ht_res

  (* `hashtableEquivalenceFunction ht` returns the equivalence predicate of `ht`. *)
  val hashtableEquivalenceFunction : ScmVal.scm_val -> ScmVal.scm_val ht_res

  (* `hashtableHashFunction ht` returns the hash function or `#f` for `eq`/`eqv` tables. *)
  val hashtableHashFunction : ScmVal.scm_val -> ScmVal.scm_val ht_res

  (* ---- Standard hash functions ---- *)

  (* `stringHash arr` hashes Unicode scalar array `arr` case-sensitively. *)
  val stringHash : int array -> int

  (* `stringCiHash arr` hashes Unicode scalar array `arr` after full case folding. *)
  val stringCiHash : int array -> int

  (* `symbolHash s` hashes interned symbol string `s`. *)
  val symbolHash : string -> int

  (* `equalHash v` hashes `v` structurally, terminating on cyclic graphs. *)
  val equalHash : ScmVal.scm_val -> int

  (* `eqHash v` returns a GC-safe hash based on `eq?` identity. *)
  val eqHash : ScmVal.scm_val -> int

  (* `eqvHash v` returns a GC-safe hash consistent with `eqv?`. *)
  val eqvHash : ScmVal.scm_val -> int

  (* ---- Direct operations (for eq/eqv tables) & CPS operations (general) ---- *)

  (* `hashtableRef (ht, key, def)` looks up `key` in an `eq`/`eqv` hashtable. *)
  val hashtableRef : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val ht_res

  (* `hashtableSet (ht, key, v)` stores `(key, v)` in a mutable `eq`/`eqv` hashtable. *)
  val hashtableSet : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> unit ht_res

  (* `hashtableDelete (ht, key)` removes `key` from a mutable `eq`/`eqv` hashtable. *)
  val hashtableDelete : ScmVal.scm_val * ScmVal.scm_val -> unit ht_res

  (* `hashtableContains (ht, key)` tests membership in an `eq`/`eqv` hashtable. *)
  val hashtableContains : ScmVal.scm_val * ScmVal.scm_val -> bool ht_res

  (* `hashtableCopy (ht, mut)` copies `ht` with mutability `mut`. *)
  val hashtableCopy : ScmVal.scm_val * bool -> ScmVal.scm_val ht_res

  (* `hashtableClear (ht, capOpt)` removes all entries from mutable `ht`. *)
  val hashtableClear : ScmVal.scm_val * int option -> unit ht_res

  (* `hashtableKeys ht` returns a vector of all keys in `ht`. *)
  val hashtableKeys : ScmVal.scm_val -> ScmVal.scm_val ht_res

  (* `hashtableEntries ht` returns parallel key and value vectors for `ht`. *)
  val hashtableEntries : ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) ht_res

  (* `hashtableRefCps (ht, key, def, k)` looks up `key` in any hashtable in CPS. *)
  val hashtableRefCps : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit

  (* `hashtableSetCps (ht, key, v, k)` stores `(key, v)` in any mutable hashtable in CPS. *)
  val hashtableSetCps : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit

  (* `hashtableDeleteCps (ht, key, k)` deletes `key` from any mutable hashtable in CPS. *)
  val hashtableDeleteCps : ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit

  (* `hashtableContainsCps (ht, key, k)` tests membership in any hashtable in CPS. *)
  val hashtableContainsCps : ScmVal.scm_val * ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit

  (* `hashtableUpdateCps (ht, key, proc, def, k)` updates `key` using `proc` in CPS. *)
  val hashtableUpdateCps : ScmVal.scm_val * ScmVal.scm_val * ScmVal.proc_val * ScmVal.scm_val * (ScmVal.scm_val -> unit) -> unit
end
