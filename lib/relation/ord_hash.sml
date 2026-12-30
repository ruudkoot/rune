(* Canonical total ordering, deterministic 64-bit mixing hashes, and
   string formatting witnesses for relational keys, indexes, and sorts.

   Implements: ORD_HASH *)
structure OrdHash :> ORD_HASH =
struct
  type 'a t = {
    compare : 'a * 'a -> order,
    hash : 'a -> word,
    show : 'a -> string
  }

  exception NaNKey of string

  (* ---- 64-Bit SplitMix64 (via Random.hash) & FNV-1a (via Fnv1a64) ---- *)

  val golden64 : Word64.word = 0wx9E3779B97F4A7C15
  val ieeeSignMask : Word64.word = 0wx8000000000000000
  val ieeeNanKey : Word64.word = 0wxFFF8000000000000

  fun toWord (w : Word64.word) : word =
    Word.fromLarge (Word64.xorb (w, Word64.>> (w, 0w63)))

  fun mixCombine64 (h1 : Word64.word, h2 : Word64.word) : Word64.word =
    let
      val s = Word64.+ (h1, golden64)
      val s = Word64.+ (s, Word64.<< (h2, 0w6))
      val s = Word64.+ (s, Word64.>> (h2, 0w2))
    in
      Random.hash (Word64.xorb (h1, s))
    end

  fun hashWord64 (w : Word64.word) : word = toWord (Random.hash w)

  fun hashInt64Raw (n : Int64.int) : Word64.word =
    Word64.fromLargeInt (Int64.toLarge n)

  local
    val z0 = IntInf.fromInt 0
    val z1 = IntInf.fromInt 1
    val mask64 = IntInf.- (IntInf.<< (z1, 0w64), z1)
    val minI64 = IntInf.~ (IntInf.<< (z1, 0w63))
    val maxI64 = IntInf.- (IntInf.<< (z1, 0w63), z1)
  in
    fun hashIntInf64 (n : IntInf.int) : Word64.word =
      if IntInf.>= (n, minI64) andalso IntInf.<= (n, maxI64) then
        Random.hash (Word64.fromLargeInt n)
      else
        let
          val signTag : Word64.word =
            if IntInf.< (n, z0) then 0wx5555555555555555
            else 0wxAAAAAAAAAAAAAAAA
          fun loop (m, acc) =
            if IntInf.<= (m, z0) then acc
            else
              let
                val q = IntInf.~>> (m, 0w64)
                val w = Word64.fromLargeInt (IntInf.andb (m, mask64))
              in
                loop (q, mixCombine64 (acc, w))
              end
        in
          loop (IntInf.abs n, signTag)
        end
  end

  fun hashString64 (s : string) : Word64.word =
    Random.hash (Fnv1a64.computeString s)

  (* ---- Equality & Built-In Witnesses ---- *)

  fun equal (w : 'a t) (x : 'a, y : 'a) : bool =
    #compare w (x, y) = EQUAL

  val unit : unit t = {
    compare = fn ((), ()) => EQUAL,
    hash = fn () => toWord (Random.hash 0wx1),
    show = fn () => "()"
  }

  val bool : bool t = {
    compare = fn (false, false) => EQUAL
               | (false, true) => LESS
               | (true, false) => GREATER
               | (true, true) => EQUAL,
    hash = fn b => toWord (Random.hash (if b then 0w1 else 0w0)),
    show = fn b => if b then "true" else "false"
  }

  val int : int t = {
    compare = Int.compare,
    hash = fn n => toWord (Random.hash (Word64.fromLargeInt (Int.toLarge n))),
    show = Int.toString
  }

  val int64 : Int64.int t = {
    compare = Int64.compare,
    hash = fn n => toWord (Random.hash (hashInt64Raw n)),
    show = Int64.toString
  }

  val word : word t = {
    compare = Word.compare,
    hash = fn w => toWord (Random.hash (Word.toLarge w)),
    show = fn w => "0wx" ^ Word.toString w
  }

  val char : char t = {
    compare = Char.compare,
    hash = fn c => toWord (Random.hash (Word64.fromInt (Char.ord c))),
    show = fn c => "#\"" ^ Char.toString c ^ "\""
  }

  val string : string t = {
    compare = String.compare,
    hash = fn s => toWord (hashString64 s),
    show = fn s => s
  }

  (* IEEE-754 binary64 canonical key via BinaryFloat.encodeF64:
     - Unifies -0.0 and +0.0 to +0.0.
     - Unifies all NaN payloads to canonical `ieeeNanKey` (> +inf).
     - Maps negative non-NaN to bitwise-complement, non-negative to sign-bit-flipped,
       so unsigned Word64.compare is exact totalOrder: ~inf < finite < +inf < NaN. *)
  fun canonRealKey (r : real) : Word64.word =
    if Real.isNan r then
      ieeeNanKey
    else
      let
        val r' = if Real.== (r, 0.0) then 0.0 else r
        val u = Binary.getU64BEW (BinaryFloat.encodeF64 (Binary.BigEndian, r'), 0)
      in
        if Word64.>= (u, ieeeSignMask) then
          Word64.notb u
        else
          Word64.xorb (u, ieeeSignMask)
      end

  fun compareRealTotal (x : real, y : real) : order =
    if Real.isNan x then
      if Real.isNan y then EQUAL else GREATER
    else if Real.isNan y then
      LESS
    else if x < y then LESS
    else if x > y then GREATER
    else EQUAL

  fun showRealCanon (r : real) : string =
    if Real.isNan r then "NaN"
    else if Real.== (r, 0.0) then "0.0"
    else Real.toString r

  val realTotal : real t = {
    compare = compareRealTotal,
    hash = fn x => hashWord64 (canonRealKey x),
    show = showRealCanon
  }

  val realStrict : real t = {
    compare = fn (x, y) =>
      if Real.isNan x orelse Real.isNan y then
        raise NaNKey "OrdHash.realStrict: NaN key"
      else if x < y then LESS
      else if x > y then GREATER
      else EQUAL,
    hash = fn x =>
      if Real.isNan x then raise NaNKey "OrdHash.realStrict: NaN key"
      else hashWord64 (canonRealKey x),
    show = showRealCanon
  }

  val civilDate : CivilDate.t t = {
    compare = CivilDate.compare,
    hash = fn d => toWord (Random.hash (Word64.fromLargeInt (Int.toLarge (CivilDate.toRataDie d)))),
    show = CalendarFormat.toIsoDate
  }

  val instant : DateTime.instant t = {
    compare = DateTime.compareInstant,
    hash = fn inst =>
      let
        val p = DateTime.instantToUtcPlain inst
        val rd = Word64.fromLargeInt (Int.toLarge (CivilDate.toRataDie (DateTime.plainDate p)))
        val ns = Word64.fromLargeInt (Int.toLarge (TimeOfDay.toNanos (DateTime.plainTime p)))
      in
        toWord (mixCombine64 (Random.hash rd, Random.hash ns))
      end,
    show = CalendarFormat.toRfc3339Utc
  }

  val rational : Rational.t t = {
    compare = Rational.compare,
    hash = fn q =>
      toWord (mixCombine64 (hashIntInf64 (Rational.num q), hashIntInf64 (Rational.den q))),
    show = Rational.toString
  }

  (* ---- Combinators ---- *)

  fun option (w : 'a t) : 'a option t = {
    compare = fn (NONE, NONE) => EQUAL
               | (NONE, SOME _) => LESS
               | (SOME _, NONE) => GREATER
               | (SOME a, SOME b) => #compare w (a, b),
    hash = fn NONE => toWord (Random.hash 0wx243F6A8885A308D3)
            | SOME x => toWord (mixCombine64 (0wx13198A2E03707344, Word.toLarge (#hash w x))),
    show = fn NONE => "NONE"
            | SOME x => "SOME(" ^ #show w x ^ ")"
  }

  fun pair (wa : 'a t, wb : 'b t) : ('a * 'b) t = {
    compare = fn ((a1, b1), (a2, b2)) =>
      (case #compare wa (a1, a2) of
         EQUAL => #compare wb (b1, b2)
       | ord => ord),
    hash = fn (a, b) =>
      toWord (mixCombine64 (Word.toLarge (#hash wa a), Word.toLarge (#hash wb b))),
    show = fn (a, b) => "(" ^ #show wa a ^ ", " ^ #show wb b ^ ")"
  }

  fun triple (wa : 'a t, wb : 'b t, wc : 'c t) : ('a * 'b * 'c) t = {
    compare = fn ((a1, b1, c1), (a2, b2, c2)) =>
      (case #compare wa (a1, a2) of
         EQUAL =>
           (case #compare wb (b1, b2) of
              EQUAL => #compare wc (c1, c2)
            | ord => ord)
       | ord => ord),
    hash = fn (a, b, c) =>
      let
        val h12 = mixCombine64 (Word.toLarge (#hash wa a), Word.toLarge (#hash wb b))
      in
        toWord (mixCombine64 (h12, Word.toLarge (#hash wc c)))
      end,
    show = fn (a, b, c) =>
      "(" ^ #show wa a ^ ", " ^ #show wb b ^ ", " ^ #show wc c ^ ")"
  }

  fun list (w : 'a t) : 'a list t =
    let
      fun cmpLists ([], []) = EQUAL
        | cmpLists ([], _ :: _) = LESS
        | cmpLists (_ :: _, []) = GREATER
        | cmpLists (x :: xs, y :: ys) =
            (case #compare w (x, y) of
               EQUAL => cmpLists (xs, ys)
             | ord => ord)
      fun hashList xs =
        let
          fun loop ([], acc) = toWord acc
            | loop (x :: rest, acc) =
                loop (rest, mixCombine64 (acc, Word.toLarge (#hash w x)))
        in
          loop (xs, golden64)
        end
      fun showList xs = "[" ^ String.concatWith ", " (List.map (#show w) xs) ^ "]"
    in
      {compare = cmpLists, hash = hashList, show = showList}
    end

  fun vector (w : 'a t) : 'a vector t = {
    compare = fn (v1, v2) =>
      let
        val n1 = Vector.length v1
        val n2 = Vector.length v2
        val m = if n1 < n2 then n1 else n2
        fun loop i =
          if i >= m then Int.compare (n1, n2)
          else
            case #compare w (Vector.sub (v1, i), Vector.sub (v2, i)) of
              EQUAL => loop (i + 1)
            | ord => ord
      in
        loop 0
      end,
    hash = fn v =>
      let
        val n = Vector.length v
        fun loop (i, acc) =
          if i >= n then toWord acc
          else loop (i + 1, mixCombine64 (acc, Word.toLarge (#hash w (Vector.sub (v, i)))))
      in
        loop (0, mixCombine64 (golden64, Word64.fromInt n))
      end,
    show = fn v =>
      let
        val n = Vector.length v
        val elems = List.tabulate (n, fn i => #show w (Vector.sub (v, i)))
      in
        "#[" ^ String.concatWith ", " elems ^ "]"
      end
  }

  fun contramap (f : 'b -> 'a, show : 'b -> string) (w : 'a t) : 'b t = {
    compare = fn (x, y) => #compare w (f x, f y),
    hash = fn x => #hash w (f x),
    show = show
  }

  fun desc (w : 'a t) : 'a t = {
    compare = fn (x, y) => #compare w (y, x),
    hash = #hash w,
    show = #show w
  }

  fun chain ([] : ('a * 'a -> order) list) (_ : 'a * 'a) : order = EQUAL
    | chain (c :: cs) (x, y) =
        case c (x, y) of
          EQUAL => chain cs (x, y)
        | ord => ord
end
