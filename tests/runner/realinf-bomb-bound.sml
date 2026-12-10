(* M15 capped-heap bomb-resistance proof: verifies all six lib/realinf
   adversarial bomb classes are cleanly rejected or bounded inside a hard
   16 MiB VM heap cap (--heap-size 16777216 --heap-limit 16777216) without
   OOM or stack overflow (docs/plans/lib/realinf.md, M15):
     1. huge-exponent-parse-and-scale: "1e999999999999", "1e-999999999999",
        BigFloat.mul2Exp beyond maxExpBits, and RealElem.exp (1e100 / -1e100)
     2. extreme-precision-and-misaligned-add: prec < 1 / prec > maxPrecBits
        -> BigFloat.BudgetError pre-allocation, plus 2^100000000 +/- 2^-100000000
        sticky-bit O(p) addition
     3. shared-dag-and-deep-expr: 80-doubling shared DAG (2^80 logical nodes)
        evaluated in O(80) and DAG depth > maxDagDepth (4096) raising
        RealInf.PrecisionLimit cleanly
     4. unseparated-zero-and-half-ulp-tie: sin(pi), exp(i*pi) + 1,
        sqrt(2)^2 - 2, zeta(-2), and exact half-ULP tie termination
     5. near-pole-divergent-and-huge-order-special: gamma(-1000000), zeta(1),
        hypergeom2F1(1,1,2,1), divergent hypergeomPFQ, besselJ(1e6, 1e6),
        weierstrassP(0, i), bernoulliRat 1000000
     6. quadrature-multiplicity-matrix-and-pslq: sin(1/x) quadrature under
        budget, (x - 1)^20 root isolation, oversized matrix > maxMatrixDim
        raising LinAlgError, and non-converging PSLQ returning NONE *)
