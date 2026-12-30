(* Pure immutable multi-engine pseudo-random number generators covering all
   NAG G05 base generators plus modern statistical engines (PCG64-DXSM,
   Xoshiro256++), with deterministic skip-ahead, leapfrog substreams, and
   portable ASCII serialization. Zero global mutable state, zero ref cells. *)

(* Implements: RANDOM_ENGINE *)
structure RandomEngine :> RANDOM_ENGINE =
struct
  datatype engine =
      SplitMix64
    | Mt19937_64
    | Mrg32k3a
    | WichmannHill of int
    | NagBasic
    | Pcg64
    | Xoshiro256pp

  datatype raw_state =
      StSplitMix64 of {seed : Word64.word, gamma : Word64.word}
    | StMt19937_64 of {mt : Word64.word vector, mti : int}
    | StMrg32k3a of {s10 : Word64.word, s11 : Word64.word, s12 : Word64.word,
                      s20 : Word64.word, s21 : Word64.word, s22 : Word64.word}
    | StWichmannHill of {subId : int,
                          a1 : Word64.word, m1 : Word64.word,
                          a2 : Word64.word, m2 : Word64.word,
                          a3 : Word64.word, m3 : Word64.word,
                          a4 : Word64.word, m4 : Word64.word,
                          w : Word64.word, x : Word64.word,
                          y : Word64.word, z : Word64.word}
    | StNagBasic of Word64.word
    | StPcg64 of {sHi : Word64.word, sLo : Word64.word,
                   iHi : Word64.word, iLo : Word64.word}
    | StXoshiro256pp of {s0 : Word64.word, s1 : Word64.word,
                          s2 : Word64.word, s3 : Word64.word}

  type state = {raw : raw_state, stride : IntInf.int}

  (* ---- Common constants and bit helpers ---- *)

  val zeroInf : IntInf.int = IntInf.fromInt 0
  val oneInf : IntInf.int = IntInf.fromInt 1
  val twoInf : IntInf.int = IntInf.fromInt 2
  val golden : Word64.word = 0wx9E3779B97F4A7C15
  val invTwo53 : real = 1.0 / 9007199254740992.0
  val invTwo52 : real = 1.0 / 4503599627370496.0
  val invMrgNorm : real = 1.0 / 4294967088.0

  val pow16Inf : IntInf.int = IntInf.fromInt 65536
  val pow32Inf : IntInf.int = IntInf.* (pow16Inf, pow16Inf)
  val pow63Inf : IntInf.int = IntInf.* (IntInf.fromInt 32768, IntInf.* (pow16Inf, pow32Inf))
  val pow64Inf : IntInf.int = IntInf.* (pow32Inf, pow32Inf)
  val mask64Inf : IntInf.int = IntInf.- (pow64Inf, oneInf)
  val minI64Inf : IntInf.int = IntInf.~ pow63Inf
  val maxI64Inf : IntInf.int = IntInf.- (pow63Inf, oneInf)

  val intFits64 : bool =
    case Int.precision of
      SOME p => p <= 64
    | NONE => false

  fun infToLowW64 (n : IntInf.int) : Word64.word =
    Word64.fromLargeInt (IntInf.toLarge (IntInf.andb (n, mask64Inf)))

  fun w64ToInf (w : Word64.word) : IntInf.int =
    IntInf.fromLarge (Word64.toLargeInt w)

  (* Convert positive IntInf to MSB-first list of bits. *)
  fun infToBitsMsb (n : IntInf.int) : bool list =
    let
      fun go (cur, acc) =
        if cur = zeroInf then acc
        else
          let
            val bit = IntInf.andb (cur, oneInf) = oneInf
          in
            go (IntInf.~>> (cur, 0w1), bit :: acc)
          end
    in
      go (n, [])
    end

  fun rotl64 (x : Word64.word, k : Word.word) : Word64.word =
    Word64.orb (Word64.<< (x, k), Word64.>> (x, Word.- (0w64, k)))

  fun bitCount64 (w : Word64.word) : int =
    let
      val w = Word64.- (w, Word64.andb (Word64.>> (w, 0w1), 0wx5555555555555555))
      val w = Word64.+ (Word64.andb (w, 0wx3333333333333333),
                        Word64.andb (Word64.>> (w, 0w2), 0wx3333333333333333))
      val w = Word64.andb (Word64.+ (w, Word64.>> (w, 0w4)), 0wx0F0F0F0F0F0F0F0F)
    in
      Word64.toInt (Word64.>> (Word64.* (w, 0wx0101010101010101), 0w56))
    end

  fun mixGamma (z : Word64.word) : Word64.word =
    let
      val z = Word64.* (Word64.xorb (z, Word64.>> (z, 0w33)), 0wxFF51AFD7ED558CCD)
      val z = Word64.* (Word64.xorb (z, Word64.>> (z, 0w33)), 0wxC4CEB9FE1A85EC53)
      val z = Word64.orb (Word64.xorb (z, Word64.>> (z, 0w33)), 0w1)
    in
      if bitCount64 (Word64.xorb (z, Word64.>> (z, 0w1))) < 24 then
        Word64.xorb (z, 0wxAAAAAAAAAAAAAAAA)
      else z
    end

  fun mul64to128 (a : Word64.word, b : Word64.word) : Word64.word * Word64.word =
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

  fun add128 ((aHi, aLo) : Word64.word * Word64.word,
              (bHi, bLo) : Word64.word * Word64.word) : Word64.word * Word64.word =
    let
      val lo = Word64.+ (aLo, bLo)
      val carry = if lo < aLo then 0w1 else 0w0
      val hi = Word64.+ (Word64.+ (aHi, bHi), carry)
    in
      (hi, lo)
    end

  fun mul128 ((aHi, aLo) : Word64.word * Word64.word,
              (bHi, bLo) : Word64.word * Word64.word) : Word64.word * Word64.word =
    let
      val (pHi, pLo) = mul64to128 (aLo, bLo)
      val hi = Word64.+ (pHi, Word64.+ (Word64.* (aHi, bLo), Word64.* (aLo, bHi)))
    in
      (hi, pLo)
    end

  (* Spread 32-bit word into even bit positions of a 64-bit word (GF(2) square). *)
  fun spread32 (x : Word64.word) : Word64.word =
    let
      val x = Word64.andb (x, 0wx00000000FFFFFFFF)
      val x = Word64.andb (Word64.orb (x, Word64.<< (x, 0w16)), 0wx0000FFFF0000FFFF)
      val x = Word64.andb (Word64.orb (x, Word64.<< (x, 0w8)),  0wx00FF00FF00FF00FF)
      val x = Word64.andb (Word64.orb (x, Word64.<< (x, 0w4)),  0wx0F0F0F0F0F0F0F0F)
      val x = Word64.andb (Word64.orb (x, Word64.<< (x, 0w2)),  0wx3333333333333333)
    in
      Word64.andb (Word64.orb (x, Word64.<< (x, 0w1)), 0wx5555555555555555)
    end

  fun word64ToReal (w : Word64.word) : real =
    let
      val high = Word64.toInt (Word64.>> (w, 0w37))
      val low = Word64.toInt (Word64.andb (Word64.>> (w, 0w11), 0wx3FFFFFF))
    in
      (Real.fromInt high * 67108864.0 + Real.fromInt low) * invTwo53
    end

  fun word64ToRealOpen (w : Word64.word) : real =
    let
      val high = Word64.toInt (Word64.>> (w, 0w38))
      val low = Word64.toInt (Word64.andb (Word64.>> (w, 0w12), 0wx3FFFFFF))
    in
      (Real.fromInt high * 67108864.0 + Real.fromInt low + 0.5) * invTwo52
    end

  (* Internal SplitMix64 helper for deterministic seed expansion. *)
  fun smNext (s : Word64.word, g : Word64.word) : Word64.word * Word64.word =
    let
      val s' = Word64.+ (s, g)
    in
      (Random.hash s', s')
    end

  fun mixSeedArray (seeds : Word64.word vector) : Word64.word =
    let
      val n = Vector.length seeds
      fun loop (i, acc) =
        if i >= n then Random.hash acc
        else
          let
            val w = Vector.sub (seeds, i)
            val acc' = Random.hash (Word64.+ (Word64.xorb (acc, w), golden))
          in
            loop (i + 1, acc')
          end
    in
      loop (0, Word64.fromInt n)
    end

  (* ---- Hex parsing / formatting helpers ---- *)

  fun hex16 (w : Word64.word) : string =
    StringCvt.padLeft #"0" 16 (Word64.fmt StringCvt.HEX w)

  fun hex8 (w : Word64.word) : string =
    StringCvt.padLeft #"0" 8 (Word64.fmt StringCvt.HEX w)

  fun hexDigit (c : char) : int option =
    if #"0" <= c andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
    else if #"a" <= c andalso c <= #"f" then SOME (Char.ord c - Char.ord #"a" + 10)
    else if #"A" <= c andalso c <= #"F" then SOME (Char.ord c - Char.ord #"A" + 10)
    else NONE

  fun hexValUnsafe (c : char) : int =
    if #"0" <= c andalso c <= #"9" then Char.ord c - Char.ord #"0"
    else if #"A" <= c andalso c <= #"F" then Char.ord c - Char.ord #"A" + 10
    else Char.ord c - Char.ord #"a" + 10

  fun parseHexW64Range (s : string, start : int, stop : int) : Word64.word option =
    if start >= stop then NONE
    else
      let
        fun go (i, acc) =
          if i = stop then SOME acc
          else
            case hexDigit (String.sub (s, i)) of
              NONE => NONE
            | SOME d =>
                if Word64.>> (acc, 0w60) <> 0w0 then NONE
                else go (i + 1, Word64.orb (Word64.<< (acc, 0w4), Word64.fromInt d))
      in
        go (start, 0w0)
      end

  fun parseHexW64 (s : string) : Word64.word option =
    parseHexW64Range (s, 0, String.size s)

  fun parseHexInf (s : string) : IntInf.int option =
    let
      val n = String.size s
      fun go (i, acc) =
        if i = n then SOME acc
        else
          case hexDigit (String.sub (s, i)) of
            NONE => NONE
          | SOME d => go (i + 1, IntInf.+ (IntInf.<< (acc, 0w4), IntInf.fromInt d))
    in
      if n = 0 then NONE else go (0, zeroInf)
    end

  fun parseDecInt (s : string) : int option =
    let
      val n = String.size s
      fun go (i, acc) =
        if i = n then SOME acc
        else
          let val c = String.sub (s, i)
          in
            if #"0" <= c andalso c <= #"9" then
              let val d = Char.ord c - Char.ord #"0"
              in
                if acc > 100000000 then NONE else go (i + 1, acc * 10 + d)
              end
            else NONE
          end
    in
      if n = 0 then NONE else go (0, 0)
    end

  (* ---- Engine 1: SplitMix64 ---- *)

  fun smInit (seed : Word64.word) : raw_state =
    StSplitMix64 {seed = seed, gamma = golden}

  fun smInitArray (seeds : Word64.word vector) : raw_state =
    if Vector.length seeds = 1 then
      StSplitMix64 {seed = Vector.sub (seeds, 0), gamma = golden}
    else
      let
        val h1 = mixSeedArray seeds
        val h2 = Random.hash (Word64.+ (h1, golden))
      in
        StSplitMix64 {seed = h1, gamma = mixGamma h2}
      end

  fun smStep ({seed, gamma} : {seed : Word64.word, gamma : Word64.word})
      : Word64.word * raw_state =
    let
      val s' = Word64.+ (seed, gamma)
    in
      (Random.hash s', StSplitMix64 {seed = s', gamma = gamma})
    end

  fun smSkip (steps : IntInf.int, {seed, gamma}) : raw_state =
    let
      val k = infToLowW64 steps
      val s' = Word64.+ (seed, Word64.* (k, gamma))
    in
      StSplitMix64 {seed = s', gamma = gamma}
    end

  (* ---- Engine 2: MT19937-64 (Matsumoto-Nishimura 2004) ---- *)

  val mtNN : int = 312
  val mtMM : int = 156
  val mtMatrixA : Word64.word = 0wxB5026F5AA96619E9
  val mtUM : Word64.word = 0wxFFFFFFFF80000000
  val mtLM : Word64.word = 0wx000000007FFFFFFF
  val mtDeg : int = 19937

  (* Sparse non-zero bit positions of phi(z) - z^19937 (284 terms, degree gap 311). *)
  val mtPhiBits : int vector = Vector.fromList [
    0, 312, 468, 1092, 1248, 1716, 1872, 2028, 2496, 2652, 2808, 3120,
    3276, 3432, 3588, 3900, 4056, 4368, 4680, 4992, 5303, 5460, 5613, 5615,
    5616, 6078, 6084, 6234, 6237, 6240, 6388, 6390, 6396, 6543, 6544, 6546,
    6552, 6702, 6855, 6858, 6864, 7008, 7014, 7163, 7164, 7170, 7176, 7475,
    7632, 7636, 7644, 7787, 7788, 7791, 7792, 7938, 7956, 8093, 8094, 8099,
    8103, 8112, 8250, 8256, 8268, 8406, 8411, 8412, 8558, 8713, 8714, 8717,
    8723, 8868, 8870, 8880, 9023, 9024, 9026, 9035, 9036, 9048, 9182, 9333,
    9335, 9338, 9347, 9360, 9494, 9650, 9798, 9953, 9954, 9957, 9961, 9984,
    10110, 10116, 10266, 10271, 10272, 10295, 10422, 10434, 10578, 10581, 10583, 10589,
    10590, 10605, 10607, 10734, 10746, 10890, 10902, 11046, 11054, 11070, 11202, 11205,
    11209, 11210, 11213, 11226, 11229, 11358, 11364, 11366, 11380, 11382, 11514, 11519,
    11520, 11522, 11535, 11536, 11538, 11670, 11678, 11694, 11826, 11829, 11831, 11834,
    11847, 11850, 11982, 11990, 12000, 12006, 12138, 12146, 12155, 12156, 12162, 12294,
    12450, 12453, 12457, 12467, 12606, 12612, 12624, 12628, 12762, 12767, 12768, 12779,
    12780, 12783, 12784, 12918, 12930, 13074, 13077, 13079, 13085, 13086, 13091, 13095,
    13230, 13242, 13248, 13386, 13398, 13403, 13404, 13542, 13550, 13698, 13701, 13705,
    13706, 13709, 13715, 13854, 13860, 13862, 13872, 14010, 14015, 14016, 14018, 14027,
    14028, 14166, 14174, 14322, 14325, 14327, 14330, 14339, 14478, 14486, 14634, 14642,
    14790, 14946, 14949, 14953, 15102, 15108, 15258, 15263, 15264, 15414, 15426, 15570,
    15573, 15575, 15581, 15582, 15726, 15738, 15882, 15894, 16038, 16046, 16194, 16197,
    16201, 16202, 16205, 16350, 16356, 16358, 16506, 16511, 16512, 16514, 16662, 16670,
    16818, 16821, 16823, 16826, 16974, 16982, 17130, 17138, 17286, 17442, 17445, 17449,
    17598, 17604, 17754, 17759, 17760, 17910, 18066, 18069, 18071, 18222, 18378, 18534,
    18690, 18693, 18846, 19002, 19158, 19314, 19470, 19626
  ]

  fun mtInitRaw (seed : Word64.word) : Word64.word vector =
    let
      val arr = Array.array (mtNN, 0w0 : Word64.word)
      val () = Array.update (arr, 0, seed)
      fun fill i =
        if i >= mtNN then Array.vector arr
        else
          let
            val prev = Array.sub (arr, i - 1)
            val v = Word64.+ (Word64.* (0w6364136223846793005,
                                        Word64.xorb (prev, Word64.>> (prev, 0w62))),
                              Word64.fromInt i)
          in
            Array.update (arr, i, v);
            fill (i + 1)
          end
    in
      fill 1
    end

  fun mtInit (seed : Word64.word) : raw_state =
    StMt19937_64 {mt = mtInitRaw seed, mti = mtNN}

  fun mtInitArray (keys : Word64.word vector) : raw_state =
    let
      val keyLen = Vector.length keys
      val initVec = mtInitRaw 0w19650218
      val arr = Array.tabulate (mtNN, fn idx => Vector.sub (initVec, idx))
      val k0 = if mtNN > keyLen then mtNN else keyLen
      fun loop1 (rem, i, j) =
        if rem = 0 then i
        else
          let
            val prev = Array.sub (arr, i - 1)
            val mixed = Word64.* (Word64.xorb (prev, Word64.>> (prev, 0w62)),
                                  0w3935559000370003845)
            val v = Word64.+ (Word64.+ (Word64.xorb (Array.sub (arr, i), mixed),
                                        Vector.sub (keys, j)),
                              Word64.fromInt j)
            val () = Array.update (arr, i, v)
            val i1 = i + 1
            val j1 = j + 1
            val i2 = if i1 >= mtNN then (Array.update (arr, 0, Array.sub (arr, mtNN - 1)); 1) else i1
            val j2 = if j1 >= keyLen then 0 else j1
          in
            loop1 (rem - 1, i2, j2)
          end
      val iAfter1 = loop1 (k0, 1, 0)
      fun loop2 (rem, i) =
        if rem = 0 then ()
        else
          let
            val prev = Array.sub (arr, i - 1)
            val mixed = Word64.* (Word64.xorb (prev, Word64.>> (prev, 0w62)),
                                  0w2862933555777941757)
            val v = Word64.- (Word64.xorb (Array.sub (arr, i), mixed), Word64.fromInt i)
            val () = Array.update (arr, i, v)
            val i1 = i + 1
            val i2 = if i1 >= mtNN then (Array.update (arr, 0, Array.sub (arr, mtNN - 1)); 1) else i1
          in
            loop2 (rem - 1, i2)
          end
      val () = loop2 (mtNN - 1, iAfter1)
      val () = Array.update (arr, 0, 0wx8000000000000000)
    in
      StMt19937_64 {mt = Array.vector arr, mti = mtNN}
    end

  fun mtTwist (mt : Word64.word vector) : Word64.word vector =
    let
      val arr = Array.tabulate (mtNN, fn idx => Vector.sub (mt, idx))
      fun stepOne (i, otherIdx, nextIdx) =
        let
          val x = Word64.orb (Word64.andb (Array.sub (arr, i), mtUM),
                              Word64.andb (Array.sub (arr, nextIdx), mtLM))
          val mag = if Word64.andb (x, 0w1) = 0w0 then 0w0 else mtMatrixA
          val v = Word64.xorb (Word64.xorb (Array.sub (arr, otherIdx), Word64.>> (x, 0w1)), mag)
        in
          Array.update (arr, i, v)
        end
      fun loop1 i =
        if i >= mtNN - mtMM then ()
        else (stepOne (i, i + mtMM, i + 1); loop1 (i + 1))
      fun loop2 i =
        if i >= mtNN - 1 then ()
        else (stepOne (i, i + mtMM - mtNN, i + 1); loop2 (i + 1))
      val () = loop1 0
      val () = loop2 (mtNN - mtMM)
      val () = stepOne (mtNN - 1, mtMM - 1, 0)
    in
      Array.vector arr
    end

  fun mtTemper (x : Word64.word) : Word64.word =
    let
      val x = Word64.xorb (x, Word64.andb (Word64.>> (x, 0w29), 0wx5555555555555555))
      val x = Word64.xorb (x, Word64.andb (Word64.<< (x, 0w17), 0wx71D67FFFEDA60000))
      val x = Word64.xorb (x, Word64.andb (Word64.<< (x, 0w37), 0wxFFF7EEE000000000))
    in
      Word64.xorb (x, Word64.>> (x, 0w43))
    end

  fun mtStep ({mt, mti} : {mt : Word64.word vector, mti : int})
      : Word64.word * raw_state =
    if mti >= mtNN then
      let
        val mt' = mtTwist mt
      in
        (mtTemper (Vector.sub (mt', 0)), StMt19937_64 {mt = mt', mti = 1})
      end
    else
      (mtTemper (Vector.sub (mt, mti)), StMt19937_64 {mt = mt, mti = mti + 1})

  (* GF(2)[z] polynomial arithmetic modulo MT19937-64 characteristic polynomial phi(z). *)
  fun mtPolyMulZMod (p : Word64.word array) : unit =
    let
      fun shiftUp (i, carry) =
        if i >= mtNN then ()
        else
          let
            val w = Array.sub (p, i)
            val nextCarry = Word64.>> (w, 0w63)
          in
            Array.update (p, i, Word64.orb (Word64.<< (w, 0w1), carry));
            shiftUp (i + 1, nextCarry)
          end
      val () = shiftUp (0, 0w0)
      val top = Array.sub (p, 311)
    in
      if Word64.andb (Word64.>> (top, 0w33), 0w1) = 0w1 then
        let
          val () = Array.update (p, 311, Word64.andb (top, 0wx00000001FFFFFFFF))
          val nTerms = Vector.length mtPhiBits
          fun xorPhi k =
            if k >= nTerms then ()
            else
              let
                val b = Vector.sub (mtPhiBits, k)
                val wi = b div 64
                val bi = Word.fromInt (b mod 64)
              in
                Array.update (p, wi, Word64.xorb (Array.sub (p, wi), Word64.<< (0w1, bi)));
                xorPhi (k + 1)
              end
        in
          xorPhi 0
        end
      else ()
    end

  fun mtPolySquareMod (p : Word64.word array, q : Word64.word array) : unit =
    let
      val nTerms = Vector.length mtPhiBits
      fun spreadLoop i =
        if i >= mtNN then ()
        else
          let
            val w = Array.sub (p, i)
            val lo = spread32 w
            val hi = spread32 (Word64.>> (w, 0w32))
          in
            Array.update (q, 2 * i, lo);
            Array.update (q, 2 * i + 1, hi);
            spreadLoop (i + 1)
          end
      val () = spreadLoop 0
      fun xorChunk (c : Word64.word, base : int, k : int) =
        if k >= nTerms then ()
        else
          let
            val pos = base + Vector.sub (mtPhiBits, k)
            val wi = pos div 64
            val bi = pos mod 64
            val shL = Word.fromInt bi
            val () = Array.update (q, wi, Word64.xorb (Array.sub (q, wi), Word64.<< (c, shL)))
            val () =
              if bi <> 0 then
                let val shR = Word.fromInt (64 - bi)
                in Array.update (q, wi + 1, Word64.xorb (Array.sub (q, wi + 1), Word64.>> (c, shR))) end
              else ()
          in
            xorChunk (c, base, k + 1)
          end
      fun reduceHigh w =
        if w < 312 then ()
        else
          let
            val c = Array.sub (q, w)
            val () = if c <> 0w0 then (xorChunk (c, 64 * w - mtDeg, 0); Array.update (q, w, 0w0)) else ()
          in
            reduceHigh (w - 1)
          end
      val () = reduceHigh 623
      val w311 = Array.sub (q, 311)
      val topC = Word64.>> (w311, 0w33)
      val () = Array.update (q, 311, Word64.andb (w311, 0wx00000001FFFFFFFF))
      val () = if topC <> 0w0 then xorChunk (topC, 0, 0) else ()
      fun copyBack i =
        if i >= mtNN then ()
        else (Array.update (p, i, Array.sub (q, i)); copyBack (i + 1))
    in
      copyBack 0
    end

  fun mtZPowMod (e : IntInf.int) : Word64.word vector =
    let
      val p = Array.array (mtNN, 0w0 : Word64.word)
      val q = Array.array (2 * mtNN, 0w0 : Word64.word)
      val () = Array.update (p, 0, 0w1)
      fun loop [] = Array.vector p
        | loop (bit :: rest) =
            (mtPolySquareMod (p, q);
             if bit then mtPolyMulZMod p else ();
             loop rest)
    in
      loop (infToBitsMsb e)
    end

  (* Apply polynomial g(F) to 312-word window w0 via slice-split ring-buffer Horner. *)
  fun mtApplyPoly (g : Word64.word vector, w0 : Word64.word vector) : Word64.word vector =
    let
      val r = Array.array (mtNN, 0w0 : Word64.word)
      fun xorSlice1 (head, k, lim) =
        if k >= lim then ()
        else
          (Array.update (r, head + k, Word64.xorb (Array.sub (r, head + k), Vector.sub (w0, k)));
           xorSlice1 (head, k + 1, lim))
      fun xorSlice2 (off, k) =
        if k >= mtNN then ()
        else
          (Array.update (r, k - off, Word64.xorb (Array.sub (r, k - off), Vector.sub (w0, k)));
           xorSlice2 (off, k + 1))
      fun loop (i, head) =
        if i < 0 then
          Vector.tabulate (mtNN, fn k => Array.sub (r, (head + k) mod mtNN))
        else
          let
            val n1 = if head + 1 >= mtNN then 0 else head + 1
            val nm = let val s = head + mtMM in if s >= mtNN then s - mtNN else s end
            val x = Word64.orb (Word64.andb (Array.sub (r, head), mtUM),
                                Word64.andb (Array.sub (r, n1), mtLM))
            val mag = if Word64.andb (x, 0w1) = 0w0 then 0w0 else mtMatrixA
            val nw = Word64.xorb (Word64.xorb (Array.sub (r, nm), Word64.>> (x, 0w1)), mag)
            val () = Array.update (r, head, nw)
            val head' = n1
            val wi = i div 64
            val bi = Word.fromInt (i mod 64)
            val () =
              if Word64.andb (Word64.>> (Vector.sub (g, wi), bi), 0w1) = 0w1 then
                let val splitAt = mtNN - head'
                in
                  xorSlice1 (head', 0, splitAt);
                  xorSlice2 (splitAt, splitAt)
                end
              else ()
          in
            loop (i - 1, head')
          end
    in
      loop (mtDeg - 1, 0)
    end

  fun mtStepWindow (w : Word64.word vector) : Word64.word vector =
    let
      val x = Word64.orb (Word64.andb (Vector.sub (w, 0), mtUM),
                          Word64.andb (Vector.sub (w, 1), mtLM))
      val mag = if Word64.andb (x, 0w1) = 0w0 then 0w0 else mtMatrixA
      val nw = Word64.xorb (Word64.xorb (Vector.sub (w, mtMM), Word64.>> (x, 0w1)), mag)
    in
      Vector.tabulate (mtNN, fn i => if i < mtNN - 1 then Vector.sub (w, i + 1) else nw)
    end

  fun mtSkip (steps : IntInf.int, {mt, mti}) : raw_state =
    if steps = zeroInf then StMt19937_64 {mt = mt, mti = mti}
    else if IntInf.<= (steps, IntInf.fromInt 4096) then
      let
        fun small (curMt, curMti, rem) =
          if rem = 0 then StMt19937_64 {mt = curMt, mti = curMti}
          else if curMti + rem <= mtNN then StMt19937_64 {mt = curMt, mti = curMti + rem}
          else
            let val left = mtNN - curMti
            in small (mtTwist curMt, 0, rem - left) end
      in
        small (mt, mti, IntInf.toInt steps)
      end
    else
      let
        val (w0, jSteps0) =
          if mti = mtNN then (mtTwist mt, steps)
          else if mti = 0 then (mt, steps)
          else (mtTwist mt, IntInf.- (steps, IntInf.fromInt (mtNN - mti)))
        val jSteps =
          if IntInf.log2 jSteps0 >= mtDeg then
            let val period = IntInf.- (IntInf.<< (oneInf, Word.fromInt mtDeg), oneInf)
            in IntInf.mod (jSteps0, period) end
          else jSteps0
      in
        if jSteps = zeroInf then StMt19937_64 {mt = w0, mti = 0}
        else
          let
            val g = mtZPowMod (IntInf.- (jSteps, oneInf))
            val wPrev = mtApplyPoly (g, w0)
            val wFinal = mtStepWindow wPrev
          in
            StMt19937_64 {mt = wFinal, mti = 0}
          end
      end

  (* ---- Engine 3: MRG32k3a (L'Ecuyer 1999, NAG G05 ID 3) ---- *)

  val mrgM1 : Word64.word = 0w4294967087
  val mrgM2 : Word64.word = 0w4294944443
  val mrgA12 : Word64.word = 0w1403580
  val mrgA13Neg : Word64.word = 0w810728
  val mrgA13Pos : Word64.word = Word64.- (mrgM1, mrgA13Neg)
  val mrgA21 : Word64.word = 0w527612
  val mrgA23Neg : Word64.word = 0w1370589
  val mrgA23Pos : Word64.word = Word64.- (mrgM2, mrgA23Neg)

  type mat3 =
    Word64.word * Word64.word * Word64.word *
    Word64.word * Word64.word * Word64.word *
    Word64.word * Word64.word * Word64.word

  val mrgMat1 : mat3 = (0w0, 0w1, 0w0, 0w0, 0w0, 0w1, mrgA13Pos, mrgA12, 0w0)
  val mrgMat2 : mat3 = (0w0, 0w1, 0w0, 0w0, 0w0, 0w1, mrgA23Pos, 0w0, mrgA21)
  val mat3Id : mat3 = (0w1, 0w0, 0w0, 0w0, 0w1, 0w0, 0w0, 0w0, 0w1)

  fun addMod32 (a : Word64.word, b : Word64.word, m : Word64.word) : Word64.word =
    let val s = Word64.+ (a, b) in if s >= m then Word64.- (s, m) else s end

  fun dot3Mod (a0, a1, a2, b0, b1, b2, m) : Word64.word =
    let
      val t0 = Word64.mod (Word64.* (a0, b0), m)
      val t1 = Word64.mod (Word64.* (a1, b1), m)
      val t2 = Word64.mod (Word64.* (a2, b2), m)
    in
      addMod32 (addMod32 (t0, t1, m), t2, m)
    end

  fun mat3Mul (m : Word64.word)
      ((a00, a01, a02, a10, a11, a12, a20, a21, a22) : mat3,
       (b00, b01, b02, b10, b11, b12, b20, b21, b22) : mat3) : mat3 =
    (dot3Mod (a00, a01, a02, b00, b10, b20, m),
     dot3Mod (a00, a01, a02, b01, b11, b21, m),
     dot3Mod (a00, a01, a02, b02, b12, b22, m),
     dot3Mod (a10, a11, a12, b00, b10, b20, m),
     dot3Mod (a10, a11, a12, b01, b11, b21, m),
     dot3Mod (a10, a11, a12, b02, b12, b22, m),
     dot3Mod (a20, a21, a22, b00, b10, b20, m),
     dot3Mod (a20, a21, a22, b01, b11, b21, m),
     dot3Mod (a20, a21, a22, b02, b12, b22, m))

  fun mat3Vec (m : Word64.word)
      ((a00, a01, a02, a10, a11, a12, a20, a21, a22) : mat3,
       (v0, v1, v2) : Word64.word * Word64.word * Word64.word)
      : Word64.word * Word64.word * Word64.word =
    (dot3Mod (a00, a01, a02, v0, v1, v2, m),
     dot3Mod (a10, a11, a12, v0, v1, v2, m),
     dot3Mod (a20, a21, a22, v0, v1, v2, m))

  fun mat3Pow (m : Word64.word, base : mat3, bits : bool list) : mat3 =
    let
      fun go ([], acc) = acc
        | go (b :: rest, acc) =
            let
              val sq = mat3Mul m (acc, acc)
              val acc' = if b then mat3Mul m (sq, base) else sq
            in
              go (rest, acc')
            end
    in
      go (bits, mat3Id)
    end

  fun fixTriple (a, b, c, m) =
    let
      val a' = Word64.mod (a, m)
      val b' = Word64.mod (b, m)
      val c' = Word64.mod (c, m)
    in
      if a' = 0w0 andalso b' = 0w0 andalso c' = 0w0 then (0w1, 0w0, 0w0)
      else (a', b', c')
    end

  fun mrgInitFromSeed (seed : Word64.word) : raw_state =
    let
      val (w0, s0) = smNext (seed, golden)
      val (w1, s1) = smNext (s0, golden)
      val (w2, s2) = smNext (s1, golden)
      val (w3, s3) = smNext (s2, golden)
      val (w4, s4) = smNext (s3, golden)
      val (w5, _)  = smNext (s4, golden)
      val (s10, s11, s12) = fixTriple (w0, w1, w2, mrgM1)
      val (s20, s21, s22) = fixTriple (w3, w4, w5, mrgM2)
    in
      StMrg32k3a {s10 = s10, s11 = s11, s12 = s12,
                   s20 = s20, s21 = s21, s22 = s22}
    end

  fun mrgInitArray (seeds : Word64.word vector) : raw_state =
    if Vector.length seeds = 6 then
      let
        val (s10, s11, s12) = fixTriple (Vector.sub (seeds, 0), Vector.sub (seeds, 1), Vector.sub (seeds, 2), mrgM1)
        val (s20, s21, s22) = fixTriple (Vector.sub (seeds, 3), Vector.sub (seeds, 4), Vector.sub (seeds, 5), mrgM2)
      in
        StMrg32k3a {s10 = s10, s11 = s11, s12 = s12,
                     s20 = s20, s21 = s21, s22 = s22}
      end
    else mrgInitFromSeed (mixSeedArray seeds)

  fun mrgStep ({s10, s11, s12, s20, s21, s22})
      : Word64.word * Word64.word * raw_state =
    let
      val t1 = Word64.mod (Word64.* (mrgA12, s11), mrgM1)
      val t2 = Word64.mod (Word64.* (mrgA13Neg, s10), mrgM1)
      val p1 = if t1 >= t2 then Word64.- (t1, t2) else Word64.- (Word64.+ (t1, mrgM1), t2)
      val u1 = Word64.mod (Word64.* (mrgA21, s22), mrgM2)
      val u2 = Word64.mod (Word64.* (mrgA23Neg, s20), mrgM2)
      val p2 = if u1 >= u2 then Word64.- (u1, u2) else Word64.- (Word64.+ (u1, mrgM2), u2)
    in
      (p1, p2, StMrg32k3a {s10 = s11, s11 = s12, s12 = p1,
                            s20 = s21, s21 = s22, s22 = p2})
    end

  fun mrgRealFrom (p1 : Word64.word, p2 : Word64.word) : real =
    let
      val z = if p1 <= p2 then Word64.- (Word64.+ (p1, mrgM1), p2) else Word64.- (p1, p2)
      val hi = Word64.toInt (Word64.>> (z, 0w16))
      val lo = Word64.toInt (Word64.andb (z, 0wxFFFF))
    in
      (Real.fromInt hi * 65536.0 + Real.fromInt lo) * invMrgNorm
    end

  fun mrgWordFrom (p1 : Word64.word, p2 : Word64.word) : Word64.word =
    Random.hash (Word64.orb (Word64.<< (p1, 0w32), p2))

  fun mrgSkip (steps : IntInf.int, {s10, s11, s12, s20, s21, s22}) : raw_state =
    if steps = zeroInf then
      StMrg32k3a {s10 = s10, s11 = s11, s12 = s12, s20 = s20, s21 = s21, s22 = s22}
    else
      let
        val bits = infToBitsMsb steps
        val p1 = mat3Pow (mrgM1, mrgMat1, bits)
        val p2 = mat3Pow (mrgM2, mrgMat2, bits)
        val (n10, n11, n12) = mat3Vec mrgM1 (p1, (s10, s11, s12))
        val (n20, n21, n22) = mat3Vec mrgM2 (p2, (s20, s21, s22))
      in
        StMrg32k3a {s10 = n10, s11 = n11, s12 = n12,
                     s20 = n20, s21 = n21, s22 = n22}
      end

  (* ---- Engine 4: Wichmann-Hill 273 independent 4-component generators ---- *)

  val whBasePrime : Word64.word = 0w16718909
  val whBaseMult : Word64.word = 0w112

  (* 273 sets x 4 components x 5 hex chars (4-hex prime offset + 1-hex mult offset).
     All 1,092 moduli are strictly distinct primes in [16718909, 16776971]; all 4
     multipliers per generator are distinct verified primitive roots in [112, 127]
     yielding combined periods > 2^81 across all 273 sub-generators. *)
  val wh273Hex : string =
    String.concat [
      "E2862E1964E1728DF56DDEC62DBF65DDEEADDCADDCFE2DA2E4DCAABDC9EE",
      "DC263D93E7DBAEADABECDA523D7764D91ABD9DAFD9B61D5425D6CE8D902D",
      "D7BE2D4A64D4768D64AFD5BA3D3025D122BD52AFD51E0D1FA5CBFA8D3F2C",
      "D28A2CF7E7CACEAD2D2ECFDE3CE8E6C9AEBD056ECEEE3CB165C74A8CF06C",
      "CB6A2CA1A6C52EACBA6DC89A1C80A5C38AACA3EDC70E3C6D26C222BC9A2E",
      "C4861C3964BFD68C732FC31E0C3124BE32BC4FEEC11A1C0664BCE2BC17AE",
      "BF760BF164B93A8BFCAEBD5A3BD367B796ABD72DBB262BA665B5C2BBBB6D",
      "B9BE1B95E6B32E8B9D6DB81A1B80E6AF62AB71EEB6520B6164ADCAAB526F",
      "B3A60B3824AAFABB2B6CB2AA1B27A5A956BB256DB17E3B14E6A7B2BB112E",
      "B08E3AF867A49A8AEBAEAE963AC625995A8ADBEDAD6A1A96E5979EAAA9AD",
      "A9CE3A8066964EAA932EA8A23A67A793C6AA7A6FA1520A0E65923ABA266D",
      "9F1E19E8248F168A0AAE9D6209DF278CEEA9E46E9BD639C8A58C3AB9DDAF",
      "9AC209BB24897689C66D981629AAA586BEA9AE6D970E397C2683CAB98E2F",
      "95A619696480FA8973EF932A0946E47EDEB9612D91861925E77CCEB93A2D",
      "8D8A38FE277B7EA91AAF8C7638D7247AE2A8DDEF8B4A08D364781288D4ED",
      "8A2A18C466763E88CBEE875A28AF657506A8BE6E855628A1E47116B87D2C",
      "84C60871276E76A8682D83763853E76CD2A8502F7FCE3840666AFEB838EE",
      "7E72182C246612A7FF2C7BDE07D825628EA7EA2D7B2A17BBA5619287C0ED",
      "78963783665FD6A79C2F76CE376AA45DF6A76E6F754E0752A45BDA8757EC",
      "72BA272AE6587AB7386D716A3712E75712A71A6E709216EEE755AAB710AF",
      "6FDE16DCE4520286FEAF6E2226B6A54DE286E5ED6C421695A64BEAB6C96E",
      "6A7A3668A4493286AF2C685E262A644866A691EE6336161F264536B644AD",
      "6216261026448E86246D613E35FFA7419A8617AC60EA25E8643E5285FB2C",
      "5F7615DD253B0A85DDEE5AAE15A3673726A5B62E581A058B653462B59E2F",
      "56D6057A2533368583EE543605652432BE854D2D523E2541E42FE2853A6E",
      "503A0522642DD2B5082F4F8614FE642C46B4F92E4CF224E9652AC6B4D16D",
      "497A24CC25277E84AFAE48F61487E522CEB4902F46620460E420EE84752C",
      "44CA144BE51F6284506E43B63431A61D2EA440AF41EE13EB271C6EA41FAF",
      "408603D0E41ACA840FED3F7E03B6A418F6A406ED3D862383A5187E83DFEE",
      "3BD6235CA41752A3C5AC39BA234CE7161AB39DEC365A233AE5154EB36D2D",
      "350A232FA4125A835A6D33DE2300670F96B3456D331202E6260B5E8332AC",
      "328212CD65088282F8ED2F6A32AF6607DAA2D12D2CFA2297670666A2BCEF",
      "2B02128264044A82A7ED2A06126BE502CAA28FED28320248A4008AB275AF",
      "26E2323464E268A25DAF24DE321D24E1DE8244EC241211D5E7E0EEB2292F",
      "224A21CAA5E04081FB6C1F7A31BDE4DF50B1F26F1DA63194A4DEA8B1D0AC",
      "19E6118BA5DD2EB1C56D1842317BE5DC08B1A8EE169E1167A4DAD6B1746D",
      "15AE215724D872A15C6C13E6112DE5D6FEB152AD122A2112E6D69AB1242E",
      "109E0104A7D5EAB1116F0E6A10DE65D4FAA0EBED0C4E10C2A5D2C6B0D6ED",
      "0ADA309366D20EA0AFED08523080A4D11EA086AC06C6006AE4D032806DED",
      "05762046E5CDF2B05EED03A2303667CC7EA040EE0186300AE4CBA280252C",
      "004E2E2CA4CB5AA0072CE24A1E1FE6CA76ADF32DE1AA2E1264C918BDE30E",
      "E16E1E0726C8CAADCF8CDEDE0DFC24C79EADB78DDD9A2DEDA5C75EBDA42E",
      "DCE63DD706C5FABD78EEDB603DC827C49A8D6FAEDA280DB004C276BD650D",
      "D6C83D93A5C13E8D35EFD6383D7726C0BAAD2A2FD4A21D6AA4BEC8BD1B8D",
      "D2721D6224BE808D110CD1281D5324BD6E8CFC6CD0B62D3567BA12BCD22E",
      "CF623D3526B8C88CC78FCE720D33A4B862BCBA0CCCC62D22A5B7788CB06E",
      "CBE82D0466B6F68CA02ECB7E0CF307B4A8AC8D2CCA980CE405B42AAC8AEE",
      "C98A2CC967B2928C792EC8520CBDE6B20E8C588EC6AE0C9627B0E88C480F",
      "C5420C90E4B04E8C3C2CC4521C8D05ADA2AC246DC3261C7E06AD5E8C138F",
      "C1C80C63E4ABBAAC096CC0CE1C4E05AAD28BC88CC0483C4226AA52BBC22C",
      "BEB20C2FA6A8F08BB32FBE5E0C1507A8028B996CBC280C0C04A52ABB8BEE",
      "BBF81BF6A7A3CABB82ECBAC23BEAA7A296AB6EEFB9720BDFE7A1E8BB55EF",
      "B77E0BB924A0688B478CB6D01BA4A59EE2BB3FADB3420B8CE49E0A8B1A8C",
      "B2460B86879D16BB0E2FB19E1B73249B8ABB036CB0580B61059A4ABAF9AE",
      "AE180B51A799608AEAACAD103B43079810AAD46DAC981B2FE6977A8ACB2E",
      "ABA81B22059600AABAEFA9262B18A494C8BAACAEA8780B052493D8BAA5ED",
      "A7D00AFE0492C68A8AECA6562AF3A591688A7DEEA5C63ADFA79090BA6C2E",
      "A5003AD7E78F968A5EAFA4B82AC0248E2EBA4E2EA3161AB1268D9EBA3A6C",
      "A22A0AA8A78C52BA27ECA1CA1A90A78AC0AA1D0DA0D60A8566898ABA0F2E",
      "A00A1A6F8688EE8A022F9D3E0A60858816B9D92E9CF23A5627878689D08C",
      "9C622A4F6586E2A9C86E9B1E2A4B25869AB9B28F9AA63A2C0585AAB9AFEE",
      "9A383A202684D889A46C99061A1B8583C6B993EE97D62A076781AAB97F8D",
      "970229FFE680A089752F964A39E9A77FA6896A2C94B609D2E77F20B956AC",
      "931A19BEE67DD089366F91DA399F277CB0A92B8E913A1984657AA2B9146F",
      "901E097B25790E890D8C8FBA296AE57866A9072D8F2A294E267736B8F6AD",
      "8D18193DE776C2A8E08C8AEA192E2475CE88D42C8A00191B66743A88C22D",
      "89700912277350A8A78E88803909277296A897EF87A228FCA47016888D6E",
      "876638F9A66F4EA8802D85FA38E7A76DFAB8640E853828C7246D46B8586F",
      "844E08AE656ADA8849EC834E189E2569FE883B8F81F0388F8569DAB820AC",
      "810E0883A567E2B805AC8046387905671AA7F62C7F3A1872A6670E87EFEE",
      "7E3E386B26652E87DB8E7D720841E764B687D52F7D280829E763CEB7C22E",
      "7BC0181AE5634EA7A82C7A46080E8561E2B7908D78F00802876048B77EEC",
      "77D607E3055E0EA7728E771027D5865C3AA7682C764A27CE265B8E875C0F",
      "759617AE875AAA873BEE742A279E0659FAB7308F739A0788A75972B728AC",
      "726E3775A656E88720EE7200076FA55636B70E6E7052075F655550B6F30C",
      "6F9E17470554BAB6DA6C6ECA073C8752B0B6CF2C6D82372E675216B6C72F",
      "6CEA172606514A86A9ED6C02371DE44E72B69E6C6A8E2703864C98B69A8E",
      "690E16F9044B8A868B2C68A006DFE44A88A67CED67BE16D5054986B667EE",
      "671606CB66486286522E66F236B667476686482E65E806A20446B6861AAF",
      "64E0168BE545C6B6006C6408068966433EA5E92F63AA267B0742EAB5E0AC",
      "6312366D2642A285CC6E61523654074140A5C2ED5F5A364D6540C8B5B80D",
      "5E50063F06405E859F6F5D600636044032A58AAD5C423631A54026857D2E",
      "5C0A062DE53F66856B2E5BEE360A873DB2A5612E5AFE05EC853D76B53D6F",
      "5A2615E3863CC6B52AAF59A605E2E43BB8851C6F589815CEE63B9685130F",
      "558215BF253B72B4F6EC553A15B9853A98B4E2AE531025A1E43A86A4D2AE",
      "527A159A043A16A4C80F517205846439C084B62C508E2579E6394884AEAF",
      "4F382566A538E884A76E4DC62550E738A684956F4D10052F843840B47B8F",
      "4C761523A53816A4758D4B3224FB0737FAA4676C4AE234EF0737F2B445EC",
      "4A2814D3A637AAB43EEE494A24CCE7377AA41B2D46FA34BA863732A406AE",
      "45FE14AEE736D8A4056F43F224AA6436868400EC43CA249E653618B3ECAD",
      "432E348A8635A083E82E42BA3478A43596A3D26C41AE046E05355E83C1EF"
    ]

  fun whComponent (subId : int, comp : int) : Word64.word * Word64.word =
    let
      val off = ((subId - 1) * 4 + comp) * 5
      val d0 = hexValUnsafe (String.sub (wh273Hex, off))
      val d1 = hexValUnsafe (String.sub (wh273Hex, off + 1))
      val d2 = hexValUnsafe (String.sub (wh273Hex, off + 2))
      val d3 = hexValUnsafe (String.sub (wh273Hex, off + 3))
      val aOff = hexValUnsafe (String.sub (wh273Hex, off + 4))
      val delta = ((d0 * 16 + d1) * 16 + d2) * 16 + d3
      val m = Word64.+ (whBasePrime, Word64.fromInt delta)
      val a = Word64.+ (whBaseMult, Word64.fromInt aOff)
    in
      (a, m)
    end

  fun whParams (subId : int) =
    if subId < 1 orelse subId > 273 then raise Domain
    else
      let
        val (a1, m1) = whComponent (subId, 0)
        val (a2, m2) = whComponent (subId, 1)
        val (a3, m3) = whComponent (subId, 2)
        val (a4, m4) = whComponent (subId, 3)
      in
        (a1, m1, a2, m2, a3, m3, a4, m4)
      end

  fun whResidue (r : Word64.word, m : Word64.word) : Word64.word =
    Word64.+ (0w1, Word64.mod (r, Word64.- (m, 0w1)))

  fun whInit (subId : int, seed : Word64.word) : raw_state =
    let
      val (a1, m1, a2, m2, a3, m3, a4, m4) = whParams subId
      val (r0, s0) = smNext (seed, golden)
      val (r1, s1) = smNext (s0, golden)
      val (r2, s2) = smNext (s1, golden)
      val (r3, _)  = smNext (s2, golden)
    in
      StWichmannHill {
        subId = subId,
        a1 = a1, m1 = m1, a2 = a2, m2 = m2,
        a3 = a3, m3 = m3, a4 = a4, m4 = m4,
        w = whResidue (r0, m1), x = whResidue (r1, m2),
        y = whResidue (r2, m3), z = whResidue (r3, m4)
      }
    end

  fun whInitArray (subId : int, seeds : Word64.word vector) : raw_state =
    let
      val (a1, m1, a2, m2, a3, m3, a4, m4) = whParams subId
    in
      if Vector.length seeds = 4 then
        StWichmannHill {
          subId = subId,
          a1 = a1, m1 = m1, a2 = a2, m2 = m2,
          a3 = a3, m3 = m3, a4 = a4, m4 = m4,
          w = whResidue (Vector.sub (seeds, 0), m1),
          x = whResidue (Vector.sub (seeds, 1), m2),
          y = whResidue (Vector.sub (seeds, 2), m3),
          z = whResidue (Vector.sub (seeds, 3), m4)
        }
      else whInit (subId, mixSeedArray seeds)
    end

  fun powModSmall (base : Word64.word, exp : Word64.word, m : Word64.word) : Word64.word =
    let
      fun go (b, e, acc) =
        if e = 0w0 then acc
        else
          let
            val acc' = if Word64.andb (e, 0w1) = 0w1 then Word64.mod (Word64.* (acc, b), m) else acc
            val b' = Word64.mod (Word64.* (b, b), m)
          in
            go (b', Word64.>> (e, 0w1), acc')
          end
    in
      go (Word64.mod (base, m), exp, 0w1)
    end

  fun whAdvanceComp (steps : IntInf.int, a : Word64.word, m : Word64.word, v : Word64.word) : Word64.word =
    let
      val pm1 = w64ToInf (Word64.- (m, 0w1))
      val e = infToLowW64 (IntInf.mod (steps, pm1))
      val mult = powModSmall (a, e, m)
    in
      Word64.mod (Word64.* (v, mult), m)
    end

  fun whStep ({subId, a1, m1, a2, m2, a3, m3, a4, m4, w, x, y, z})
      : Word64.word * Word64.word * Word64.word * Word64.word * raw_state =
    let
      val w' = Word64.mod (Word64.* (a1, w), m1)
      val x' = Word64.mod (Word64.* (a2, x), m2)
      val y' = Word64.mod (Word64.* (a3, y), m3)
      val z' = Word64.mod (Word64.* (a4, z), m4)
    in
      (w', x', y', z',
       StWichmannHill {subId = subId,
                        a1 = a1, m1 = m1, a2 = a2, m2 = m2,
                        a3 = a3, m3 = m3, a4 = a4, m4 = m4,
                        w = w', x = x', y = y', z = z'})
    end

  fun whRealFrom (m1, m2, m3, m4, w, x, y, z) : real =
    let
      val s =
        Real.fromInt (Word64.toInt w) / Real.fromInt (Word64.toInt m1)
        + Real.fromInt (Word64.toInt x) / Real.fromInt (Word64.toInt m2)
        + Real.fromInt (Word64.toInt y) / Real.fromInt (Word64.toInt m3)
        + Real.fromInt (Word64.toInt z) / Real.fromInt (Word64.toInt m4)
      val u =
        if s >= 3.0 then s - 3.0
        else if s >= 2.0 then s - 2.0
        else if s >= 1.0 then s - 1.0
        else s
    in
      if u >= 1.0 orelse u < 0.0 then 0.0 else u
    end

  fun whWordFrom (w, x, y, z) : Word64.word =
    let
      val p1 = Word64.orb (Word64.<< (w, 0w32), x)
      val p2 = Word64.orb (Word64.<< (y, 0w32), z)
    in
      Random.hash (Word64.xorb (p1, Random.hash p2))
    end

  fun whSkip (steps : IntInf.int, {subId, a1, m1, a2, m2, a3, m3, a4, m4, w, x, y, z}) : raw_state =
    if steps = zeroInf then
      StWichmannHill {subId = subId, a1 = a1, m1 = m1, a2 = a2, m2 = m2,
                       a3 = a3, m3 = m3, a4 = a4, m4 = m4, w = w, x = x, y = y, z = z}
    else
      StWichmannHill {
        subId = subId,
        a1 = a1, m1 = m1, a2 = a2, m2 = m2,
        a3 = a3, m3 = m3, a4 = a4, m4 = m4,
        w = whAdvanceComp (steps, a1, m1, w),
        x = whAdvanceComp (steps, a2, m2, x),
        y = whAdvanceComp (steps, a3, m3, y),
        z = whAdvanceComp (steps, a4, m4, z)
      }

  (* ---- Engine 5: NAG Basic 59-bit LCG (13^13 mod 2^59, NAG G05 ID 1) ---- *)

  val nagMult : Word64.word = 0wx000113769B23C5FD
  val nagMask : Word64.word = 0wx07FFFFFFFFFFFFFF
  val nagPeriodMask : Word64.word = 0wx01FFFFFFFFFFFFFF

  fun nagInit (seed : Word64.word) : raw_state =
    StNagBasic (Word64.andb (Word64.orb (Word64.<< (seed, 0w1), 0w1), nagMask))

  fun nagInitArray (seeds : Word64.word vector) : raw_state =
    if Vector.length seeds = 1 then nagInit (Vector.sub (seeds, 0))
    else nagInit (mixSeedArray seeds)

  fun nagStep (x : Word64.word) : Word64.word * raw_state =
    let
      val x' = Word64.andb (Word64.* (nagMult, x), nagMask)
    in
      (x', StNagBasic x')
    end

  fun powMod59 (base : Word64.word, exp : Word64.word) : Word64.word =
    let
      fun go (b, e, acc) =
        if e = 0w0 then acc
        else
          let
            val acc' = if Word64.andb (e, 0w1) = 0w1 then Word64.andb (Word64.* (acc, b), nagMask) else acc
            val b' = Word64.andb (Word64.* (b, b), nagMask)
          in
            go (b', Word64.>> (e, 0w1), acc')
          end
    in
      go (Word64.andb (base, nagMask), exp, 0w1)
    end

  fun nagSkip (steps : IntInf.int, x : Word64.word) : raw_state =
    let
      val e = Word64.andb (infToLowW64 steps, nagPeriodMask)
      val mult = powMod59 (nagMult, e)
    in
      StNagBasic (Word64.andb (Word64.* (x, mult), nagMask))
    end

  (* ---- Engine 6: PCG64-DXSM (O'Neill / NumPy default) ---- *)

  val pcgMult : Word64.word = 0wxDA942042E4DD58B5
  val pcgDefaultIncHi : Word64.word = 0wx2360ED051FC65DA4
  val pcgDefaultIncLo : Word64.word = 0wx4385DF649FCCF645

  fun pcgAdvance1 (sHi, sLo, iHi, iLo) : Word64.word * Word64.word =
    let
      val (pHi, pLo) = mul64to128 (sLo, pcgMult)
      val mHi = Word64.+ (pHi, Word64.* (sHi, pcgMult))
    in
      add128 ((mHi, pLo), (iHi, iLo))
    end

  fun pcgSeedRaw (initHi, initLo, incHi, incLo) : raw_state =
    let
      val iLo = Word64.orb (incLo, 0w1)
      val (s1Hi, s1Lo) = pcgAdvance1 (0w0, 0w0, incHi, iLo)
      val (s2Hi, s2Lo) = add128 ((s1Hi, s1Lo), (initHi, initLo))
      val (s3Hi, s3Lo) = pcgAdvance1 (s2Hi, s2Lo, incHi, iLo)
    in
      StPcg64 {sHi = s3Hi, sLo = s3Lo, iHi = incHi, iLo = iLo}
    end

  fun pcgInit (seed : Word64.word) : raw_state =
    pcgSeedRaw (0w0, seed, pcgDefaultIncHi, pcgDefaultIncLo)

  fun pcgInitArray (seeds : Word64.word vector) : raw_state =
    if Vector.length seeds = 4 then
      pcgSeedRaw (Vector.sub (seeds, 0), Vector.sub (seeds, 1),
                  Vector.sub (seeds, 2), Vector.sub (seeds, 3))
    else
      let
        val h0 = mixSeedArray seeds
        val (w0, s0) = smNext (h0, golden)
        val (w1, s1) = smNext (s0, golden)
        val (w2, s2) = smNext (s1, golden)
        val (w3, _)  = smNext (s2, golden)
      in
        pcgSeedRaw (w0, w1, w2, w3)
      end

  fun pcgStep ({sHi, sLo, iHi, iLo}) : Word64.word * raw_state =
    let
      val loOdd = Word64.orb (sLo, 0w1)
      val h1 = Word64.xorb (sHi, Word64.>> (sHi, 0w32))
      val h2 = Word64.* (h1, pcgMult)
      val h3 = Word64.xorb (h2, Word64.>> (h2, 0w48))
      val out = Word64.* (h3, loOdd)
      val (nHi, nLo) = pcgAdvance1 (sHi, sLo, iHi, iLo)
    in
      (out, StPcg64 {sHi = nHi, sLo = nLo, iHi = iHi, iLo = iLo})
    end

  fun pcgSkip (steps : IntInf.int, {sHi, sLo, iHi, iLo}) : raw_state =
    let
      val dLo0 = infToLowW64 steps
      val dHi0 = infToLowW64 (IntInf.~>> (steps, 0w64))
      fun go (dHi, dLo, cm, cp, am, ap) =
        if dHi = 0w0 andalso dLo = 0w0 then
          let val (nHi, nLo) = add128 (mul128 (am, (sHi, sLo)), ap)
          in StPcg64 {sHi = nHi, sLo = nLo, iHi = iHi, iLo = iLo} end
        else
          let
            val (am', ap') =
              if Word64.andb (dLo, 0w1) = 0w1 then
                (mul128 (am, cm), add128 (mul128 (ap, cm), cp))
              else (am, ap)
            val cp' = mul128 (add128 (cm, (0w0, 0w1)), cp)
            val cm' = mul128 (cm, cm)
            val dLo' = Word64.orb (Word64.>> (dLo, 0w1), Word64.<< (dHi, 0w63))
            val dHi' = Word64.>> (dHi, 0w1)
          in
            go (dHi', dLo', cm', cp', am', ap')
          end
    in
      go (dHi0, dLo0, (0w0, pcgMult), (iHi, iLo), (0w0, 0w1), (0w0, 0w0))
    end

  (* ---- Engine 7: Xoshiro256++ (Blackman-Vigna) ---- *)

  val xoshCp0 : Word64.word = 0wx9D116F2BB0F0F001
  val xoshCp1 : Word64.word = 0wx0280002BCEFD1A5E
  val xoshCp2 : Word64.word = 0wx04B4EDCF26259F85
  val xoshCp3 : Word64.word = 0wx0003C03C3F3ECB19

  fun xoshNonZero (s0, s1, s2, s3) : raw_state =
    if s0 = 0w0 andalso s1 = 0w0 andalso s2 = 0w0 andalso s3 = 0w0 then
      StXoshiro256pp {s0 = golden, s1 = 0w0, s2 = 0w0, s3 = 0w0}
    else
      StXoshiro256pp {s0 = s0, s1 = s1, s2 = s2, s3 = s3}

  fun xoshInit (seed : Word64.word) : raw_state =
    let
      val (w0, s0) = smNext (seed, golden)
      val (w1, s1) = smNext (s0, golden)
      val (w2, s2) = smNext (s1, golden)
      val (w3, _)  = smNext (s2, golden)
    in
      xoshNonZero (w0, w1, w2, w3)
    end

  fun xoshInitArray (seeds : Word64.word vector) : raw_state =
    if Vector.length seeds = 4 then
      xoshNonZero (Vector.sub (seeds, 0), Vector.sub (seeds, 1),
                   Vector.sub (seeds, 2), Vector.sub (seeds, 3))
    else xoshInit (mixSeedArray seeds)

  fun xoshStepRaw (s0, s1, s2, s3) : Word64.word * (Word64.word * Word64.word * Word64.word * Word64.word) =
    let
      val res = Word64.+ (rotl64 (Word64.+ (s0, s3), 0w23), s0)
      val t = Word64.<< (s1, 0w17)
      val s2' = Word64.xorb (s2, s0)
      val s3' = Word64.xorb (s3, s1)
      val s1' = Word64.xorb (s1, s2')
      val s0' = Word64.xorb (s0, s3')
      val s2'' = Word64.xorb (s2', t)
      val s3'' = rotl64 (s3', 0w45)
    in
      (res, (s0', s1', s2'', s3''))
    end

  fun xoshStep ({s0, s1, s2, s3}) : Word64.word * raw_state =
    let
      val (res, (n0, n1, n2, n3)) = xoshStepRaw (s0, s1, s2, s3)
    in
      (res, StXoshiro256pp {s0 = n0, s1 = n1, s2 = n2, s3 = n3})
    end

  fun xoshPolyMulZMod (p0, p1, p2, p3) =
    let
      val top = Word64.>> (p3, 0w63)
      val q3 = Word64.orb (Word64.<< (p3, 0w1), Word64.>> (p2, 0w63))
      val q2 = Word64.orb (Word64.<< (p2, 0w1), Word64.>> (p1, 0w63))
      val q1 = Word64.orb (Word64.<< (p1, 0w1), Word64.>> (p0, 0w63))
      val q0 = Word64.<< (p0, 0w1)
    in
      if top = 0w1 then
        (Word64.xorb (q0, xoshCp0), Word64.xorb (q1, xoshCp1),
         Word64.xorb (q2, xoshCp2), Word64.xorb (q3, xoshCp3))
      else (q0, q1, q2, q3)
    end

  fun xoshPolySquareMod (p0, p1, p2, p3) =
    let
      val q = Array.fromList [
        spread32 p0, spread32 (Word64.>> (p0, 0w32)),
        spread32 p1, spread32 (Word64.>> (p1, 0w32)),
        spread32 p2, spread32 (Word64.>> (p2, 0w32)),
        spread32 p3, spread32 (Word64.>> (p3, 0w32))
      ]
      fun xorAt (baseBit : int, w : Word64.word) =
        let
          val wi = baseBit div 64
          val bi = baseBit mod 64
          val () = Array.update (q, wi, Word64.xorb (Array.sub (q, wi), Word64.<< (w, Word.fromInt bi)))
        in
          if bi <> 0 then
            Array.update (q, wi + 1, Word64.xorb (Array.sub (q, wi + 1), Word64.>> (w, Word.fromInt (64 - bi))))
          else ()
        end
      fun reduceBit bit =
        if bit < 256 then ()
        else
          let
            val wi = bit div 64
            val bi = Word.fromInt (bit mod 64)
            val isSet = Word64.andb (Word64.>> (Array.sub (q, wi), bi), 0w1) = 0w1
            val () =
              if isSet then
                let val sh = bit - 256
                in
                  Array.update (q, wi, Word64.xorb (Array.sub (q, wi), Word64.<< (0w1, bi)));
                  xorAt (sh, xoshCp0);
                  xorAt (sh + 64, xoshCp1);
                  xorAt (sh + 128, xoshCp2);
                  xorAt (sh + 192, xoshCp3)
                end
              else ()
          in
            reduceBit (bit - 1)
          end
      val () = reduceBit 510
    in
      (Array.sub (q, 0), Array.sub (q, 1), Array.sub (q, 2), Array.sub (q, 3))
    end

  fun xoshZPowMod (e : IntInf.int) =
    let
      fun go ([], p) = p
        | go (b :: rest, p) =
            let
              val sq = xoshPolySquareMod p
              val p' = if b then xoshPolyMulZMod sq else sq
            in
              go (rest, p')
            end
    in
      go (infToBitsMsb e, (0w1, 0w0, 0w0, 0w0))
    end

  fun xoshSkip (steps : IntInf.int, {s0, s1, s2, s3}) : raw_state =
    if steps = zeroInf then StXoshiro256pp {s0 = s0, s1 = s1, s2 = s2, s3 = s3}
    else if IntInf.<= (steps, IntInf.fromInt 256) then
      let
        fun small (0, cur) =
              let val (c0, c1, c2, c3) = cur
              in StXoshiro256pp {s0 = c0, s1 = c1, s2 = c2, s3 = c3} end
          | small (k, cur) = small (k - 1, #2 (xoshStepRaw cur))
      in
        small (IntInf.toInt steps, (s0, s1, s2, s3))
      end
    else
      let
        val e =
          if IntInf.log2 steps >= 256 then
            let val period = IntInf.- (IntInf.<< (oneInf, 0w256), oneInf)
            in IntInf.mod (steps, period) end
          else steps
        val (g0, g1, g2, g3) = xoshZPowMod e
        fun applyWord (gw : Word64.word, b : int, cur, acc) =
          if b >= 64 then (cur, acc)
          else
            let
              val (c0, c1, c2, c3) = cur
              val (a0, a1, a2, a3) = acc
              val acc' =
                if Word64.andb (Word64.>> (gw, Word.fromInt b), 0w1) = 0w1 then
                  (Word64.xorb (a0, c0), Word64.xorb (a1, c1),
                   Word64.xorb (a2, c2), Word64.xorb (a3, c3))
                else acc
              val (_, cur') = xoshStepRaw cur
            in
              applyWord (gw, b + 1, cur', acc')
            end
        val (cur1, acc1) = applyWord (g0, 0, (s0, s1, s2, s3), (0w0, 0w0, 0w0, 0w0))
        val (cur2, acc2) = applyWord (g1, 0, cur1, acc1)
        val (cur3, acc3) = applyWord (g2, 0, cur2, acc2)
        val (_, (r0, r1, r2, r3)) = applyWord (g3, 0, cur3, acc3)
      in
        StXoshiro256pp {s0 = r0, s1 = r1, s2 = r2, s3 = r3}
      end

  (* ---- Unified dispatch across all 7 engines ---- *)

  fun rawEngineOf (r : raw_state) : engine =
    case r of
      StSplitMix64 _ => SplitMix64
    | StMt19937_64 _ => Mt19937_64
    | StMrg32k3a _ => Mrg32k3a
    | StWichmannHill {subId, ...} => WichmannHill subId
    | StNagBasic _ => NagBasic
    | StPcg64 _ => Pcg64
    | StXoshiro256pp _ => Xoshiro256pp

  fun rawSkip (steps : IntInf.int, r : raw_state) : raw_state =
    if steps = zeroInf then r
    else
      case r of
        StSplitMix64 st => smSkip (steps, st)
      | StMt19937_64 st => mtSkip (steps, st)
      | StMrg32k3a st => mrgSkip (steps, st)
      | StWichmannHill st => whSkip (steps, st)
      | StNagBasic x => nagSkip (steps, x)
      | StPcg64 st => pcgSkip (steps, st)
      | StXoshiro256pp st => xoshSkip (steps, st)

  fun rawAdvanceStride (r : raw_state, stride : IntInf.int) : raw_state =
    if stride = oneInf then r
    else rawSkip (IntInf.- (stride, oneInf), r)

  fun init (eng : engine, seed : Word64.word) : state =
    let
      val raw =
        case eng of
          SplitMix64 => smInit seed
        | Mt19937_64 => mtInit seed
        | Mrg32k3a => mrgInitFromSeed seed
        | WichmannHill k => whInit (k, seed)
        | NagBasic => nagInit seed
        | Pcg64 => pcgInit seed
        | Xoshiro256pp => xoshInit seed
    in
      {raw = raw, stride = oneInf}
    end

  fun initArray (eng : engine, seeds : Word64.word vector) : state =
    if Vector.length seeds = 0 then raise Domain
    else
      let
        val raw =
          case eng of
            SplitMix64 => smInitArray seeds
          | Mt19937_64 => mtInitArray seeds
          | Mrg32k3a => mrgInitArray seeds
          | WichmannHill k => whInitArray (k, seeds)
          | NagBasic => nagInitArray seeds
          | Pcg64 => pcgInitArray seeds
          | Xoshiro256pp => xoshInitArray seeds
      in
        {raw = raw, stride = oneInf}
      end

  fun engineOf ({raw, ...} : state) : engine = rawEngineOf raw

  fun skipAhead (steps : IntInf.int, {raw, stride} : state) : state =
    if IntInf.< (steps, zeroInf) then raise Domain
    else if steps = zeroInf then {raw = raw, stride = stride}
    else {raw = rawSkip (IntInf.* (steps, stride), raw), stride = stride}

  fun leapfrog {streams : int, index : int} ({raw, stride} : state) : state =
    if streams <= 0 orelse index < 0 orelse index >= streams then raise Domain
    else
      let
        val offset = IntInf.* (IntInf.fromInt index, stride)
        val raw' = rawSkip (offset, raw)
        val stride' = IntInf.* (stride, IntInf.fromInt streams)
      in
        {raw = raw', stride = stride'}
      end

  fun word64 ({raw, stride} : state) : Word64.word * state =
    let
      val (w, raw1) =
        case raw of
          StSplitMix64 st => smStep st
        | StMt19937_64 st => mtStep st
        | StMrg32k3a st =>
            let val (p1, p2, r1) = mrgStep st
            in (mrgWordFrom (p1, p2), r1) end
        | StWichmannHill st =>
            let val (w', x', y', z', r1) = whStep st
            in (whWordFrom (w', x', y', z'), r1) end
        | StNagBasic x =>
            let val (x', r1) = nagStep x
            in (Random.hash x', r1) end
        | StPcg64 st => pcgStep st
        | StXoshiro256pp st => xoshStep st
      val raw2 = rawAdvanceStride (raw1, stride)
    in
      (w, {raw = raw2, stride = stride})
    end

  fun real ({raw, stride} : state) : real * state =
    let
      val (u, raw1) =
        case raw of
          StSplitMix64 st =>
            let val (w, r1) = smStep st in (word64ToReal w, r1) end
        | StMt19937_64 st =>
            let val (w, r1) = mtStep st in (word64ToReal w, r1) end
        | StMrg32k3a st =>
            let val (p1, p2, r1) = mrgStep st in (mrgRealFrom (p1, p2), r1) end
        | StWichmannHill (st as {m1, m2, m3, m4, ...}) =>
            let val (w', x', y', z', r1) = whStep st
            in (whRealFrom (m1, m2, m3, m4, w', x', y', z'), r1) end
        | StNagBasic x =>
            let val (x', r1) = nagStep x
            in (word64ToReal (Word64.<< (x', 0w5)), r1) end
        | StPcg64 st =>
            let val (w, r1) = pcgStep st in (word64ToReal w, r1) end
        | StXoshiro256pp st =>
            let val (w, r1) = xoshStep st in (word64ToReal w, r1) end
      val raw2 = rawAdvanceStride (raw1, stride)
    in
      (u, {raw = raw2, stride = stride})
    end

  fun realOpen ({raw, stride} : state) : real * state =
    let
      val (u, raw1) =
        case raw of
          StSplitMix64 st =>
            let val (w, r1) = smStep st in (word64ToRealOpen w, r1) end
        | StMt19937_64 st =>
            let val (w, r1) = mtStep st in (word64ToRealOpen w, r1) end
        | StMrg32k3a st =>
            let val (p1, p2, r1) = mrgStep st in (mrgRealFrom (p1, p2), r1) end
        | StWichmannHill (st as {m1, m2, m3, m4, ...}) =>
            let
              val (w', x', y', z', r1) = whStep st
              val v = whRealFrom (m1, m2, m3, m4, w', x', y', z')
              val vOpen = if v <= 0.0 then invTwo53 else if v >= 1.0 then 1.0 - invTwo53 else v
            in
              (vOpen, r1)
            end
        | StNagBasic x =>
            let val (x', r1) = nagStep x
            in (word64ToRealOpen (Word64.<< (x', 0w5)), r1) end
        | StPcg64 st =>
            let val (w, r1) = pcgStep st in (word64ToRealOpen w, r1) end
        | StXoshiro256pp st =>
            let val (w, r1) = xoshStep st in (word64ToRealOpen w, r1) end
      val raw2 = rawAdvanceStride (raw1, stride)
    in
      (u, {raw = raw2, stride = stride})
    end

  fun split (s as {raw, stride} : state) : state * state =
    case raw of
      StSplitMix64 {seed, gamma} =>
        if stride = oneInf then
          let
            val s1 = Word64.+ (seed, gamma)
            val x = Random.hash s1
            val s2 = Word64.+ (s1, gamma)
          in
            ({raw = StSplitMix64 {seed = s2, gamma = gamma}, stride = oneInf},
             {raw = StSplitMix64 {seed = x, gamma = mixGamma s2}, stride = oneInf})
          end
        else
          let
            val (w1, st1) = word64 s
            val (w2, st2) = word64 st1
          in
            (st2, {raw = StSplitMix64 {seed = w1, gamma = mixGamma w2}, stride = oneInf})
          end
    | _ =>
        let
          val eng = rawEngineOf raw
          val (w0, st1) = word64 s
          val (w1, st2) = word64 st1
          val (w2, st3) = word64 st2
          val (w3, st4) = word64 st3
          val h0 = Random.hash (Word64.xorb (w0, 0wx243F6A8885A308D3))
          val h1 = Random.hash (Word64.xorb (w1, 0wx13198A2E03707344))
          val h2 = Random.hash (Word64.xorb (w2, 0wxA4093822299F31D0))
          val h3 = Random.hash (Word64.xorb (w3, 0wx082EFA98EC4E6C89))
          val child =
            case eng of
              Mrg32k3a =>
                let
                  val h4 = Random.hash (Word64.+ (h0, h2))
                  val h5 = Random.hash (Word64.+ (h1, h3))
                in
                  initArray (eng, Vector.fromList [h0, h1, h2, h3, h4, h5])
                end
            | _ => initArray (eng, Vector.fromList [h0, h1, h2, h3])
        in
          (st4, child)
        end

  (* Lemire unbiased integer draw in [0, n). *)
  fun below (n : Word64.word) (s : state) : Word64.word * state =
    let
      fun draw st =
        let val (x, st') = word64 st
            val (hi, lo) = mul64to128 (x, n)
        in (hi, lo, st') end
      val (hi, lo, st1) = draw s
    in
      if lo >= n then (hi, st1)
      else if Word64.andb (n, Word64.- (n, 0w1)) = 0w0 then (hi, st1)
      else
        let
          val t = Word64.mod (Word64.~ n, n)
          fun again (hi, lo, st) = if lo >= t then (hi, st) else again (draw st)
        in
          again (hi, lo, st1)
        end
    end

  fun belowInf (span : IntInf.int) (s : state) : IntInf.int * state =
    let
      val bits = IntInf.log2 (IntInf.- (span, oneInf)) + 1
      val fullWords = (bits - 1) div 64
      val topBits = ((bits - 1) mod 64) + 1
      val topMask : Word64.word =
        if topBits = 64 then 0wxFFFFFFFFFFFFFFFF
        else Word64.- (Word64.<< (0w1, Word.fromInt topBits), 0w1)
      fun drawWords (0, acc, st) = (acc, st)
        | drawWords (k, acc, st) =
            let
              val (w, st') = word64 st
              val acc' = IntInf.+ (IntInf.<< (acc, 0w64), w64ToInf w)
            in
              drawWords (k - 1, acc', st')
            end
      fun attempt st =
        let
          val (top, st1) = word64 st
          val topMasked = Word64.andb (top, topMask)
          val (r, st2) = drawWords (fullWords, w64ToInf topMasked, st1)
        in
          if IntInf.< (r, span) then (r, st2) else attempt st2
        end
    in
      attempt s
    end

  fun int (lo : int, hi : int) (s : state) : int * state =
    if hi < lo then raise Domain
    else if intFits64 then
      let
        val span = Word64.+ (Word64.- (Word64.fromInt hi, Word64.fromInt lo), 0w1)
        val (x, s') = if span = 0w0 then word64 s else below span s
      in
        (Word64.toIntX (Word64.+ (Word64.fromInt lo, x)), s')
      end
    else
      let
        val loI = IntInf.fromInt lo
        val hiI = IntInf.fromInt hi
      in
        if IntInf.>= (loI, minI64Inf) andalso IntInf.<= (hiI, maxI64Inf) then
          let
            val span = Word64.+ (Word64.- (Word64.fromInt hi, Word64.fromInt lo), 0w1)
            val (x, s') = if span = 0w0 then word64 s else below span s
          in
            (Word64.toIntX (Word64.+ (Word64.fromInt lo, x)), s')
          end
        else
          let
            val span = IntInf.+ (IntInf.- (hiI, loI), oneInf)
          in
            if IntInf.<= (span, pow64Inf) then
              let
                val (x, s') =
                  if span = pow64Inf then word64 s
                  else below (Word64.fromLargeInt (IntInf.toLarge span)) s
              in
                (IntInf.toInt (IntInf.+ (loI, w64ToInf x)), s')
              end
            else
              let
                val (r, s') = belowInf span s
              in
                (IntInf.toInt (IntInf.+ (loI, r)), s')
              end
          end
      end

  fun fillReal (n : int, s : state) : RealVector.vector * state =
    if n < 0 then raise Domain
    else if n = 0 then (RealVector.fromList [], s)
    else
      let
        val arr = RealArray.array (n, 0.0)
        fun loop (i, st) =
          if i >= n then (RealArray.vector arr, st)
          else
            let val (x, st') = real st
            in RealArray.update (arr, i, x); loop (i + 1, st') end
      in
        loop (0, s)
      end

  fun fillRealOpen (n : int, s : state) : RealVector.vector * state =
    if n < 0 then raise Domain
    else if n = 0 then (RealVector.fromList [], s)
    else
      let
        val arr = RealArray.array (n, 0.0)
        fun loop (i, st) =
          if i >= n then (RealArray.vector arr, st)
          else
            let val (x, st') = realOpen st
            in RealArray.update (arr, i, x); loop (i + 1, st') end
      in
        loop (0, s)
      end

  (* ---- Serialization and Random.gen bridge ---- *)

  fun toString ({raw, stride} : state) : string =
    let
      val stHex = IntInf.fmt StringCvt.HEX stride
    in
      case raw of
        StSplitMix64 {seed, gamma} =>
          "SM64:" ^ stHex ^ ":" ^ hex16 seed ^ ":" ^ hex16 gamma
      | StMt19937_64 {mt, mti} =>
          let
            val parts = List.tabulate (mtNN, fn i => hex16 (Vector.sub (mt, i)))
          in
            "MT64:" ^ stHex ^ ":" ^ Int.toString mti ^ ":" ^ String.concat parts
          end
      | StMrg32k3a {s10, s11, s12, s20, s21, s22} =>
          "MRG32K3A:" ^ stHex ^ ":"
          ^ hex8 s10 ^ ":" ^ hex8 s11 ^ ":" ^ hex8 s12 ^ ":"
          ^ hex8 s20 ^ ":" ^ hex8 s21 ^ ":" ^ hex8 s22
      | StWichmannHill {subId, w, x, y, z, ...} =>
          "WH:" ^ Int.toString subId ^ ":" ^ stHex ^ ":"
          ^ hex8 w ^ ":" ^ hex8 x ^ ":" ^ hex8 y ^ ":" ^ hex8 z
      | StNagBasic x =>
          "NAGBASIC:" ^ stHex ^ ":" ^ hex16 x
      | StPcg64 {sHi, sLo, iHi, iLo} =>
          "PCG64:" ^ stHex ^ ":"
          ^ hex16 sHi ^ ":" ^ hex16 sLo ^ ":" ^ hex16 iHi ^ ":" ^ hex16 iLo
      | StXoshiro256pp {s0, s1, s2, s3} =>
          "XOSHIRO256PP:" ^ stHex ^ ":"
          ^ hex16 s0 ^ ":" ^ hex16 s1 ^ ":" ^ hex16 s2 ^ ":" ^ hex16 s3
    end

  fun fromString (tok : string) : state option =
    let
      val fields = String.fields (fn c => c = #":") tok
      fun validStride s =
        case parseHexInf s of
          SOME k => if IntInf.>= (k, oneInf) then SOME k else NONE
        | NONE => NONE
    in
      case fields of
        ["SM64", stS, seedS, gammaS] =>
          (case (validStride stS, parseHexW64 seedS, parseHexW64 gammaS) of
             (SOME stride, SOME seed, SOME gamma) =>
               if Word64.andb (gamma, 0w1) = 0w1 then
                 SOME {raw = StSplitMix64 {seed = seed, gamma = gamma}, stride = stride}
               else NONE
           | _ => NONE)
      | ["MT64", stS, mtiS, blob] =>
          (case (validStride stS, parseDecInt mtiS) of
             (SOME stride, SOME mti) =>
               if mti < 0 orelse mti > mtNN orelse String.size blob <> mtNN * 16 then NONE
               else
                 let
                   val arr = Array.array (mtNN, 0w0 : Word64.word)
                   fun parseLoop (i, nonZero) =
                     if i >= mtNN then
                       if nonZero then
                         SOME {raw = StMt19937_64 {mt = Array.vector arr, mti = mti}, stride = stride}
                       else NONE
                     else
                       case parseHexW64Range (blob, i * 16, (i + 1) * 16) of
                         NONE => NONE
                       | SOME w =>
                           let
                             val nz = nonZero orelse (if i = 0 then Word64.andb (w, mtUM) <> 0w0 else w <> 0w0)
                           in
                             Array.update (arr, i, w);
                             parseLoop (i + 1, nz)
                           end
                 in
                   parseLoop (0, false)
                 end
           | _ => NONE)
      | ["MRG32K3A", stS, a, b, c, d, e, f] =>
          (case (validStride stS, parseHexW64 a, parseHexW64 b, parseHexW64 c,
                 parseHexW64 d, parseHexW64 e, parseHexW64 f) of
             (SOME stride, SOME s10, SOME s11, SOME s12, SOME s20, SOME s21, SOME s22) =>
               if s10 < mrgM1 andalso s11 < mrgM1 andalso s12 < mrgM1
                  andalso s20 < mrgM2 andalso s21 < mrgM2 andalso s22 < mrgM2
                  andalso (s10 <> 0w0 orelse s11 <> 0w0 orelse s12 <> 0w0)
                  andalso (s20 <> 0w0 orelse s21 <> 0w0 orelse s22 <> 0w0)
               then
                 SOME {raw = StMrg32k3a {s10 = s10, s11 = s11, s12 = s12,
                                           s20 = s20, s21 = s21, s22 = s22},
                       stride = stride}
               else NONE
           | _ => NONE)
      | ["WH", subS, stS, wS, xS, yS, zS] =>
          (case (parseDecInt subS, validStride stS,
                 parseHexW64 wS, parseHexW64 xS, parseHexW64 yS, parseHexW64 zS) of
             (SOME subId, SOME stride, SOME w, SOME x, SOME y, SOME z) =>
               if subId < 1 orelse subId > 273 then NONE
               else
                 let
                   val (a1, m1, a2, m2, a3, m3, a4, m4) = whParams subId
                 in
                   if w >= 0w1 andalso w < m1 andalso x >= 0w1 andalso x < m2
                      andalso y >= 0w1 andalso y < m3 andalso z >= 0w1 andalso z < m4
                   then
                     SOME {raw = StWichmannHill {subId = subId,
                                                   a1 = a1, m1 = m1, a2 = a2, m2 = m2,
                                                   a3 = a3, m3 = m3, a4 = a4, m4 = m4,
                                                   w = w, x = x, y = y, z = z},
                           stride = stride}
                   else NONE
                 end
           | _ => NONE)
      | ["NAGBASIC", stS, xS] =>
          (case (validStride stS, parseHexW64 xS) of
             (SOME stride, SOME x) =>
               if x <= nagMask andalso Word64.andb (x, 0w1) = 0w1 then
                 SOME {raw = StNagBasic x, stride = stride}
               else NONE
           | _ => NONE)
      | ["PCG64", stS, shS, slS, ihS, ilS] =>
          (case (validStride stS, parseHexW64 shS, parseHexW64 slS,
                 parseHexW64 ihS, parseHexW64 ilS) of
             (SOME stride, SOME sHi, SOME sLo, SOME iHi, SOME iLo) =>
               if Word64.andb (iLo, 0w1) = 0w1 then
                 SOME {raw = StPcg64 {sHi = sHi, sLo = sLo, iHi = iHi, iLo = iLo},
                       stride = stride}
               else NONE
           | _ => NONE)
      | ["XOSHIRO256PP", stS, a, b, c, d] =>
          (case (validStride stS, parseHexW64 a, parseHexW64 b, parseHexW64 c, parseHexW64 d) of
             (SOME stride, SOME s0, SOME s1, SOME s2, SOME s3) =>
               if s0 <> 0w0 orelse s1 <> 0w0 orelse s2 <> 0w0 orelse s3 <> 0w0 then
                 SOME {raw = StXoshiro256pp {s0 = s0, s1 = s1, s2 = s2, s3 = s3},
                       stride = stride}
               else NONE
           | _ => NONE)
      | _ => NONE
    end

  fun toRandomGen (s : state) : Random.gen * state =
    let
      val (w, s') = word64 s
    in
      (Random.fromSeed w, s')
    end
end
