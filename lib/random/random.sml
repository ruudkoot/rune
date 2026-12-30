(* SplitMix64 (docs/plans/quickcheck.md, D2): the generator of Vigna's
   splitmix64.c, and the split of Java's SplittableRandom, whose mixGamma is
   taken from the JDK (the paper's printed version tests the wrong way round).
   All the arithmetic is in Word64, so that the numbers are the same on every
   compiler; an int appears only at the interface. *)

(* Implements: RANDOM *)
structure Random :> RANDOM =
struct
  type gen = {seed : Word64.word, gamma : Word64.word}

  (* the golden gamma: 2^64 / the golden ratio, made odd *)
  val golden : Word64.word = 0wx9E3779B97F4A7C15

  (* the finaliser: Stafford's variant 13, as splitmix64.c has it *)
  fun hash (z : Word64.word) : Word64.word =
    let
      val z = Word64.* (Word64.xorb (z, Word64.>> (z, 0w30)), 0wxBF58476D1CE4E5B9)
      val z = Word64.* (Word64.xorb (z, Word64.>> (z, 0w27)), 0wx94D049BB133111EB)
    in
      Word64.xorb (z, Word64.>> (z, 0w31))
    end

  fun bitCount (w : Word64.word) : int =
    let
      val w = Word64.- (w, Word64.andb (Word64.>> (w, 0w1), 0wx5555555555555555))
      val w = Word64.+ (Word64.andb (w, 0wx3333333333333333),
                        Word64.andb (Word64.>> (w, 0w2), 0wx3333333333333333))
      val w = Word64.andb (Word64.+ (w, Word64.>> (w, 0w4)), 0wx0F0F0F0F0F0F0F0F)
    in
      Word64.toInt (Word64.>> (Word64.* (w, 0wx0101010101010101), 0w56))
    end

  (* the gamma of a new generator: odd, with at least 24 changes between
     neighbouring bits (SplittableRandom.mixGamma) *)
  fun mixGamma (z : Word64.word) : Word64.word =
    let
      val z = Word64.* (Word64.xorb (z, Word64.>> (z, 0w33)), 0wxFF51AFD7ED558CCD)
      val z = Word64.* (Word64.xorb (z, Word64.>> (z, 0w33)), 0wxC4CEB9FE1A85EC53)
      val z = Word64.orb (Word64.xorb (z, Word64.>> (z, 0w33)), 0w1)
    in
      if bitCount (Word64.xorb (z, Word64.>> (z, 0w1))) < 24 then Word64.xorb (z, 0wxAAAAAAAAAAAAAAAA) else z
    end

  fun fromSeed (s : Word64.word) : gen = {seed = s, gamma = golden}

  fun word64 ({seed, gamma} : gen) : Word64.word * gen =
    let val s = Word64.+ (seed, gamma)
    in (hash s, {seed = s, gamma = gamma}) end

  (* new SplittableRandom (nextLong (), mixGamma (nextSeed ())) *)
  fun split (g : gen) : gen * gen =
    let
      val (x, {seed, gamma}) = word64 g
      val s = Word64.+ (seed, gamma)
    in
      ({seed = s, gamma = gamma}, {seed = x, gamma = mixGamma s})
    end

  (* the high and the low word of the 128-bit product, from 32-bit halves *)
  fun multiply (a : Word64.word, b : Word64.word) : Word64.word * Word64.word =
    let
      val mask = 0wxFFFFFFFF : Word64.word
      val (ah, al) = (Word64.>> (a, 0w32), Word64.andb (a, mask))
      val (bh, bl) = (Word64.>> (b, 0w32), Word64.andb (b, mask))
      val ll = Word64.* (al, bl)
      val lh = Word64.* (al, bh)
      val hl = Word64.* (ah, bl)
      val hh = Word64.* (ah, bh)
      val cross = Word64.+ (Word64.+ (Word64.>> (ll, 0w32), Word64.andb (lh, mask)), hl)
    in
      (Word64.+ (Word64.+ (hh, Word64.>> (lh, 0w32)), Word64.>> (cross, 0w32)),
       Word64.orb (Word64.<< (cross, 0w32), Word64.andb (ll, mask)))
    end

  (* Lemire, "Fast random integer generation in an interval" (2019): the
     high word of x * n, drawn again while the low word is below
     (2^64 - n) mod n, which is computed only when the low word is below n *)
  fun below (n : Word64.word) (g : gen) : Word64.word * gen =
    if n = 0w0 then raise Domain
    else
      let
        fun draw g = let val (x, g) = word64 g val (hi, lo) = multiply (x, n) in (hi, lo, g) end
        val (hi, lo, g) = draw g
      in
        if lo >= n then (hi, g)
        else if Word64.andb (n, Word64.- (n, 0w1)) = 0w0 then (hi, g)
        else
          let
            val t = Word64.mod (Word64.~ n, n)
            fun again (hi, lo, g) = if lo >= t then (hi, g) else again (draw g)
          in
            again (hi, lo, g)
          end
      end

  val intFits64 : bool =
    case Int.precision of
      SOME p => p <= 64
    | NONE => false

  val pow16Inf : IntInf.int = IntInf.fromInt 65536
  val pow32Inf : IntInf.int = IntInf.* (pow16Inf, pow16Inf)
  val pow63Inf : IntInf.int = IntInf.* (IntInf.fromInt 32768, IntInf.* (pow16Inf, pow32Inf))
  val pow64Inf : IntInf.int = IntInf.* (pow32Inf, pow32Inf)
  val minI64Inf : IntInf.int = IntInf.~ pow63Inf
  val maxI64Inf : IntInf.int = IntInf.- (pow63Inf, IntInf.fromInt 1)

  (* Unbiased rejection sampling in [0, span) for span > 2^64 (e.g. Poly/ML's
     arbitrary-precision Int). *)
  fun belowInf (span : IntInf.int) (g : gen) : IntInf.int * gen =
    let
      val bits = IntInf.log2 (IntInf.- (span, IntInf.fromInt 1)) + 1
      val fullWords = (bits - 1) div 64
      val topBits = ((bits - 1) mod 64) + 1
      val topMask : Word64.word =
        if topBits = 64 then 0wxFFFFFFFFFFFFFFFF
        else Word64.- (Word64.<< (0w1, Word.fromInt topBits), 0w1)
      fun drawWords (0, acc, g) = (acc, g)
        | drawWords (k, acc, g) =
            let
              val (w, g) = word64 g
              val acc' = IntInf.+ (IntInf.<< (acc, 0w64), IntInf.fromLarge (Word64.toLargeInt w))
            in
              drawWords (k - 1, acc', g)
            end
      fun attempt g =
        let
          val (top, g) = word64 g
          val topMasked = Word64.andb (top, topMask)
          val (r, g) = drawWords (fullWords, IntInf.fromLarge (Word64.toLargeInt topMasked), g)
        in
          if IntInf.< (r, span) then (r, g) else attempt g
        end
    in
      attempt g
    end

  fun int (lo : int, hi : int) (g : gen) : int * gen =
    if hi < lo then raise Domain
    else if intFits64 then
      let
        val span = Word64.+ (Word64.- (Word64.fromInt hi, Word64.fromInt lo), 0w1)
        val (x, g) = if span = 0w0 then word64 g else below span g
      in
        (Word64.toIntX (Word64.+ (Word64.fromInt lo, x)), g)
      end
    else
      let
        val loI = IntInf.fromInt lo
        val hiI = IntInf.fromInt hi
      in
        if IntInf.>= (loI, minI64Inf) andalso IntInf.<= (hiI, maxI64Inf) then
          let
            val span = Word64.+ (Word64.- (Word64.fromInt hi, Word64.fromInt lo), 0w1)
            val (x, g) = if span = 0w0 then word64 g else below span g
          in
            (Word64.toIntX (Word64.+ (Word64.fromInt lo, x)), g)
          end
        else
          let
            val span = IntInf.+ (IntInf.- (hiI, loI), IntInf.fromInt 1)
          in
            if IntInf.<= (span, pow64Inf) then
              let
                val (x, g) =
                  if span = pow64Inf then word64 g
                  else below (Word64.fromLargeInt (IntInf.toLarge span)) g
              in
                (IntInf.toInt (IntInf.+ (loI, IntInf.fromLarge (Word64.toLargeInt x))), g)
              end
            else
              let
                val (r, g) = belowInf span g
              in
                (IntInf.toInt (IntInf.+ (loI, r)), g)
              end
          end
      end

  val invTwo53 : real = 1.0 / 9007199254740992.0

  (* 53 bits, as 27 and 26 so that an int of 31 bits holds each *)
  fun real (g : gen) : real * gen =
    let
      val (x, g) = word64 g
      val high = Word64.toInt (Word64.>> (x, 0w37))
      val low = Word64.toInt (Word64.andb (Word64.>> (x, 0w11), 0wx3FFFFFF))
    in
      ((Real.fromInt high * 67108864.0 + Real.fromInt low) * invTwo53, g)
    end

  fun bool (g : gen) : bool * gen =
    let val (x, g) = word64 g
    in (Word64.>> (x, 0w63) = 0w1, g) end

  fun hashString (s : string) : Word64.word =
    hash (CharVector.foldl (fn (c, h) => hash (Word64.+ (Word64.xorb (h, Word64.fromInt (Char.ord c)), golden)))
                           (Word64.fromInt (String.size s)) s)

  fun hex (w : Word64.word) : string = StringCvt.padLeft #"0" 16 (Word64.fmt StringCvt.HEX w)

  fun toString ({seed, gamma} : gen) : string = hex seed ^ ":" ^ hex gamma

  fun hexDigit (c : char) : Word64.word option =
    if #"0" <= c andalso c <= #"9" then SOME (Word64.fromInt (Char.ord c - Char.ord #"0"))
    else if #"a" <= c andalso c <= #"f" then SOME (Word64.fromInt (Char.ord c - Char.ord #"a" + 10))
    else if #"A" <= c andalso c <= #"F" then SOME (Word64.fromInt (Char.ord c - Char.ord #"A" + 10))
    else NONE

  fun parseHexRange (s : string, start : int, stop : int) : Word64.word option =
    if start >= stop then NONE
    else
      let
        fun loop (i, acc) =
          if i = stop then SOME acc
          else
            case hexDigit (String.sub (s, i)) of
              NONE => NONE
            | SOME d =>
                if Word64.>> (acc, 0w60) <> 0w0 then NONE
                else loop (i + 1, Word64.orb (Word64.<< (acc, 0w4), d))
      in
        loop (start, 0w0)
      end

  fun fromString (s : string) : gen option =
    let
      val n = String.size s
      fun findColon i =
        if i = n then NONE
        else if String.sub (s, i) = #":" then SOME i
        else findColon (i + 1)
    in
      case findColon 0 of
        NONE => NONE
      | SOME sep =>
          (case (parseHexRange (s, 0, sep), parseHexRange (s, sep + 1, n)) of
             (SOME seed, SOME gamma) =>
               if Word64.andb (gamma, 0w1) = 0w1 then SOME {seed = seed, gamma = gamma} else NONE
           | _ => NONE)
    end

  val entropyCounter : Word64.word ref = ref 0w0

  (* 16 bytes of /dev/urandom as a seed and a gamma; the clock mixed with a
     monotonic counter when there is no such file *)
  fun fromEntropy () : gen =
    let
      fun word (v, i) =
        Word8VectorSlice.foldl
          (fn (b, w) => Word64.orb (Word64.<< (w, 0w8), Word64.fromLarge (Word8.toLarge b)))
          0w0
          (Word8VectorSlice.slice (v, i, SOME 8))
      val bytes =
        (let
           val ins = BinIO.openIn "/dev/urandom"
           val v =
             BinIO.inputN (ins, 16)
             handle ex => ((BinIO.closeIn ins handle _ => ()); raise ex)
           val () = BinIO.closeIn ins
         in
           v
         end)
        handle IO.Io _ => Word8Vector.fromList []
             | OS.SysErr _ => Word8Vector.fromList []
    in
      if Word8Vector.length bytes = 16 then
        {seed = word (bytes, 0), gamma = mixGamma (word (bytes, 8))}
      else
        let
          val c = !entropyCounter
          val () = entropyCounter := Word64.+ (c, 0w1)
          val t = Word64.fromLargeInt (Time.toNanoseconds (Time.now ()))
          val mixed = Word64.xorb (hash t, hash (Word64.+ (Word64.* (c, golden), golden)))
        in
          {seed = hash mixed, gamma = mixGamma (hash (Word64.+ (mixed, golden)))}
        end
    end
end
