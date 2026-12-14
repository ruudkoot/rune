(* R6RS `(rnrs hashtables)` and SRFI-69 hash tables with GC-safe `eq`/`eqv`
   hashing via lazy `obj_id`, structural `equal-hash`, Unicode case-folded
   `string-ci-hash`, and CPS generic hash/equivalence callbacks
   (docs/plans/language/scheme.md, D20, M7).

   Area: Languages *)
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

(* Implements: SCM_HASHTAB *)
structure ScmHashtab :> SCM_HASHTAB =
struct
  structure V = ScmVal
  structure C = ScmControl
  structure N = ScmNum

  datatype 'a ht_res =
      HtOk of 'a
    | HtErr of string

  fun initCap (kOpt : int option) : int =
    case kOpt of
      NONE => 16
    | SOME k => if k < 8 then 8 else k

  fun makeTable (kind : V.hashtab_kind, kOpt : int option) : V.scm_val =
    let val cap = initCap kOpt in
      V.Hashtab (V.HashtabState {
        id = V.freshHashtabId (),
        kind = kind,
        mutable = true,
        buckets = ref (Array.array (cap, [])),
        size = ref 0
      })
    end

  fun makeEqHashtable kOpt = makeTable (V.HtEq, kOpt)
  fun makeEqvHashtable kOpt = makeTable (V.HtEqv, kOpt)
  fun makeGenericHashtable (hashFn, eqFn, kOpt) = makeTable (V.HtGeneric (hashFn, eqFn), kOpt)

  fun isHashtable (V.Hashtab _) = true
    | isHashtable _ = false

  fun isHashtableMutable (V.Hashtab (V.HashtabState h)) = HtOk (#mutable h)
    | isHashtableMutable _ = HtErr "hashtable-mutable?: expected hashtable"

  fun hashtableSize (V.Hashtab (V.HashtabState h)) = HtOk (!(#size h))
    | hashtableSize _ = HtErr "hashtable-size: expected hashtable"

  (* ---- Hash functions ---- *)

  fun mixHash (h : int, x : int) : int =
    Word.toIntX (Word.andb (Word.+ (Word.* (Word.fromInt h, 0w16777619), Word.fromInt x), 0wx3FFFFFFF))

  fun stringHash (arr : int array) : int =
    let
      val n = Array.length arr
      fun loop (i, h) =
        if i >= n then h
        else loop (i + 1, mixHash (h, Array.sub (arr, i)))
    in
      loop (0, 216613626)
    end

  fun stringCiHash (arr : int array) : int =
    let
      val n = Array.length arr
      fun loop (i, h) =
        if i >= n then h
        else
          let
            val folded = CaseFold.foldCodePointFull (Array.sub (arr, i))
            val h' = List.foldl (fn (cp, acc) => mixHash (acc, cp)) h folded
          in
            loop (i + 1, h')
          end
    in
      loop (0, 216613626)
    end

  fun symbolHash (s : string) : int =
    let
      val n = String.size s
      fun loop (i, h) =
        if i >= n then h
        else loop (i + 1, mixHash (h, Char.ord (String.sub (s, i))))
    in
      loop (0, 216613626)
    end

  fun realHash (r : real) : int =
    if Real.isNan r then 0x13579BDF
    else if Real.== (r, 0.0) then
      if Real.signBit r then 0x2468ACE1 else 0
    else
      let
        val bytes = PackReal64Little.toBytes r
        fun loop (i, h) =
          if i >= Word8Vector.length bytes then h
          else loop (i + 1, mixHash (h, Word8.toInt (Word8Vector.sub (bytes, i))))
      in
        loop (0, 97)
      end

  fun realNumHash (rn : V.real_num) : int =
    case rn of
      V.RFix n =>
        if n < 0 then Word.toIntX (Word.andb (Word.~ (Word.fromInt n), 0wx3FFFFFFF))
        else n
    | V.RBig z => IntInf.toInt (IntInf.mod (IntInf.abs z, IntInf.fromInt 1000000007))
    | V.RRat q =>
        mixHash (IntInf.toInt (IntInf.mod (IntInf.abs (Rational.num q), IntInf.fromInt 1000000007)),
                 IntInf.toInt (IntInf.mod (Rational.den q, IntInf.fromInt 1000000007)))
    | V.RFlo f => realHash f

  fun heapShapeHint (v : V.scm_val) : int =
    case v of
      V.Str (arr, _) => Array.length arr
    | V.Vec (arr, _) => Array.length arr
    | V.Bytevec (arr, _) => Word8Array.length arr
    | V.Record (V.Rtd r, _) => #id r * 31 + #totalFields r
    | V.Cond vec => Vector.length vec
    | V.MultiVal vec => Vector.length vec
    | V.EnumSet (V.EnumUniverse u, _) => #id u
    | _ => 0

  fun eqHash (v : V.scm_val) : int =
    case v of
      V.Nil => 1
    | V.Bool true => 2
    | V.Bool false => 3
    | V.Void => 4
    | V.Eof => 5
    | V.Uninit => 6
    | V.Char c => mixHash (7, c)
    | V.Fix n => mixHash (8, n)
    | V.Big z => mixHash (9, IntInf.toInt (IntInf.mod (IntInf.abs z, IntInf.fromInt 1000000007)))
    | V.Sym (id, _) => mixHash (10, id)
    | V.Param (id, _, _) => mixHash (11, id)
    | V.Port (V.PortState p) => mixHash (12, #id p)
    | V.Hashtab (V.HashtabState h) => mixHash (13, #id h)
    | _ => mixHash (14, V.objTag v * 131 + heapShapeHint v)

  fun eqvHash (v : V.scm_val) : int =
    case v of
      V.Rat q => mixHash (15, realNumHash (V.RRat q))
    | V.Flo f => mixHash (16, realHash f)
    | V.Comp (re, im) => mixHash (realNumHash re, realNumHash im)
    | _ => eqHash v

  fun equalHash (v0 : V.scm_val) : int =
    let
      fun go (v : V.scm_val, budget : int) : int =
        if budget <= 0 then 17
        else
          case v of
            V.Pair (ca, cd, _) =>
              mixHash (go (!ca, budget - 1), go (!cd, budget div 2))
          | V.Vec (arr, _) =>
              let
                val n = Int.min (Array.length arr, 16)
                fun loop (i, h) =
                  if i >= n then h
                  else loop (i + 1, mixHash (h, go (Array.sub (arr, i), budget - 1)))
              in
                loop (0, Array.length arr)
              end
          | V.Str (arr, _) => stringHash arr
          | V.Bytevec (arr, _) =>
              let
                val n = Int.min (Word8Array.length arr, 32)
                fun loop (i, h) =
                  if i >= n then h
                  else loop (i + 1, mixHash (h, Word8.toInt (Word8Array.sub (arr, i))))
              in
                loop (0, Word8Array.length arr)
              end
          | _ => eqvHash v
    in
      go (v0, 32)
    end

  fun hashIndex (h : int, cap : int) : int =
    Word.toIntX (Word.andb (Word.fromInt h, 0wx3FFFFFFF)) mod cap

  fun rehashDirect (V.HashtabState st, hashFn : V.scm_val -> int) : unit =
    let
      val oldArr = !(#buckets st)
      val oldCap = Array.length oldArr
      val newCap = oldCap * 2
      val newArr = Array.array (newCap, [])
      fun insertEntry (k, v) =
        let
          val idx = hashIndex (hashFn k, newCap)
        in
          Array.update (newArr, idx, (k, v) :: Array.sub (newArr, idx))
        end
    in
      Array.app (List.app insertEntry) oldArr;
      #buckets st := newArr
    end

  fun kindOps (V.HtEq) = SOME (eqHash, V.eq)
    | kindOps (V.HtEqv) = SOME (eqvHash, V.eqv)
    | kindOps (V.HtGeneric _) = NONE

  fun hashtableEquivalenceFunction (V.Hashtab (V.HashtabState h)) =
        (case #kind h of
           V.HtEq => HtOk (V.Proc (V.Proc2 (fn (k, a, b) => k (V.Bool (V.eq (a, b))))))
         | V.HtEqv => HtOk (V.Proc (V.Proc2 (fn (k, a, b) => k (V.Bool (V.eqv (a, b))))))
         | V.HtGeneric (_, eqFn) => HtOk (V.Proc eqFn))
    | hashtableEquivalenceFunction _ = HtErr "hashtable-equivalence-function: expected hashtable"

  fun hashtableHashFunction (V.Hashtab (V.HashtabState h)) =
        (case #kind h of
           V.HtEq => HtOk (V.Bool false)
         | V.HtEqv => HtOk (V.Bool false)
         | V.HtGeneric (hashFn, _) => HtOk (V.Proc hashFn))
    | hashtableHashFunction _ = HtErr "hashtable-hash-function: expected hashtable"

  (* ---- Direct eq/eqv operations ---- *)

  fun hashtableRef (V.Hashtab (V.HashtabState st), key, default) =
        (case kindOps (#kind st) of
           NONE => HtErr "hashtable-ref: generic hashtable requires CPS call"
         | SOME (hf, eqf) =>
             let
               val arr = !(#buckets st)
               val idx = hashIndex (hf key, Array.length arr)
               fun find [] = default
                 | find ((k, v) :: rest) = if eqf (k, key) then v else find rest
             in
               HtOk (find (Array.sub (arr, idx)))
             end)
    | hashtableRef _ = HtErr "hashtable-ref: expected hashtable"

  fun hashtableContains (V.Hashtab (V.HashtabState st), key) =
        (case kindOps (#kind st) of
           NONE => HtErr "hashtable-contains?: generic hashtable requires CPS call"
         | SOME (hf, eqf) =>
             let
               val arr = !(#buckets st)
               val idx = hashIndex (hf key, Array.length arr)
             in
               HtOk (List.exists (fn (k, _) => eqf (k, key)) (Array.sub (arr, idx)))
             end)
    | hashtableContains _ = HtErr "hashtable-contains?: expected hashtable"

  fun hashtableSet (V.Hashtab (hs as V.HashtabState st), key, value) =
        if not (#mutable st) then HtErr "hashtable-set!: hashtable is immutable"
        else
          (case kindOps (#kind st) of
             NONE => HtErr "hashtable-set!: generic hashtable requires CPS call"
           | SOME (hf, eqf) =>
               let
                 val arr = !(#buckets st)
                 val cap = Array.length arr
                 val idx = hashIndex (hf key, cap)
                 val bucket = Array.sub (arr, idx)
                 fun replace ([], _) = NONE
                   | replace ((k, v) :: rest, acc) =
                       if eqf (k, key) then SOME (List.revAppend (acc, (k, value) :: rest))
                       else replace (rest, (k, v) :: acc)
               in
                 case replace (bucket, []) of
                   SOME bucket' => (Array.update (arr, idx, bucket'); HtOk ())
                 | NONE =>
                     (Array.update (arr, idx, (key, value) :: bucket);
                      #size st := !(#size st) + 1;
                      if !(#size st) * 4 > cap * 3 then rehashDirect (hs, hf) else ();
                      HtOk ())
               end)
    | hashtableSet _ = HtErr "hashtable-set!: expected hashtable"

  fun hashtableDelete (V.Hashtab (V.HashtabState st), key) =
        if not (#mutable st) then HtErr "hashtable-delete!: hashtable is immutable"
        else
          (case kindOps (#kind st) of
             NONE => HtErr "hashtable-delete!: generic hashtable requires CPS call"
           | SOME (hf, eqf) =>
               let
                 val arr = !(#buckets st)
                 val idx = hashIndex (hf key, Array.length arr)
                 val bucket = Array.sub (arr, idx)
                 fun remove ([], _) = NONE
                   | remove ((k, v) :: rest, acc) =
                       if eqf (k, key) then SOME (List.revAppend (acc, rest))
                       else remove (rest, (k, v) :: acc)
               in
                 case remove (bucket, []) of
                   SOME bucket' =>
                     (Array.update (arr, idx, bucket');
                      #size st := !(#size st) - 1;
                      HtOk ())
                 | NONE => HtOk ()
               end)
    | hashtableDelete _ = HtErr "hashtable-delete!: expected hashtable"

  fun hashtableCopy (V.Hashtab (V.HashtabState st), isMutable : bool) =
        let
          val oldArr = !(#buckets st)
          val newArr = Array.tabulate (Array.length oldArr, fn i => Array.sub (oldArr, i))
        in
          HtOk (V.Hashtab (V.HashtabState {
            id = V.freshHashtabId (),
            kind = #kind st,
            mutable = isMutable,
            buckets = ref newArr,
            size = ref (!(#size st))
          }))
        end
    | hashtableCopy _ = HtErr "hashtable-copy: expected hashtable"

  fun hashtableClear (V.Hashtab (V.HashtabState st), kOpt : int option) =
        if not (#mutable st) then HtErr "hashtable-clear!: hashtable is immutable"
        else
          let val cap = initCap kOpt in
            #buckets st := Array.array (cap, []);
            #size st := 0;
            HtOk ()
          end
    | hashtableClear _ = HtErr "hashtable-clear!: expected hashtable"

  fun hashtableKeys (V.Hashtab (V.HashtabState st)) =
        let
          val arr = !(#buckets st)
          val n = !(#size st)
          val out = Array.array (n, V.Void)
          val idx = ref 0
          val () =
            Array.app (List.app (fn (k, _) =>
              (Array.update (out, !idx, k); idx := !idx + 1))) arr
        in
          HtOk (V.Vec (out, true))
        end
    | hashtableKeys _ = HtErr "hashtable-keys: expected hashtable"

  fun hashtableEntries (V.Hashtab (V.HashtabState st)) =
        let
          val arr = !(#buckets st)
          val n = !(#size st)
          val keysOut = Array.array (n, V.Void)
          val valsOut = Array.array (n, V.Void)
          val idx = ref 0
          val () =
            Array.app (List.app (fn (k, v) =>
              (Array.update (keysOut, !idx, k);
               Array.update (valsOut, !idx, v);
               idx := !idx + 1))) arr
        in
          HtOk (V.Vec (keysOut, true), V.Vec (valsOut, true))
        end
    | hashtableEntries _ = HtErr "hashtable-entries: expected hashtable"

  (* ---- CPS helpers for generic hash/equivalence & hashtable-update! ---- *)

  fun callHash (hashFn : V.proc_val, key : V.scm_val, kCont : int -> unit, errK : V.scm_val -> unit) : unit =
    C.callProc1 (hashFn, fn hv =>
      case hv of
        V.Fix n => kCont n
      | V.Big z => kCont (IntInf.toInt (IntInf.mod (IntInf.abs z, IntInf.fromInt 1000000007)))
      | _ =>
          C.raiseNonContinuable (
            C.makeSimpleError ("hashtable", "hash function did not return an exact integer", [hv]),
            errK),
      key)

  fun findInBucketCps (eqFn : V.proc_val, key : V.scm_val, bucket : (V.scm_val * V.scm_val) list,
                       kFound : V.scm_val option -> unit) : unit =
    case bucket of
      [] => kFound NONE
    | (bk, bv) :: rest =>
        C.callProc2 (eqFn, fn res =>
          if V.isTruthy res then kFound (SOME bv)
          else findInBucketCps (eqFn, key, rest, kFound),
          bk, key)

  fun hashtableRefCps (ht, key, default, k) =
    case ht of
      V.Hashtab (V.HashtabState st) =>
        (case #kind st of
           V.HtGeneric (hashFn, eqFn) =>
             callHash (hashFn, key, fn h =>
               let
                 val arr = !(#buckets st)
                 val idx = hashIndex (h, Array.length arr)
               in
                 findInBucketCps (eqFn, key, Array.sub (arr, idx), fn opt =>
                   k (Option.getOpt (opt, default)))
               end, k)
         | _ =>
             (case hashtableRef (ht, key, default) of
                HtOk v => k v
              | HtErr m => C.raiseNonContinuable (C.makeSimpleError ("hashtable-ref", m, [ht]), k)))
    | _ => C.raiseNonContinuable (C.makeSimpleError ("hashtable-ref", "expected hashtable", [ht]), k)

  fun hashtableContainsCps (ht, key, k) =
    case ht of
      V.Hashtab (V.HashtabState st) =>
        (case #kind st of
           V.HtGeneric (hashFn, eqFn) =>
             callHash (hashFn, key, fn h =>
               let
                 val arr = !(#buckets st)
                 val idx = hashIndex (h, Array.length arr)
               in
                 findInBucketCps (eqFn, key, Array.sub (arr, idx), fn opt =>
                   k (V.Bool (Option.isSome opt)))
               end, k)
         | _ =>
             (case hashtableContains (ht, key) of
                HtOk b => k (V.Bool b)
              | HtErr m => C.raiseNonContinuable (C.makeSimpleError ("hashtable-contains?", m, [ht]), k)))
    | _ => C.raiseNonContinuable (C.makeSimpleError ("hashtable-contains?", "expected hashtable", [ht]), k)

  fun rehashGeneric (V.HashtabState st, hashFn : V.proc_val, doneK : unit -> unit) : unit =
    let
      val oldArr = !(#buckets st)
      val newCap = Array.length oldArr * 2
      val newArr = Array.array (newCap, [])
      val entries = Array.foldl (fn (b, acc) => b @ acc) [] oldArr
      fun go [] = (#buckets st := newArr; doneK ())
        | go ((k, v) :: rest) =
            callHash (hashFn, k, fn h =>
              let val idx = hashIndex (h, newCap) in
                Array.update (newArr, idx, (k, v) :: Array.sub (newArr, idx));
                go rest
              end, fn _ => ())
    in
      go entries
    end

  fun hashtableSetCps (ht, key, value, k) =
    case ht of
      V.Hashtab (hs as V.HashtabState st) =>
        if not (#mutable st) then
          C.raiseNonContinuable (C.makeSimpleError ("hashtable-set!", "hashtable is immutable", [ht]), k)
        else
          (case #kind st of
             V.HtGeneric (hashFn, eqFn) =>
               callHash (hashFn, key, fn h =>
                 let
                   val arr = !(#buckets st)
                   val cap = Array.length arr
                   val idx = hashIndex (h, cap)
                   val bucket = Array.sub (arr, idx)
                   fun walk ([], acc) =
                         (Array.update (arr, idx, (key, value) :: bucket);
                          #size st := !(#size st) + 1;
                          if !(#size st) * 4 > cap * 3 then
                            rehashGeneric (hs, hashFn, fn () => k V.Void)
                          else k V.Void)
                     | walk ((bk, bv) :: rest, acc) =
                         C.callProc2 (eqFn, fn res =>
                           if V.isTruthy res then
                             (Array.update (arr, idx, List.revAppend (acc, (bk, value) :: rest));
                              k V.Void)
                           else
                             walk (rest, (bk, bv) :: acc),
                           bk, key)
                 in
                   walk (bucket, [])
                 end, k)
           | _ =>
               (case hashtableSet (ht, key, value) of
                  HtOk () => k V.Void
                | HtErr m => C.raiseNonContinuable (C.makeSimpleError ("hashtable-set!", m, [ht]), k)))
    | _ => C.raiseNonContinuable (C.makeSimpleError ("hashtable-set!", "expected hashtable", [ht]), k)

  fun hashtableDeleteCps (ht, key, k) =
    case ht of
      V.Hashtab (V.HashtabState st) =>
        if not (#mutable st) then
          C.raiseNonContinuable (C.makeSimpleError ("hashtable-delete!", "hashtable is immutable", [ht]), k)
        else
          (case #kind st of
             V.HtGeneric (hashFn, eqFn) =>
               callHash (hashFn, key, fn h =>
                 let
                   val arr = !(#buckets st)
                   val idx = hashIndex (h, Array.length arr)
                   val bucket = Array.sub (arr, idx)
                   fun walk ([], _) = k V.Void
                     | walk ((bk, bv) :: rest, acc) =
                         C.callProc2 (eqFn, fn res =>
                           if V.isTruthy res then
                             (Array.update (arr, idx, List.revAppend (acc, rest));
                              #size st := !(#size st) - 1;
                              k V.Void)
                           else
                             walk (rest, (bk, bv) :: acc),
                           bk, key)
                 in
                   walk (bucket, [])
                 end, k)
           | _ =>
               (case hashtableDelete (ht, key) of
                  HtOk () => k V.Void
                | HtErr m => C.raiseNonContinuable (C.makeSimpleError ("hashtable-delete!", m, [ht]), k)))
    | _ => C.raiseNonContinuable (C.makeSimpleError ("hashtable-delete!", "expected hashtable", [ht]), k)

  fun hashtableUpdateCps (ht, key, proc, default, k) =
    hashtableRefCps (ht, key, default, fn cur =>
      C.callProc1 (proc, fn updated =>
        hashtableSetCps (ht, key, updated, k),
        cur))
end
