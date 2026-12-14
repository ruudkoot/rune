(* Total ordering and 63-bit-safe SplitMix64/FNV-1a hashing dictionaries. *)
structure OrdHash :> ORD_HASH =
struct
  type 'a t = {
    compare : 'a * 'a -> order,
    hash : 'a -> word,
    show : 'a -> string
  }

  exception NaNKey

  fun equal (d : 'a t) (x : 'a, y : 'a) : bool =
    #compare d (x, y) = EQUAL

  (* SplitMix64 finalizer reduced cleanly to host word width. *)
  fun mix64 (w : Word64.word) : Word64.word =
    let
      val z1 = Word64.* (Word64.xorb (w, Word64.>> (w, 0w30)), 0wxbf58476d1ce4e5b9)
      val z2 = Word64.* (Word64.xorb (z1, Word64.>> (z1, 0w27)), 0wx94d049bb133111eb)
    in
      Word64.xorb (z2, Word64.>> (z2, 0w31))
    end

  fun toWord (w : Word64.word) : word =
    Word.fromLarge (Word64.toLarge w)

  fun combine64 (h1 : Word64.word, h2 : Word64.word) : Word64.word =
    let
      val spread = Word64.+ (Word64.<< (h1, 0w6), Word64.>> (h1, 0w2))
    in
      mix64 (Word64.xorb (h1, Word64.+ (Word64.+ (h2, 0wx9e3779b97f4a7c15), spread)))
    end

  fun hashInt64Bits (w : Word64.word) : word =
    toWord (mix64 w)

  fun bytesToWord64BE (v : Word8Vector.vector) : Word64.word =
    let
      fun b i = Word64.fromLarge (Word8.toLarge (Word8Vector.sub (v, i)))
    in
      Word64.orb (Word64.<< (b 0, 0w56),
        Word64.orb (Word64.<< (b 1, 0w48),
          Word64.orb (Word64.<< (b 2, 0w40),
            Word64.orb (Word64.<< (b 3, 0w32),
              Word64.orb (Word64.<< (b 4, 0w24),
                Word64.orb (Word64.<< (b 5, 0w16),
                  Word64.orb (Word64.<< (b 6, 0w8), b 7)))))))
    end

  fun hashString64 (s : string) : Word64.word =
    let
      val n = String.size s
      fun go (i, h) =
        if i >= n then mix64 h
        else
          let
            val c = Word64.fromInt (Char.ord (String.sub (s, i)))
            val h' = Word64.* (Word64.xorb (h, c), 0wx100000001b3)
          in
            go (i + 1, h')
          end
    in
      go (0, 0wxcbf29ce484222325)
    end

  val unit : unit t = {
    compare = fn ((), ()) => EQUAL,
    hash = fn () => 0w1,
    show = fn () => "()"
  }

  val bool : bool t = {
    compare = fn (false, false) => EQUAL
                 | (false, true) => LESS
                 | (true, false) => GREATER
                 | (true, true) => EQUAL,
    hash = fn b => if b then toWord (mix64 0w1231) else toWord (mix64 0w1237),
    show = Bool.toString
  }

  val int : int t = {
    compare = Int.compare,
    hash = fn n => hashInt64Bits (Word64.fromLargeInt (Int.toLarge n)),
    show = Int.toString
  }

  val int64 : Int64.int t = {
    compare = Int64.compare,
    hash = fn n => hashInt64Bits (Word64.fromLargeInt (Int64.toLarge n)),
    show = Int64.toString
  }

  val word : word t = {
    compare = Word.compare,
    hash = fn w => hashInt64Bits (Word64.fromLarge (Word.toLarge w)),
    show = fn w => "0wx" ^ Word.toString w
  }

  val char : char t = {
    compare = Char.compare,
    hash = fn c => hashInt64Bits (Word64.fromInt (Char.ord c)),
    show = fn c => "#\"" ^ Char.toString c ^ "\""
  }

  val string : string t = {
    compare = String.compare,
    hash = fn s => toWord (hashString64 s),
    show = fn s => "\"" ^ String.toString s ^ "\""
  }

  (* Compare two finite or infinite non-zero IEEE-754 binary64 numbers via
     big-endian sign-magnitude to monotonic unsigned byte transformation. *)
  fun compareNonZeroNonNan (x : real, y : real) : order =
    let
      val bx = PackRealBig.toBytes x
      val by = PackRealBig.toBytes y
      val negX = Word8.>= (Word8Vector.sub (bx, 0), 0wx80)
      val negY = Word8.>= (Word8Vector.sub (by, 0), 0wx80)
      fun xformByte (b : Word8Vector.vector, neg : bool, i : int) : Word8.word =
        let
          val byte = Word8Vector.sub (b, i)
        in
          if neg then Word8.xorb (byte, 0wxFF)
          else if i = 0 then Word8.xorb (byte, 0wx80)
          else byte
        end
      fun cmpIdx i =
        if i >= 8 then EQUAL
        else
          case Word8.compare (xformByte (bx, negX, i), xformByte (by, negY, i)) of
            EQUAL => cmpIdx (i + 1)
          | ord => ord
    in
      cmpIdx 0
    end

  fun compareRealTotal (x : real, y : real) : order =
    if Real.isNan x then
      if Real.isNan y then EQUAL else GREATER
    else if Real.isNan y then
      LESS
    else if Real.== (x, 0.0) andalso Real.== (y, 0.0) then
      EQUAL
    else
      compareNonZeroNonNan (x, y)

  val canonicalNanHash : word =
    toWord (mix64 0wx7ff8000000000001)

  val canonicalZeroHash : word =
    toWord (mix64 0w0)

  fun hashRealTotal (x : real) : word =
    if Real.isNan x then
      canonicalNanHash
    else if Real.== (x, 0.0) then
      canonicalZeroHash
    else
      hashInt64Bits (bytesToWord64BE (PackRealBig.toBytes x))

  fun showReal (x : real) : string =
    if Real.isNan x then "nan"
    else if Real.== (x, 0.0) then "0.0"
    else Real.toString x

  val realTotal : real t = {
    compare = compareRealTotal,
    hash = hashRealTotal,
    show = showReal
  }

  val realStrict : real t = {
    compare = fn (x, y) =>
      if Real.isNan x orelse Real.isNan y then raise NaNKey
      else if Real.== (x, 0.0) andalso Real.== (y, 0.0) then EQUAL
      else compareNonZeroNonNan (x, y),
    hash = fn x =>
      if Real.isNan x then raise NaNKey
      else if Real.== (x, 0.0) then canonicalZeroHash
      else hashInt64Bits (bytesToWord64BE (PackRealBig.toBytes x)),
    show = showReal
  }

  val civilDate : CivilDate.t t = {
    compare = CivilDate.compare,
    hash = fn d => hashInt64Bits (Word64.fromLargeInt (Int.toLarge (CivilDate.toRataDie d))),
    show = CalendarFormat.toIsoDate
  }

  fun hashIntInf64 (n : IntInf.int) : Word64.word =
    hashString64 (IntInf.toString n)

  val instant : DateTime.instant t = {
    compare = DateTime.compareInstant,
    hash = fn inst => toWord (hashIntInf64 (DateTime.instantToEpochNanos inst)),
    show = CalendarFormat.toRfc3339Utc
  }

  val rational : Rational.t t = {
    compare = Rational.compare,
    hash = fn r =>
      toWord (combine64 (hashIntInf64 (Rational.num r), hashIntInf64 (Rational.den r))),
    show = Rational.toString
  }

  fun option (d : 'a t) : 'a option t = {
    compare = fn (NONE, NONE) => EQUAL
                 | (NONE, SOME _) => LESS
                 | (SOME _, NONE) => GREATER
                 | (SOME a, SOME b) => #compare d (a, b),
    hash = fn NONE => toWord (mix64 0wx517cc1b727220a95)
              | SOME x => toWord (combine64 (0wx9e3779b97f4a7c15,
                                             Word64.fromLarge (Word.toLarge (#hash d x)))),
    show = fn NONE => "NONE"
              | SOME x => "SOME(" ^ #show d x ^ ")"
  }

  fun list (d : 'a t) : 'a list t =
    let
      fun cmp ([], []) = EQUAL
        | cmp ([], _) = LESS
        | cmp (_, []) = GREATER
        | cmp (x :: xs, y :: ys) =
            case #compare d (x, y) of
              EQUAL => cmp (xs, ys)
            | ord => ord
      fun h xs =
        let
          fun go ([], acc) = toWord acc
            | go (x :: rest, acc) =
                go (rest, combine64 (acc, Word64.fromLarge (Word.toLarge (#hash d x))))
        in
          go (xs, 0wxcbf29ce484222325)
        end
      fun sh xs =
        "[" ^ String.concatWith ", " (List.map (#show d) xs) ^ "]"
    in
      {compare = cmp, hash = h, show = sh}
    end

  fun vector (d : 'a t) : 'a vector t =
    let
      fun cmp (u, v) =
        let
          val nu = Vector.length u
          val nv = Vector.length v
          fun go i =
            if i >= nu andalso i >= nv then EQUAL
            else if i >= nu then LESS
            else if i >= nv then GREATER
            else
              case #compare d (Vector.sub (u, i), Vector.sub (v, i)) of
                EQUAL => go (i + 1)
              | ord => ord
        in
          go 0
        end
      fun h v =
        let
          val n = Vector.length v
          fun go (i, acc) =
            if i >= n then toWord acc
            else
              go (i + 1, combine64 (acc, Word64.fromLarge (Word.toLarge (#hash d (Vector.sub (v, i))))))
        in
          go (0, 0wx811c9dc51234567)
        end
      fun sh v =
        let
          val n = Vector.length v
          val elems = List.tabulate (n, fn i => #show d (Vector.sub (v, i)))
        in
          "#[" ^ String.concatWith ", " elems ^ "]"
        end
    in
      {compare = cmp, hash = h, show = sh}
    end

  fun pair (da : 'a t, db : 'b t) : ('a * 'b) t = {
    compare = fn ((a1, b1), (a2, b2)) =>
      case #compare da (a1, a2) of
        EQUAL => #compare db (b1, b2)
      | ord => ord,
    hash = fn (a, b) =>
      toWord (combine64 (Word64.fromLarge (Word.toLarge (#hash da a)),
                         Word64.fromLarge (Word.toLarge (#hash db b)))),
    show = fn (a, b) => "(" ^ #show da a ^ ", " ^ #show db b ^ ")"
  }

  fun triple (da : 'a t, db : 'b t, dc : 'c t) : ('a * 'b * 'c) t = {
    compare = fn ((a1, b1, c1), (a2, b2, c2)) =>
      (case #compare da (a1, a2) of
         EQUAL =>
           (case #compare db (b1, b2) of
              EQUAL => #compare dc (c1, c2)
            | ord => ord)
       | ord => ord),
    hash = fn (a, b, c) =>
      let
        val h1 = Word64.fromLarge (Word.toLarge (#hash da a))
        val h2 = Word64.fromLarge (Word.toLarge (#hash db b))
        val h3 = Word64.fromLarge (Word.toLarge (#hash dc c))
      in
        toWord (combine64 (combine64 (h1, h2), h3))
      end,
    show = fn (a, b, c) =>
      "(" ^ #show da a ^ ", " ^ #show db b ^ ", " ^ #show dc c ^ ")"
  }

  fun contramap (f : 'b -> 'a, sh : 'b -> string) (d : 'a t) : 'b t = {
    compare = fn (x, y) => #compare d (f x, f y),
    hash = fn x => #hash d (f x),
    show = sh
  }

  fun desc (d : 'a t) : 'a t = {
    compare = fn (x, y) => #compare d (y, x),
    hash = #hash d,
    show = #show d
  }

  fun descOn (get : 'b -> 'a, d : 'a t) (x : 'b, y : 'b) : order =
    #compare d (get y, get x)

  fun chain (cmps : ('a * 'a -> order) list) (x : 'a, y : 'a) : order =
    let
      fun go [] = EQUAL
        | go (c :: rest) =
            case c (x, y) of
              EQUAL => go rest
            | ord => ord
    in
      go cmps
    end
end
