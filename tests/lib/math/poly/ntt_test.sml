(* libraries: test/unit rational math/algebra math/nt math/realinf math/poly *)
(* Unit tests for Ntt in lib/math/poly:
   Word64 / Montgomery / IntInf NTT & INTT, mixed-radix & Bluestein NTT,
   3-prime Garner CRT exact signed IntInf convolution with 24-bit limb chunking,
   arbitrary-modulus convolution, primality/primitive-root validation, and MathError. *)

structure NttTest =
struct
  structure Nt = Ntt

  val check = Expect.that

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun schoolbookMod (p : IntInf.int, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if na = 0 orelse nb = 0 then Vector.fromList []
      else
        let
          val nc = na + nb - 1
          val arr = Array.array (nc, IntInf.fromInt 0)
          fun lpI i =
            if i >= na then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun lpJ j =
                  if j >= nb then ()
                  else
                    let
                      val cur = Array.sub (arr, i + j)
                      val prod = IntInf.* (ai, Vector.sub (b, j))
                    in
                      Array.update (arr, i + j, IntInf.+ (cur, prod));
                      lpJ (j + 1)
                    end
              in
                lpJ 0;
                lpI (i + 1)
              end
          val () = lpI 0
        in
          Vector.tabulate (nc, fn k =>
            if p <= 0 then Array.sub (arr, k)
            else IntInf.mod (Array.sub (arr, k), p))
        end
    end

  fun testStandardModuliAndMixedRadix () =
    let
      val moduli = [
        Nt.prime998244353,
        Nt.prime2281701377,
        Nt.prime2013265921,
        Nt.prime469762049,
        Nt.prime60Bit
      ]
      val aList = [3, 1, 4, 1, 5, 9, 2, 6, 5, 3, 5]
      val bList = [2, 7, 1, 8, 2, 8, 1, 8, 2]
      val a64 = Vector.fromList (List.map Word64.fromInt aList)
      val b64 = Vector.fromList (List.map Word64.fromInt bList)
      val aInf = Vector.fromList (List.map IntInf.fromInt aList)
      val bInf = Vector.fromList (List.map IntInf.fromInt bList)

      val nttAllModOk =
        List.all (fn m =>
          let
            val p = Nt.modulusPrime m
            val xPow2 = Vector.tabulate (16, fn i => Word64.fromInt ((i * 12345 + 7) mod 100000))
            val yPow2 = Nt.nttWord64 m xPow2
            val rtPow2 = Nt.inttWord64 m yPow2
            val convW = Nt.convolveModWord64 m (a64, b64)
            val convI = Nt.convolveMod m (aInf, bInf)
            val refConv = schoolbookMod (p, aInf, bInf)
          in
            rtPow2 = xPow2
            andalso Vector.length convW = Vector.length refConv
            andalso List.all (fn i =>
              Word64.toLargeInt (Vector.sub (convW, i)) = Vector.sub (refConv, i)
              andalso Vector.sub (convI, i) = Vector.sub (refConv, i))
              (List.tabulate (Vector.length refConv, fn i => i))
          end) moduli

      (* Mixed-radix lengths exercising hoisted r=2 stage alongside odd prime stages *)
      val x14 = Vector.tabulate (14, fn i => Word64.fromInt (i * i + 3))
      val rt14 = Nt.inttWord64 Nt.prime998244353 (Nt.nttWord64 Nt.prime998244353 x14)
      val x28 = Vector.tabulate (28, fn i => Word64.fromInt (i * 19 + 5))
      val rt28 = Nt.inttWord64 Nt.prime998244353 (Nt.nttWord64 Nt.prime998244353 x28)
      val x12 = Vector.tabulate (12, fn i => Word64.fromInt (i * 23 + 7))
      val rt12 = Nt.inttWord64 Nt.prime2013265921 (Nt.nttWord64 Nt.prime2013265921 x12)
      val x30 = Vector.tabulate (30, fn i => Word64.fromInt (i * 11 + 1))
      val rt30 = Nt.inttWord64 Nt.prime2013265921 (Nt.nttWord64 Nt.prime2013265921 x30)

      (* Custom prime p = 257 with Bluestein / mixed-radix and auto primitive root *)
      val m17 = Nt.makeModulus {p = IntInf.fromInt 17, root = NONE}
      val m2 = Nt.makeModulus {p = IntInf.fromInt 2, root = NONE}
      val x16_17 = Vector.tabulate (16, fn i => Word64.fromInt (i mod 17))
      val rt16_17 = Nt.inttWord64 m17 (Nt.nttWord64 m17 x16_17)

      (* Larger convolution exercising NTT pow2 path (> 8 elements) *)
      val bigA64 = Vector.tabulate (37, fn i => Word64.fromInt (i * 17 + 5))
      val bigB64 = Vector.tabulate (29, fn i => Word64.fromInt (i * 31 + 11))
      val bigAInf = Vector.map Word64.toLargeInt bigA64
      val bigBInf = Vector.map Word64.toLargeInt bigB64
      val conv60W = Nt.convolveModWord64 Nt.prime60Bit (bigA64, bigB64)
      val conv60Ref = schoolbookMod (Nt.modulusPrime Nt.prime60Bit, bigAInf, bigBInf)
    in
      check ("standard 5 moduli Word64 & IntInf parity", nttAllModOk);
      check ("mixed-radix length 14 round-trip", rt14 = x14);
      check ("mixed-radix length 28 round-trip (r=2 hoisted)", rt28 = x28);
      check ("mixed-radix length 12 round-trip (2*2*3)", rt12 = x12);
      check ("mixed-radix length 30 round-trip (2*3*5)", rt30 = x30);
      check ("p=17 smallest primitive root = 3", Nt.primitiveRoot m17 = IntInf.fromInt 3);
      check ("p=2 primitive root = 1", Nt.primitiveRoot m2 = IntInf.fromInt 1);
      check ("p=17 length 16 round-trip", rt16_17 = x16_17);
      check ("prime60Bit Montgomery NTT convolution parity",
        Vector.map Word64.toLargeInt conv60W = conv60Ref)
    end

  fun testIntInfCrtAndErrors () =
    let
      (* Custom IntInf > 2^62 prime modulus: 83010348331692982273 = 18 * 2^62 + 1, root = 11 *)
      val bigP = Option.valOf (IntInf.fromString "83010348331692982273")
      val mBig = Nt.makeModulus {p = bigP, root = SOME (IntInf.fromInt 11)}
      val vBig = Vector.tabulate (16, fn i =>
        IntInf.+ (IntInf.<< (IntInf.fromInt (i + 1), 0w58), IntInf.fromInt (i * 19 + 5)))
      val yBig = Nt.ntt mBig vBig
      val rtBig = Nt.intt mBig yBig
      val convBig = Nt.convolveMod mBig (vBig, Vector.tabulate (9, fn i => IntInf.fromInt (i - 3)))
      val convBigRef = schoolbookMod (bigP, vBig, Vector.tabulate (9, fn i => IntInf.fromInt (i - 3)))

      (* 3-prime CRT exact signed IntInf convolution (negative & huge 180-bit coefficients) *)
      val bigShift = IntInf.<< (IntInf.fromInt 1, 0w180)
      val exactA = Vector.tabulate (25, fn i =>
        let val s = if i mod 2 = 0 then 1 else ~1
        in IntInf.* (IntInf.fromInt s, IntInf.+ (IntInf.* (IntInf.fromInt (i + 1), bigShift), IntInf.fromInt (i * 97 + 13))) end)
      val exactB = Vector.tabulate (19, fn i =>
        let val s = if i mod 3 = 0 then ~1 else 1
        in IntInf.* (IntInf.fromInt s, IntInf.+ (IntInf.* (IntInf.fromInt (i + 2), bigShift), IntInf.fromInt (i * 41 + 7))) end)
      val exactGot = Nt.convolveExact (exactA, exactB)
      val exactRef = schoolbookMod (IntInf.fromInt 0, exactA, exactB)

      (* Arbitrary composite and prime moduli *)
      val arbMods = [IntInf.fromInt 1, IntInf.fromInt 10, IntInf.fromInt 1000000007,
                     Option.valOf (IntInf.fromString "1000000000000000123")]
      val arbOk =
        List.all (fn mv =>
          let
            val got = Nt.convolveArbitraryMod mv (exactA, exactB)
            val exp = schoolbookMod (mv, exactA, exactB)
          in
            got = exp
          end) arbMods
    in
      check ("custom >2^62 prime NTT round-trip & convolveMod",
        rtBig = vBig andalso convBig = convBigRef);
      check ("convolveExact 3-prime CRT + 24-bit limb chunking", exactGot = exactRef);
      check ("convolveExact empty input -> empty",
        Nt.convolveExact (Vector.fromList [], exactB) = Vector.fromList []);
      check ("convolveArbitraryMod composite & large moduli", arbOk);
      expectMathError ("makeModulus < 2 raises NotPrime", MathError.NotPrime,
        fn () => Nt.makeModulus {p = IntInf.fromInt 1, root = NONE});
      expectMathError ("makeModulus composite raises NotPrime", MathError.NotPrime,
        fn () => Nt.makeModulus {p = IntInf.fromInt 15, root = NONE});
      expectMathError ("makeModulus non-primitive root raises Domain", MathError.Domain,
        fn () => Nt.makeModulus {p = IntInf.fromInt 17, root = SOME (IntInf.fromInt 2)});
      expectMathError ("ntt length 0 raises Domain", MathError.Domain,
        fn () => Nt.ntt Nt.prime998244353 (Vector.fromList []));
      expectMathError ("ntt length not dividing p-1 raises Domain", MathError.Domain,
        fn () => Nt.nttWord64 Nt.prime998244353 (Vector.tabulate (13, fn i => Word64.fromInt i)));
      expectMathError ("nttWord64 on >2^62 prime raises Domain", MathError.Domain,
        fn () => Nt.nttWord64 mBig (Vector.tabulate (4, fn i => Word64.fromInt i)));
      expectMathError ("convolveArbitraryMod <= 0 raises Domain", MathError.Domain,
        fn () => Nt.convolveArbitraryMod (IntInf.fromInt 0) (exactA, exactB))
    end

  val tests =
    Test.describe "math/poly/ntt"
      [Test.it "standard-moduli-and-mixed-radix" testStandardModuliAndMixedRadix,
       Test.it "intinf-crt-and-errors" testIntInfCrtAndErrors]
end

structure NttTestMain =
  Main (struct val name = "math/poly/ntt" val tests = NttTest.tests end)
val () = NttTestMain.main ()
