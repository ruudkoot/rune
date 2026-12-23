(* libraries: test/unit rational math/algebra math/nt math/realinf math/poly *)
(* M9 black-box acceptance tests for lib/math/poly:
   IntPoly, RatPoly, PolyFn, and PolyCtx. *)

structure PolyPart1Test =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure IP = IntPoly
  structure RP = RatPoly
  structure PC = PolyCtx
  structure PInt = PolyFn (struct structure R = MathAlg.IntRing end)
  structure PRat = PolyFn (struct structure R = MathAlg.RatField end)

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun zs (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME v => v
    | NONE => Expect.fail ("bad IntInf literal: " ^ s)

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun infVecShow (v : IntInf.int vector) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString (vecToList v)) ^ "]"

  fun ratVecShow (v : R.t vector) : string =
    "[" ^ String.concatWith ", " (List.map R.toString (vecToList v)) ^ "]"

  fun intListShow (xs : IntInf.int list) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"

  fun cballEnclosesExact (label : string, prec : int, actual : CB.t, expected : CB.t) : unit =
    (Expect.that (label ^ "-finite", CB.isFinite actual);
     Expect.that (label ^ "-overlaps", CB.overlaps (actual, expected));
     Expect.that (label ^ "-accurate",
       CB.isExact actual orelse CB.relAccuracyBits actual >= prec div 2))

  (* Deterministic LCG for reproducible pseudo-random test polynomials *)
  fun nextRand (seed : IntInf.int) : IntInf.int =
    IntInf.mod (IntInf.+ (IntInf.* (zs "6364136223846793005", seed), zs "1442695040888963407"),
                zs "2305843009213693951")

  fun randIntPoly (seed0 : IntInf.int, deg : int, bound : IntInf.int) : IP.t * IntInf.int =
    let
      val span = IntInf.+ (IntInf.* (z 2, bound), z 1)
      fun loop (i, s, acc) =
        if i > deg then (IP.fromCoeffs (Vector.fromList (List.rev acc)), s)
        else
          let
            val s' = nextRand s
            val raw = IntInf.- (IntInf.mod (s', span), bound)
            val c = if i = deg andalso raw = z 0 then z 1 else raw
          in
            loop (i + 1, s', c :: acc)
          end
    in
      loop (0, seed0, [])
    end

  fun randBigIntPoly (seed0 : IntInf.int, deg : int, limbs : int) : IP.t * IntInf.int =
    let
      val base = IntInf.pow (z 2, 32 * limbs)
      val span = IntInf.+ (IntInf.* (z 2, base), z 1)
      fun loop (i, s, acc) =
        if i > deg then (IP.fromCoeffs (Vector.fromList (List.rev acc)), s)
        else
          let
            val s1 = nextRand s
            val s2 = nextRand s1
            val raw = IntInf.- (IntInf.mod (IntInf.+ (IntInf.* (s1, zs "2305843009213693951"), s2), span), base)
            val c = if i = deg andalso raw = z 0 then IntInf.div (base, z 3) else raw
          in
            loop (i + 1, s2, c :: acc)
          end
    in
      loop (0, seed0, [])
    end

  fun modPoly (p : IP.t, m : IntInf.int) : IP.t =
    let
      val cs = IP.toCoeffs p
      val cs' = Vector.tabulate (Vector.length cs, fn i => IntInf.mod (Vector.sub (cs, i), m))
    in
      IP.fromCoeffs cs'
    end

  fun prodIntPolys (ps : IP.t list) : IP.t =
    List.foldl (fn (p, acc) => IP.mul (acc, p)) IP.one ps

  (* ---- 1. IntPoly ---- *)
  fun testIntPoly () =
    let
      (* Construction, canonicalization, inspection *)
      val p1 = IP.fromCoeffs (Vector.fromList [z 3, z ~2, z 5, z 0, z 0])
      val p2 = IP.fromDescCoeffs [z 0, z 0, z 5, z ~2, z 3]
      val z1 = IP.fromCoeffs (Vector.fromList [])
      val z2 = IP.fromCoeffs (Vector.fromList [z 0, z 0, z 0])
      val z3 = IP.fromDescCoeffs []
      val z4 = IP.fromDescCoeffs [z 0, z 0]
      val () = (
        Expect.that ("ip-zero-isZero", IP.isZero IP.zero);
        Expect.that ("ip-const0-isZero", IP.isZero (IP.const (z 0)));
        Expect.that ("ip-empty-isZero", z1 = IP.zero andalso z2 = IP.zero andalso z3 = IP.zero andalso z4 = IP.zero);
        Expect.that ("ip-one-not-zero", not (IP.isZero IP.one));
        Expect.eq Int.toString ("ip-deg-zero", ~1, fn () => IP.degree IP.zero);
        Expect.eq Int.toString ("ip-deg-one", 0, fn () => IP.degree IP.one);
        Expect.eq Int.toString ("ip-deg-x", 1, fn () => IP.degree IP.x);
        Expect.eq Int.toString ("ip-deg-p1", 2, fn () => IP.degree p1);
        Expect.that ("ip-fromCoeffs=fromDescCoeffs", p1 = p2);
        Expect.equal (fn (a, b) => a = b, infVecShow) ("ip-toCoeffs-zero",
          Vector.fromList [], fn () => IP.toCoeffs IP.zero);
        Expect.equal (fn (a, b) => a = b, infVecShow) ("ip-toCoeffs-p1",
          Vector.fromList [z 3, z ~2, z 5], fn () => IP.toCoeffs p1);
        Expect.eq IntInf.toString ("ip-lead-zero", z 0, fn () => IP.lead IP.zero);
        Expect.eq IntInf.toString ("ip-lead-p1", z 5, fn () => IP.lead p1);
        Expect.eq IntInf.toString ("ip-coeff-neg", z 0, fn () => IP.coeff (p1, ~1));
        Expect.eq IntInf.toString ("ip-coeff-1", z ~2, fn () => IP.coeff (p1, 1));
        Expect.eq IntInf.toString ("ip-coeff-high", z 0, fn () => IP.coeff (p1, 9))
      )

      (* Basic arithmetic *)
      val a0 = IP.fromCoeffs (Vector.fromList [z 1, z ~3, z 2])
      val b0 = IP.fromCoeffs (Vector.fromList [z 4, z 3, z ~2])
      val () = (
        Expect.that ("ip-add-cancel-lead",
          IP.add (a0, b0) = IP.const (z 5));
        Expect.that ("ip-sub-self", IP.sub (a0, a0) = IP.zero);
        Expect.that ("ip-neg", IP.add (a0, IP.neg a0) = IP.zero);
        Expect.that ("ip-scale-0", IP.scale (z 0, a0) = IP.zero);
        Expect.that ("ip-scale-3",
          IP.scale (z 3, a0) = IP.fromCoeffs (Vector.fromList [z 3, z ~9, z 6]));
        Expect.that ("ip-pow-0", IP.pow (a0, 0) = IP.one);
        Expect.that ("ip-pow-zero-0", IP.pow (IP.zero, 0) = IP.one);
        Expect.that ("ip-pow-zero-3", IP.pow (IP.zero, 3) = IP.zero);
        Expect.that ("ip-pow-3",
          IP.pow (IP.fromCoeffs (Vector.fromList [z 1, z 1]), 4) =
            IP.fromCoeffs (Vector.fromList [z 1, z 4, z 6, z 4, z 1]))
      )

      (* Degree 20, 40, 140 multiplication (schoolbook, Karatsuba, Kronecker) *)
      fun checkMulLaws (label : string, pa : IP.t, pb : IP.t, pc : IP.t) : unit =
        let
          val ab = IP.mul (pa, pb)
          val ba = IP.mul (pb, pa)
          val abc1 = IP.mul (ab, pc)
          val abc2 = IP.mul (pa, IP.mul (pb, pc))
          val dist1 = IP.mul (pa, IP.add (pb, pc))
          val dist2 = IP.add (ab, IP.mul (pa, pc))
        in
          Expect.eq Int.toString (label ^ "-deg", IP.degree pa + IP.degree pb, fn () => IP.degree ab);
          Expect.that (label ^ "-comm", ab = ba);
          Expect.that (label ^ "-assoc", abc1 = abc2);
          Expect.that (label ^ "-distrib", dist1 = dist2);
          List.app
            (fn v =>
              Expect.eq IntInf.toString (label ^ "-eval-" ^ IntInf.toString v,
                IntInf.* (IP.eval (pa, v), IP.eval (pb, v)),
                fn () => IP.eval (ab, v)))
            [z ~7, z 0, z 1, z 3, z 17]
        end

      val (m20a, s1) = randIntPoly (z 101, 20, z 500)
      val (m20b, s2) = randIntPoly (s1, 20, z 500)
      val (m20c, s3) = randIntPoly (s2, 20, z 500)
      val (m40a, s4) = randIntPoly (s3, 40, z 10000)
      val (m40b, s5) = randIntPoly (s4, 40, z 10000)
      val (m40c, s6) = randIntPoly (s5, 40, z 10000)
      val (m140a, s7) = randBigIntPoly (s6, 140, 4)
      val (m140b, s8) = randBigIntPoly (s7, 140, 4)
      val (m140c, s9) = randBigIntPoly (s8, 140, 4)
      val () = (
        checkMulLaws ("ip-mul-deg20", m20a, m20b, m20c);
        checkMulLaws ("ip-mul-deg40", m40a, m40b, m40c);
        checkMulLaws ("ip-mul-deg140", m140a, m140b, m140c)
      )

      (* pseudoDivRem, exactDiv, content, primitivePart *)
      val pDivA = IP.fromCoeffs (Vector.fromList [z 5, z ~3, z 7, z 2, z 6])
      val pDivB = IP.fromCoeffs (Vector.fromList [z 1, z ~2, z 3])
      val (pq, pr) = IP.pseudoDivRem (pDivA, pDivB)
      val scalePow = IntInf.pow (IP.lead pDivB, IP.degree pDivA - IP.degree pDivB + 1)
      val (pqSmall, prSmall) = IP.pseudoDivRem (pDivB, pDivA)
      val prodEx = IP.mul (pDivA, pDivB)
      val pCont = IP.fromCoeffs (Vector.fromList [z ~12, z 18, z ~30, z 6])
      val pPrim = IP.primitivePart pCont
      val () = (
        Expect.that ("ip-pseudoDivRem-identity",
          IP.scale (scalePow, pDivA) = IP.add (IP.mul (pq, pDivB), pr));
        Expect.that ("ip-pseudoDivRem-degR", IP.degree pr < IP.degree pDivB);
        Expect.that ("ip-pseudoDivRem-small", pqSmall = IP.zero andalso prSmall = pDivB);
        expectMathError ("ip-pseudoDivRem-zero", MathError.DivByZero,
          fn () => IP.pseudoDivRem (pDivA, IP.zero));
        Expect.that ("ip-exactDiv-exact", IP.exactDiv (prodEx, pDivB) = SOME pDivA);
        Expect.that ("ip-exactDiv-zero", IP.exactDiv (IP.zero, pDivB) = SOME IP.zero);
        Expect.that ("ip-exactDiv-nonexact-rem",
          IP.exactDiv (IP.add (prodEx, IP.one), pDivB) = NONE);
        Expect.that ("ip-exactDiv-nonexact-coeff",
          IP.exactDiv (IP.scale (z 2, pDivB), IP.scale (z 3, pDivB)) = NONE);
        Expect.eq IntInf.toString ("ip-content-zero", z 0, fn () => IP.content IP.zero);
        Expect.that ("ip-primitive-zero", IP.primitivePart IP.zero = IP.zero);
        Expect.eq IntInf.toString ("ip-content-pCont", z 6, fn () => IP.content pCont);
        Expect.eq IntInf.toString ("ip-primitive-content", z 1, fn () => IP.content pPrim);
        Expect.that ("ip-primitive-posLead", IntInf.> (IP.lead pPrim, z 0));
        Expect.that ("ip-primitive-reconstruct",
          IP.scale (IP.content pCont, pPrim) = pCont);
        let
          val pNeg = IP.neg pCont
          val ppNeg = IP.primitivePart pNeg
        in
          Expect.that ("ip-primitive-negLead-normalized",
            IntInf.> (IP.lead ppNeg, z 0) andalso ppNeg = pPrim)
        end
      )

      (* gcd: zero, constant, common factors, large random degree-15 pairs *)
      val gCommon = IP.fromCoeffs (Vector.fromList [z 3, z ~1, z 2, z 4])
      val (r15a, s10) = randIntPoly (s9, 15, z 200)
      val (r15b, s11) = randIntPoly (s10, 15, z 200)
      val (r15c, s12) = randIntPoly (s11, 15, z 200)
      val (r15g, s13) = randIntPoly (s12, 4, z 50)
      val ga = IP.scale (z 6, IP.mul (r15g, r15a))
      val gb = IP.scale (z ~15, IP.mul (r15g, r15b))
      val gFound = IP.gcd (ga, gb)
      val gCoprime = IP.gcd (r15a, IP.add (IP.mul (r15a, r15b), IP.one))
      val () = (
        Expect.that ("ip-gcd-zero-zero", IP.gcd (IP.zero, IP.zero) = IP.zero);
        Expect.that ("ip-gcd-p-zero", IP.gcd (pCont, IP.zero) = pCont);
        Expect.that ("ip-gcd-zero-p", IP.gcd (IP.zero, IP.neg pCont) = pCont);
        Expect.that ("ip-gcd-const-nonconst",
          IP.gcd (IP.const (z 12), pCont) = IP.const (z 6));
        Expect.that ("ip-gcd-const-const",
          IP.gcd (IP.const (z 12), IP.const (z 18)) = IP.const (z 6));
        Expect.that ("ip-gcd-common-divides-ga", IP.exactDiv (ga, gFound) <> NONE);
        Expect.that ("ip-gcd-common-divides-gb", IP.exactDiv (gb, gFound) <> NONE);
        Expect.that ("ip-gcd-common-divisible-by-g", IP.exactDiv (gFound, IP.primitivePart r15g) <> NONE);
        Expect.that ("ip-gcd-posLead", IntInf.> (IP.lead gFound, z 0));
        Expect.that ("ip-gcd-coprime-deg15", gCoprime = IP.one);
        Expect.that ("ip-gcd-deg15-pair",
          let
            val g2 = IP.gcd (IP.mul (gCommon, r15b), IP.mul (gCommon, r15c))
          in
            IP.exactDiv (g2, IP.primitivePart gCommon) <> NONE andalso
            IP.exactDiv (IP.mul (gCommon, r15b), g2) <> NONE andalso
            IP.exactDiv (IP.mul (gCommon, r15c), g2) <> NONE
          end)
      )

      (* resultant, resultantExt, disc, discFactors, discReduced, sylvesterMatrix, newtonSym *)
      val ra = IP.fromCoeffs (Vector.fromList [z 1, z ~2, z 3])  (* 3x^2 - 2x + 1 *)
      val rb = IP.fromCoeffs (Vector.fromList [z 2, z 1, z ~1, z 2]) (* 2x^3 - x^2 + x + 2 *)
      val rc = IP.fromCoeffs (Vector.fromList [z ~3, z 1]) (* x - 3 *)
      val resAB = IP.resultant (ra, rb)
      val {res = resExtVal, u = resU, v = resV} = IP.resultantExt (ra, rb)
      val resShared = IP.resultant (IP.mul (ra, rc), IP.mul (rb, rc))
      val {res = resSharedExt, u = resSU, v = resSV} =
        IP.resultantExt (IP.mul (ra, rc), IP.mul (rb, rc))
      val pMonicCubic = IP.fromCoeffs (Vector.fromList [z ~1, z ~1, z 0, z 1]) (* x^3 - x - 1, disc = -23 *)
      val pNonMonicCubic = IP.fromCoeffs (Vector.fromList [z ~7, z 5, z ~3, z 2]) (* 2x^3 - 3x^2 + 5x - 7 *)
      val pNonMonicQuad = IP.fromCoeffs (Vector.fromList [z 1, z 2, z 2]) (* 2x^2 + 2x + 1, disc = -4, discRed = 1 *)
      val pNonMonicQuad7 = IP.fromCoeffs (Vector.fromList [z 2, z 3, z 2]) (* 2x^2 + 3x + 2, disc = -7, discRed = 7 *)
      val pNonMonicQuad36 = IP.fromCoeffs (Vector.fromList [z 6, z 6, z 3]) (* 3x^2 + 6x + 6, disc = -36 *)
      val pX3Minus2 = IP.fromCoeffs (Vector.fromList [z ~2, z 0, z 0, z 1]) (* x^3 - 2, disc = -108, discRed = 6 *)
      val pRepRoot = IP.mul (IP.pow (IP.fromCoeffs (Vector.fromList [z ~2, z 1]), 2), rc)
      val (dfMonic, facMonic) = IP.discFactors (pX3Minus2, false)
      val (dfMonicPart, _) = IP.discFactors (pX3Minus2, true)
      val (dfNonMonic, facNonMonic) = IP.discFactors (pNonMonicCubic, false)
      val syl = IP.sylvesterMatrix (ra, rb)
      val pRoots123 = prodIntPolys [
        IP.fromCoeffs (Vector.fromList [z ~1, z 1]),
        IP.fromCoeffs (Vector.fromList [z ~2, z 1]),
        IP.fromCoeffs (Vector.fromList [z ~3, z 1])
      ]
      val ns = IP.newtonSym (pRoots123, 4)
      val () = (
        Expect.eq IntInf.toString ("ip-resultant-linear", z 4,
          fn () => IP.resultant (IP.fromCoeffs (Vector.fromList [z ~2, z 1]),
                                 IP.fromCoeffs (Vector.fromList [z 2, z 1])));
        Expect.eq IntInf.toString ("ip-resultant-mult",
          IntInf.* (IP.resultant (ra, rc), IP.resultant (rb, rc)),
          fn () => IP.resultant (IP.mul (ra, rb), rc));
        Expect.eq IntInf.toString ("ip-resultant-const", z 8,
          fn () => IP.resultant (IP.const (z 2), rb));
        Expect.eq IntInf.toString ("ip-resultantExt-res", resAB, fn () => resExtVal);
        Expect.that ("ip-resultantExt-bezout",
          IP.add (IP.mul (resU, ra), IP.mul (resV, rb)) = IP.const resExtVal);
        Expect.eq IntInf.toString ("ip-resultant-shared-0", z 0, fn () => resShared);
        Expect.eq IntInf.toString ("ip-resultantExt-shared-0", z 0, fn () => resSharedExt);
        Expect.that ("ip-resultantExt-shared-bezout",
          IP.add (IP.mul (resSU, IP.mul (ra, rc)), IP.mul (resSV, IP.mul (rb, rc))) = IP.zero);
        Expect.eq IntInf.toString ("ip-disc-quad", z ~7,
          fn () => IP.disc (IP.fromCoeffs (Vector.fromList [z 2, z 3, z 2])));
        Expect.eq IntInf.toString ("ip-disc-cubic-m23", z ~23, fn () => IP.disc pMonicCubic);
        Expect.eq IntInf.toString ("ip-disc-rep-0", z 0, fn () => IP.disc pRepRoot);
        Expect.eq IntInf.toString ("ip-disc-nonmonic-formula",
          IntInf.quot (IntInf.* (z ~1, IP.resultant (pNonMonicCubic, IP.deriv pNonMonicCubic)),
                       IP.lead pNonMonicCubic),
          fn () => IP.disc pNonMonicCubic);
        Expect.eq IntInf.toString ("ip-discFactors-monic-val", IP.disc pX3Minus2, fn () => dfMonic);
        Expect.eq IntInf.toString ("ip-discFactors-monic-partial", IP.disc pX3Minus2, fn () => dfMonicPart);
        Expect.eq IntInf.toString ("ip-discFactors-monic-back", IntInf.abs (IP.disc pX3Minus2),
          fn () => IntInf.abs (FactorInt.factorBack facMonic));
        Expect.eq IntInf.toString ("ip-discFactors-nonmonic-val", IP.disc pNonMonicCubic, fn () => dfNonMonic);
        Expect.eq IntInf.toString ("ip-discFactors-nonmonic-back", IntInf.abs (IP.disc pNonMonicCubic),
          fn () => IntInf.abs (FactorInt.factorBack facNonMonic));
        Expect.eq IntInf.toString ("ip-discReduced-x3-x-1", z 23, fn () => IP.discReduced pMonicCubic);
        Expect.eq IntInf.toString ("ip-discReduced-x3-2", z 6, fn () => IP.discReduced pX3Minus2);
        Expect.eq IntInf.toString ("ip-discReduced-nonmonic-quad", z 1, fn () => IP.discReduced pNonMonicQuad);
        Expect.eq IntInf.toString ("ip-discReduced-nonmonic-quad7", z 7, fn () => IP.discReduced pNonMonicQuad7);
        Expect.that ("ip-discReduced-nonmonic-quad36",
          let val dr = IP.discReduced pNonMonicQuad36
          in IntInf.> (dr, z 1) andalso IntInf.rem (z 36, dr) = z 0 andalso IntInf.rem (dr, z 3) = z 0 end);
        Expect.that ("ip-discReduced-nonmonic-cubic-div",
          let
            val dr = IP.discReduced pNonMonicCubic
            val d = IP.disc pNonMonicCubic
          in
            IntInf.> (dr, z 0) andalso IntInf.rem (d, dr) = z 0
          end);
        Expect.eq Int.toString ("ip-sylvester-rows", 5, fn () => Vector.length syl);
        Expect.that ("ip-sylvester-cols",
          List.all (fn r => Vector.length r = 5) (vecToList syl));
        Expect.equal (fn (a, b) => a = b, infVecShow) ("ip-newtonSym-123",
          Vector.fromList [z 3, z 6, z 14, z 36, z 98], fn () => ns)
      )

      (* Calculus, substitution, recip, toMonic, graeffe, henselLift, toString, ringCtx *)
      val pCalc = IP.fromCoeffs (Vector.fromList [z 5, z ~2, z 3, z 0, z 1]) (* x^4 + 3x^2 - 2x + 5 *)
      val qSub = IP.fromCoeffs (Vector.fromList [z 1, z 2])
      val pSubst = IP.subst (pCalc, qSub)
      val oldS = IP.fromCoeffs (Vector.fromList [z 1, z 0, z 1]) (* x^2 + 1 *)
      val newS = IP.x
      val pWithOld = IP.add (IP.pow (oldS, 2), IP.add (IP.scale (z 3, oldS), IP.const (z 2)))
      val pRecipSrc = IP.fromCoeffs (Vector.fromList [z 0, z 0, z 3, z 5]) (* 5x^3 + 3x^2 *)
      val pToMon = IP.toMonic pNonMonicCubic
      val pGra = IP.graeffe pNonMonicCubic
      val pGraMon = IP.graeffe pMonicCubic

      (* 2-factor and 4-factor quadratic tree Hensel lifting *)
      val hf2a = IP.fromCoeffs (Vector.fromList [z 1, z 1])
      val hf2b = IP.fromCoeffs (Vector.fromList [z 3, z 1])
      val hPoly2 = IP.add (IP.mul (hf2a, hf2b), IP.scale (z 7, IP.fromCoeffs (Vector.fromList [z 2, z ~1])))
      val hLifted2 = IP.henselLift {poly = hPoly2, factors = [hf2a, hf2b], prime = z 7, liftExp = 3}

      (* Quadratic tree Hensel lifting: 4 factors mod 5 lifted to 5^4 = 625 *)
      val hf1 = IP.fromCoeffs (Vector.fromList [z ~1, z 1])
      val hf2 = IP.fromCoeffs (Vector.fromList [z 1, z 1])
      val hf3 = IP.fromCoeffs (Vector.fromList [z 2, z 1, z 1])
      val hf4 = IP.fromCoeffs (Vector.fromList [z 3, z 2, z 1])
      val hPoly = IP.add (prodIntPolys [hf1, hf2, hf3, hf4],
                          IP.scale (z 5, IP.fromCoeffs (Vector.fromList [z 1, z ~2, z 3, z 1, z ~1])))
      val hLifted = IP.henselLift {poly = hPoly, factors = [hf1, hf2, hf3, hf4], prime = z 5, liftExp = 4}
      val hMod625 = z 625
      val hProd = prodIntPolys hLifted

      val pStr = IP.toString ("x", IP.fromCoeffs (Vector.fromList [z ~1, z 0, z 2, z ~3]))
      val zStr = IP.toString ("x", IP.zero)
      val rCtx = IP.ringCtx
    in
      (
        Expect.that ("ip-deriv",
          IP.deriv pCalc = IP.fromCoeffs (Vector.fromList [z ~2, z 6, z 0, z 4]));
        Expect.that ("ip-derivN-0", IP.derivN (pCalc, 0) = pCalc);
        Expect.that ("ip-derivN-2", IP.derivN (pCalc, 2) = IP.deriv (IP.deriv pCalc));
        Expect.that ("ip-derivN-over", IP.derivN (pCalc, 5) = IP.zero);
        Expect.eq IntInf.toString ("ip-eval-neg2", z 37, fn () => IP.eval (pCalc, z ~2));
        Expect.that ("ip-subst-id", IP.subst (pCalc, IP.x) = pCalc);
        Expect.that ("ip-subst-zero", IP.subst (pCalc, IP.zero) = IP.const (z 5));
        List.app
          (fn v =>
            Expect.eq IntInf.toString ("ip-subst-eval-" ^ IntInf.toString v,
              IP.eval (pCalc, IP.eval (qSub, v)), fn () => IP.eval (pSubst, v)))
          [z ~3, z 0, z 2, z 5];
        Expect.that ("ip-substPol",
          IP.substPol (pWithOld, oldS, newS) = IP.fromCoeffs (Vector.fromList [z 2, z 3, z 1]));
        Expect.that ("ip-recip-drop0",
          IP.recip pRecipSrc = IP.fromCoeffs (Vector.fromList [z 5, z 3]));
        Expect.eq IntInf.toString ("ip-toMonic-lead", z 1, fn () => IP.lead pToMon);
        Expect.eq Int.toString ("ip-toMonic-deg", IP.degree pNonMonicCubic, fn () => IP.degree pToMon);
        List.app
          (fn v =>
            let
              val a = IP.lead pNonMonicCubic
              val d = IP.degree pNonMonicCubic
            in
              Expect.eq IntInf.toString ("ip-toMonic-eval-" ^ IntInf.toString v,
                IntInf.* (IntInf.pow (a, d - 1), IP.eval (pNonMonicCubic, v)),
                fn () => IP.eval (pToMon, IntInf.* (a, v)))
            end)
          [z ~2, z 0, z 3];
        Expect.that ("ip-graeffe-monic",
          IP.subst (pGraMon, IP.pow (IP.x, 2)) =
            IP.mul (pMonicCubic, IP.subst (pMonicCubic, IP.neg IP.x)));
        Expect.that ("ip-graeffe-nonmonic",
          IP.subst (pGra, IP.pow (IP.x, 2)) =
            IP.mul (pNonMonicCubic, IP.subst (pNonMonicCubic, IP.neg IP.x)));
        Expect.eq Int.toString ("ip-henselLift2-count", 2, fn () => List.length hLifted2);
        Expect.that ("ip-henselLift2-product-mod-343",
          modPoly (prodIntPolys hLifted2, z 343) = modPoly (hPoly2, z 343));
        Expect.eq Int.toString ("ip-henselLift-count", 4, fn () => List.length hLifted);
        Expect.that ("ip-henselLift-mod-p",
          ListPair.all (fn (lf, orig) => modPoly (lf, z 5) = modPoly (orig, z 5)) (hLifted, [hf1, hf2, hf3, hf4]));
        Expect.that ("ip-henselLift-product-mod-pk",
          modPoly (hProd, hMod625) = modPoly (hPoly, hMod625));
        Expect.eq String.toString ("ip-toString-zero", "0", fn () => zStr);
        Expect.that ("ip-toString-nonempty-ascii",
          String.size pStr > 0 andalso CharVector.all (fn c => Char.ord c < 128) pStr);
        Expect.that ("ip-ringCtx-zero-one",
          #isZero rCtx (#zero rCtx) andalso
          #equal rCtx (#mul rCtx (pCalc, #one rCtx), pCalc) andalso
          #equal rCtx (#add rCtx (pCalc, #neg rCtx pCalc), #zero rCtx))
      )
    end

  (* ---- 2. RatPoly ---- *)
  fun testRatPoly () =
    let
      val rp1 = RP.fromCoeffs (Vector.fromList [q (1, 2), q (~3, 4), q (5, 6), R.zero])
      val rp2 = RP.fromCoeffs (Vector.fromList [q (2, 3), q (1, 5), q (~1, 2)])
      val (prim1, den1) = RP.clearDenom rp1
      val rp1Mon = RP.makeMonic rp1
      val (qdr, rdr) = RP.divRem (RP.mul (rp1, rp2), rp1)
      val (qdr2, rdr2) = RP.divRem (RP.add (RP.mul (rp1, rp2), RP.const (q (7, 11))), rp1)

      (* Degree 35+ and degree 120+ halfGcd & gcdExt Bezout identity *)
      val (ipA35, sA) = randIntPoly (z 777, 34, z 2)
      val (ipB34, sB) = randIntPoly (sA, 33, z 2)
      val (ipG2, sC) = randIntPoly (sB, 2, z 2)
      val rpA36 = RP.scale (q (1, 3), RP.fromIntPoly (IP.mul (ipG2, ipA35)))
      val rpB35 = RP.scale (q (1, 2), RP.fromIntPoly (IP.mul (ipG2, ipB34)))
      val (ipA120, sD) = randIntPoly (sC, 122, z 1)
      val (ipB119, _) = randIntPoly (sD, 120, z 1)
      val rpA122 = RP.fromIntPoly (IP.mul (ipG2, ipA120))
      val rpB120 = RP.fromIntPoly (IP.mul (ipG2, ipB119))
      val {g = gBig, u = uBig, v = vBig} = RP.gcdExt (rpA36, rpB35)
      val hgSmall = RP.halfGcd (rp2, rp1)
      val hgBig = RP.halfGcd (rpA36, rpB35)
      val hgHuge = RP.halfGcd (rpA122, rpB120)

      fun checkHalfGcd (label : string, a0 : RP.t, b0 : RP.t,
                        res : {m00 : RP.t, m01 : RP.t, m10 : RP.t, m11 : RP.t, a : RP.t, b : RP.t}) =
        let
          val det = RP.sub (RP.mul (#m00 res, #m11 res), RP.mul (#m01 res, #m10 res))
          val g0 = RP.gcd (a0, b0)
          val g1 = RP.gcd (#a res, #b res)
          val fwd0 = RP.add (RP.mul (#m00 res, a0), RP.mul (#m01 res, b0))
          val fwd1 = RP.add (RP.mul (#m10 res, a0), RP.mul (#m11 res, b0))
          val degLimit = (Int.max (RP.degree a0, RP.degree b0) + 1) div 2
        in
          Expect.that (label ^ "-det-unit", det = RP.one orelse det = RP.neg RP.one);
          Expect.that (label ^ "-forward-matrix-a", fwd0 = #a res);
          Expect.that (label ^ "-forward-matrix-b", fwd1 = #b res);
          Expect.that (label ^ "-gcd-preserved", g0 = g1);
          Expect.that (label ^ "-deg-b-strict", RP.degree (#b res) < degLimit);
          Expect.that (label ^ "-deg-a-reduced", RP.degree (#a res) <= RP.degree a0)
        end

      val rpLcm = RP.lcm (rp1, rp2)
      val rpProdMon = RP.makeMonic (RP.mul (rp1, rp2))

      (* Calculus, interpolation, fromRoots, euclideanCtx *)
      val pIntSrc = RP.fromCoeffs (Vector.fromList [q (1, 2), q (~2, 3), q (3, 4), q (4, 5)])
      val pAntideriv = RP.intFormal pIntSrc
      val pSumSrc = RP.pow (RP.x, 2)
      val pSum = RP.sumFormal pSumSrc
      val xsInterp = Vector.fromList [q (~1, 2), q (0, 1), q (1, 3), q (2, 1)]
      val ysInterp = Vector.fromList [q (3, 4), q (~1, 2), q (5, 7), q (9, 2)]
      val pInterp = RP.interpolate (xsInterp, ysInterp)
      val rootsList = [q (1, 2), q (~2, 3), q (5, 1)]
      val pFromR = RP.fromRoots rootsList
      val eCtx = RP.euclideanCtx
    in
      Expect.that ("rp-zero", RP.isZero RP.zero andalso RP.degree RP.zero = ~1);
      Expect.eq Int.toString ("rp-deg-rp1", 2, fn () => RP.degree rp1);
      Expect.eq R.toString ("rp-lead-rp1", q (5, 6), fn () => RP.lead rp1);
      Expect.eq R.toString ("rp-coeff-1", q (~3, 4), fn () => RP.coeff (rp1, 1));
      Expect.that ("rp-clearDenom-reconstruct",
        RP.scale (R.make (z 1, den1), RP.fromIntPoly prim1) = rp1 andalso
        IntInf.> (den1, z 0) andalso IP.content prim1 = z 1);
      Expect.eq R.toString ("rp-makeMonic-lead", R.one, fn () => RP.lead rp1Mon);
      Expect.that ("rp-makeMonic-scale", RP.scale (RP.lead rp1, rp1Mon) = rp1);
      Expect.that ("rp-divRem-exact", qdr = rp2 andalso RP.isZero rdr);
      Expect.that ("rp-divRem-rem",
        qdr2 = rp2 andalso rdr2 = RP.const (q (7, 11)) andalso RP.degree rdr2 < RP.degree rp1);
      expectMathError ("rp-divRem-zero", MathError.DivByZero, fn () => RP.divRem (rp1, RP.zero));
      Expect.that ("rp-gcd-zero", RP.gcd (RP.zero, RP.zero) = RP.zero);
      Expect.that ("rp-gcdExt-deg36-bezout",
        RP.add (RP.mul (uBig, rpA36), RP.mul (vBig, rpB35)) = gBig);
      Expect.that ("rp-gcdExt-deg36-divides",
        RP.isZero (#2 (RP.divRem (rpA36, gBig))) andalso
        RP.isZero (#2 (RP.divRem (rpB35, gBig))) andalso
        RP.degree gBig >= IP.degree ipG2);
      checkHalfGcd ("rp-halfGcd-small", rp2, rp1, hgSmall);
      checkHalfGcd ("rp-halfGcd-deg36", rpA36, rpB35, hgBig);
      checkHalfGcd ("rp-halfGcd-deg124", rpA122, rpB120, hgHuge);
      Expect.that ("rp-lcm-identity",
        RP.mul (RP.gcd (rp1, rp2), rpLcm) = rpProdMon);
      Expect.eq R.toString ("rp-resultant-fromIntPoly",
        R.fromIntInf (IP.resultant (IP.fromCoeffs (Vector.fromList [z 1, z ~2, z 3]),
                                    IP.fromCoeffs (Vector.fromList [z 2, z 1, z ~1]))),
        fn () => RP.resultant (RP.fromIntPoly (IP.fromCoeffs (Vector.fromList [z 1, z ~2, z 3])),
                               RP.fromIntPoly (IP.fromCoeffs (Vector.fromList [z 2, z 1, z ~1]))));
      Expect.eq R.toString ("rp-disc-quad", q (~7, 1),
        fn () => RP.disc (RP.fromCoeffs (Vector.fromList [R.fromInt 2, R.fromInt 3, R.fromInt 2])));
      Expect.that ("rp-derivN", RP.derivN (pIntSrc, 2) = RP.deriv (RP.deriv pIntSrc));
      Expect.eq R.toString ("rp-subst-eval",
        RP.eval (rp1, RP.eval (rp2, q (1, 3))),
        fn () => RP.eval (RP.subst (rp1, rp2), q (1, 3)));
      Expect.that ("rp-intFormal-deriv", RP.deriv pAntideriv = pIntSrc);
      Expect.eq R.toString ("rp-intFormal-const0", R.zero, fn () => RP.coeff (pAntideriv, 0));
      Expect.eq R.toString ("rp-sumFormal-at-0", R.zero, fn () => RP.eval (pSum, R.zero));
      Expect.that ("rp-sumFormal-diff",
        RP.sub (pSum, RP.subst (pSum, RP.sub (RP.x, RP.one))) = pSumSrc);
      Expect.that ("rp-interpolate-deg", RP.degree pInterp < Vector.length xsInterp);
      Expect.that ("rp-interpolate-points",
        List.all (fn i => RP.eval (pInterp, Vector.sub (xsInterp, i)) = Vector.sub (ysInterp, i))
          (List.tabulate (Vector.length xsInterp, fn i => i)));
      expectMathError ("rp-interpolate-mismatch", MathError.Domain,
        fn () => RP.interpolate (Vector.fromList [R.zero, R.one], Vector.fromList [R.zero]));
      expectMathError ("rp-interpolate-dup", MathError.Domain,
        fn () => RP.interpolate (Vector.fromList [R.one, R.one], Vector.fromList [R.zero, R.one]));
      Expect.eq Int.toString ("rp-fromRoots-deg", 3, fn () => RP.degree pFromR);
      Expect.eq R.toString ("rp-fromRoots-lead", R.one, fn () => RP.lead pFromR);
      Expect.that ("rp-fromRoots-eval0",
        List.all (fn r => R.isZero (RP.eval (pFromR, r))) rootsList);
      Expect.that ("rp-toString-ascii",
        let val s = RP.toString ("t", rp1)
        in String.size s > 0 andalso CharVector.all (fn c => Char.ord c < 128) s end);
      Expect.that ("rp-euclideanCtx-gcd",
        #equal (#ring eCtx) (#gcd eCtx (rp1, rp2), RP.gcd (rp1, rp2)))
    end

  (* ---- 3. PolyFn & PolyCtx ---- *)
  fun testPolyFnAndCtx () =
    let
      (* 3a. PolyFn over MathAlg.IntRing and MathAlg.RatField *)
      val piA = PInt.fromCoeffs (Vector.fromList [z 1, z ~2, z 3, z 0])
      val piB = PInt.fromCoeffs (Vector.fromList [z 2, z 1])
      val prA = PRat.fromCoeffs (Vector.fromList [q (1, 2), q (~1, 3), q (2, 5), R.zero])
      val prB = PRat.fromCoeffs (Vector.fromList [q (3, 4), q (1, 2)])
      val () = (
        Expect.eq Int.toString ("polyfn-int-deg", 2, fn () => PInt.degree piA);
        Expect.eq IntInf.toString ("polyfn-int-lead", z 3, fn () => PInt.lead piA);
        Expect.eq IntInf.toString ("polyfn-int-coeff", z ~2, fn () => PInt.coeff (piA, 1));
        Expect.that ("polyfn-int-one-x-const",
          PInt.toCoeffs (PInt.add (PInt.mul (PInt.const (z 2), PInt.x), PInt.one)) =
          Vector.fromList [z 1, z 2]);
        Expect.that ("polyfn-int-add-sub",
          PInt.toCoeffs (PInt.sub (PInt.add (piA, piB), piB)) = PInt.toCoeffs piA);
        Expect.that ("polyfn-int-neg",
          PInt.toCoeffs (PInt.add (piA, PInt.neg piA)) = PInt.toCoeffs PInt.zero);
        Expect.that ("polyfn-int-pow-subst-eval",
          PInt.eval (PInt.subst (PInt.pow (piB, 2), piA), z 2) =
          IntInf.pow (PInt.eval (piB, PInt.eval (piA, z 2)), 2));
        Expect.that ("polyfn-int-deriv",
          PInt.toCoeffs (PInt.deriv piA) = Vector.fromList [z ~2, z 6]);
        Expect.eq Int.toString ("polyfn-rat-deg", 2, fn () => PRat.degree prA);
        Expect.eq R.toString ("polyfn-rat-lead", q (2, 5), fn () => PRat.lead prA);
        Expect.that ("polyfn-rat-mul-comm",
          PRat.toCoeffs (PRat.mul (prA, prB)) = PRat.toCoeffs (PRat.mul (prB, prA)));
        Expect.eq R.toString ("polyfn-rat-eval",
          PRat.eval (PRat.add (prA, prB), q (1, 3)),
          fn () => R.+ (PRat.eval (prA, q (1, 3)), PRat.eval (prB, q (1, 3))));
        Expect.that ("polyfn-rat-deriv",
          PRat.toCoeffs (PRat.deriv prA) = Vector.fromList [q (~1, 3), q (4, 5)])
      )

      (* 3b. PolyCtx over RingCtx.intRingCtx and RingCtx.ratFieldCtx *)
      val ziCtx = RingCtx.intRingCtx
      val rfCtx = RingCtx.ratFieldCtx
      val rrCtx = #ring rfCtx
      val pczA = PC.normalize ziCtx (Vector.fromList [z 1, z ~3, z 2, z 0, z 0])
      val pczB = PC.normalize ziCtx (Vector.fromList [z 2, z 1])
      val pcrA = PC.normalize rrCtx (Vector.fromList [q (1, 2), q (~1, 3), q (2, 5), R.zero])
      val pcrB = PC.normalize rrCtx (Vector.fromList [q (3, 4), q (1, 2)])
      val (pcrQ, pcrR) = PC.divRem rfCtx (PC.mul rrCtx (pcrA, pcrB), pcrB)
      val {g = pcrG, u = pcrU, v = pcrV} = PC.gcdExt rfCtx (pcrA, pcrB)
      val pMod = PC.normalize rrCtx (Vector.fromList [R.one, R.zero, R.one]) (* x^2 + 1 *)
      val pPow = PC.powMod rfCtx (PC.normalize rrCtx (Vector.fromList [R.zero, R.one]), z 6, pMod)
      val pInterpC = PC.interpolate rfCtx
        (Vector.fromList [R.zero, R.one, R.fromInt 2],
         Vector.fromList [R.one, q (5, 2), R.fromInt 7])
      val pRootsC = PC.fromRoots rrCtx [R.one, q (1, 2)]
      val prCtx = PC.polyRingCtx ziCtx
      val peCtx = PC.polyEuclideanCtx rfCtx
      val () = (
        Expect.eq Int.toString ("polyctx-int-deg", 2, fn () => PC.degree pczA);
        Expect.that ("polyctx-int-arith",
          PC.sub ziCtx (PC.add ziCtx (pczA, pczB), pczB) = pczA andalso
          PC.add ziCtx (pczA, PC.neg ziCtx pczA) = #zero prCtx);
        Expect.that ("polyctx-int-deriv-eval",
          PC.eval ziCtx (PC.deriv ziCtx pczA, z 3) = z 9);
        Expect.that ("polyctx-rat-divRem", pcrQ = pcrA andalso PC.degree pcrR = ~1);
        expectMathError ("polyctx-rat-divRem-zero", MathError.DivByZero,
          fn () => PC.divRem rfCtx (pcrA, Vector.fromList []));
        Expect.that ("polyctx-rat-gcdExt",
          PC.gcd rfCtx (pcrA, pcrB) = pcrG andalso
          PC.add rrCtx (PC.mul rrCtx (pcrU, pcrA), PC.mul rrCtx (pcrV, pcrB)) = pcrG);
        Expect.that ("polyctx-rat-powMod-x^6-mod-x^2+1",
          pPow = PC.normalize rrCtx (Vector.fromList [R.fromInt ~1]));
        Expect.eq R.toString ("polyctx-rat-resultant",
          RP.resultant (RP.fromCoeffs pcrA, RP.fromCoeffs pcrB),
          fn () => PC.resultant rfCtx (pcrA, pcrB));
        Expect.eq R.toString ("polyctx-rat-disc",
          RP.disc (RP.fromCoeffs pcrA),
          fn () => PC.disc rfCtx pcrA);
        Expect.eq R.toString ("polyctx-rat-interpolate-at-1", q (5, 2),
          fn () => PC.eval rrCtx (pInterpC, R.one));
        Expect.that ("polyctx-rat-fromRoots",
          R.isZero (PC.eval rrCtx (pRootsC, q (1, 2))));
        Expect.that ("polyctx-polyRingCtx-polyEuclideanCtx",
          #equal prCtx (#mul prCtx (pczA, pczB), PC.mul ziCtx (pczA, pczB)) andalso
          #equal (#ring peCtx) (#gcd peCtx (pcrA, pcrB), pcrG))
      )

      (* 3c. Finite fields: F_2, F_4, F_5, F_9, F_25 *)
      fun polyEq (rCtx : 'a RingCtx.ring_ctx) (a : 'a vector, b : 'a vector) : bool =
        let
          val na = PC.normalize rCtx a
          val nb = PC.normalize rCtx b
        in
          Vector.length na = Vector.length nb andalso
          List.all (fn i => #equal rCtx (Vector.sub (na, i), Vector.sub (nb, i)))
            (List.tabulate (Vector.length na, fn i => i))
        end

      fun polyPow (rCtx : 'a RingCtx.ring_ctx) (p : 'a vector, e : int) : 'a vector =
        let
          fun go (k, acc) = if k <= 0 then acc else go (k - 1, PC.mul rCtx (acc, p))
        in
          go (e, Vector.fromList [#one rCtx])
        end

      fun polyScale (rCtx : 'a RingCtx.ring_ctx) (c : 'a, p : 'a vector) : 'a vector =
        PC.normalize rCtx (Vector.tabulate (Vector.length p, fn i => #mul rCtx (c, Vector.sub (p, i))))

      fun testFF (label : string, p : IntInf.int, degExt : int, extraSeed : int) : unit =
        let
          val ff = FiniteField.init (p, degExt)
          val ffCtx = FiniteField.finiteFieldCtx ff
          val fCtx = #field ffCtx
          val rCtx = #ring fCtx
          val zeroE = #zero rCtx
          val oneE = #one rCtx
          val genE = #primRoot ffCtx
          fun mkP cs = PC.normalize rCtx (Vector.fromList cs)
          val xP = mkP [zeroE, oneE]
          (* Build linear, quadratic, and non-squarefree test polynomials *)
          val c1 = oneE
          val c2 =
            if p = z 2 andalso degExt = 1 then zeroE
            else if p = z 2 then genE
            else #fromInt rCtx (z 2)
          val leadScalar = if #isZero rCtx c2 then oneE else c2
          val lin1 = mkP [#neg rCtx c1, oneE]
          val lin2 = mkP [#neg rCtx c2, oneE]
          val f1 = PC.mul rCtx (lin1, lin2)
          (* Find an irreducible quadratic/cubic via isIrreducibleFiniteField *)
          fun elemAt (idx : int) =
            if idx = 0 then zeroE
            else
              let
                fun powGen (m, acc) = if m <= 0 then acc else powGen (m - 1, #mul rCtx (acc, genE))
              in
                powGen (idx - 1, oneE)
              end
          fun findIrred (d : int, k : int) =
            if k > 80 then Expect.fail (label ^ "-findIrred-timeout-deg" ^ Int.toString d)
            else
              let
                val a0 = elemAt (1 + (k mod 7))
                val a1 = elemAt (k div 7)
                val cand =
                  if d = 2 then mkP [a0, a1, oneE]
                  else mkP [a0, a1, zeroE, oneE]
              in
                if PC.isIrreducibleFiniteField ffCtx cand then cand
                else findIrred (d, k + 1)
              end
          val irred2 = findIrred (2, 0)
          val irred2b = findIrred (2, 5)
          val irred3 = findIrred (3, 0)
          (* Non-squarefree polynomial including f(x^p) form:
             (x - c1)^p * (irred2)^2 * irred3 *)
          val pInt = IntInf.toInt p
          val fp = PC.mul rCtx (polyScale rCtx (leadScalar, polyPow rCtx (lin1, pInt)),
                               PC.mul rCtx (polyPow rCtx (irred2, 2), irred3))
          (* Also pure f(x^p): substitute x^p into irred2 *)
          val irred2Xp =
            mkP (List.concat (List.tabulate (Vector.length irred2, fn i =>
              let val c = Vector.sub (irred2, i)
              in if i = Vector.length irred2 - 1 then [c]
                 else c :: List.tabulate (pInt - 1, fn _ => zeroE)
              end)))
          val sqfRes = PC.factorSqf ffCtx fp
          val sqfXpRes = PC.factorSqf ffCtx irred2Xp
          val (ffLc, ffFacs) = PC.factorFiniteField ffCtx fp
          val sqfMonic = PC.mul rCtx (lin1, PC.mul rCtx (irred2, irred3))
          val ddfRes = PC.factorDdf ffCtx sqfMonic
          val cantorProd =
            if polyEq rCtx (irred2, irred2b) then irred2
            else PC.mul rCtx (irred2, irred2b)
          val cantorRes =
            if polyEq rCtx (irred2, irred2b) then [irred2]
            else PC.factorCantor ffCtx (cantorProd, 2)
          val rts = PC.rootsFiniteField ffCtx fp
          val fpLead = Vector.sub (fp, Vector.length fp - 1)
        in
          Expect.that (label ^ "-irred2", PC.isIrreducibleFiniteField ffCtx irred2);
          Expect.that (label ^ "-irred3", PC.isIrreducibleFiniteField ffCtx irred3);
          Expect.that (label ^ "-reducible-false", not (PC.isIrreducibleFiniteField ffCtx f1));

          (* factorSqf on mixed fp *)
          Expect.that (label ^ "-sqf-reconstruct",
            let
              val prod = List.foldl
                (fn ((g, e), acc) => PC.mul rCtx (acc, polyPow rCtx (g, e)))
                (mkP [fpLead]) sqfRes
            in
              polyEq rCtx (prod, fp)
            end);
          Expect.that (label ^ "-sqf-each-sqf",
            List.all (fn (g, _) =>
              PC.degree (PC.gcd fCtx (g, PC.deriv rCtx g)) = 0) sqfRes);

          (* factorSqf on f(x^p) *)
          Expect.that (label ^ "-sqf-fxp-reconstruct",
            let
              val prod = List.foldl
                (fn ((g, e), acc) => PC.mul rCtx (acc, polyPow rCtx (g, e)))
                (mkP [oneE]) sqfXpRes
            in
              polyEq rCtx (prod, irred2Xp) andalso
              List.exists (fn (_, e) => e >= pInt) sqfXpRes
            end);

          (* factorDdf *)
          Expect.that (label ^ "-ddf-reconstruct",
            let
              val prod = List.foldl (fn ((h, _), acc) => PC.mul rCtx (acc, h)) (mkP [oneE]) ddfRes
            in
              polyEq rCtx (prod, sqfMonic) andalso
              List.all (fn (h, d) => PC.degree h >= d andalso PC.degree h mod d = 0) ddfRes
            end);

          (* factorCantor *)
          Expect.that (label ^ "-cantor",
            let
              val prod = List.foldl (fn (h, acc) => PC.mul rCtx (acc, h)) (mkP [oneE]) cantorRes
            in
              polyEq rCtx (prod, cantorProd) andalso
              List.all (fn h => PC.degree h = 2 andalso PC.isIrreducibleFiniteField ffCtx h) cantorRes
            end);

          (* factorFiniteField *)
          Expect.that (label ^ "-factorFF-lead", #equal rCtx (ffLc, fpLead));
          Expect.that (label ^ "-factorFF-reconstruct",
            let
              val prod = List.foldl
                (fn ((g, e), acc) => PC.mul rCtx (acc, polyPow rCtx (g, e)))
                (mkP [ffLc]) ffFacs
            in
              polyEq rCtx (prod, fp) andalso
              List.all (fn (g, _) =>
                #equal rCtx (Vector.sub (g, Vector.length g - 1), oneE) andalso
                PC.isIrreducibleFiniteField ffCtx g) ffFacs
            end);

          (* rootsFiniteField *)
          Expect.that (label ^ "-rootsFF-eval0",
            List.all (fn (rt, m) =>
              m >= 1 andalso #isZero rCtx (PC.eval rCtx (fp, rt))) rts);
          Expect.that (label ^ "-rootsFF-contains-c1-mult-p",
            List.exists (fn (rt, m) => #equal rCtx (rt, c1) andalso m = pInt) rts);
          (* Split polynomial roots *)
          let
            val splitP = polyScale rCtx (leadScalar, PC.mul rCtx (polyPow rCtx (lin1, 2), lin2))
            val splitRts = PC.rootsFiniteField ffCtx splitP
          in
            Expect.that (label ^ "-rootsFF-split",
              List.exists (fn (rt, m) => #equal rCtx (rt, c1) andalso m = 2) splitRts andalso
              List.exists (fn (rt, m) => #equal rCtx (rt, c2) andalso m = 1) splitRts)
          end
        end

      val () = (
        testFF ("F2", z 2, 1, 1);
        testFF ("F4", z 2, 2, 3);
        testFF ("F5", z 5, 1, 2);
        testFF ("F9", z 3, 2, 4);
        testFF ("F25", z 5, 2, 5)
      )

      (* Regression: F_{2^24} equal-trace linear splits in factorCantor and factorFiniteField *)
      val () =
        let
          val ff24 = FiniteField.init (z 2, 24)
          val ff24Ctx = FiniteField.finiteFieldCtx ff24
          val r24 = #ring (#field ff24Ctx)
          val zero24 = #zero r24
          val one24 = #one r24
          val g24 = #primRoot ff24Ctx
          val g24p1 = #add r24 (g24, one24)
          fun mkP24 cs = PC.normalize r24 (Vector.fromList cs)
          val pX2X = mkP24 [zero24, one24, one24]
          val pEqTrace = PC.mul r24 (mkP24 [g24, one24], mkP24 [g24p1, one24])
          val cantorX2X = PC.factorCantor ff24Ctx (pX2X, 1)
          val cantorEq = PC.factorCantor ff24Ctx (pEqTrace, 1)
          val (lcX2X, ffX2X) = PC.factorFiniteField ff24Ctx pX2X
          val (lcEq, ffEq) = PC.factorFiniteField ff24Ctx pEqTrace
          fun prodList ps = List.foldl (fn (f, acc) => PC.mul r24 (acc, f)) (mkP24 [one24]) ps
          fun prodPow (lc, facs) =
            List.foldl
              (fn ((f, e), acc) => PC.mul r24 (acc, polyPow r24 (f, e)))
              (mkP24 [lc]) facs
        in
          Expect.eq Int.toString ("F2^24-cantor-x2+x-count", 2, fn () => List.length cantorX2X);
          Expect.that ("F2^24-cantor-x2+x-deg1-prod",
            List.all (fn f => PC.degree f = 1) cantorX2X andalso
            polyEq r24 (prodList cantorX2X, pX2X));
          Expect.eq Int.toString ("F2^24-cantor-eqtrace-count", 2, fn () => List.length cantorEq);
          Expect.that ("F2^24-cantor-eqtrace-deg1-prod",
            List.all (fn f => PC.degree f = 1) cantorEq andalso
            polyEq r24 (prodList cantorEq, pEqTrace));
          Expect.that ("F2^24-factorFF-x2+x",
            #equal r24 (lcX2X, one24) andalso
            List.length ffX2X = 2 andalso
            List.all (fn (f, e) => PC.degree f = 1 andalso e = 1) ffX2X andalso
            polyEq r24 (prodPow (lcX2X, ffX2X), pX2X));
          Expect.that ("F2^24-factorFF-eqtrace",
            #equal r24 (lcEq, one24) andalso
            List.length ffEq = 2 andalso
            List.all (fn (f, e) => PC.degree f = 1 andalso e = 1) ffEq andalso
            polyEq r24 (prodPow (lcEq, ffEq), pEqTrace))
        end

      (* factorModPrime, factorModCyclo, rootsModPrime *)
      val mpPoly = IP.fromCoeffs (Vector.fromList [z 6, z ~1, z ~4, z 1, z 2]) (* 2x^4 + x^3 - 4x^2 - x + 6 *)
      val (mpLc, mpFacs) = PC.factorModPrime (z 5, mpPoly)
      val mpProd = List.foldl (fn ((f, e), acc) => IP.mul (acc, IP.pow (f, e))) (IP.const mpLc) mpFacs
      val cycloFacs = PC.factorModCyclo (12, z 5) (* Phi_12(x) = x^4 - x^2 + 1 mod 5 splits into two deg-2 factors *)
      val cycloProd = modPoly (prodIntPolys cycloFacs, z 5)
      val phi12 = IP.fromCoeffs (Vector.fromList [z 1, z 0, z ~1, z 0, z 1])
      val rtsMod5 = PC.rootsModPrime (z 5, IP.fromCoeffs (Vector.fromList [z 4, z 0, z ~1])) (* x^2 - 4 -> 2, 3 *)
      val () = (
        Expect.that ("polyctx-factorModPrime-reconstruct",
          modPoly (mpProd, z 5) = modPoly (mpPoly, z 5));
        expectMathError ("polyctx-factorModPrime-notprime", MathError.NotPrime,
          fn () => PC.factorModPrime (z 15, mpPoly));
        Expect.eq Int.toString ("polyctx-factorModCyclo-12-5-count", 2, fn () => List.length cycloFacs);
        Expect.that ("polyctx-factorModCyclo-12-5-deg2",
          List.all (fn f => IP.degree f = 2) cycloFacs);
        Expect.that ("polyctx-factorModCyclo-12-5-prod",
          cycloProd = modPoly (phi12, z 5));
        Expect.equal (fn (a, b) => a = b, intListShow) ("polyctx-rootsModPrime-5",
          [z 2, z 3], fn () => rtsMod5)
      )

      (* 3d. Complex FFT & fftInv *)
      val prec = 128
      val v8 = Vector.tabulate (8, fn j => CB.rect (RB.fromInt (j + 1), RB.fromInt ((j mod 3) - 1)))
      val emptyRoots = Vector.fromList []
      val fvEmpty = PC.fft prec (emptyRoots, v8)
      val invEmpty = PC.fftInv prec (emptyRoots, fvEmpty)

      (* Explicit N-th roots of unity for N = 8: w_k = exp(-2*pi*i*k/8) via sqrt(1/2) *)
      val nFft = 8
      val halfSqrt2 = RB.sqrt prec (RB.fromRational prec (q (1, 2)))
      val w1Minus = CB.rect (halfSqrt2, RB.neg halfSqrt2)
      val w1Plus = CB.rect (halfSqrt2, halfSqrt2)
      fun cpow (b : CB.t, k : int) : CB.t =
        let
          fun go (m, acc) = if m <= 0 then acc else go (m - 1, CB.mul prec (acc, b))
        in
          go (k, CB.one)
        end
      val explicitRoots = Vector.tabulate (nFft, fn k => cpow (w1Minus, k))
      val fvExplicit = PC.fft prec (explicitRoots, v8)
      val invExplicit = PC.fftInv prec (explicitRoots, fvExplicit)

      (* Exact DFT reference: X_k = sum_{j=0}^{N-1} v_j * root^(j*k) *)
      fun exactDftElem (root : CB.t, k : int) : CB.t =
        List.foldl
          (fn (j, acc) =>
            let
              val w = cpow (root, (j * k) mod nFft)
            in
              CB.add prec (acc, CB.mul prec (Vector.sub (v8, j), w))
            end)
          CB.zero
          (List.tabulate (nFft, fn j => j))
    in
      Expect.eq Int.toString ("polyctx-fft-len", 8, fn () => Vector.length fvEmpty);
      List.app
        (fn k =>
          (cballEnclosesExact ("polyctx-fft-empty-vs-dft-" ^ Int.toString k, prec,
             Vector.sub (fvEmpty, k), exactDftElem (w1Plus, k));
           cballEnclosesExact ("polyctx-fft-roundtrip-empty-" ^ Int.toString k, prec,
             Vector.sub (invEmpty, k), Vector.sub (v8, k));
           cballEnclosesExact ("polyctx-fft-explicit-vs-dft-" ^ Int.toString k, prec,
             Vector.sub (fvExplicit, k), exactDftElem (w1Minus, k));
           cballEnclosesExact ("polyctx-fft-roundtrip-explicit-" ^ Int.toString k, prec,
             Vector.sub (invExplicit, k), Vector.sub (v8, k))))
        (List.tabulate (nFft, fn k => k));
      expectMathError ("polyctx-fft-nonpow2", MathError.Domain,
        fn () => PC.fft prec (emptyRoots, Vector.fromList [CB.one, CB.one, CB.one]))
    end

  val tests =
    Test.describe "math/poly/poly_part1"
      [Test.it "int-poly" testIntPoly,
       Test.it "rat-poly" testRatPoly,
       Test.it "poly-fn-and-ctx" testPolyFnAndCtx]
end

structure PolyPart1TestMain =
  Main (struct val name = "math/poly/poly_part1" val tests = PolyPart1Test.tests end)
val () = PolyPart1TestMain.main ()