structure RealInfBombBound =
struct
  structure BF = BigFloat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure RE = RealElem
  structure CE = ComplexElem
  structure SB = SpecialBall
  structure BL = BallLinAlg
  structure BC = BallCalc
  structure RI = RealInf
  structure CI = ComplexInf
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (p : int, d : int) : R.t = R.make (z p, z d)

  fun containsSubstr (needle : string, hay : string) : bool =
    let
      val nLen = String.size needle
      val hLen = String.size hay
      fun loop i =
        if i + nLen > hLen then false
        else if String.substring (hay, i, nLen) = needle then true
        else loop (i + 1)
    in
      if nLen = 0 then true else loop 0
    end

  fun raisesBudgetError (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle BF.BudgetError _ => true

  fun raisesPrecisionLimit (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle RI.PrecisionLimit _ => true

  fun raisesLinAlgError (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle BL.LinAlgError _ => true

  (* ---- Bomb 1: Huge-Exponent Parse & Scale Bombs ---- *)

  fun testBomb1HugeExponents () : bool =
    let
      val hugePos = BF.fromString (64, BF.ToNearestEven, "1e999999999999")
      val hugeNeg = BF.fromString (64, BF.ToNearestEven, "1e-999999999999")
      val hugeBall = RB.fromString 64 "1e999999999999"
      val hugeCBall = CB.fromString 64 "1e999999999999 + 1e999999999999i"
      val hugeBin = BF.mul2Exp (BF.one, IntInf.+ (BF.maxExpBits, z 1000000))
      val hugeNegBin = BF.mul2Exp (BF.one, IntInf.~ (IntInf.+ (BF.maxExpBits, z 1000000)))
      val hugeExpArg = RB.fromIntInf (IntInf.pow (z 10, 100))
      val hugeExpRes = RE.exp 64 hugeExpArg
      val hugeNegExpRes = RE.exp 64 (RB.neg hugeExpArg)
    in
      not (Option.isSome hugePos)
      andalso not (Option.isSome hugeNeg)
      andalso not (Option.isSome hugeBall)
      andalso not (Option.isSome hugeCBall)
      andalso (BF.isInf hugeBin orelse (BF.isFinite hugeBin andalso BF.gt (hugeBin, BF.one)))
      andalso (BF.isZero hugeNegBin orelse (BF.isFinite hugeNegBin andalso BF.gt (hugeNegBin, BF.zero) andalso BF.lt (hugeNegBin, BF.one)))
      andalso not (RB.isFinite hugeExpRes)
      andalso RB.isFinite hugeNegExpRes
      andalso RB.containsZero hugeNegExpRes
    end

  (* ---- Bomb 2: Extreme-Precision Request & Misaligned-Addition Bombs ---- *)

  fun testBomb2PrecisionAndMisaligned () : bool =
    let
      val bigPos = BF.from2Exp (z 100000000)
      val bigTiny = BF.from2Exp (z ~100000000)
      val sumEven = BF.add (64, BF.ToNearestEven, bigPos, bigTiny)
      val sumUp = BF.add (64, BF.ToPosInf, bigPos, bigTiny)
      val sumDown = BF.sub (64, BF.ToNegInf, BF.neg bigPos, bigTiny)
    in
      raisesBudgetError (fn () => BF.fromRational (0, BF.ToNearestEven, R.one))
      andalso raisesBudgetError (fn () => BF.fromRational (~5, BF.ToNearestEven, R.one))
      andalso raisesBudgetError (fn () => BF.fromRational (BF.maxPrecBits + 1, BF.ToNearestEven, R.one))
      andalso raisesBudgetError (fn () => RB.add (BF.maxPrecBits + 1) (RB.one, RB.one))
      andalso raisesBudgetError (fn () => CB.add (BF.maxPrecBits + 1) (CB.one, CB.one))
      andalso BF.same (sumEven, bigPos)
      andalso BF.compare (sumUp, bigPos) = GREATER
      andalso BF.compare (sumDown, BF.neg bigPos) = LESS
    end

  (* ---- Bomb 3: Exponential Shared-DAG & Deep-Expression Bombs ---- *)

  fun testBomb3SharedDagAndDepth () : bool =
    let
      fun doubleReal (0, acc) = acc
        | doubleReal (k, acc) = doubleReal (k - 1, RI.+ (acc, acc))
      val dag80 = doubleReal (80, RI.sqrt2)
      val dag80Val = RI.approxBall 128 dag80
      val refDag80 = RB.mul2Exp (RC.sqrt2 128, z 80)

      fun doubleComplex (0, acc) = acc
        | doubleComplex (k, acc) = doubleComplex (k - 1, CI.+ (acc, acc))
      val cdag80 = doubleComplex (80, CI.rect (RI.sqrt2, RI.pi))
      val cdag80Val = CI.approxBall 128 cdag80
      val refCDag80 = CB.mul2Exp (CB.rect (RC.sqrt2 128, RC.pi 128), z 80)

      fun deepReal (0, acc) = acc
        | deepReal (k, acc) = deepReal (k - 1, RI.+ (acc, RI.sqrt2))
      fun deepComplex (0, acc) = acc
        | deepComplex (k, acc) = deepComplex (k - 1, CI.+ (acc, CI.rect (RI.sqrt2, RI.one)))
    in
      RB.isFinite dag80Val
      andalso RB.overlaps (dag80Val, refDag80)
      andalso CB.isFinite cdag80Val
      andalso CB.overlaps (cdag80Val, refCDag80)
      andalso raisesPrecisionLimit (fn () => RI.approxBall 64 (deepReal (4200, RI.zero)))
      andalso raisesPrecisionLimit (fn () => CI.approxBall 64 (deepComplex (4200, CI.zero)))
    end

  (* ---- Bomb 4: Unseparated-Zero & Table-Maker's-Dilemma Bombs ---- *)

  fun testBomb4UnseparatedAndHalfUlp () : bool =
    let
      val zSinPi = RI.sin RI.pi
      val zEuler = CI.+ (CI.exp (CI.scale (RI.pi, CI.i)), CI.one)
      val zSqrt2 = RI.- (RI.sqr RI.sqrt2, RI.fromInt 2)
      val zZetaNeg2 = SB.zetaReal 128 (RB.fromInt ~2)
      val halfUlpTie = RI.+ (RI.fromRational (q (1, 2000000)), zSinPi)
      val sTie = RI.toDecimalFixed {digits = 6, maxBits = 256} halfUlpTie
      val sSinPi = RI.toStringAt (12, zSinPi)
      val sEuler = CI.toStringAt (12, zEuler)
    in
      not (Option.isSome (RI.decideCompare {maxBits = 256} (zSinPi, RI.zero)))
      andalso not (Option.isSome (RI.decideSign {maxBits = 256} zSqrt2))
      andalso not (Option.isSome (CI.decideZero {maxBits = 256} zEuler))
      andalso RB.containsZero zZetaNeg2
      andalso (containsSubstr ("+/-", sTie) orelse containsSubstr ("\194\177", sTie))
      andalso String.size sSinPi > 0
      andalso String.size sEuler > 0
    end

  (* ---- Bomb 5: Near-Pole, Divergent-Series & Huge-Order Special Bombs ---- *)

  fun testBomb5SpecialBombs () : bool =
    let
      val gamPole = SB.gammaReal 64 (RB.fromInt ~1000000)
      val zetaPole = SB.zetaReal 64 RB.one
      val zetaCPole = SB.zetaComplex 64 CB.one
      val h2f1Pole = SB.hypergeom2F1 64 (CB.one, CB.one, CB.fromInt 2, CB.one)
      val pfqDiv = SB.hypergeomPFQ 64 ([CB.fromInt 100, CB.fromInt 100], [CB.one], CB.fromInt 10)
      val bessHuge = SB.besselJReal 64 (RB.fromInt 1000000, RB.fromInt 1000000)
      val wpPole = SB.weierstrassP 64 (CB.zero, CB.i)
      val bernOk =
        (ignore (SB.bernoulliRat 1000000); false)
        handle BF.BudgetError _ => true
             | Domain => true
             | Size => true
    in
      not (RB.isFinite gamPole)
      andalso not (RB.isFinite zetaPole)
      andalso not (CB.isFinite zetaCPole)
      andalso not (CB.isFinite h2f1Pole)
      andalso not (CB.isFinite pfqDiv)
      andalso not (RB.isFinite bessHuge)
      andalso not (CB.isFinite wpPole)
      andalso bernOk
    end

  (* ---- Bomb 6: Quadrature, Multiplicity, Oversized-Matrix & PSLQ Bombs ---- *)

  fun testBomb6NumericalBombs () : bool =
    let
      val qRes = BC.integrateReal
        {prec = 64, relTolBits = 50, absTolBits = 50, maxEvals = 128, maxDepth = 4}
        (fn p' => fn z' => CE.sin p' (CB.inv p' z'), RB.zero, RB.one)
      val tsRes = BC.integrateRealTanhSinh
        {prec = 64, relTolBits = 50, absTolBits = 50, maxEvals = 128, maxDepth = 4}
        (fn p' => fn x' => RE.sin p' (RB.inv p' x'), RB.zero, RB.one)

      fun binom (n, k) =
        let
          fun loop (i, acc) =
            if i >= k then acc
            else loop (i + 1, IntInf.div (IntInf.* (acc, z (n - i)), z (i + 1)))
        in
          loop (0, z 1)
        end
      val mult20Coeffs = List.tabulate (21, fn k =>
        let
          val c = binom (20, k)
          val sc = if (20 - k) mod 2 = 0 then c else IntInf.~ c
        in
          R.fromIntInf sc
        end)
      val mult20Roots = BC.isolateRealPolyRoots 64 mult20Coeffs
      val mult20Ok =
        case mult20Roots of
          [r] => RB.contains (r, RB.one)
        | _ => false

      val pslqNone = BL.pslq {prec = 96, maxSteps = 20, maxCoeffBits = 8}
        [RB.one, RC.pi 96, RC.e 96]
    in
      not (RB.isFinite qRes)
      andalso RB.isFinite tsRes
      andalso RB.provablyLe (RB.abs tsRes, RB.fromInt 2)
      andalso RB.contains (tsRes, RB.fromRational 64 (q (504067, 1000000)))
      andalso mult20Ok
      andalso raisesLinAlgError (fn () => BL.realIdentity (BL.maxMatrixDim + 1))
      andalso raisesLinAlgError (fn () => BL.complexIdentity (BL.maxMatrixDim + 1))
      andalso not (Option.isSome pslqNone)
    end

  fun main () : unit =
    let
      val b1 = testBomb1HugeExponents ()
      val b2 = testBomb2PrecisionAndMisaligned ()
      val b3 = testBomb3SharedDagAndDepth ()
      val b4 = testBomb4UnseparatedAndHalfUlp ()
      val b5 = testBomb5SpecialBombs ()
      val b6 = testBomb6NumericalBombs ()
      val passed =
        (if b1 then 1 else 0)
        + (if b2 then 1 else 0)
        + (if b3 then 1 else 0)
        + (if b4 then 1 else 0)
        + (if b5 then 1 else 0)
        + (if b6 then 1 else 0)
    in
      if passed = 6 then
        print "PASS realinf-bomb-bound: 6/6 bombs rejected cleanly under 16 MiB heap limit\n"
      else (
        print ("FAIL realinf-bomb-bound: " ^ Int.toString passed ^ "/6 bombs rejected"
               ^ " (huge-exp=" ^ Bool.toString b1
               ^ " prec-misaligned=" ^ Bool.toString b2
               ^ " dag-depth=" ^ Bool.toString b3
               ^ " unseparated-tie=" ^ Bool.toString b4
               ^ " special-bombs=" ^ Bool.toString b5
               ^ " num-bombs=" ^ Bool.toString b6 ^ ")\n");
        OS.Process.exit OS.Process.failure
      )
    end
end

val () = RealInfBombBound.main ()
