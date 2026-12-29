(* libraries: test/unit rational math/algebra math/nt math/realinf math/poly *)
(* M10 black-box acceptance tests for lib/math/poly:
   PolyFactor, SpecialPoly, and MPoly. *)

structure FactorSpecialMpolyTest =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure IP = IntPoly
  structure RP = RatPoly
  structure PF = PolyFactor
  structure SP = SpecialPoly
  structure MP = MPoly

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

  fun ipFromList (cs : int list) : IP.t =
    IP.fromCoeffs (Vector.fromList (List.map z cs))

  fun ipFromInfList (cs : IntInf.int list) : IP.t =
    IP.fromCoeffs (Vector.fromList cs)

  fun rpFromList (cs : (int * int) list) : RP.t =
    RP.fromCoeffs (Vector.fromList (List.map q cs))

  fun prodIntPolys (ps : IP.t list) : IP.t =
    List.foldl (fn (p, acc) => IP.mul (acc, p)) IP.one ps

  fun prodRatPolys (ps : RP.t list) : RP.t =
    List.foldl (fn (p, acc) => RP.mul (acc, p)) RP.one ps

  (* Compute Swinnerton-Dyer polynomial S_k for first k primes [2, 3, 5, ...] *)
  fun swinnertonDyer (primes : int list) : IP.t =
    let
      (* Element a(x) + b(x) * sqrt(p) in Z[x][sqrt(p)] *)
      fun mulQuad (p : IntInf.int) ((a1, b1), (a2, b2)) =
        (IP.add (IP.mul (a1, a2), IP.scale (p, IP.mul (b1, b2))),
         IP.add (IP.mul (a1, b2), IP.mul (a2, b1)))
      fun addQuad ((a1, b1), (a2, b2)) = (IP.add (a1, a2), IP.add (b1, b2))
      fun step (pInt : int, poly : IP.t) : IP.t =
        let
          val p = z pInt
          val cs = IP.toCoeffs poly
          val deg = Vector.length cs - 1
          val xPlusSqrt = (IP.x, IP.one)
          fun horner (i : int, acc) =
            if i < 0 then acc
            else
              let
                val c = (IP.const (Vector.sub (cs, i)), IP.zero)
              in
                horner (i - 1, addQuad (mulQuad p (acc, xPlusSqrt), c))
              end
          val (a, b) = horner (deg, (IP.zero, IP.zero))
        in
          IP.sub (IP.mul (a, a), IP.scale (p, IP.mul (b, b)))
        end
    in
      List.foldl step IP.x primes
    end

  fun evalRatPolyCBall (prec : int, p : RP.t, x : CB.t) : CB.t =
    let
      val cs = RP.toCoeffs p
      val n = Vector.length cs
      fun horner (i : int, acc : CB.t) : CB.t =
        if i < 0 then acc
        else
          let
            val ci = CB.rect (RB.fromRational prec (Vector.sub (cs, i)), RB.zero)
          in
            horner (i - 1, CB.add prec (CB.mul prec (acc, x), ci))
          end
    in
      if n = 0 then CB.zero
      else horner (n - 1, CB.zero)
    end

  fun evalRatPolyRBall (prec : int, p : RP.t, x : RB.t) : RB.t =
    let
      val cs = RP.toCoeffs p
      val n = Vector.length cs
      fun horner (i : int, acc : RB.t) : RB.t =
        if i < 0 then acc
        else
          let
            val ci = RB.fromRational prec (Vector.sub (cs, i))
          in
            horner (i - 1, RB.add prec (RB.mul prec (acc, x), ci))
          end
    in
      if n = 0 then RB.zero
      else horner (n - 1, RB.zero)
    end

  fun cpow (prec : int, b : CB.t, k : int) : CB.t =
    let
      fun go (m, acc) = if m <= 0 then acc else go (m - 1, CB.mul prec (acc, b))
    in
      go (k, CB.one)
    end

  fun listSetEq (eq : 'a * 'a -> bool) (xs : 'a list, ys : 'a list) : bool =
    List.length xs = List.length ys andalso
    List.all (fn x => List.exists (fn y => eq (x, y)) ys) xs andalso
    List.all (fn y => List.exists (fn x => eq (x, y)) xs) ys

  fun testPolyFactorPart1 () =
    let
      (* Zero and constant edge cases *)
      val () = (
        expectMathError ("pf-factorInt-zero", MathError.Domain,
          fn () => PF.factorIntPoly IP.zero);
        expectMathError ("pf-factorRat-zero", MathError.Domain,
          fn () => PF.factorRatPoly RP.zero);
        Expect.that ("pf-factorInt-const1",
          PF.factorIntPoly (IP.const (z 1)) = (z 1, []));
        Expect.that ("pf-factorInt-const-neg12",
          let
            val (c, fs) = PF.factorIntPoly (IP.const (z ~12))
          in
            fs = [] andalso c = z ~12
          end);
        Expect.that ("pf-factorRat-const",
          PF.factorRatPoly (RP.const (q (~7, 5))) = (q (~7, 5), []));
        Expect.that ("pf-isIrredInt-zero-false", not (PF.isIrreducibleInt IP.zero));
        Expect.that ("pf-isIrredInt-const-false", not (PF.isIrreducibleInt (IP.const (z 5))));
        Expect.that ("pf-isIrredRat-zero-false", not (PF.isIrreducibleRat RP.zero));
        Expect.that ("pf-isIrredRat-const-false", not (PF.isIrreducibleRat (RP.const (q (2, 3)))))
      )

      (* Non-monic and repeated/power factors over Z[x] *)
      fun verifyIntFactorization (label : string, p : IP.t, expectedMults : int list) : unit =
        let
          val (cont, facs) = PF.factorIntPoly p
          val prod = List.foldl (fn ((f, e), acc) => IP.mul (acc, IP.pow (f, e))) (IP.const cont) facs
          val mults = List.map #2 facs
        in
          Expect.that (label ^ "-reconstruct", prod = p);
          Expect.that (label ^ "-pos-content-or-unit", cont <> z 0);
          Expect.that (label ^ "-each-irred-prim-poslead",
            List.all (fn (f, e) =>
              e >= 1 andalso
              IP.content f = z 1 andalso
              IntInf.> (IP.lead f, z 0) andalso
              PF.isIrreducibleInt f) facs);
          Expect.that (label ^ "-mults-match",
            listSetEq (op =) (mults, expectedMults) andalso
            List.length facs = List.length expectedMults)
        end

      val fNonMonic1 = ipFromList [~3, 2]       (* 2x - 3 *)
      val fNonMonic2 = ipFromList [1, 0, 3]     (* 3x^2 + 1 *)
      val fNonMonic3 = ipFromList [7, ~2, 0, 5] (* 5x^3 - 2x + 7 *)
      val pNonMonicRep =
        IP.scale (z ~6,
          IP.mul (IP.pow (fNonMonic1, 3),
                  IP.mul (IP.pow (fNonMonic2, 2), fNonMonic3)))

      (* Swinnerton-Dyer S_3 (deg 8), S_4 (deg 16), S_5 (deg 32) *)
      val sd3 = swinnertonDyer [2, 3, 5]
      val sd4 = swinnertonDyer [2, 3, 5, 7]
      val sd5 = swinnertonDyer [2, 3, 5, 7, 11]

      (* Degree 22 product of 6 distinct irreducible factors (van Hoeij LLL recombination) *)
      val g1 = ipFromList [1, 1, 1]              (* deg 2 *)
      val g2 = ipFromList [~2, 0, 0, 1]          (* deg 3: x^3 - 2 *)
      val g3 = ipFromList [1, 0, 0, 0, 1]        (* deg 4: x^4 + 1 *)
      val g4 = ipFromList [1, 1, 0, 0, 1]        (* deg 4: x^4 + x + 1 *)
      val g5 = ipFromList [~1, ~1, 0, 0, 1]      (* deg 4: x^4 - x - 1 *)
      val g6 = ipFromList [1, 2, 0, 0, 0, 3]     (* deg 5: 3x^5 + 2x + 1 *)
      val pDeg22 = IP.scale (z 12, prodIntPolys [g1, g2, g3, g4, g5, g6])

      (* Gate 2 regression: lc == 1 mod 7,11,13,17 factoring into 3 irreducible quadratics *)
      val pRegLc1Mod =
        ipFromInfList [zs "~1338120", zs "2964375", zs "19010181",
                       zs "~30894765", zs "24313241", zs "~5182330", zs "17018"]

      (* Regression: asymmetric degree split (deg 2 * deg 8, mod 5 splits as [x+1, x-1, x^8+2],
         testing complement reconstruction when subset degree > d/2 in zassenhausRecombine) *)
      val pAsym2 = ipFromList [~11, 0, 6]
      val pAsym8 = ipFromList [~63, 205, ~85, 175, 100, 0, 0, 0, 1]
      val pAsym = IP.mul (pAsym2, pAsym8)

      (* factorRatPoly & isIrreducibleRat *)
      val rq =
        RP.scale (q (5, 7),
          prodRatPolys [
            RP.pow (rpFromList [(~1, 2), (1, 1)], 2),
            rpFromList [(3, 5), (0, 1), (1, 1)],
            rpFromList [(1, 11), (~2, 7), (0, 1), (1, 1)]
          ])
      val (rqLc, rqFacs) = PF.factorRatPoly rq
      val rqRecon =
        List.foldl (fn ((f, e), acc) => RP.mul (acc, RP.pow (f, e))) (RP.const rqLc) rqFacs
    in
      verifyIntFactorization ("pf-nonmonic-rep", pNonMonicRep, [3, 2, 1]);
      Expect.that ("pf-nonmonic-not-irred", not (PF.isIrreducibleInt pNonMonicRep));
      Expect.that ("pf-sd3-coeff-check",
        sd3 = ipFromList [576, 0, ~960, 0, 352, 0, ~40, 0, 1]);
      Expect.that ("pf-sd3-irred", PF.isIrreducibleInt sd3);
      verifyIntFactorization ("pf-sd3-factor", sd3, [1]);
      Expect.eq Int.toString ("pf-sd4-deg", 16, fn () => IP.degree sd4);
      Expect.that ("pf-sd4-irred", PF.isIrreducibleInt sd4);
      verifyIntFactorization ("pf-sd4-factor", sd4, [1]);
      Expect.eq Int.toString ("pf-sd5-deg", 32, fn () => IP.degree sd5);
      Expect.that ("pf-sd5-irred", PF.isIrreducibleInt sd5);
      verifyIntFactorization ("pf-sd5-factor", sd5, [1]);
      verifyIntFactorization ("pf-deg22-6facs", pDeg22, [1, 1, 1, 1, 1, 1]);
      verifyIntFactorization ("pf-reg-lc1mod", pRegLc1Mod, [1, 1, 1]);
      Expect.that ("pf-reg-lc1mod-3-quads",
        let
          val (_, fs) = PF.factorIntPoly pRegLc1Mod
        in
          List.length fs = 3 andalso
          List.all (fn (f, e) => IP.degree f = 2 andalso e = 1) fs
        end);
      verifyIntFactorization ("pf-reg-asym-complement", pAsym, [1, 1]);

      Expect.eq R.toString ("pf-rat-lead", RP.lead rq, fn () => rqLc);
      Expect.that ("pf-rat-reconstruct", rqRecon = rq);
      Expect.that ("pf-rat-each-monic-irred",
        List.all (fn (f, e) =>
          e >= 1 andalso RP.lead f = R.one andalso PF.isIrreducibleRat f) rqFacs);
      Expect.eq Int.toString ("pf-rat-fac-count", 3, fn () => List.length rqFacs);
      Expect.that ("pf-rat-irred-true", PF.isIrreducibleRat (rpFromList [(3, 5), (0, 1), (1, 1)]));
      Expect.that ("pf-rat-irred-false", not (PF.isIrreducibleRat rq))
    end

  fun testPolyFactorRoots () =
    let
      (* rootsBound, sturmCount, rootsReal *)
        val prec = 128
        val pRoots =
          prodRatPolys [
            rpFromList [(~1, 1), (1, 1)],
            RP.pow (rpFromList [(~2, 1), (1, 1)], 2),
            RP.pow (rpFromList [(~3, 1), (1, 1)], 3),
            rpFromList [(1, 1), (0, 1), (1, 1)]
          ]
        val pBounds =
          prodRatPolys [
            rpFromList [(~5, 1), (1, 1)],
            rpFromList [(3, 1), (1, 1)],
            rpFromList [(16, 1), (0, 1), (1, 1)]
          ]
        val triTrue = RB.lt (RB.zero, RB.one)
        val bnd = PF.rootsBound prec pBounds
        val pNoReal = rpFromList [(5, 1), (0, 1), (2, 1), (0, 1), (1, 1)]

        (* Mignotte polynomial: x^8 - (10x - 1)^2 = x^8 - 100x^2 + 20x - 1 *)
        val pMig = rpFromList [(~1, 1), (20, 1), (~100, 1), (0, 1), (0, 1), (0, 1), (0, 1), (0, 1), (1, 1)]
        val rtsMig = PF.rootsReal prec (pMig, NONE)
        val rtsClosed = PF.rootsReal prec (pRoots, SOME (q (1, 1), q (3, 1)))
        val rtsAll = PF.rootsReal prec (pRoots, NONE)
      in
        expectMathError ("pf-rootsBound-zero", MathError.Domain, fn () => PF.rootsBound prec RP.zero);
        Expect.that ("pf-rootsBound-finite", RB.isFinite bnd);
        Expect.that ("pf-rootsBound-ge-5", RB.lt (bnd, RB.fromInt 5) <> triTrue);

        expectMathError ("pf-sturmCount-zero", MathError.Domain, fn () => PF.sturmCount (RP.zero, NONE));
        Expect.eq Int.toString ("pf-sturm-all", 3, fn () => PF.sturmCount (pRoots, NONE));
        Expect.eq Int.toString ("pf-sturm-noreal", 0, fn () => PF.sturmCount (pNoReal, NONE));
        Expect.eq Int.toString ("pf-sturm-halfopen-1-3", 2,
          fn () => PF.sturmCount (pRoots, SOME (q (1, 1), q (3, 1))));
        Expect.eq Int.toString ("pf-sturm-halfopen-1-2", 1,
          fn () => PF.sturmCount (pRoots, SOME (q (1, 1), q (2, 1))));
        Expect.eq Int.toString ("pf-sturm-halfopen-2-3", 1,
          fn () => PF.sturmCount (pRoots, SOME (q (2, 1), q (3, 1))));
        Expect.eq Int.toString ("pf-sturm-halfopen-1-1", 0,
          fn () => PF.sturmCount (pRoots, SOME (q (1, 1), q (1, 1))));
        Expect.eq Int.toString ("pf-sturm-wide", 3,
          fn () => PF.sturmCount (pRoots, SOME (q (~1000000, 1), q (1000000, 1))));

        expectMathError ("pf-rootsReal-zero", MathError.Domain, fn () => PF.rootsReal prec (RP.zero, NONE));
        Expect.eq Int.toString ("pf-rootsReal-all-count", 3, fn () => List.length rtsAll);
        Expect.eq Int.toString ("pf-rootsReal-closed-1-3-count", 3, fn () => List.length rtsClosed);
        Expect.that ("pf-rootsReal-closed-1-3-values",
          case rtsClosed of
            [(r1, m1), (r2, m2), (r3, m3)] =>
              m1 = 1 andalso m2 = 2 andalso m3 = 3 andalso
              RB.overlaps (r1, RB.fromInt 1) andalso
              RB.overlaps (r2, RB.fromInt 2) andalso
              RB.overlaps (r3, RB.fromInt 3)
          | _ => false);
        Expect.eq Int.toString ("pf-rootsReal-mignotte-count", 4, fn () => List.length rtsMig);
        Expect.that ("pf-rootsReal-mignotte-eval0",
          List.all (fn (r, m) =>
            m = 1 andalso RB.isFinite r andalso
            RB.overlaps (evalRatPolyRBall (prec, pMig, r), RB.zero)) rtsMig);
        Expect.that ("pf-rootsReal-mignotte-ascending-disjoint",
          let
            fun check [] = true
              | check [_] = true
              | check ((a, _) :: (rest as (b, _) :: _)) =
                  RB.lt (a, b) = triTrue andalso check rest
          in
            check rtsMig
          end)
    end

  fun testPolyFactorComplexAndApprox () =
    let
      (* rootsComplex & rootsComplexBall *)
        val prec = 128
        (* Wilkinson W_8 = prod_{k=1..8} (x - k) *)
        val wilk8 =
          prodRatPolys (List.tabulate (8, fn k => rpFromList [(~(k + 1), 1), (1, 1)]))
        val wRoots = PF.rootsComplex prec wilk8

        (* Repeated + complex conjugate pairs:
           2 * (x - 2)^3 * (x^2 + 1)^2 * (x^2 - 2x + 5) *)
        val pMix =
          RP.scale (q (2, 1),
            prodRatPolys [
              RP.pow (rpFromList [(~2, 1), (1, 1)], 3),
              RP.pow (rpFromList [(1, 1), (0, 1), (1, 1)], 2),
              rpFromList [(5, 1), (~2, 1), (1, 1)]
            ])
        val mixRoots = PF.rootsComplex prec pMix
        val expectedMix =
          [(CB.rect (RB.fromInt 2, RB.zero), 3),
           (CB.rect (RB.zero, RB.one), 2),
           (CB.rect (RB.zero, RB.neg RB.one), 2),
           (CB.rect (RB.fromInt 1, RB.fromInt 2), 1),
           (CB.rect (RB.fromInt 1, RB.fromInt ~2), 1)]

        (* Reconstruct normalized monic polynomial from complex root balls *)
        fun ballPolyMul (pVec : CB.t vector, r : CB.t) : CB.t vector =
          let
            val n = Vector.length pVec
          in
            Vector.tabulate (n + 1, fn i =>
              let
                val hi = if i = 0 then CB.zero else Vector.sub (pVec, i - 1)
                val lo = if i = n then CB.zero else CB.mul prec (CB.neg r, Vector.sub (pVec, i))
              in
                CB.add prec (hi, lo)
              end)
          end
        val reconMix =
          List.foldl
            (fn ((r, m), acc) =>
              let
                fun rep (0, v) = v
                  | rep (k, v) = rep (k - 1, ballPolyMul (v, r))
              in
                rep (m, acc)
              end)
            (Vector.fromList [CB.one])
            mixRoots
        val pMixMonic = RP.toCoeffs (RP.makeMonic pMix)

        (* rootsComplexBall with complex-valued coefficients:
           (z - (1+2i)) * (z - (-3+i)) * (z - (0.5 - 1.5i)) *)
        val cr1 = CB.rect (RB.fromInt 1, RB.fromInt 2)
        val cr2 = CB.rect (RB.fromInt ~3, RB.one)
        val cr3 = CB.rect (RB.fromRational prec (q (1, 2)), RB.fromRational prec (q (~3, 2)))
        val cVec0 = Vector.fromList [CB.one]
        val cVec = List.foldl (fn (r, acc) => ballPolyMul (acc, r)) cVec0 [cr1, cr2, cr3]
        val cbRoots = PF.rootsComplexBall prec cVec
        (* Gate 2 regression: (z - 1)^3 = z^3 - 3z^2 + 3z - 1 *)
        val cbTriRootVec =
          Vector.fromList [CB.rect (RB.fromInt ~1, RB.zero),
                           CB.rect (RB.fromInt 3, RB.zero),
                           CB.rect (RB.fromInt ~3, RB.zero),
                           CB.one]
        val cbTriRoots = PF.rootsComplexBall prec cbTriRootVec
        (* Regression: huge-scale polynomial x^6 - 10^60 (Fujiwara initial radius + reciprocal Newton step)
           and exact zero-root stripping on x^2 * (x^2 + 1) *)
        val c10_60 = IntInf.pow (z 10, 60)
        val c10_10 = IntInf.pow (z 10, 10)
        val pHugeScale = RP.sub (RP.pow (RP.x, 6), RP.const (R.fromIntInf c10_60))
        val hugeRoots = PF.rootsComplex prec pHugeScale
        val pWithZero = RP.mul (RP.pow (RP.x, 2), rpFromList [(1, 1), (0, 1), (1, 1)])
        val zeroRoots = PF.rootsComplex prec pWithZero
      in
        expectMathError ("pf-rootsComplex-zero", MathError.Domain, fn () => PF.rootsComplex prec RP.zero);
        Expect.eq Int.toString ("pf-wilk8-count", 8, fn () => List.length wRoots);
        Expect.that ("pf-wilk8-all-match",
          List.all (fn k =>
            List.exists (fn (r, m) => m = 1 andalso CB.overlaps (r, CB.rect (RB.fromInt k, RB.zero))) wRoots)
            [1, 2, 3, 4, 5, 6, 7, 8]);
        Expect.eq Int.toString ("pf-mix-deg-sum", 9,
          fn () => List.foldl (fn ((_, m), s) => s + m) 0 mixRoots);
        Expect.that ("pf-mix-enclosures-match",
          List.all (fn (expR, expM) =>
            List.exists (fn (r, m) => m = expM andalso CB.overlaps (r, expR)) mixRoots)
            expectedMix);
        Expect.eq Int.toString ("pf-mix-recon-len", Vector.length pMixMonic,
          fn () => Vector.length reconMix);
        Expect.that ("pf-mix-recon-overlaps",
          List.all (fn i =>
            CB.overlaps (Vector.sub (reconMix, i),
                         CB.rect (RB.fromRational prec (Vector.sub (pMixMonic, i)), RB.zero)))
            (List.tabulate (Vector.length pMixMonic, fn i => i)));
        Expect.eq Int.toString ("pf-rootsComplexBall-count", 3, fn () => List.length cbRoots);
        Expect.that ("pf-rootsComplexBall-match",
          List.all (fn expR =>
            List.exists (fn r => CB.overlaps (r, expR)) cbRoots) [cr1, cr2, cr3]);
        Expect.eq Int.toString ("pf-rootsComplexBall-reg-tri-count", 3,
          fn () => List.length cbTriRoots);
        Expect.that ("pf-rootsComplexBall-reg-tri-finite-overlaps1",
          List.all (fn r =>
            CB.isFinite r andalso
            RB.isFinite (CB.re r) andalso RB.isFinite (CB.im r) andalso
            CB.overlaps (r, CB.one)) cbTriRoots);
        Expect.eq Int.toString ("pf-rootsComplex-hugescale-count", 6, fn () => List.length hugeRoots);
        Expect.that ("pf-rootsComplex-hugescale-enclosures",
          List.all (fn (r, m) =>
            m = 1 andalso CB.isFinite r andalso
            RB.overlaps (CB.abs prec r, RB.fromIntInf c10_10) andalso
            CB.overlaps (CB.sub prec (CB.powInt prec (r, z 6), CB.fromIntInf c10_60), CB.zero)) hugeRoots);
        Expect.eq Int.toString ("pf-rootsComplex-zero-strip-count", 3, fn () => List.length zeroRoots);
        Expect.that ("pf-rootsComplex-zero-strip-mults",
          List.exists (fn (r, m) => m = 2 andalso CB.overlaps (r, CB.zero)) zeroRoots andalso
          List.exists (fn (r, m) => m = 1 andalso CB.overlaps (r, CB.rect (RB.zero, RB.one))) zeroRoots andalso
          List.exists (fn (r, m) => m = 1 andalso CB.overlaps (r, CB.rect (RB.zero, RB.neg RB.one))) zeroRoots);

      (* Continued fractions and bestAppr / bestApprPade *)
      let
        val cf355 = ArithFn.contFracRat (q (355, 113))
        val convsAll = ArithFn.contFracPnqn (cf355, true)
        val convLast = ArithFn.contFracPnqn (cf355, false)
        val piBall = RB.fromRational 256 (R.make (zs "314159265358979323846", zs "100000000000000000000"))
        val cfPi = BallAnalysis.contFracBall (piBall, 6)

        (* exp(x) = sum_{k=0}^6 x^k / k! *)
        fun fact (k : int) : IntInf.int =
          if k <= 1 then z 1 else IntInf.* (z k, fact (k - 1))
        val expSeries = Vector.tabulate (7, fn k => R.make (z 1, fact k))
        val (padeP, padeQ) = RatFunc.bestApprPade {series = expSeries, numDeg = 3, denDeg = 3}
        val expPoly = RP.fromCoeffs expSeries
        val padeDiff = RP.sub (padeP, RP.mul (padeQ, expPoly))
      in
        Expect.that ("pf-contFracRat-355-113", cf355 = [z 3, z 7, z 16]);
        Expect.that ("pf-contFracRat-0", ArithFn.contFracRat R.zero = [z 0]);
        Expect.that ("pf-contFracPnqn-all",
          convsAll = [(z 3, z 1), (z 22, z 7), (z 355, z 113)]);
        Expect.that ("pf-contFracPnqn-last",
          convLast = [(z 355, z 113)]);
        Expect.that ("pf-contFracBall-pi",
          cfPi = [z 3, z 7, z 15, z 1, z 292, z 1]);
        Expect.eq R.toString ("pf-bestAppr-pi-10", q (22, 7),
          fn () => BallAnalysis.bestAppr (piBall, z 10));
        Expect.eq R.toString ("pf-bestAppr-pi-200", q (355, 113),
          fn () => BallAnalysis.bestAppr (piBall, z 200));
        Expect.eq R.toString ("pf-bestAppr-pi-1", q (3, 1),
          fn () => BallAnalysis.bestAppr (piBall, z 1));
        expectMathError ("pf-bestAppr-domain", MathError.Domain,
          fn () => BallAnalysis.bestAppr (piBall, z 0));
        Expect.that ("pf-pade-exp-degs",
          RP.degree padeP <= 3 andalso RP.degree padeQ <= 3 andalso
          not (R.isZero (RP.coeff (padeQ, 0))));
        Expect.that ("pf-pade-exp-order7",
          List.all (fn k => R.isZero (RP.coeff (padeDiff, k))) [0, 1, 2, 3, 4, 5, 6]);
        expectMathError ("pf-pade-negdeg", MathError.Domain,
          fn () => RatFunc.bestApprPade {series = expSeries, numDeg = ~1, denDeg = 2});
        expectMathError ("pf-pade-short", MathError.Precision,
          fn () => RatFunc.bestApprPade {series = Vector.fromList [R.one, R.one], numDeg = 2, denDeg = 2});
        expectMathError ("pf-pade-reg-singular", MathError.Singular,
          fn () => RatFunc.bestApprPade {series = Vector.fromList [R.zero, R.zero, R.one], numDeg = 1, denDeg = 1});
        (* log(1+x) = x - x^2/2 + x^3/3 - x^4/4 + x^5/5 - x^6/6 *)
        let
          val logSeries = Vector.fromList [q (0, 1), q (1, 1), q (~1, 2), q (1, 3), q (~1, 4), q (1, 5), q (~1, 6)]
          val (lp, lq) = RatFunc.bestApprPade {series = logSeries, numDeg = 2, denDeg = 2}
          val logDiff = RP.sub (lp, RP.mul (lq, RP.fromCoeffs logSeries))
        in
          Expect.that ("pf-pade-log-degs",
            RP.degree lp <= 2 andalso RP.degree lq <= 2 andalso
            not (R.isZero (RP.coeff (lq, 0))));
          Expect.that ("pf-pade-log-order5",
            List.all (fn k => R.isZero (RP.coeff (logDiff, k))) [0, 1, 2, 3, 4])
        end
      end
    end

  (* ---- 2. SpecialPoly ---- *)
  fun testSpecialCyclo () =
    let
      (* Cyclotomic polynomials Phi_1 .. Phi_15 and Phi_105 *)
      val phi1 = SP.cyclo 1
      val phi2 = SP.cyclo 2
      val phi6 = SP.cyclo 6
      val phi12 = SP.cyclo 12
      val phi105 = SP.cyclo 105
      val x15Minus1 = IP.sub (IP.pow (IP.x, 15), IP.one)
      val prodDiv15 = prodIntPolys [SP.cyclo 1, SP.cyclo 3, SP.cyclo 5, SP.cyclo 15]

      (* Salem & Pisot non-cyclotomic polynomials *)
      val pisotPlastic = ipFromList [~1, ~1, 0, 1] (* x^3 - x - 1 *)
      val salemLehmer = ipFromList [1, 1, 0, ~1, ~1, ~1, ~1, ~1, 0, 1, 1]
      val cycloTestProd = IP.scale (z 1, prodIntPolys [phi1, IP.pow (phi2, 2), phi6])
      val mixedWithCyclo = IP.scale (z 6, IP.mul (cycloTestProd, ipFromList [2, 0, 1]))
      val cfList = SP.cycloFactors mixedWithCyclo
    in
      expectMathError ("sp-cyclo-0", MathError.Domain, fn () => SP.cyclo 0);
      Expect.that ("sp-phi1", phi1 = ipFromList [~1, 1]);
      Expect.that ("sp-phi2", phi2 = ipFromList [1, 1]);
      Expect.that ("sp-phi6", phi6 = ipFromList [1, ~1, 1]);
      Expect.that ("sp-phi12", phi12 = ipFromList [1, 0, ~1, 0, 1]);
      Expect.that ("sp-prod-div-x15-1", prodDiv15 = x15Minus1);
      Expect.that ("sp-phi1..15-irred",
        List.all (fn n => PF.isIrreducibleInt (SP.cyclo n)) (List.tabulate (15, fn i => i + 1)));
      Expect.eq Int.toString ("sp-phi105-deg", 48, fn () => IP.degree phi105);
      Expect.eq IntInf.toString ("sp-phi105-coeff7-minus2", z ~2, fn () => IP.coeff (phi105, 7));
      Expect.eq IntInf.toString ("sp-phi105-coeff41-minus2", z ~2, fn () => IP.coeff (phi105, 41));
      Expect.that ("sp-phi105-irred", PF.isIrreducibleInt phi105);

      Expect.that ("sp-isCyclo-12", SP.isCyclo phi12 = SOME 12);
      Expect.that ("sp-isCyclo-105", SP.isCyclo phi105 = SOME 105);
      Expect.that ("sp-isCyclo-none-pisot", SP.isCyclo pisotPlastic = NONE);
      Expect.that ("sp-isCyclo-none-prod", SP.isCyclo (IP.mul (phi1, phi2)) = NONE);
      Expect.that ("sp-isCycloProd-true", SP.isCycloProd cycloTestProd);
      Expect.that ("sp-isCycloProd-one-false", not (SP.isCycloProd IP.one));
      Expect.that ("sp-isCycloProd-nonmonic-false",
        not (SP.isCycloProd (IP.scale (z 2, phi6))));
      Expect.that ("sp-isCycloProd-pisot-false", not (SP.isCycloProd pisotPlastic));
      Expect.that ("sp-isCycloProd-salem-false", not (SP.isCycloProd salemLehmer));
      Expect.that ("sp-cycloFactors-exact",
        listSetEq (op =) (cfList, [phi1, phi2, phi6]));
      expectMathError ("sp-cycloFactors-zero", MathError.Domain,
        fn () => SP.cycloFactors IP.zero)
    end

  fun testSpecialSubcyclo () =
    let
      (* Subcyclotomic polynomials *)
        val sc8_2 = SP.subcyclo (z 8, 2)
        val sc15_2 = SP.subcyclo (z 15, 2)
        val sc7_3 = SP.subcyclo (z 7, 3)
        val sc11_5 = SP.subcyclo (z 11, 5)
        val sc13_4 = SP.subcyclo (z 13, 4)
        val sc13_6 = SP.subcyclo (z 13, 6)
        val sc19_6 = SP.subcyclo (z 19, 6)
        val scf7_3 = SP.subcycloFast (z 7, 3)
        val scf11_5 = SP.subcycloFast (z 11, 5)
        val scf13_4 = SP.subcycloFast (z 13, 4)
        val scf13_6 = SP.subcycloFast (z 13, 6)
        val scf19_6 = SP.subcycloFast (z 19, 6)
        val scf31_5 = SP.subcycloFast (z 31, 5)
        (* Gate 2 regression: large-prime BSGS & Stickelberger subcycloFast *)
        val scf25031_5 = SP.subcycloFast (z 25031, 5)
        val scf25033_6 = SP.subcycloFast (z 25033, 6)
        val scf25057_9 = SP.subcycloFast (z 25057, 9)
        (* Regression: Minkowski LLL all-row norm-p scan + sign normalization (l=17, 19)
           and non-principal prime fallback (l=23, h(Q(zeta_23)) = 3) *)
        val scf25603_17 = SP.subcycloFast (z 25603, 17)
        val scf25537_19 = SP.subcycloFast (z 25537, 19)
        val scf25117_23 = SP.subcycloFast (z 25117, 23)
        fun modPolyP (f : IP.t, m : IntInf.int) : IP.t =
          let val cs = IP.toCoeffs f in
            IP.fromCoeffs (Vector.tabulate (Vector.length cs, fn i => IntInf.mod (Vector.sub (cs, i), m)))
          end
        fun powModP (base : IP.t, e : int, m : IntInf.int) : IP.t =
          let
            fun go (b, k, acc) =
              if k = 0 then acc
              else
                let val acc' = if k mod 2 = 1 then modPolyP (IP.mul (acc, b), m) else acc in
                  if k = 1 then acc' else go (modPolyP (IP.mul (b, b), m), k div 2, acc')
                end
          in
            go (modPolyP (base, m), e, IP.one)
          end
        fun checkGaussPeriodModP (label : string, p : IntInf.int, d : int, poly : IP.t) : unit =
          let
            val m = IntInf.quot (IntInf.- (p, z 1), z d)
            val lin = IP.fromCoeffs (Vector.fromList [IntInf.~ m, z 1])
            val expectedModP = powModP (lin, d, p)
          in
            Expect.that (label,
              IP.degree poly = d andalso
              IP.lead poly = z 1 andalso
              IP.coeff (poly, d - 1) = z 1 andalso
              modPolyP (poly, p) = expectedModP)
          end
      in
        expectMathError ("sp-subcyclo-domain", MathError.Domain, fn () => SP.subcyclo (z 0, 2));
        expectMathError ("sp-subcycloFast-notprime", MathError.NotPrime, fn () => SP.subcycloFast (z 15, 2));
        expectMathError ("sp-subcycloFast-nondiv", MathError.Domain, fn () => SP.subcycloFast (z 7, 4));
        Expect.eq Int.toString ("sp-subcyclo-8-2-count", 3, fn () => List.length sc8_2);
        Expect.eq Int.toString ("sp-subcyclo-15-2-count", 3, fn () => List.length sc15_2);
        Expect.that ("sp-subcyclo-15-2-irred-deg2",
          List.all (fn p => IP.degree p = 2 andalso PF.isIrreducibleInt p) sc15_2);
        Expect.eq Int.toString ("sp-subcyclo-7-3-count", 1, fn () => List.length sc7_3);
        Expect.eq IntInf.toString ("sp-subcycloFast-7-3-disc", z 49, fn () => IP.disc scf7_3);
        Expect.that ("sp-subcyclo-vs-fast-7-3", sc7_3 = [scf7_3]);
        Expect.that ("sp-subcyclo-vs-fast-11-5", sc11_5 = [scf11_5]);
        Expect.that ("sp-subcyclo-vs-fast-13-4", sc13_4 = [scf13_4]);
        Expect.that ("sp-subcyclo-vs-fast-13-6", sc13_6 = [scf13_6]);
        Expect.that ("sp-subcyclo-vs-fast-19-6", sc19_6 = [scf19_6]);
        Expect.that ("sp-subcycloFast-31-5-deg-irred",
          IP.degree scf31_5 = 5 andalso PF.isIrreducibleInt scf31_5);
        Expect.that ("sp-subcycloFast-reg-25031-5",
          IP.degree scf25031_5 = 5 andalso IP.lead scf25031_5 = z 1 andalso PF.isIrreducibleInt scf25031_5);
        Expect.that ("sp-subcycloFast-reg-25033-6",
          IP.degree scf25033_6 = 6 andalso IP.lead scf25033_6 = z 1 andalso PF.isIrreducibleInt scf25033_6);
        Expect.that ("sp-subcycloFast-reg-25057-9",
          IP.degree scf25057_9 = 9 andalso IP.lead scf25057_9 = z 1 andalso PF.isIrreducibleInt scf25057_9);
        checkGaussPeriodModP ("sp-subcycloFast-reg-25031-5-gp", z 25031, 5, scf25031_5);
        checkGaussPeriodModP ("sp-subcycloFast-reg-25057-9-gp", z 25057, 9, scf25057_9);
        checkGaussPeriodModP ("sp-subcycloFast-reg-25603-17-gp", z 25603, 17, scf25603_17);
        checkGaussPeriodModP ("sp-subcycloFast-reg-25537-19-gp", z 25537, 19, scf25537_19);
        checkGaussPeriodModP ("sp-subcycloFast-reg-25117-23-gp", z 25117, 23, scf25117_23)
    end

  fun testSpecialOrtho () =
    let
      (* Orthogonal & combinatorial polynomials *)
        val x2 = IP.scale (z 2, IP.x)
        val t0 = SP.chebyshev (0, 1)
        val t1 = SP.chebyshev (1, 1)
        val t2 = SP.chebyshev (2, 1)
        val t3 = SP.chebyshev (3, 1)
        val t4 = SP.chebyshev (4, 1)
        val u0 = SP.chebyshev (0, 2)
        val u1 = SP.chebyshev (1, 2)
        val u2 = SP.chebyshev (2, 2)
        val u3 = SP.chebyshev (3, 2)

        val l0 = SP.legendre 0
        val l1 = SP.legendre 1
        val l2 = SP.legendre 2
        val l3 = SP.legendre 3
        val l4 = SP.legendre 4

        val h0 = SP.hermite 0
        val h1 = SP.hermite 1
        val h2 = SP.hermite 2
        val h3 = SP.hermite 3
        val h4 = SP.hermite 4

        val lag0 = SP.laguerre (0, NONE)
        val lag1 = SP.laguerre (1, NONE)
        val lag2 = SP.laguerre (2, NONE)
        val lag3 = SP.laguerre (3, NONE)
        val lag2a = SP.laguerre (2, SOME (q (1, 2)))
        val lag3a = SP.laguerre (3, SOME (q (1, 2)))
        val lag2ap1 = SP.laguerre (2, SOME (q (3, 2)))

        val b0 = SP.bernPol 0
        val b1 = SP.bernPol 1
        val b2 = SP.bernPol 2
        val b3 = SP.bernPol 3
        val b4 = SP.bernPol 4

        val e0 = SP.eulerPol 0
        val e1 = SP.eulerPol 1
        val e2 = SP.eulerPol 2
        val e3 = SP.eulerPol 3

        val eu0 = SP.eulerianPol 0
        val eu1 = SP.eulerianPol 1
        val eu2 = SP.eulerianPol 2
        val eu3 = SP.eulerianPol 3
        val eu4 = SP.eulerianPol 4

        val zag21 = SP.zagier (2, 1)
        val zag31 = SP.zagier (3, 1)
        val zag42 = SP.zagier (4, 2)
      in
        expectMathError ("sp-cheb-neg", MathError.Domain, fn () => SP.chebyshev (~1, 1));
        expectMathError ("sp-cheb-kind3", MathError.Domain, fn () => SP.chebyshev (2, 3));
        Expect.that ("sp-cheb-T0..4",
          t0 = IP.one andalso t1 = IP.x andalso
          t2 = ipFromList [~1, 0, 2] andalso
          t3 = ipFromList [0, ~3, 0, 4] andalso
          t4 = ipFromList [1, 0, ~8, 0, 8]);
        Expect.that ("sp-cheb-T-comp",
          IP.subst (t3, t4) = SP.chebyshev (12, 1));
        Expect.that ("sp-cheb-U0..3",
          u0 = IP.one andalso u1 = x2 andalso
          u2 = ipFromList [~1, 0, 4] andalso
          u3 = ipFromList [0, ~4, 0, 8]);
        Expect.that ("sp-cheb-deriv",
          IP.deriv t4 = IP.scale (z 4, u3));

        expectMathError ("sp-leg-neg", MathError.Domain, fn () => SP.legendre ~1);
        Expect.that ("sp-leg-0..4",
          l0 = RP.one andalso l1 = RP.x andalso
          l2 = rpFromList [(~1, 2), (0, 1), (3, 2)] andalso
          l3 = rpFromList [(0, 1), (~3, 2), (0, 1), (5, 2)] andalso
          l4 = rpFromList [(3, 8), (0, 1), (~30, 8), (0, 1), (35, 8)]);
        Expect.eq R.toString ("sp-leg-5-at-1", R.one, fn () => RP.eval (SP.legendre 5, R.one));

        expectMathError ("sp-herm-neg", MathError.Domain, fn () => SP.hermite ~1);
        Expect.that ("sp-herm-0..4",
          h0 = IP.one andalso h1 = x2 andalso
          h2 = ipFromList [~2, 0, 4] andalso
          h3 = ipFromList [0, ~12, 0, 8] andalso
          h4 = ipFromList [12, 0, ~48, 0, 16]);
        Expect.that ("sp-herm-deriv",
          IP.deriv h4 = IP.scale (z 8, h3));

        expectMathError ("sp-lag-neg", MathError.Domain, fn () => SP.laguerre (~1, NONE));
        Expect.that ("sp-lag-0..3",
          lag0 = RP.one andalso lag1 = rpFromList [(1, 1), (~1, 1)] andalso
          lag2 = rpFromList [(1, 1), (~2, 1), (1, 2)] andalso
          lag3 = rpFromList [(1, 1), (~3, 1), (3, 2), (~1, 6)]);
        Expect.that ("sp-lag-alpha-deriv",
          RP.deriv lag3a = RP.neg lag2ap1 andalso RP.degree lag2a = 2);

        expectMathError ("sp-bern-neg", MathError.Domain, fn () => SP.bernPol ~1);
        Expect.that ("sp-bern-0..4",
          b0 = RP.one andalso b1 = rpFromList [(~1, 2), (1, 1)] andalso
          b2 = rpFromList [(1, 6), (~1, 1), (1, 1)] andalso
          b3 = rpFromList [(0, 1), (1, 2), (~3, 2), (1, 1)] andalso
          b4 = rpFromList [(~1, 30), (0, 1), (1, 1), (~2, 1), (1, 1)]);
        Expect.that ("sp-bern-diff",
          RP.sub (RP.subst (b4, RP.add (RP.x, RP.one)), b4) =
          RP.scale (q (4, 1), RP.pow (RP.x, 3)));

        expectMathError ("sp-euler-neg", MathError.Domain, fn () => SP.eulerPol ~1);
        Expect.that ("sp-euler-0..3",
          e0 = RP.one andalso e1 = rpFromList [(~1, 2), (1, 1)] andalso
          e2 = rpFromList [(0, 1), (~1, 1), (1, 1)] andalso
          e3 = rpFromList [(1, 4), (0, 1), (~3, 2), (1, 1)]);
        Expect.that ("sp-euler-sum",
          RP.add (RP.subst (e3, RP.add (RP.x, RP.one)), e3) =
          RP.scale (q (2, 1), RP.pow (RP.x, 3)));

        expectMathError ("sp-eulerian-neg", MathError.Domain, fn () => SP.eulerianPol ~1);
        Expect.that ("sp-eulerian-0..4",
          eu0 = IP.one andalso
          (eu1 = IP.one orelse eu1 = IP.x) andalso
          (eu2 = ipFromList [1, 1] orelse eu2 = ipFromList [0, 1, 1]) andalso
          (eu3 = ipFromList [1, 4, 1] orelse eu3 = ipFromList [0, 1, 4, 1]) andalso
          (eu4 = ipFromList [1, 11, 11, 1] orelse eu4 = ipFromList [0, 1, 11, 11, 1]) andalso
          IP.eval (eu1, z 1) = z 1 andalso
          IP.eval (eu2, z 1) = z 2 andalso
          IP.eval (eu3, z 1) = z 6 andalso
          IP.eval (eu4, z 1) = z 24);

        expectMathError ("sp-zagier-neg", MathError.Domain, fn () => SP.zagier (~1, 0));
        Expect.that ("sp-zagier-exact",
          zag21 = rpFromList [(1, 1), (~8, 1), (8, 1)] andalso
          zag31 = rpFromList [(1, 1), (~20, 1), (54, 1), (~36, 1)] andalso
          zag42 = rpFromList [(1, 1), (~40, 1), (632, 3), (~1024, 3), (512, 3)])
    end

  fun testSpecialClass () =
    let
      val hc7J = SP.hilbertClassPoly {disc = z ~7, inv = SP.InvJ}
      val hc11J = SP.hilbertClassPoly {disc = z ~11, inv = SP.InvJ}
      val hc23J = SP.hilbertClassPoly {disc = z ~23, inv = SP.InvJ}
      val hc7W = SP.hilbertClassPoly {disc = z ~7, inv = SP.InvWeberF}
      val hc23W = SP.hilbertClassPoly {disc = z ~23, inv = SP.InvWeberF}
      val hc7Code0 = SP.hilbertClassPoly {disc = z ~7, inv = SP.InvCode 0}
      val hc23Code1 = SP.hilbertClassPoly {disc = z ~23, inv = SP.InvCode 1}
    in
      expectMathError ("sp-hc-pos-disc", MathError.Domain,
        fn () => SP.hilbertClassPoly {disc = z 5, inv = SP.InvJ});
      expectMathError ("sp-hc-bad-mod4", MathError.Domain,
        fn () => SP.hilbertClassPoly {disc = z ~6, inv = SP.InvJ});
      expectMathError ("sp-hc-11-weberF-incompat", MathError.Domain,
        fn () => SP.hilbertClassPoly {disc = z ~11, inv = SP.InvWeberF});
      Expect.that ("sp-hc-7-J", hc7J = ipFromList [3375, 1]);
      Expect.that ("sp-hc-11-J", hc11J = ipFromList [32768, 1]);
      Expect.that ("sp-hc-7-code0", hc7Code0 = hc7J);
      Expect.that ("sp-hc-23-code1", hc23Code1 = hc23W);
      Expect.that ("sp-hc-7-weberF",
        IP.degree hc7W = 1 andalso IP.lead hc7W = z 1);
      Expect.that ("sp-hc-23-J",
        hc23J = ipFromInfList [zs "12771880859375", zs "~5151296875", z 3491750, z 1] andalso
        PF.isIrreducibleInt hc23J);
      Expect.that ("sp-hc-23-weberF",
        IP.degree hc23W = 3 andalso IP.lead hc23W = z 1 andalso PF.isIrreducibleInt hc23W)
    end

  fun testSpecialClassDoubleEta () =
    let
      val hc23D = SP.hilbertClassPoly {disc = z ~23, inv = SP.InvDoubleEta}
    in
      Expect.that ("sp-hc-23-doubleEta",
        IP.degree hc23D = 3 andalso IP.lead hc23D = z 1 andalso PF.isIrreducibleInt hc23D)
    end

  fun testSpecialIsClass () =
    let
      val hc7J = SP.hilbertClassPoly {disc = z ~7, inv = SP.InvJ}
      val hc23J = SP.hilbertClassPoly {disc = z ~23, inv = SP.InvJ}
    in
      Expect.that ("sp-isClassPoly-7",
        case SP.isClassPoly (hc7J, SOME (z ~7)) of
          SOME (d, _) => d = z ~7 | NONE => false);
      Expect.that ("sp-isClassPoly-23",
        case SP.isClassPoly (hc23J, NONE) of
          SOME (d, _) => d = z ~23 | NONE => false);
      Expect.that ("sp-isClassPoly-none",
        SP.isClassPoly (ipFromList [~2, 0, 0, 1], NONE) = NONE)
    end

  fun testSpecialModular () =
    let
      val mod2 = SP.modularPoly {level = 2, inv = SP.InvJ, seadataHook = NONE}
      val mod3 = SP.modularPoly {level = 3, inv = SP.InvJ, seadataHook = NONE}
      val mod5 = SP.modularPoly {level = 5, inv = SP.InvJ, seadataHook = NONE}
      val mod2G2 = SP.modularPoly {level = 2, inv = SP.InvCode 5, seadataHook = NONE}
      val mod5W = SP.modularPoly {level = 5, inv = SP.InvWeberF, seadataHook = NONE}
      val mod5W23 = SP.modularPoly {level = 5, inv = SP.InvCode 6, seadataHook = NONE}

      fun checkModSymmetry (label : string, ell : int, mat : IP.t vector) : unit =
        let
          val n = Vector.length mat
          fun coeffXY (i, j) = IP.coeff (Vector.sub (mat, i), j)
        in
          Expect.eq Int.toString (label ^ "-len", ell + 2, fn () => n);
          Expect.that (label ^ "-monic-X", Vector.sub (mat, ell + 1) = IP.one);
          Expect.that (label ^ "-symmetric",
            List.all (fn i =>
              List.all (fn j => coeffXY (i, j) = coeffXY (j, i))
                (List.tabulate (ell + 2, fn j => j)))
              (List.tabulate (ell + 2, fn i => i)))
        end

      fun evalBivar (mat : IP.t vector, x : IntInf.int, y : IntInf.int) : IntInf.int =
        let
          val n = Vector.length mat
          fun go (i, acc) =
            if i < 0 then acc
            else go (i - 1, IntInf.+ (IntInf.* (acc, x), IP.eval (Vector.sub (mat, i), y)))
        in
          go (n - 1, z 0)
        end
    in
      checkModSymmetry ("sp-mod2", 2, mod2);
      checkModSymmetry ("sp-mod3", 3, mod3);
      checkModSymmetry ("sp-mod5", 5, mod5);
      Expect.eq IntInf.toString ("sp-mod2-0-54000", z 0,
        fn () => evalBivar (mod2, z 0, z 54000));
      Expect.eq IntInf.toString ("sp-mod2-m3375-m3375", z 0,
        fn () => evalBivar (mod2, z ~3375, z ~3375));
      Expect.eq IntInf.toString ("sp-mod3-m32768-m32768", z 0,
        fn () => evalBivar (mod3, z ~32768, z ~32768));
      checkModSymmetry ("sp-mod2-gamma2", 2, mod2G2);
      Expect.that ("sp-mod2-gamma2-exact",
        Vector.sub (mod2G2, 0) = ipFromList [~54000, 0, 0, 1] andalso
        Vector.sub (mod2G2, 1) = ipFromList [0, 495] andalso
        Vector.sub (mod2G2, 2) = ipFromList [0, 0, ~1] andalso
        Vector.sub (mod2G2, 3) = IP.one);
      checkModSymmetry ("sp-mod5-weberF", 5, mod5W);
      Expect.that ("sp-mod5-weberF-exact",
        Vector.sub (mod5W, 0) = ipFromList [0, 0, 0, 0, 0, 0, 1] andalso
        Vector.sub (mod5W, 1) = ipFromList [0, 4] andalso
        Vector.sub (mod5W, 2) = IP.zero andalso
        Vector.sub (mod5W, 3) = IP.zero andalso
        Vector.sub (mod5W, 4) = IP.zero andalso
        Vector.sub (mod5W, 5) = ipFromList [0, 0, 0, 0, 0, ~1] andalso
        Vector.sub (mod5W, 6) = IP.one);
      checkModSymmetry ("sp-mod5-w23", 5, mod5W23);
      Expect.that ("sp-mod5-w23-exact",
        Vector.sub (mod5W23, 0) = ipFromList [0, 0, 0, 0, 0, 0, 1] andalso
        Vector.sub (mod5W23, 1) = ipFromList [0, ~1] andalso
        Vector.sub (mod5W23, 2) = IP.zero andalso
        Vector.sub (mod5W23, 3) = ipFromList [0, 0, 0, 5] andalso
        Vector.sub (mod5W23, 4) = IP.zero andalso
        Vector.sub (mod5W23, 5) = ipFromList [0, 0, 0, 0, 0, ~1] andalso
        Vector.sub (mod5W23, 6) = IP.one);
      expectMathError ("sp-mod-notprime", MathError.NotPrime,
        fn () => SP.modularPoly {level = 4, inv = SP.InvJ, seadataHook = NONE})
    end

  (* ---- 3. MPoly ---- *)
  fun testMPolyOps () =
    let
      val zCtx = RingCtx.intRingCtx
      val qCtx = #ring RingCtx.ratFieldCtx
      val spec2 : MP.ring_spec = {vars = Vector.fromList ["x", "y"]}
      val spec3 : MP.ring_spec = {vars = Vector.fromList ["x", "y", "z"]}
      val specAlt : MP.ring_spec = {vars = Vector.fromList ["u", "v", "w"]}

      fun mvarZ i = MP.var zCtx (spec3, i)
      fun mconstZ c = MP.const zCtx (spec3, c)
      fun mpowZ (p, e) =
        let fun go (k, acc) = if k <= 0 then acc else go (k - 1, MP.mul zCtx (acc, p))
        in go (e, mconstZ (z 1)) end

      val xZ = mvarZ 0
      val yZ = mvarZ 1
      val zZ = mvarZ 2

      fun mono3 (a, b, c) : MP.mono = Vector.fromList [a, b, c]

      (* fromTerms canonicalization & GrevLex *)
      val pDup = MP.fromTerms zCtx (spec3, [
        (z 3, mono3 (1, 0, 2)),
        (z 2, mono3 (2, 1, 0)),
        (z 5, mono3 (0, 3, 0)),
        (z ~2, mono3 (2, 1, 0)),
        (z 1, mono3 (1, 2, 0)),
        (z 7, mono3 (2, 0, 0))
      ])
      val termsDup = MP.toTerms pDup
      val pXZ = MP.add zCtx (MP.mul zCtx (mconstZ (z 3), mpowZ (xZ, 2)),
                             MP.mul zCtx (mconstZ (z 5), zZ))

      (* x^3 + y^3 + z^3 - 3xyz = (x+y+z)(x^2+y^2+z^2-xy-yz-zx) *)
      val fSum = MP.add zCtx (xZ, MP.add zCtx (yZ, zZ))
      val fQuad =
        MP.sub zCtx
          (MP.add zCtx (mpowZ (xZ, 2), MP.add zCtx (mpowZ (yZ, 2), mpowZ (zZ, 2))),
           MP.add zCtx (MP.mul zCtx (xZ, yZ), MP.add zCtx (MP.mul zCtx (yZ, zZ), MP.mul zCtx (zZ, xZ))))
      val fCubSym =
        MP.sub zCtx
          (MP.add zCtx (mpowZ (xZ, 3), MP.add zCtx (mpowZ (yZ, 3), mpowZ (zZ, 3))),
           MP.mul zCtx (mconstZ (z 3), MP.mul zCtx (xZ, MP.mul zCtx (yZ, zZ))))

      (* substVec simultaneous swap and linear substitution *)
      val pNonSym = MP.add zCtx (MP.mul zCtx (mpowZ (xZ, 2), yZ), zZ)
      val pSwapped = MP.substVec zCtx (pNonSym, Vector.fromList [0, 1], Vector.fromList [yZ, xZ])
      val pSwappedExp = MP.add zCtx (MP.mul zCtx (xZ, mpowZ (yZ, 2)), zZ)
      val pt = Vector.fromList [z 3, z ~2, z 5]

      (* diffOp: Euler operator on homogeneous cubic fCubSym & rotation on x^2+y^2 *)
      val dEuler1 = MP.diffOp zCtx {expr = fCubSym, derivs = Vector.fromList [xZ, yZ, zZ], order = 1}
      val dEuler2 = MP.diffOp zCtx {expr = fCubSym, derivs = Vector.fromList [xZ, yZ, zZ], order = 2}
      val dEuler0 = MP.diffOp zCtx {expr = fCubSym, derivs = Vector.fromList [xZ, yZ, zZ], order = 0}
      val rCircle = MP.add zCtx (mpowZ (xZ, 2), mpowZ (yZ, 2))
      val dRot = MP.diffOp zCtx {expr = rCircle, derivs = Vector.fromList [yZ, MP.sub zCtx (MP.zero spec3, xZ), MP.zero spec3], order = 1}
      val pLinSub = MP.substVec zCtx (fSum, Vector.fromList [0, 1],
                                 Vector.fromList [MP.add zCtx (xZ, yZ), MP.sub zCtx (xZ, yZ)])

      (* Multivariate operations over Q *)
      val xQ = MP.var qCtx (spec2, 0)
      val yQ = MP.var qCtx (spec2, 1)
      val pQ = MP.add qCtx (MP.mul qCtx (MP.const qCtx (spec2, q (1, 2)), MP.mul qCtx (xQ, yQ)),
                            MP.const qCtx (spec2, q (~3, 4)))
    in
      Expect.that ("mp-zero-empty", MP.toTerms (MP.zero spec3) = []);
      Expect.that ("mp-const0-empty", MP.toTerms (mconstZ (z 0)) = []);
      Expect.that ("mp-variables-xz", MP.variables pXZ = ["x", "z"]);
      Expect.that ("mp-fromTerms-canonical-dropped-dup",
        List.length termsDup = 4 andalso
        not (List.exists (fn (c, _) => c = z 0) termsDup));
      Expect.that ("mp-grevlex-order",
        List.map #2 termsDup = [mono3 (1, 2, 0), mono3 (0, 3, 0), mono3 (1, 0, 2), mono3 (2, 0, 0)]);
      Expect.that ("mp-cubic-identity",
        MP.toTerms (MP.mul zCtx (fSum, fQuad)) = MP.toTerms fCubSym);
      Expect.that ("mp-deriv-product-rule",
        MP.toTerms (MP.deriv zCtx (MP.mul zCtx (fSum, fQuad), 0)) =
        MP.toTerms (MP.add zCtx (MP.mul zCtx (MP.deriv zCtx (fSum, 0), fQuad),
                                MP.mul zCtx (fSum, MP.deriv zCtx (fQuad, 0)))));
      Expect.that ("mp-deriv-clairaut",
        MP.toTerms (MP.deriv zCtx (MP.deriv zCtx (pDup, 0), 1)) =
        MP.toTerms (MP.deriv zCtx (MP.deriv zCtx (pDup, 1), 0)));
      Expect.eq IntInf.toString ("mp-eval-mul",
        IntInf.* (MP.eval zCtx (fSum, pt), MP.eval zCtx (fQuad, pt)),
        fn () => MP.eval zCtx (fCubSym, pt));
      Expect.that ("mp-substVec-swap",
        MP.toTerms pSwapped = MP.toTerms pSwappedExp);
      Expect.eq IntInf.toString ("mp-substVec-linear-eval",
        MP.eval zCtx (pLinSub, pt),
        fn () => MP.eval zCtx (fSum, Vector.fromList [IntInf.+ (Vector.sub (pt, 0), Vector.sub (pt, 1)),
                                                      IntInf.- (Vector.sub (pt, 0), Vector.sub (pt, 1)),
                                                      Vector.sub (pt, 2)]));
      Expect.that ("mp-diffOp-0", MP.toTerms dEuler0 = MP.toTerms fCubSym);
      Expect.that ("mp-diffOp-euler-1",
        MP.toTerms dEuler1 = MP.toTerms (MP.mul zCtx (mconstZ (z 3), fCubSym)));
      Expect.that ("mp-diffOp-euler-2",
        MP.toTerms dEuler2 = MP.toTerms (MP.mul zCtx (mconstZ (z 9), fCubSym)));
      Expect.that ("mp-diffOp-rotation-0", MP.toTerms dRot = []);
      Expect.eq R.toString ("mp-rat-eval", q (~5, 4),
        fn () => MP.eval qCtx (pQ, Vector.fromList [q (1, 2), q (~2, 1)]));

      expectMathError ("mp-var-oob", MathError.Domain, fn () => MP.var zCtx (spec3, 3));
      expectMathError ("mp-deriv-oob", MathError.Domain, fn () => MP.deriv zCtx (fSum, ~1));
      expectMathError ("mp-fromTerms-dim", MathError.DimensionMismatch,
        fn () => MP.fromTerms zCtx (spec3, [(z 1, Vector.fromList [1, 0])]));
      expectMathError ("mp-fromTerms-negexp", MathError.Domain,
        fn () => MP.fromTerms zCtx (spec3, [(z 1, mono3 (1, ~1, 0))]));
      expectMathError ("mp-eval-dim", MathError.DimensionMismatch,
        fn () => MP.eval zCtx (fSum, Vector.fromList [z 1, z 2]));
      expectMathError ("mp-add-mismatch", MathError.RingMismatch,
        fn () => MP.add zCtx (xZ, MP.var zCtx (specAlt, 0)));
      expectMathError ("mp-substVec-dim", MathError.DimensionMismatch,
        fn () => MP.substVec zCtx (fSum, Vector.fromList [0, 1], Vector.fromList [xZ]));
      expectMathError ("mp-substVec-oob", MathError.Domain,
        fn () => MP.substVec zCtx (fSum, Vector.fromList [5], Vector.fromList [xZ]));
      expectMathError ("mp-substVec-ring", MathError.RingMismatch,
        fn () => MP.substVec zCtx (fSum, Vector.fromList [0], Vector.fromList [MP.var zCtx (specAlt, 0)]));
      expectMathError ("mp-diffOp-neg-order", MathError.Domain,
        fn () => MP.diffOp zCtx {expr = fSum, derivs = Vector.fromList [xZ, yZ, zZ], order = ~1});
      expectMathError ("mp-diffOp-dim", MathError.DimensionMismatch,
        fn () => MP.diffOp zCtx {expr = fSum, derivs = Vector.fromList [xZ, yZ], order = 1});
      expectMathError ("mp-diffOp-ring", MathError.RingMismatch,
        fn () => MP.diffOp zCtx {expr = fSum, derivs = Vector.fromList [MP.var zCtx (specAlt, 0), yZ, zZ], order = 1});
      expectMathError ("mp-factor-zero", MathError.Domain,
        fn () => MP.factorIntMPoly (MP.zero spec3))
    end

  fun testMPolyFactor () =
    let
      val zCtx = RingCtx.intRingCtx
      val spec2 : MP.ring_spec = {vars = Vector.fromList ["x", "y"]}
      val spec3 : MP.ring_spec = {vars = Vector.fromList ["x", "y", "z"]}

      fun mvarZ i = MP.var zCtx (spec3, i)
      fun mconstZ c = MP.const zCtx (spec3, c)
      fun mpowZ (p, e) =
        let fun go (k, acc) = if k <= 0 then acc else go (k - 1, MP.mul zCtx (acc, p))
        in go (e, mconstZ (z 1)) end

      val xZ = mvarZ 0
      val yZ = mvarZ 1
      val zZ = mvarZ 2

      val fCubSym =
        MP.sub zCtx
          (MP.add zCtx (mpowZ (xZ, 3), MP.add zCtx (mpowZ (yZ, 3), mpowZ (zZ, 3))),
           MP.mul zCtx (mconstZ (z 3), MP.mul zCtx (xZ, MP.mul zCtx (yZ, zZ))))

      fun verifyMPolyFactor (label : string, p : IntInf.int MP.mpoly,
                             spec : MP.ring_spec, expectedMults : int list) : unit =
        let
          val (cont, facs) = MP.factorIntMPoly p
          fun powM (f, e) =
            let fun go (k, acc) = if k <= 0 then acc else go (k - 1, MP.mul zCtx (acc, f))
            in go (e, MP.const zCtx (spec, z 1)) end
          val prod =
            List.foldl (fn ((f, e), acc) => MP.mul zCtx (acc, powM (f, e)))
              (MP.const zCtx (spec, cont)) facs
          val mults = List.map #2 facs
        in
          Expect.that (label ^ "-reconstruct", MP.toTerms prod = MP.toTerms p);
          Expect.that (label ^ "-mults",
            listSetEq (op =) (mults, expectedMults) andalso
            List.length facs = List.length expectedMults);
          Expect.that (label ^ "-each-irred",
            List.all (fn (f, _) =>
              let val (fc, ffs) = MP.factorIntMPoly f
              in List.length ffs = 1 andalso (fc = z 1 orelse fc = z ~1) end) facs)
        end

      val x2 = MP.var zCtx (spec2, 0)
      val y2 = MP.var zCtx (spec2, 1)
      fun c2 n = MP.const zCtx (spec2, z n)
      fun pow2 (p, e) =
        let fun go (k, acc) = if k <= 0 then acc else go (k - 1, MP.mul zCtx (acc, p))
        in go (e, c2 1) end

      val bivF1 = MP.sub zCtx (MP.add zCtx (MP.mul zCtx (c2 2, x2), MP.mul zCtx (c2 3, y2)), c2 1)
      val bivF2 =
        MP.add zCtx
          (MP.sub zCtx (MP.mul zCtx (c2 3, pow2 (x2, 2)), MP.mul zCtx (c2 5, MP.mul zCtx (x2, y2))),
           MP.add zCtx (MP.mul zCtx (c2 2, pow2 (y2, 2)), c2 7))
      val bivF3 =
        MP.add zCtx
          (MP.sub zCtx (MP.mul zCtx (x2, y2), MP.mul zCtx (c2 3, y2)),
           MP.add zCtx (MP.mul zCtx (c2 2, x2), c2 1))
      val bivProd = MP.mul zCtx (c2 ~6, MP.mul zCtx (pow2 (bivF1, 2), MP.mul zCtx (bivF2, bivF3)))
      val bivIrred = MP.sub zCtx (MP.add zCtx (pow2 (x2, 2), pow2 (y2, 2)), c2 1)
      (* Regression: PRS degree-drop >= 2 in pseudoRemU inside gcdIntMPoly / Yun SQF *)
      val bivDrop1 = MP.mul zCtx (pow2 (MP.add zCtx (pow2 (x2, 2), y2), 2),
                                  MP.add zCtx (MP.mul zCtx (y2, pow2 (x2, 3)), c2 1))
      val bivDrop2 = MP.mul zCtx (pow2 (MP.add zCtx (MP.mul zCtx (y2, pow2 (x2, 2)), c2 1), 2),
                                  MP.add zCtx (MP.mul zCtx (y2, pow2 (x2, 3)), MP.add zCtx (x2, c2 1)))
      (* Regression: splits at y=0 as (x-1)(x+1) but irreducible at y=1 *)
      val bivIrredSplitY0 = MP.sub zCtx (MP.sub zCtx (pow2 (x2, 2), pow2 (y2, 2)), c2 1)

      val trivF1_3 =
        MP.add zCtx (MP.sub zCtx (MP.mul zCtx (mconstZ (z 2), xZ), yZ),
                     MP.add zCtx (MP.mul zCtx (mconstZ (z 3), zZ), mconstZ (z 1)))
      val trivF2_3 =
        MP.add zCtx (MP.sub zCtx (MP.mul zCtx (xZ, yZ), mpowZ (zZ, 2)), mconstZ (z 5))
      val trivF3_3 =
        MP.sub zCtx (MP.add zCtx (xZ, MP.mul zCtx (mconstZ (z 2), MP.mul zCtx (yZ, zZ))), mconstZ (z 3))
      val trivProd =
        MP.mul zCtx (mconstZ (z 10),
          MP.mul zCtx (mpowZ (trivF1_3, 2), MP.mul zCtx (trivF2_3, trivF3_3)))
    in
      verifyMPolyFactor ("mp-factor-biv-nonmonic-rep", bivProd, spec2, [2, 1, 1]);
      verifyMPolyFactor ("mp-factor-biv-irred", bivIrred, spec2, [1]);
      verifyMPolyFactor ("mp-factor-biv-prs-degdrop-1", bivDrop1, spec2, [2, 1]);
      verifyMPolyFactor ("mp-factor-biv-prs-degdrop-2", bivDrop2, spec2, [2, 1]);
      verifyMPolyFactor ("mp-factor-biv-irred-split-y0", bivIrredSplitY0, spec2, [1]);
      verifyMPolyFactor ("mp-factor-triv-homog", fCubSym, spec3, [1, 1]);
      verifyMPolyFactor ("mp-factor-triv-nonhomog-rep", trivProd, spec3, [2, 1, 1])
    end

  val tests =
    Test.describe "math/poly/factor_special_mpoly"
      [Test.it "poly-factor" testPolyFactorPart1,
       Test.it "poly-roots" testPolyFactorRoots,
       Test.it "poly-complex-approx" testPolyFactorComplexAndApprox,
       Test.it "special-cyclo" testSpecialCyclo,
       Test.it "special-subcyclo" testSpecialSubcyclo,
       Test.it "special-ortho" testSpecialOrtho,
       Test.it "special-class" testSpecialClass,
       Test.it "special-class-double-eta" testSpecialClassDoubleEta,
       Test.it "special-isclass" testSpecialIsClass,
       Test.it "special-modular" testSpecialModular,
       Test.it "mpoly-ops" testMPolyOps,
       Test.it "mpoly-factor" testMPolyFactor]
end

structure FactorSpecialMpolyTestMain =
  Main (struct val name = "math/poly/factor_special_mpoly" val tests = FactorSpecialMpolyTest.tests end)
val () = FactorSpecialMpolyTestMain.main ()
