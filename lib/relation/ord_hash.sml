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

  exception NaNKey

  (* ---- 64-Bit SplitMix64 & 63-Bit Hash Mixing ---- *)

  val golden64 : Word64.word = 0wx9E3779B97F4A7C15
  val fnvOffset64 : Word64.word = 0wxCBF29CE484222325
  val fnvPrime64 : Word64.word = 0wx00000100000001B3
  val ieeeSignMask : Word64.word = 0wx8000000000000000
  val ieeeNanKey : Word64.word = 0wxFFF8000000000000

  fun mix64 (x : Word64.word) : Word64.word =
    let
      val x1 = Word64.* (Word64.xorb (x, Word64.>> (x, 0w30)), 0wxBF58476D1CE4E5B9)
      val x2 = Word64.* (Word64.xorb (x1, Word64.>> (x1, 0w27)), 0wx94D049BB133111EB)
    in
      Word64.xorb (x2, Word64.>> (x2, 0w31))
    end

  fun toWord (w : Word64.word) : word =
    Word.fromLarge (Word64.xorb (w, Word64.>> (w, 0w63)))

  fun mixCombine64 (h1 : Word64.word, h2 : Word64.word) : Word64.word =
    let
      val s = Word64.+ (h1, golden64)
      val s = Word64.+ (s, Word64.<< (h2, 0w6))
      val s = Word64.+ (s, Word64.>> (h2, 0w2))
    in
      mix64 (Word64.xorb (h1, s))
    end

  fun hashWord64 (w : Word64.word) : word = toWord (mix64 w)

  fun hashInt64Raw (n : Int64.int) : Word64.word =
    let
      val two32 : Int64.int = 4294967296
      val hi = Int64.toInt (Int64.div (n, two32))
      val lo = Int64.toInt (Int64.mod (n, two32))
    in
      Word64.+ (Word64.<< (Word64.fromInt hi, 0w32), Word64.fromInt lo)
    end

  local
    val two32Big = IntInf.fromInt 4294967296
    val minSmall =
      case Int.minInt of
        SOME m => IntInf.fromInt m
      | NONE => IntInf.fromInt ~4611686018427387904
    val maxSmall =
      case Int.maxInt of
        SOME m => IntInf.fromInt m
      | NONE => IntInf.fromInt 4611686018427387903
  in
    fun hashIntInf64 (n : IntInf.int) : Word64.word =
      if IntInf.>= (n, minSmall) andalso IntInf.<= (n, maxSmall) then
        mix64 (Word64.fromInt (IntInf.toInt n))
      else
        let
          val signTag : Word64.word =
            if IntInf.< (n, IntInf.fromInt 0) then 0wx5555555555555555
            else 0wxAAAAAAAAAAAAAAAA
          fun loop (m, acc) =
            if IntInf.<= (m, IntInf.fromInt 0) then acc
            else
              let
                val (q, r) = IntInf.divMod (m, two32Big)
                val w = Word64.fromInt (IntInf.toInt r)
              in
                loop (q, mixCombine64 (acc, w))
              end
        in
          loop (IntInf.abs n, signTag)
        end
  end

  fun hashString64 (s : string) : Word64.word =
    let
      val n = String.size s
      fun loop (i, h) =
        if i >= n then mix64 h
        else
          let
            val b = Word64.fromInt (Char.ord (String.sub (s, i)))
            val h' = Word64.* (Word64.xorb (h, b), fnvPrime64)
          in
            loop (i + 1, h')
          end
    in
      loop (0, fnvOffset64)
    end

  (* ---- Equality & Built-In Witnesses ---- *)

  fun equal (w : 'a t) (x : 'a, y : 'a) : bool =
    #compare w (x, y) = EQUAL

  val unit : unit t = {
    compare = fn ((), ()) => EQUAL,
    hash = fn () => toWord (mix64 0wx1),
    show = fn () => "()"
  }

  val bool : bool t = {
    compare = fn (false, false) => EQUAL
               | (false, true) => LESS
               | (true, false) => GREATER
               | (true, true) => EQUAL,
    hash = fn b => toWord (mix64 (if b then 0w1 else 0w0)),
    show = fn b => if b then "true" else "false"
  }

  val int : int t = {
    compare = Int.compare,
    hash = fn n => toWord (mix64 (Word64.fromInt n)),
    show = Int.toString
  }

  val int64 : Int64.int t = {
    compare = Int64.compare,
    hash = fn n => toWord (mix64 (hashInt64Raw n)),
    show = Int64.toString
  }

  val word : word t = {
    compare = Word.compare,
    hash = fn w => toWord (mix64 (Word.toLarge w)),
    show = fn w => "0wx" ^ Word.toString w
  }

  val char : char t = {
    compare = Char.compare,
    hash = fn c => toWord (mix64 (Word64.fromInt (Char.ord c))),
    show = fn c => "#\"" ^ Char.toString c ^ "\""
  }

  val string : string t = {
    compare = String.compare,
    hash = fn s => toWord (hashString64 s),
    show = fn s => s
  }

  (* IEEE-754 binary64 canonical key via PackRealBig.toBytes:
     - Unifies -0.0 and +0.0 to +0.0.
     - Unifies all NaN payloads to canonical `ieeeNanKey` (> +inf).
     - Maps negative non-NaN to bitwise-complement, non-negative to sign-bit-flipped,
       so unsigned Word64.compare is exact totalOrder: ~inf < finite < +inf < NaN. *)
  fun packRealBytesToWord64 (v : Word8Vector.vector) : Word64.word =
    let
      fun b i = Word64.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
      val hi =
        Word64.orb
          (Word64.orb (Word64.<< (b 0, 0w56), Word64.<< (b 1, 0w48)),
           Word64.orb (Word64.<< (b 2, 0w40), Word64.<< (b 3, 0w32)))
      val lo =
        Word64.orb
          (Word64.orb (Word64.<< (b 4, 0w24), Word64.<< (b 5, 0w16)),
           Word64.orb (Word64.<< (b 6, 0w8), b 7))
    in
      Word64.orb (hi, lo)
    end

  fun canonRealKey (r : real) : Word64.word =
    if Real.isNan r then
      ieeeNanKey
    else
      let
        val r' = if Real.== (r, 0.0) then 0.0 else r
        val u = packRealBytesToWord64 (PackRealBig.toBytes r')
      in
        if Word64.>= (u, ieeeSignMask) then
          Word64.notb u
        else
          Word64.xorb (u, ieeeSignMask)
      end

  fun showRealCanon (r : real) : string =
    if Real.isNan r then "NaN"
    else if Real.== (r, 0.0) then "0.0"
    else Real.toString r

  val realTotal : real t = {
    compare = fn (x, y) => Word64.compare (canonRealKey x, canonRealKey y),
    hash = fn x => hashWord64 (canonRealKey x),
    show = showRealCanon
  }

  val realStrict : real t = {
    compare = fn (x, y) =>
      if Real.isNan x orelse Real.isNan y then raise NaNKey
      else Word64.compare (canonRealKey x, canonRealKey y),
    hash = fn x =>
      if Real.isNan x then raise NaNKey
      else hashWord64 (canonRealKey x),
    show = showRealCanon
  }

  val civilDate : CivilDate.t t = {
    compare = CivilDate.compare,
    hash = fn d => toWord (mix64 (Word64.fromInt (CivilDate.toRataDie d))),
    show = CalendarFormat.toIsoDate
  }

  val instant : DateTime.instant t = {
    compare = DateTime.compareInstant,
    hash = fn inst =>
      let
        val p = DateTime.instantToUtcPlain inst
        val rd = Word64.fromInt (CivilDate.toRataDie (DateTime.plainDate p))
        val ns = Word64.fromInt (TimeOfDay.toNanos (DateTime.plainTime p))
      in
        toWord (mixCombine64 (mix64 rd, mix64 ns))
      end,
    show = CalendarFormat.toRfc3339Utc
  }

  val rational : Rational.t t = {
    compare = Rational.compare,
    hash = fn r =>
      toWord (mixCombine64 (hashIntInf64 (Rational.num r), hashIntInf64 (Rational.den r))),
    show = Rational.toString
  }

  (* ---- Witness Combinators ---- *)

  fun option (w : 'a t) : 'a option t = {
    compare = fn (NONE, NONE) => EQUAL
               | (NONE, SOME _) => LESS
               | (SOME _, NONE) => GREATER
               | (SOME x, SOME y) => #compare w (x, y),
    hash = fn NONE => toWord (mix64 0wx243F6A8885A308D3)
            | SOME x => toWord (mixCombine64 (0wx13198A2E03707344, Word.toLarge (#hash w x))),
    show = fn NONE => "NONE"
            | SOME x => "SOME(" ^ #show w x ^ ")"
  }

  fun list (w : 'a t) : 'a list t =
    let
      fun cmp ([], []) = EQUAL
        | cmp ([], _) = LESS
        | cmp (_, []) = GREATER
        | cmp (x :: xs, y :: ys) =
            case #compare w (x, y) of
              EQUAL => cmp (xs, ys)
            | ord => ord
      fun hsh xs =
        let
          fun loop ([], acc, len) = toWord (mixCombine64 (acc, Word64.fromInt len))
            | loop (x :: rest, acc, len) =
                loop (rest, mixCombine64 (acc, Word.toLarge (#hash w x)), len + 1)
        in
          loop (xs, fnvOffset64, 0)
        end
      fun shw xs =
        "[" ^ String.concatWith ", " (List.map (#show w) xs) ^ "]"
    in
      {compare = cmp, hash = hsh, show = shw}
    end

  fun vector (w : 'a t) : 'a vector t =
    let
      fun cmp (vx, vy) =
        let
          val lx = Vector.length vx
          val ly = Vector.length vy
          val n = if lx < ly then lx else ly
          fun loop i =
            if i >= n then Int.compare (lx, ly)
            else
              case #compare w (Vector.sub (vx, i), Vector.sub (vy, i)) of
                EQUAL => loop (i + 1)
              | ord => ord
        in
          loop 0
        end
      fun hsh v =
        let
          val n = Vector.length v
          fun loop (i, acc) =
            if i >= n then toWord (mixCombine64 (acc, Word64.fromInt n))
            else loop (i + 1, mixCombine64 (acc, Word.toLarge (#hash w (Vector.sub (v, i)))))
        in
          loop (0, fnvOffset64)
        end
      fun shw v =
        "#[" ^ String.concatWith ", "
          (List.tabulate (Vector.length v, fn i => #show w (Vector.sub (v, i)))) ^ "]"
    in
      {compare = cmp, hash = hsh, show = shw}
    end

  fun pair (wa : 'a t, wb : 'b t) : ('a * 'b) t = {
    compare = fn ((a1, b1), (a2, b2)) =>
      (case #compare wa (a1, a2) of
         EQUAL => #compare wb (b1, b2)
       | ord => ord),
    hash = fn (a, b) =>
      toWord (mixCombine64 (Word.toLarge (#hash wa a), Word.toLarge (#hash wb b))),
    show = fn (a, b) =>
      "(" ^ #show wa a ^ ", " ^ #show wb b ^ ")"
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
        val h1 = Word.toLarge (#hash wa a)
        val h2 = Word.toLarge (#hash wb b)
        val h3 = Word.toLarge (#hash wc c)
      in
        toWord (mixCombine64 (mixCombine64 (h1, h2), h3))
      end,
    show = fn (a, b, c) =>
      "(" ^ #show wa a ^ ", " ^ #show wb b ^ ", " ^ #show wc c ^ ")"
  }

  fun contramap (f : 'b -> 'a, showFn : 'b -> string) (w : 'a t) : 'b t = {
    compare = fn (x, y) => #compare w (f x, f y),
    hash = fn x => #hash w (f x),
    show = showFn
  }

  fun desc (w : 'a t) : 'a t = {
    compare = fn (x, y) => #compare w (y, x),
    hash = #hash w,
    show = #show w
  }

  fun chain (cmps : ('a * 'a -> order) list) (x : 'a, y : 'a) : order =
    case cmps of
      [] => EQUAL
    | cmp :: rest =>
        (case cmp (x, y) of
           EQUAL => chain rest (x, y)
         | ord => ord)
end
