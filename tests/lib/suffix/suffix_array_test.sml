(* libraries: test/unit collections unicode suffix *)
(* Unit and differential tests for lib/suffix (SuffixArray :> SUFFIX_ARRAY). *)
structure SuffixArrayTest =
struct
  val check = Expect.that

  fun raisesSize f = (ignore (f ()); false) handle Size => true | _ => false
  fun raisesDomain f = (ignore (f ()); false) handle Domain => true | _ => false

  fun vecToList v = Vector.foldr (op ::) [] v

  fun bytesOfString (s : string) : Word8Vector.vector =
    Word8Vector.tabulate (String.size s, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))

  fun stringOfBytes (bv : Word8Vector.vector) : string =
    String.implode (List.tabulate (Word8Vector.length bv, fn i =>
      Char.chr (Word8.toInt (Word8Vector.sub (bv, i)))))

  (* ---- Naive O(n^2 log n) differential oracle ---- *)

  fun cmpSuffix (v : int vector) (i : int, j : int) : order =
    let
      val n = Vector.length v
      fun go (a, b) =
        if a = n andalso b = n then EQUAL
        else if a = n then LESS
        else if b = n then GREATER
        else
          case Int.compare (Vector.sub (v, a), Vector.sub (v, b)) of
            EQUAL => go (a + 1, b + 1)
          | ord => ord
    in
      go (i, j)
    end

  fun naiveSa (v : int vector) : int vector =
    let
      val n = Vector.length v
      val indices = Vector.tabulate (n, fn i => i)
    in
      VectorSort.sort (cmpSuffix v) indices
    end

  fun naiveLcp (v : int vector, sa : int vector) : int vector =
    let
      val n = Vector.length v
      fun lcpPair (i, j) =
        let
          fun go k =
            if i + k < n andalso j + k < n andalso
               Vector.sub (v, i + k) = Vector.sub (v, j + k)
            then go (k + 1)
            else k
        in
          go 0
        end
    in
      Vector.tabulate (n, fn r =>
        if r = 0 then 0 else lcpPair (Vector.sub (sa, r - 1), Vector.sub (sa, r)))
    end

  fun naiveRank (sa : int vector) : int vector =
    let
      val n = Vector.length sa
      val arr = Array.array (n, 0)
      fun fill i =
        if i >= n then ()
        else (Array.update (arr, Vector.sub (sa, i), i); fill (i + 1))
    in
      fill 0;
      Array.vector arr
    end

  fun verifyIndexAgainstOracle (idx : SuffixArray.t, syms : int vector) : bool =
    let
      val n = Vector.length syms
      val expSa = naiveSa syms
      val expLcp = naiveLcp (syms, expSa)
      val expRank = naiveRank expSa
      val gotSa = SuffixArray.sa idx
      val gotLcp = SuffixArray.lcp idx
      val gotRank = SuffixArray.rank idx
      val isaOk =
        Vector.length gotSa = n andalso
        Vector.length gotRank = n andalso
        List.all (fn i => Vector.sub (gotRank, Vector.sub (gotSa, i)) = i)
          (List.tabulate (n, fn i => i))
    in
      SuffixArray.length idx = n andalso
      vecToList gotSa = vecToList expSa andalso
      vecToList gotLcp = vecToList expLcp andalso
      vecToList gotRank = vecToList expRank andalso
      isaOk
    end

  fun cmpRotation (bytes : Word8Vector.vector) (i : int, j : int) : order =
    let
      val n = Word8Vector.length bytes
      fun go k =
        if k >= n then Int.compare (i, j)
        else
          let
            val a = Word8Vector.sub (bytes, (i + k) mod n)
            val b = Word8Vector.sub (bytes, (j + k) mod n)
          in
            case Word8.compare (a, b) of
              EQUAL => go (k + 1)
            | ord => ord
          end
    in
      go 0
    end

  fun naiveBwt (bytes : Word8Vector.vector) : {bwt : Word8Vector.vector, primaryIndex : int} =
    let
      val n = Word8Vector.length bytes
    in
      if n = 0 then {bwt = Word8Vector.fromList [], primaryIndex = 0}
      else
        let
          val rots = VectorSort.sort (cmpRotation bytes) (Vector.tabulate (n, fn i => i))
          val bwtVec = Word8Vector.tabulate (n, fn r =>
            let val start = Vector.sub (rots, r) in
              Word8Vector.sub (bytes, if start = 0 then n - 1 else start - 1)
            end)
          fun findZero r =
            if Vector.sub (rots, r) = 0 then r else findZero (r + 1)
        in
          {bwt = bwtVec, primaryIndex = findZero 0}
        end
    end

  fun verifyBytesIndexAndBwt (bytes : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length bytes
      val syms = Vector.tabulate (n, fn i => Word8.toInt (Word8Vector.sub (bytes, i)))
      val idx = SuffixArray.buildBytes bytes
      val idxStr = SuffixArray.buildString (stringOfBytes bytes)
      val saOnly = SuffixArray.suffixArrayBytes bytes
      val lcpOnly = SuffixArray.lcpArrayBytes (bytes, saOnly)
      val {bwt, primaryIndex} = SuffixArray.bwt bytes
      val expBwt = naiveBwt bytes
      val roundtrip = SuffixArray.invertBwt {bwt = bwt, primaryIndex = primaryIndex}
    in
      verifyIndexAgainstOracle (idx, syms) andalso
      vecToList (SuffixArray.sa idxStr) = vecToList (SuffixArray.sa idx) andalso
      vecToList (SuffixArray.lcp idxStr) = vecToList (SuffixArray.lcp idx) andalso
      vecToList saOnly = vecToList (SuffixArray.sa idx) andalso
      vecToList lcpOnly = vecToList (SuffixArray.lcp idx) andalso
      bwt = #bwt expBwt andalso
      primaryIndex = #primaryIndex expBwt andalso
      roundtrip = bytes
    end

  (* ---- Deterministic Word32 PRNG (31-bit safe) ---- *)

  fun nextRand (state : Word32.word ref) : int =
    let
      val x = !state
      val x1 = Word32.xorb (x, Word32.<< (x, 0w13))
      val x2 = Word32.xorb (x1, Word32.>> (x1, 0w17))
      val x3 = Word32.xorb (x2, Word32.<< (x2, 0w5))
      val () = state := x3
    in
      Word32.toInt (Word32.andb (x3, 0wx3FFFFFFF))
    end

  (* ---- Test Cases ---- *)

  fun testEmptyAndSingleton () =
    let
      val idxStr0 = SuffixArray.buildString ""
      val idxBytes0 = SuffixArray.buildBytes (Word8Vector.fromList [])
      val idxInt0 = SuffixArray.buildInt (Vector.fromList [])
      val idxUtf0 = SuffixArray.buildUtf8 ""

      val idxStr1 = SuffixArray.buildString "a"
      val idxBytes1 = SuffixArray.buildBytes (Word8Vector.fromList [0w42])
      val idxInt1 = SuffixArray.buildInt (Vector.fromList [~999])
      val idxUtf1 = SuffixArray.buildUtf8 "\228\184\173"

      val bwt0 = SuffixArray.bwt (Word8Vector.fromList [])
      val bwt1 = SuffixArray.bwt (Word8Vector.fromList [0w77])
    in
      check ("empty string/bytes/int/utf8",
             SuffixArray.length idxStr0 = 0 andalso
             vecToList (SuffixArray.sa idxStr0) = [] andalso
             vecToList (SuffixArray.lcp idxStr0) = [] andalso
             vecToList (SuffixArray.rank idxStr0) = [] andalso
             SuffixArray.length idxBytes0 = 0 andalso
             SuffixArray.length idxInt0 = 0 andalso
             SuffixArray.length idxUtf0 = 0 andalso
             vecToList (SuffixArray.suffixArrayBytes (Word8Vector.fromList [])) = [] andalso
             vecToList (SuffixArray.lcpArrayBytes (Word8Vector.fromList [], Vector.fromList [])) = []);
      check ("empty bwt roundtrip",
             Word8Vector.length (#bwt bwt0) = 0 andalso
             #primaryIndex bwt0 = 0 andalso
             Word8Vector.length (SuffixArray.invertBwt bwt0) = 0);
      check ("singleton string/bytes/int/utf8",
             SuffixArray.length idxStr1 = 1 andalso
             vecToList (SuffixArray.sa idxStr1) = [0] andalso
             vecToList (SuffixArray.lcp idxStr1) = [0] andalso
             vecToList (SuffixArray.rank idxStr1) = [0] andalso
             vecToList (SuffixArray.sa idxBytes1) = [0] andalso
             vecToList (SuffixArray.lcp idxBytes1) = [0] andalso
             vecToList (SuffixArray.sa idxInt1) = [0] andalso
             vecToList (SuffixArray.lcp idxInt1) = [0] andalso
             vecToList (SuffixArray.sa idxUtf1) = [0] andalso
             vecToList (SuffixArray.lcp idxUtf1) = [0] andalso
             vecToList (SuffixArray.suffixArrayBytes (Word8Vector.fromList [0w42])) = [0] andalso
             vecToList (SuffixArray.lcpArrayBytes (Word8Vector.fromList [0w42], Vector.fromList [0])) = [0]);
      check ("singleton bwt roundtrip",
             #bwt bwt1 = Word8Vector.fromList [0w77] andalso
             #primaryIndex bwt1 = 0 andalso
             SuffixArray.invertBwt bwt1 = Word8Vector.fromList [0w77])
    end

  fun testClassics () =
    let
      val ban = SuffixArray.buildString "banana"
      val banBwt = SuffixArray.bwt (bytesOfString "banana")
      val mis = SuffixArray.buildString "mississippi"
      val misBwt = SuffixArray.bwt (bytesOfString "mississippi")
    in
      check ("banana exact SA, LCP, rank",
             SuffixArray.length ban = 6 andalso
             vecToList (SuffixArray.sa ban) = [5, 3, 1, 0, 4, 2] andalso
             vecToList (SuffixArray.lcp ban) = [0, 1, 3, 0, 0, 2] andalso
             vecToList (SuffixArray.rank ban) = [3, 2, 5, 1, 4, 0]);
      check ("banana BWT & invertBwt",
             stringOfBytes (#bwt banBwt) = "nnbaaa" andalso
             #primaryIndex banBwt = 3 andalso
             stringOfBytes (SuffixArray.invertBwt banBwt) = "banana");
      check ("mississippi exact SA, LCP, rank",
             SuffixArray.length mis = 11 andalso
             vecToList (SuffixArray.sa mis) = [10, 7, 4, 1, 0, 9, 8, 6, 3, 5, 2] andalso
             vecToList (SuffixArray.lcp mis) = [0, 1, 1, 4, 0, 0, 1, 0, 2, 1, 3] andalso
             vecToList (SuffixArray.rank mis) = [4, 3, 10, 8, 2, 9, 7, 1, 6, 5, 0]);
      check ("mississippi BWT & invertBwt",
             stringOfBytes (#bwt misBwt) = "pssmipissii" andalso
             #primaryIndex misBwt = 4 andalso
             stringOfBytes (SuffixArray.invertBwt misBwt) = "mississippi")
    end

  fun testIdenticalAndMonotonic () =
    let
      val allA = bytesOfString "aaaaaa"
      val allZero = Word8Vector.tabulate (17, fn _ => 0w0)
      val all255 = Word8Vector.tabulate (17, fn _ => 0w255)
      val asc = Word8Vector.tabulate (20, fn i => Word8.fromInt i)
      val desc = Word8Vector.tabulate (20, fn i => Word8.fromInt (19 - i))
      val periodic2 = bytesOfString "abababab"
      val periodic3 = bytesOfString "abcabcabc"
      val idxAllA = SuffixArray.buildBytes allA
    in
      check ("all-identical 'aaaaaa'",
             vecToList (SuffixArray.sa idxAllA) = [5, 4, 3, 2, 1, 0] andalso
             vecToList (SuffixArray.lcp idxAllA) = [0, 1, 2, 3, 4, 5] andalso
             verifyBytesIndexAndBwt allA);
      check ("all-0x00 and all-0xFF",
             verifyBytesIndexAndBwt allZero andalso
             verifyBytesIndexAndBwt all255);
      check ("embedded 0x00 sentinel-collision tests (bytes, string, utf8, bwt)",
             let
               val nul1 = "\000a\000b\000"
               val nul2 = "\000\000a\000"
               val nul3 = "a\000\000"
               val nul4 = "\000\255\000\255\000"
               fun checkUtf8Nul s =
                 verifyIndexAgainstOracle (SuffixArray.buildUtf8 s, Vector.fromList (Utf8.explode s))
             in
               verifyBytesIndexAndBwt (bytesOfString nul1) andalso
               verifyBytesIndexAndBwt (bytesOfString nul2) andalso
               verifyBytesIndexAndBwt (bytesOfString nul3) andalso
               verifyBytesIndexAndBwt (bytesOfString nul4) andalso
               checkUtf8Nul nul1 andalso
               checkUtf8Nul nul2 andalso
               checkUtf8Nul nul3
             end);
      check ("ascending and descending bytes",
             verifyBytesIndexAndBwt asc andalso
             verifyBytesIndexAndBwt desc);
      check ("periodic strings SA/LCP/BWT",
             verifyBytesIndexAndBwt periodic2 andalso
             verifyBytesIndexAndBwt periodic3 andalso
             verifyBytesIndexAndBwt (bytesOfString "abaaba") andalso
             verifyBytesIndexAndBwt (bytesOfString "ba"))
    end

  fun testFibonacciAndThueMorse () =
    let
      fun fib (k : int) : string =
        let
          fun go (i, a, b) =
            if i >= k then a
            else go (i + 1, b, b ^ a)
        in
          go (0, "b", "a")
        end

      fun thueMorse (steps : int) : string =
        let
          fun flip s =
            String.implode (List.map (fn c => if c = #"0" then #"1" else #"0") (String.explode s))
          fun go (i, s) =
            if i >= steps then s
            else go (i + 1, s ^ flip s)
        in
          go (0, "0")
        end

      val fibs = List.tabulate (11, fib)
      val tms = List.tabulate (8, thueMorse)
    in
      check ("Fibonacci words F_0..F_10 match oracle and BWT roundtrips",
             List.all (fn s => verifyBytesIndexAndBwt (bytesOfString s)) fibs);
      check ("Thue-Morse words T_0..T_7 match oracle and BWT roundtrips",
             List.all (fn s => verifyBytesIndexAndBwt (bytesOfString s)) tms)
    end

  fun testBuildIntArbitraryAnd31Bit () =
    let
      val negMixed = Vector.fromList [~10, 5, ~10, 0, 5, ~100, 100, ~10, 0]
      val extremes = Vector.fromList [~1073741824, 1073741823, 0, ~1073741824, 1073741823, ~1, 1]
      val sparsePos = Vector.fromList [0, 65535, 1, 65535, 0]
      val smallDense = Vector.fromList [3, 1, 4, 1, 5, 9, 2, 6, 5, 3, 5]
      val allNegSame = Vector.fromList [~42, ~42, ~42, ~42, ~42]
      val allZeroInt = Vector.fromList [0, 0, 0, 0]
      val intMin = case Int.minInt of SOME v => v | NONE => ~1073741824
      val intMax = case Int.maxInt of SOME v => v | NONE => 1073741823
      val hostExtremes = Vector.fromList [intMax, intMin, 0, intMin, intMax, ~1, 1]
    in
      check ("negative & mixed ints",
             verifyIndexAgainstOracle (SuffixArray.buildInt negMixed, negMixed));
      check ("31-bit and host Int.minInt/Int.maxInt extremes",
             verifyIndexAgainstOracle (SuffixArray.buildInt extremes, extremes) andalso
             verifyIndexAgainstOracle (SuffixArray.buildInt hostExtremes, hostExtremes));
      check ("sparse large positive ints (coordinate compression)",
             verifyIndexAgainstOracle (SuffixArray.buildInt sparsePos, sparsePos));
      check ("small dense non-negative ints",
             verifyIndexAgainstOracle (SuffixArray.buildInt smallDense, smallDense));
      check ("all-identical negative and zero ints",
             verifyIndexAgainstOracle (SuffixArray.buildInt allNegSame, allNegSame) andalso
             verifyIndexAgainstOracle (SuffixArray.buildInt allZeroInt, allZeroInt))
    end

  fun testBuildUtf8 () =
    let
      (* Mix ASCII, 2-byte (U+00E9), 3-byte (U+4E2D), 4-byte (U+1F600), and invalid byte *)
      val s1 = "caf\195\169\228\184\173caf\195\169"
      val s2 = "\240\159\152\128\228\184\173\240\159\152\128a\195\169\240\159\152\128"
      val sInvalid = "a\255b\195\169\255a"
      fun checkUtf8 s =
        let
          val cps = Vector.fromList (Utf8.explode s)
          val idx = SuffixArray.buildUtf8 s
        in
          verifyIndexAgainstOracle (idx, cps)
        end
    in
      check ("multi-byte UTF-8 scalar counts",
             SuffixArray.length (SuffixArray.buildUtf8 s1) = 9 andalso
             SuffixArray.length (SuffixArray.buildUtf8 s2) = 6 andalso
             SuffixArray.length (SuffixArray.buildUtf8 sInvalid) = 6);
      check ("multi-byte UTF-8 SA, LCP, rank",
             checkUtf8 s1 andalso
             checkUtf8 s2 andalso
             checkUtf8 sInvalid)
    end

  fun testRandomDifferentialOracle () =
    let
      val rng = ref 0wx12345678
      fun genBytes (len, alpha) =
        Word8Vector.tabulate (len, fn _ => Word8.fromInt (nextRand rng mod alpha))
      fun genInts (len, spread) =
        Vector.tabulate (len, fn _ =>
          let val r = nextRand rng in
            (r mod spread) - (spread div 2)
          end)
      fun checkByteTrials (trials, maxLen, alpha) =
        let
          fun loop i =
            if i >= trials then true
            else
              let
                val len = nextRand rng mod (maxLen + 1)
                val bv = genBytes (len, alpha)
              in
                verifyBytesIndexAndBwt bv andalso loop (i + 1)
              end
        in
          loop 0
        end
      fun checkIntTrials (trials, maxLen, spread) =
        let
          fun loop i =
            if i >= trials then true
            else
              let
                val len = nextRand rng mod (maxLen + 1)
                val syms = genInts (len, spread)
              in
                verifyIndexAgainstOracle (SuffixArray.buildInt syms, syms) andalso loop (i + 1)
              end
        in
          loop 0
        end
    in
      check ("random binary strings (alpha=2, 120 trials)",
             checkByteTrials (120, 45, 2));
      check ("random ternary strings (alpha=3, 120 trials)",
             checkByteTrials (120, 45, 3));
      check ("random byte strings (alpha=256, 80 trials)",
             checkByteTrials (80, 50, 256));
      check ("random sparse/negative int vectors (100 trials)",
             checkIntTrials (100, 45, 200000))
    end

  fun testErrors () =
    let
      val bv = bytesOfString "banana"
      val saOk = SuffixArray.suffixArrayBytes bv
      val saShort = Vector.fromList [0, 1, 2]
      val saLong = Vector.fromList [0, 1, 2, 3, 4, 5, 6]
      val {bwt = bvBwt, primaryIndex = _} = SuffixArray.bwt bv
      val emptyBwt = Word8Vector.fromList []
    in
      check ("lcpArrayBytes raises Size on length mismatch",
             raisesSize (fn () => SuffixArray.lcpArrayBytes (bv, saShort)) andalso
             raisesSize (fn () => SuffixArray.lcpArrayBytes (bv, saLong)) andalso
             raisesSize (fn () => SuffixArray.lcpArrayBytes (emptyBwt, saShort)) andalso
             vecToList (SuffixArray.lcpArrayBytes (bv, saOk)) = [0, 1, 3, 0, 0, 2]);
      check ("lcpArrayBytes raises Domain on invalid permutation",
             raisesDomain (fn () => SuffixArray.lcpArrayBytes (bv, Vector.fromList [~1, 0, 1, 2, 3, 4])) andalso
             raisesDomain (fn () => SuffixArray.lcpArrayBytes (bv, Vector.fromList [0, 1, 2, 3, 4, 6])) andalso
             raisesDomain (fn () => SuffixArray.lcpArrayBytes (bv, Vector.fromList [0, 0, 1, 2, 3, 4])) andalso
             raisesDomain (fn () => SuffixArray.lcpArrayBytes (Word8Vector.fromList [0w65], Vector.fromList [1])));
      check ("invertBwt raises Domain on out-of-bounds primaryIndex",
             raisesDomain (fn () => SuffixArray.invertBwt {bwt = bvBwt, primaryIndex = ~1}) andalso
             raisesDomain (fn () => SuffixArray.invertBwt {bwt = bvBwt, primaryIndex = 6}) andalso
             raisesDomain (fn () => SuffixArray.invertBwt {bwt = bvBwt, primaryIndex = 100}) andalso
             raisesDomain (fn () => SuffixArray.invertBwt {bwt = emptyBwt, primaryIndex = ~1}) andalso
             raisesDomain (fn () => SuffixArray.invertBwt {bwt = emptyBwt, primaryIndex = 1}))
    end

  fun testAdversarialLinearScale () =
    let
      val n = 4000
      val allAStr = CharVector.tabulate (n, fn _ => #"a")
      val idxAllA = SuffixArray.buildString allAStr
      val saAllA = SuffixArray.sa idxAllA
      val lcpAllA = SuffixArray.lcp idxAllA
      val allAOk =
        Vector.length saAllA = n andalso
        Vector.sub (saAllA, 0) = n - 1 andalso
        Vector.sub (saAllA, n - 1) = 0 andalso
        Vector.sub (lcpAllA, 0) = 0 andalso
        Vector.sub (lcpAllA, n - 1) = n - 1
      val bwtAllA = SuffixArray.bwt (bytesOfString allAStr)

      val abBytes = Word8Vector.tabulate (n, fn i => if i mod 2 = 0 then 0w97 else 0w98)
      val idxAb = SuffixArray.buildBytes abBytes
      val bwtAb = SuffixArray.bwt abBytes

      val almostPerBytes = Word8Vector.tabulate (n, fn i => if i = n - 1 then 0w98 else 0w97)
      val idxAlmost = SuffixArray.buildBytes almostPerBytes
      val bwtAlmost = SuffixArray.bwt almostPerBytes
    in
      check ("all-'a' (n=4000) SA, LCP, and BWT in linear time",
             allAOk andalso
             #primaryIndex bwtAllA = 0 andalso
             SuffixArray.invertBwt bwtAllA = bytesOfString allAStr);
      check ("periodic 'ab'*2000 (n=4000) SA/LCP/BWT roundtrip",
             SuffixArray.length idxAb = n andalso
             Vector.sub (SuffixArray.sa idxAb, 0) = n - 2 andalso
             Vector.sub (SuffixArray.lcp idxAb, 1) = 2 andalso
             SuffixArray.invertBwt bwtAb = abBytes);
      check ("almost-periodic 'a'*3999 ^ 'b' (n=4000) SA/LCP/BWT roundtrip",
             SuffixArray.length idxAlmost = n andalso
             Vector.sub (SuffixArray.sa idxAlmost, 0) = 0 andalso
             Vector.sub (SuffixArray.sa idxAlmost, n - 1) = n - 1 andalso
             Vector.sub (SuffixArray.lcp idxAlmost, n - 1) = 0 andalso
             SuffixArray.invertBwt bwtAlmost = almostPerBytes)
    end

  val tests =
    Test.describe "suffix"
      [Test.it "empty-and-singleton" testEmptyAndSingleton,
       Test.it "classics" testClassics,
       Test.it "identical-and-monotonic" testIdenticalAndMonotonic,
       Test.it "fibonacci-and-thue-morse" testFibonacciAndThueMorse,
       Test.it "build-int-arbitrary-and-31bit" testBuildIntArbitraryAnd31Bit,
       Test.it "build-utf8" testBuildUtf8,
       Test.it "random-differential-oracle" testRandomDifferentialOracle,
       Test.it "errors" testErrors,
       Test.it "adversarial-linear-scale" testAdversarialLinearScale]
end

structure SuffixArrayMain =
  Main (struct val name = "suffix" val tests = SuffixArrayTest.tests end)
val () = SuffixArrayMain.main ()
