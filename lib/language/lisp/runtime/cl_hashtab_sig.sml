(* GC-safe ANSI Common Lisp hash tables (`EQ`, `EQL`, `EQUAL`, `EQUALP`) backed
   by `ClVal.objId` and `ClEqual` hashing (docs/plans/language/lisp.md, D20, M7, M15).

   Area: Compiler and languages *)
signature CL_HASHTAB =
sig
  (* `makeHashTable spec` allocates a mutable GC-safe hash table. *)
  val makeHashTable : {
    test : ClVal.hashtab_test,
    size : int,
    rehashSize : real,
    rehashSizeVal : ClVal.cl_val option,
    rehashThreshold : real
  } -> ClVal.cl_hashtab

  (* `test ht` returns the equality predicate selector of `ht`. *)
  val test : ClVal.cl_hashtab -> ClVal.hashtab_test

  (* `count ht` returns the number of entries currently stored in `ht`. *)
  val count : ClVal.cl_hashtab -> int

  (* `size ht` returns the current bucket capacity of `ht`. *)
  val size : ClVal.cl_hashtab -> int

  (* `rehashSize ht` returns the rehash growth parameter of `ht`. *)
  val rehashSize : ClVal.cl_hashtab -> real

  (* `rehashSizeVal ht` returns the exact ANSI Common Lisp `:rehash-size`
     value (integer `>= 1` or float `> 1.0`) stored for `ht`. *)
  val rehashSizeVal : ClVal.cl_hashtab -> ClVal.cl_val

  (* `rehashThreshold ht` returns the load-factor threshold of `ht`. *)
  val rehashThreshold : ClVal.cl_hashtab -> real

  (* `gethash (ht, key, defaultVal)` returns `(valueOrDefault, foundP)`. *)
  val gethash : ClVal.cl_hashtab * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val * bool

  (* `puthash (ht, key, value)` inserts or updates `key` to `value`, returning `value`. *)
  val puthash : ClVal.cl_hashtab * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val

  (* `remhash (ht, key)` removes `key` from `ht`, returning `true` iff it was present. *)
  val remhash : ClVal.cl_hashtab * ClVal.cl_val -> bool

  (* `clrhash ht` removes all entries from `ht` and returns `ht`. *)
  val clrhash : ClVal.cl_hashtab -> ClVal.cl_hashtab

  (* `maphash (f, ht)` invokes `f (key, value)` for each entry in `ht`. *)
  val maphash : (ClVal.cl_val * ClVal.cl_val -> unit) * ClVal.cl_hashtab -> unit

  (* `entries ht` returns a snapshot list of all `(key, value)` pairs in `ht`. *)
  val entries : ClVal.cl_hashtab -> (ClVal.cl_val * ClVal.cl_val) list
end
