(* libraries: test/unit rational random math/algebra math/nt math/poly math/linalg math/realinf math/nf *)
(* M16 black-box acceptance tests for lib/math/nf Part 2: Ideal. *)

structure IdealTest =
struct
  structure R = Rational
  structure RB = RealBall

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun intPoly (cs : int list) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.fromList (List.map z cs))

  fun ratPoly (cs : R.t list) : RatPoly.t =
    RatPoly.fromCoeffs (Vector.fromList cs)

  fun ratPolyInt (cs : int list) : RatPoly.t =
    ratPoly (List.map R.fromInt cs)

  fun mathErrorKindStr (k : MathError.kind) : string =
    case k of
      MathError.Domain => "Domain"
    | MathError.DimensionMismatch => "DimensionMismatch"
    | MathError.DivByZero => "DivByZero"
    | MathError.RingMismatch => "RingMismatch"
    | MathError.Budget => "Budget"
    | MathError.Precision => "Precision"
    | MathError.NotIrreducible => "NotIrreducible"
    | MathError.NotPrime => "NotPrime"
    | _ => "Other"

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.that (label ^ ": expected " ^ mathErrorKindStr expected ^ ", got " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun expectAnyMathError (label : string, kinds : MathError.kind list, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if List.exists (fn k => k = kind) kinds then Expect.that (label, true)
      else Expect.that (label ^ ": unexpected " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun isIntegralElt (x : Nf.elt) : bool =
    List.all (fn c => R.den c = z 1) (vecToList (Nf.toCoords x))

  fun fromIntCoords (xs : int list) : Nf.elt =
    Nf.fromCoords (Vector.fromList (List.map R.fromInt xs))

  fun alg (k : Nf.t, cs : R.t list) : Nf.elt =
    Nf.algToBasis (k, ratPoly cs)

  fun algInt (k : Nf.t, cs : int list) : Nf.elt =
    Nf.algToBasis (k, ratPolyInt cs)

  fun eltFromRat (k : Nf.t, r : R.t) : Nf.elt =
    Nf.algToBasis (k, ratPoly [r])

  fun inIdeal (k : Nf.t, idl : Ideal.t, x : Nf.elt) : bool =
    Ideal.add (k, idl, Ideal.hnf (k, [x])) = idl

  fun isSubsetIdeal (k : Nf.t, subIdl : Ideal.t, supIdl : Ideal.t) : bool =
    Ideal.add (k, subIdl, supIdl) = supIdl

  fun isIntegralIdeal (k : Nf.t, idl : Ideal.t) : bool =
    let
      val (_, den) = Ideal.numDen (k, idl)
    in
      den = Ideal.fromInt (k, z 1)
    end

  fun idealToRatMat (idl : Ideal.t) : RatMat.t =
    let
      val (m, d) = Ideal.toMatrix idl
      val invD = R.make (z 1, d)
    in
      RatMat.fromRows (Vector.map (fn row =>
        Vector.map (fn c => R.* (R.make (c, z 1), invD)) row) (IntMat.toRows m))
    end

  fun primeIdealEq (k : Nf.t, p1 : Nf.prime_ideal, p2 : Nf.prime_ideal) : bool =
    #p p1 = #p p2 andalso
    #e p1 = #e p2 andalso
    #f p1 = #f p2 andalso
    Ideal.fromPrime (k, p1) = Ideal.fromPrime (k, p2)

  fun powIntInf (b : IntInf.int, e : int) : IntInf.int =
    IntInf.pow (b, e)

  fun idealPhi (k : Nf.t, idl : Ideal.t) : IntInf.int =
    let
      val facs = Ideal.factor (k, idl)
    in
      List.foldl (fn ((pr, e), acc) =>
        let
          val np = powIntInf (#p pr, #f pr)
          val term = IntInf.* (IntInf.- (np, z 1), powIntInf (np, e - 1))
        in
          IntInf.* (acc, term)
        end) (z 1) facs
    end

  fun countTrue (mask : bool vector) : int =
    List.length (List.filter (fn b => b) (vecToList mask))

  fun intInfMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val r = IntInf.rem (a, m)
    in
      if r < z 0 then IntInf.+ (r, m) else r
    end

  (* Canonical test fields *)
  val pQ = intPoly [~1, 1]                  (* x - 1, deg 1, disc = 1 *)
  val pSqrt5 = intPoly [~5, 0, 1]           (* x^2 - 5, disc = 5, index = 2 *)
  val pI = intPoly [1, 0, 1]                (* x^2 + 1, disc = -4 *)
  val pSqrtM5 = intPoly [5, 0, 1]           (* x^2 + 5, disc = -20, cl = 2 *)
  val pDedekind = intPoly [~8, ~2, ~1, 1]   (* x^3 - x^2 - 2x - 8, disc = -503, idx = 2 *)
  val pZeta8 = intPoly [1, 0, 0, 0, 1]      (* x^4 + 1, disc = 256 *)
  val pQ25 = intPoly [9, 0, ~14, 0, 1]      (* x^4 - 14x^2 + 9 = Q(sqrt(2), sqrt(5)), p=2 has e=2,f=2 *)

  fun makeFields () =
    {
      kQ = Nf.init {poly = pQ, prec = 128, partialMaxOrder = false},
      kS5 = Nf.init {poly = pSqrt5, prec = 128, partialMaxOrder = false},
      kI = Nf.init {poly = pI, prec = 128, partialMaxOrder = false},
      kM5 = Nf.init {poly = pSqrtM5, prec = 128, partialMaxOrder = false},
      kDed = Nf.init {poly = pDedekind, prec = 128, partialMaxOrder = false},
      kZ8 = Nf.init {poly = pZeta8, prec = 128, partialMaxOrder = false},
      k25 = Nf.init {poly = pQ25, prec = 128, partialMaxOrder = false}
    }

  (* ---- 1. Construction, inspection, and zero ideal edge cases ---- *)
  fun testConstructionAndInspection () =
    let
      val {kQ, kS5, kI, kM5, kDed, kZ8, ...} = makeFields ()

      fun checkFieldBasics (tag : string, k : Nf.t) =
        let
          val n = Nf.degree k
          val id1 = Ideal.fromInt (k, z 1)
          val idM6 = Ideal.fromInt (k, z ~6)
          val id6 = Ideal.fromInt (k, z 6)
          val id0 = Ideal.fromInt (k, z 0)
          val idEmpty = Ideal.hnf (k, [])
          val idZeroElt = Ideal.hnf (k, [Nf.zero k])
          val (m1, d1) = Ideal.toMatrix id1
          val (m6, d6) = Ideal.toMatrix id6
          val (m0, d0) = Ideal.toMatrix id0
          val (n1, dn1) = Ideal.numDen (k, id1)
          val fracRat = eltFromRat (k, q (3, 5))
          val idFrac = Ideal.hnf (k, [fracRat])
          val (numF, denF) = Ideal.numDen (k, idFrac)
          val (a2, b2) = Ideal.twoElt (k, id6)
          val (aF, bF) = Ideal.twoElt (k, idFrac)
        in
          Expect.that (tag ^ "-fromInt-neg6=6", idM6 = id6);
          Expect.that (tag ^ "-hnf-empty=0", idEmpty = id0);
          Expect.that (tag ^ "-hnf-zero=0", idZeroElt = id0);
          Expect.that (tag ^ "-fromTwoElt-zero",
            Ideal.fromTwoElt (k, Nf.zero k, Nf.zero k) = id0);
          Expect.that (tag ^ "-fromTwoElt-one-zero",
            Ideal.fromTwoElt (k, Nf.one k, Nf.zero k) = id1);
          Expect.eq R.toString (tag ^ "-norm-1", R.one, fn () => Ideal.norm (k, id1));
          Expect.eq R.toString (tag ^ "-down-1", R.one, fn () => Ideal.down (k, id1));
          Expect.eq R.toString (tag ^ "-norm-6", R.fromInt (IntInf.toInt (powIntInf (z 6, n))),
            fn () => Ideal.norm (k, id6));
          Expect.eq R.toString (tag ^ "-down-6", R.fromInt 6, fn () => Ideal.down (k, id6));
          Expect.eq R.toString (tag ^ "-norm-0", R.zero, fn () => Ideal.norm (k, id0));
          Expect.eq R.toString (tag ^ "-down-0", R.zero, fn () => Ideal.down (k, id0));
          Expect.that (tag ^ "-toMatrix-1-pos-den", d1 > z 0);
          Expect.that (tag ^ "-toMatrix-0-all-zero",
            d0 > z 0 andalso
            List.all (fn r => List.all (fn c => c = z 0) (vecToList r))
              (vecToList (IntMat.toRows m0)));
          Expect.eq R.toString (tag ^ "-toMatrix-6-det",
            Ideal.norm (k, id6),
            fn () => R.make (IntInf.abs (IntMat.det m6), powIntInf (d6, n)));
          Expect.that (tag ^ "-toMatrix-1-det",
            R.make (IntInf.abs (IntMat.det m1), powIntInf (d1, n)) = R.one);
          Expect.that (tag ^ "-numDen-1", n1 = id1 andalso dn1 = id1);
          Expect.that (tag ^ "-frac-numDen-3/5",
            numF = Ideal.fromInt (k, z 3) andalso denF = Ideal.fromInt (k, z 5));
          Expect.eq R.toString (tag ^ "-frac-down-3/5", q (3, 5), fn () => Ideal.down (k, idFrac));
          Expect.that (tag ^ "-twoElt-6",
            Ideal.fromTwoElt (k, eltFromRat (k, a2), b2) = id6);
          Expect.that (tag ^ "-twoElt-frac",
            Ideal.fromTwoElt (k, eltFromRat (k, aF), bF) = idFrac);
          Expect.that (tag ^ "-isIdeal-1", Ideal.isIdeal (k, idealToRatMat id1));
          Expect.that (tag ^ "-isIdeal-frac", Ideal.isIdeal (k, idealToRatMat idFrac));
          (* Zero ideal arithmetic edge cases *)
          Expect.that (tag ^ "-zero-add", Ideal.add (k, id6, id0) = id6);
          Expect.that (tag ^ "-zero-mul", Ideal.mul (k, id6, id0) = id0);
          Expect.that (tag ^ "-zero-intersect", Ideal.intersect (k, id6, id0) = id0);
          Expect.that (tag ^ "-zero-pow-0", Ideal.pow (k, id0, z 0) = id1);
          Expect.that (tag ^ "-zero-pow-2", Ideal.pow (k, id0, z 2) = id0);
          Expect.that (tag ^ "-inIdeal-zero-0", inIdeal (k, id0, Nf.zero k));
          Expect.that (tag ^ "-inIdeal-zero-1-false", not (inIdeal (k, id0, Nf.one k)))
        end

      (* Non-ideal Z-lattices for isIdeal *)
      val nonIdealI = RatMat.fromRows (Vector.fromList
        [Vector.fromList [R.one, R.zero],
         Vector.fromList [R.zero, R.fromInt 2]])
      val nonIdealS5 = RatMat.fromRows (Vector.fromList
        [Vector.fromList [R.one, R.zero],
         Vector.fromList [R.zero, R.fromInt 2]])
      val rankDefI = RatMat.fromRows (Vector.fromList
        [Vector.fromList [R.one, R.fromInt 2],
         Vector.fromList [R.one, R.fromInt 2]])
      (* In Dedekind cubic, Z[theta] has index 2 in O_K; Z[theta] is NOT an O_K-ideal *)
      val thDed = algInt (kDed, [0, 1])
      val th2Ded = Nf.eltMul (kDed, thDed, thDed)
      val c0 = Nf.toCoords (Nf.one kDed)
      val c1 = Nf.toCoords thDed
      val c2 = Nf.toCoords th2Ded
      val eqOrdMat = RatMat.transpose (RatMat.fromRows (Vector.fromList [c0, c1, c2]))

      (* Non-principal ideal in Q(sqrt(-5)) and fractional two-elt *)
      val pr2M5 = hd (Ideal.primeDec (kM5, z 2, NONE))
      val idPr2M5 = Ideal.fromPrime (kM5, pr2M5)
      val (aM5, bM5) = Ideal.twoElt (kM5, idPr2M5)

      (* Ideal generated by 3 fractional elements in Q(zeta_8) *)
      val z8 = algInt (kZ8, [0, 1])
      val gZ8_1 = Nf.eltDiv (kZ8, Nf.eltAdd (kZ8, Nf.one kZ8, z8), algInt (kZ8, [2]))
      val gZ8_2 = Nf.eltDiv (kZ8, algInt (kZ8, [3]), algInt (kZ8, [5]))
      val gZ8_3 = Nf.eltMul (kZ8, z8, algInt (kZ8, [1, 1]))
      val idZ8Frac = Ideal.hnf (kZ8, [gZ8_1, gZ8_2, gZ8_3])
      val (numZ8, denZ8) = Ideal.numDen (kZ8, idZ8Frac)
    in
      checkFieldBasics ("Q", kQ);
      checkFieldBasics ("Q(sqrt5)", kS5);
      checkFieldBasics ("Q(i)", kI);
      checkFieldBasics ("Dedekind", kDed);
      checkFieldBasics ("Q(zeta8)", kZ8);

      Expect.that ("isIdeal-false-Qi-suborder", not (Ideal.isIdeal (kI, nonIdealI)));
      Expect.that ("isIdeal-false-QS5-sublattice", not (Ideal.isIdeal (kS5, nonIdealS5)));
      Expect.that ("isIdeal-false-Qi-rank1", not (Ideal.isIdeal (kI, rankDefI)));
      Expect.that ("isIdeal-false-Dedekind-Ztheta", not (Ideal.isIdeal (kDed, eqOrdMat)));

      Expect.eq R.toString ("M5-pr2-norm-2", R.fromInt 2, fn () => Ideal.norm (kM5, idPr2M5));
      Expect.that ("M5-pr2-twoElt-reconstructs",
        Ideal.fromTwoElt (kM5, eltFromRat (kM5, aM5), bM5) = idPr2M5);

      Expect.that ("Z8-frac-contains-gens",
        inIdeal (kZ8, idZ8Frac, gZ8_1) andalso
        inIdeal (kZ8, idZ8Frac, gZ8_2) andalso
        inIdeal (kZ8, idZ8Frac, gZ8_3));
      Expect.that ("Z8-frac-numDen-coprime",
        isIntegralIdeal (kZ8, numZ8) andalso
        isIntegralIdeal (kZ8, denZ8) andalso
        Ideal.add (kZ8, numZ8, denZ8) = Ideal.fromInt (kZ8, z 1) andalso
        Ideal.divI (kZ8, numZ8, denZ8) = idZ8Frac)
    end

  (* ---- 2. Arithmetic & addToOne ---- *)
  fun testArithmetic () =
    let
      val {kQ, kS5, kI, kM5, kDed, kZ8, ...} = makeFields ()

      fun checkArithField (tag : string, k : Nf.t, x : Nf.elt, y : Nf.elt) =
        let
          val unitId = Ideal.fromInt (k, z 1)
          val idI = Ideal.hnf (k, [x, algInt (k, [6])])
          val idJ = Ideal.hnf (k, [y, algInt (k, [10])])
          val sumIJ = Ideal.add (k, idI, idJ)
          val intIJ = Ideal.intersect (k, idI, idJ)
          val prodIJ = Ideal.mul (k, idI, idJ)
          val invI = Ideal.inv (k, idI)
          val divIJ = Ideal.divI (k, idI, idJ)
          val p0 = Ideal.pow (k, idI, z 0)
          val p1 = Ideal.pow (k, idI, z 1)
          val pm1 = Ideal.pow (k, idI, z ~1)
          val p3 = Ideal.pow (k, idI, z 3)
          val pm2 = Ideal.pow (k, idI, z ~2)
          val copA = Ideal.fromInt (k, z 6)
          val copB = Ideal.fromInt (k, z 35)
          val copC = Ideal.fromInt (k, z 77)
          (* 6, 35, 77 are pairwise? gcd(35,77)=7, gcd(6,35)=1, gcd(6,77)=1 => jointly coprime! *)
          val eList = Ideal.addToOne (k, [copA, copB, copC])
        in
          Expect.that (tag ^ "-add-superset",
            isSubsetIdeal (k, idI, sumIJ) andalso isSubsetIdeal (k, idJ, sumIJ));
          Expect.that (tag ^ "-intersect-subset",
            isSubsetIdeal (k, intIJ, idI) andalso isSubsetIdeal (k, intIJ, idJ));
          Expect.that (tag ^ "-dedekind-identity-(I+J)(I^J)=IJ",
            Ideal.mul (k, sumIJ, intIJ) = prodIJ);
          Expect.that (tag ^ "-inv", Ideal.mul (k, idI, invI) = unitId);
          Expect.that (tag ^ "-divI=mul-inv", divIJ = Ideal.mul (k, idI, Ideal.inv (k, idJ)));
          Expect.that (tag ^ "-divI-cancel", Ideal.mul (k, divIJ, idJ) = idI);
          Expect.that (tag ^ "-pow-0", p0 = unitId);
          Expect.that (tag ^ "-pow-1", p1 = idI);
          Expect.that (tag ^ "-pow-neg1", pm1 = invI);
          Expect.that (tag ^ "-pow-3", p3 = Ideal.mul (k, idI, Ideal.mul (k, idI, idI)));
          Expect.that (tag ^ "-pow-neg2", pm2 = Ideal.mul (k, invI, invI));
          Expect.eq R.toString (tag ^ "-norm-mul",
            R.* (Ideal.norm (k, idI), Ideal.norm (k, idJ)),
            fn () => Ideal.norm (k, prodIJ));
          Expect.eq R.toString (tag ^ "-norm-inv",
            R./ (R.one, Ideal.norm (k, idI)),
            fn () => Ideal.norm (k, invI));
          Expect.eq Int.toString (tag ^ "-addToOne-len", 3, fn () => List.length eList);
          Expect.that (tag ^ "-addToOne-membership",
            inIdeal (k, copA, List.nth (eList, 0)) andalso
            inIdeal (k, copB, List.nth (eList, 1)) andalso
            inIdeal (k, copC, List.nth (eList, 2)));
          Expect.that (tag ^ "-addToOne-sum-1",
            Nf.eltAdd (k, List.nth (eList, 0),
              Nf.eltAdd (k, List.nth (eList, 1), List.nth (eList, 2))) = Nf.one k)
        end

      (* Test addToOne on distinct primes above p=2 in Dedekind cubic! *)
      val prs2Ded = Ideal.primeDec (kDed, z 2, NONE)
      val idPrs2Ded = List.map (fn pr => Ideal.fromPrime (kDed, pr)) prs2Ded
      val esDed2 = Ideal.addToOne (kDed, idPrs2Ded)

      (* Non-principal ideals in Q(sqrt(-5)): P2 = (2, 1+w) and P3a = (3, w-1) *)
      val pr2M5 = hd (Ideal.primeDec (kM5, z 2, NONE))
      val pr3M5 = hd (Ideal.primeDec (kM5, z 3, NONE))
      val idP2 = Ideal.fromPrime (kM5, pr2M5)
      val idP3 = Ideal.fromPrime (kM5, pr3M5)
      val esM5 = Ideal.addToOne (kM5, [idP2, idP3])
    in
      checkArithField ("Q", kQ, algInt (kQ, [4]), algInt (kQ, [15]));
      checkArithField ("Q(sqrt5)", kS5, algInt (kS5, [2, 1]), algInt (kS5, [3, ~1]));
      checkArithField ("Q(i)", kI, algInt (kI, [1, 2]), algInt (kI, [3, ~1]));
      checkArithField ("Dedekind", kDed, algInt (kDed, [1, 1, 0]), algInt (kDed, [0, 1, 1]));
      checkArithField ("Q(zeta8)", kZ8, algInt (kZ8, [1, 1, 0, 0]), algInt (kZ8, [2, 0, 1, ~1]));

      Expect.eq Int.toString ("Dedekind-p2-addToOne-len", 3, fn () => List.length esDed2);
      Expect.that ("Dedekind-p2-addToOne-valid",
        ListPair.all (fn (idl, e) => inIdeal (kDed, idl, e)) (idPrs2Ded, esDed2) andalso
        List.foldl (fn (e, acc) => Nf.eltAdd (kDed, acc, e)) (Nf.zero kDed) esDed2 = Nf.one kDed);

      Expect.eq Int.toString ("M5-nonprinc-addToOne-len", 2, fn () => List.length esM5);
      Expect.that ("M5-nonprinc-addToOne-valid",
        inIdeal (kM5, idP2, List.nth (esM5, 0)) andalso
        inIdeal (kM5, idP3, List.nth (esM5, 1)) andalso
        Nf.eltAdd (kM5, List.nth (esM5, 0), List.nth (esM5, 1)) = Nf.one kM5)
    end

  (* ---- 3. Prime decomposition, factorization, valAt, isMaximal, isPower ---- *)
  fun testPrimeDecAndFactor () =
    let
      val {kQ, kS5, kI, kDed, kZ8, k25, ...} = makeFields ()

      fun checkPrimeDec (tag : string, k : Nf.t, p : IntInf.int, expSig : (int * int) list) =
        let
          val prs = Ideal.primeDec (k, p, NONE)
          val n = Nf.degree k
          val gotSig = List.map (fn pr => (#e pr, #f pr)) prs
          fun sortPairs ps =
            let
              fun insert (x as (e1, f1), []) = [x]
                | insert (x as (e1, f1), (y as (e2, f2)) :: ys) =
                    if e1 < e2 orelse (e1 = e2 andalso f1 <= f2) then x :: y :: ys
                    else y :: insert (x, ys)
            in
              List.foldl insert [] ps
            end
          val pIdl = Ideal.fromInt (k, p)
          val recon = Ideal.factorBack (k,
            List.map (fn pr => (Ideal.fromPrime (k, pr), #e pr)) prs)
          val sumEF = List.foldl (fn (pr, acc) => acc + #e pr * #f pr) 0 prs
        in
          Expect.eq Int.toString (tag ^ "-sum-ef", n, fn () => sumEF);
          Expect.that (tag ^ "-ef-sig", sortPairs gotSig = sortPairs expSig);
          Expect.that (tag ^ "-recon-p*OK", recon = pIdl);
          Expect.that (tag ^ "-all-isMaximal",
            List.all (fn pr =>
              let
                val pid = Ideal.fromPrime (k, pr)
              in
                case Ideal.isMaximal (k, pid) of
                  NONE => false
                | SOME pr2 => primeIdealEq (k, pr, pr2)
              end) prs);
          Expect.that (tag ^ "-all-valAt-p",
            List.all (fn pr => Ideal.valAt (k, pIdl, pr) = #e pr) prs)
        end

      (* Factor, factorBack, valAt, isMaximal, isPower on composite fractional ideals *)
      fun checkFactorization (tag : string, k : Nf.t) =
        let
          val prs2 = Ideal.primeDec (k, z 2, NONE)
          val prs3 = Ideal.primeDec (k, z 3, NONE)
          val prs5 = Ideal.primeDec (k, z 5, NONE)
          val p2a = hd prs2
          val p3a = hd prs3
          val p5a = hd prs5
          val idP2a = Ideal.fromPrime (k, p2a)
          val idP3a = Ideal.fromPrime (k, p3a)
          val idP5a = Ideal.fromPrime (k, p5a)
          (* Build I = p2a^3 * p3a^(-2) * p5a^1 *)
          val pairs = [(idP2a, 3), (idP3a, ~2), (idP5a, 1)]
          val idl = Ideal.factorBack (k, pairs)
          val fac = Ideal.factor (k, idl)
          val recon = Ideal.factorBack (k,
            List.map (fn (pr, e) => (Ideal.fromPrime (k, pr), e)) fac)
          val prs7 = Ideal.primeDec (k, z 7, NONE)
          val p7a = hd prs7
          (* Power check *)
          val cubeBase = Ideal.factorBack (k, [(idP2a, 2), (idP3a, ~1)])
          val cubeIdl = Ideal.pow (k, cubeBase, z 3)
          val unitId = Ideal.fromInt (k, z 1)
          val sqIdl = Ideal.mul (k, idP2a, idP3a)
        in
          Expect.that (tag ^ "-factor-recon", recon = idl);
          Expect.eq Int.toString (tag ^ "-valAt-p2a", 3, fn () => Ideal.valAt (k, idl, p2a));
          Expect.eq Int.toString (tag ^ "-valAt-p3a", ~2, fn () => Ideal.valAt (k, idl, p3a));
          Expect.eq Int.toString (tag ^ "-valAt-p5a", 1, fn () => Ideal.valAt (k, idl, p5a));
          Expect.eq Int.toString (tag ^ "-valAt-p7a", 0, fn () => Ideal.valAt (k, idl, p7a));
          Expect.that (tag ^ "-isMaximal-unit-NONE", Ideal.isMaximal (k, unitId) = NONE);
          Expect.that (tag ^ "-isMaximal-sq-NONE",
            Ideal.isMaximal (k, Ideal.pow (k, idP2a, z 2)) = NONE);
          Expect.that (tag ^ "-isMaximal-prod-NONE", Ideal.isMaximal (k, sqIdl) = NONE);
          Expect.that (tag ^ "-isMaximal-inv-NONE",
            Ideal.isMaximal (k, Ideal.inv (k, idP2a)) = NONE);
          Expect.that (tag ^ "-isMaximal-zero-NONE",
            Ideal.isMaximal (k, Ideal.fromInt (k, z 0)) = NONE);
          (case Ideal.isPower (k, cubeIdl, 3) of
             NONE => Expect.fail (tag ^ "-isPower-cube-NONE")
           | SOME rt => Expect.that (tag ^ "-isPower-cube-check", rt = cubeBase));
          Expect.that (tag ^ "-isPower-nonpower-NONE",
            Ideal.isPower (k, idl, 2) = NONE);
          (case Ideal.isPower (k, unitId, 5) of
             NONE => Expect.fail (tag ^ "-isPower-unit-NONE")
           | SOME rt => Expect.that (tag ^ "-isPower-unit-check", rt = unitId));
          (case Ideal.isPower (k, idl, 1) of
             NONE => Expect.fail (tag ^ "-isPower-exp1-NONE")
           | SOME rt => Expect.that (tag ^ "-isPower-exp1-check", rt = idl))
        end

      (* Test primeDec with maxRamOpt *)
      val prsDedMaxRam1 = Ideal.primeDec (kDed, z 2, SOME 1)
      val prsDed503MaxRam1 = Ideal.primeDec (kDed, z 503, SOME 1)
      val prsZ8MaxRam2 = Ideal.primeDec (kZ8, z 2, SOME 2)
      val prsZ8MaxRam4 = Ideal.primeDec (kZ8, z 2, SOME 4)
      val prs503Ded = Ideal.primeDec (kDed, z 503, NONE)
    in
      (* Q *)
      checkPrimeDec ("Q-p2", kQ, z 2, [(1, 1)]);
      checkPrimeDec ("Q-p3", kQ, z 3, [(1, 1)]);

      (* Q(sqrt(5)), index = 2 *)
      checkPrimeDec ("QS5-p2-inert-idx", kS5, z 2, [(1, 2)]);
      checkPrimeDec ("QS5-p3-inert", kS5, z 3, [(1, 2)]);
      checkPrimeDec ("QS5-p5-ram", kS5, z 5, [(2, 1)]);
      checkPrimeDec ("QS5-p11-split", kS5, z 11, [(1, 1), (1, 1)]);

      (* Q(i) *)
      checkPrimeDec ("Qi-p2-ram", kI, z 2, [(2, 1)]);
      checkPrimeDec ("Qi-p3-inert", kI, z 3, [(1, 2)]);
      checkPrimeDec ("Qi-p5-split", kI, z 5, [(1, 1), (1, 1)]);

      (* Dedekind cubic: p = 2 splits completely (e=1, f=1) x 3, p = 3 inert (1, 3), p = 503 ramified *)
      checkPrimeDec ("Dedekind-p2-split3", kDed, z 2, [(1, 1), (1, 1), (1, 1)]);
      checkPrimeDec ("Dedekind-p3-inert", kDed, z 3, [(1, 3)]);
      checkPrimeDec ("Dedekind-p503-ram", kDed, z 503, [(1, 1), (2, 1)]);
      Expect.eq Int.toString ("Dedekind-p503-2primes", 2, fn () => List.length prs503Ded);

      (* Q(zeta_8): p = 2 wild (e=4, f=1), p = 3, 5 (f=2, f=2), p = 17 (4 split) *)
      checkPrimeDec ("Z8-p2-e4f1", kZ8, z 2, [(4, 1)]);
      checkPrimeDec ("Z8-p3-e1f2", kZ8, z 3, [(1, 2), (1, 2)]);
      checkPrimeDec ("Z8-p5-e1f2", kZ8, z 5, [(1, 2), (1, 2)]);
      checkPrimeDec ("Z8-p17-split4", kZ8, z 17, [(1, 1), (1, 1), (1, 1), (1, 1)]);

      (* Q(sqrt(2), sqrt(5)): p = 2 has e = 2, f = 2 *)
      checkPrimeDec ("Q25-p2-e2f2", k25, z 2, [(2, 2)]);

      (* maxRamOpt *)
      Expect.eq Int.toString ("Dedekind-p2-maxRam1", 3, fn () => List.length prsDedMaxRam1);
      Expect.eq Int.toString ("Dedekind-p503-maxRam1", 1, fn () => List.length prsDed503MaxRam1);
      Expect.eq Int.toString ("Z8-p2-maxRam2", 0, fn () => List.length prsZ8MaxRam2);
      Expect.eq Int.toString ("Z8-p2-maxRam4", 1, fn () => List.length prsZ8MaxRam4);

      (* Factorization suites *)
      checkFactorization ("Q", kQ);
      checkFactorization ("Q(sqrt5)", kS5);
      checkFactorization ("Q(i)", kI);
      checkFactorization ("Dedekind", kDed);
      checkFactorization ("Q(zeta8)", kZ8);

      (* Multi-prime factorization of 120 * O_K in Dedekind cubic *)
      let
        val id120 = Ideal.fromInt (kDed, z 120)
        val fac120 = Ideal.factor (kDed, id120)
        val recon120 = Ideal.factorBack (kDed,
          List.map (fn (pr, e) => (Ideal.fromPrime (kDed, pr), e)) fac120)
      in
        Expect.that ("Dedekind-factor-120", recon120 = id120);
        Expect.that ("Dedekind-factor-120-count", List.length fac120 >= 5)
      end
    end

  (* ---- 4. CRT, coprime, and appr ---- *)
  fun testCRTAndAppr () =
    let
      val {kQ, kS5, kI, kM5, kDed, kZ8, ...} = makeFields ()

      fun checkCoprimeAndAppr (tag : string, k : Nf.t) =
        let
          val prs2 = Ideal.primeDec (k, z 2, NONE)
          val prs3 = Ideal.primeDec (k, z 3, NONE)
          val prs5 = Ideal.primeDec (k, z 5, NONE)
          val p2a = hd prs2
          val p3a = hd prs3
          val p5a = hd prs5
          val id1 = Ideal.factorBack (k,
            [(Ideal.fromPrime (k, p2a), ~2),
             (Ideal.fromPrime (k, p3a), 1),
             (Ideal.fromPrime (k, p5a), 2)])
          val id2 = Ideal.fromInt (k, z 30)
          val beta = Ideal.coprime (k, id1, id2)
          val shifted = Ideal.mul (k, Ideal.hnf (k, [beta]), id1)

          (* appr on id1 *)
          val approx = Ideal.appr (k, id1)
          val appIdl = Ideal.hnf (k, [approx])
          val quot = Ideal.divI (k, appIdl, id1)
        in
          Expect.that (tag ^ "-coprime-integral", isIntegralIdeal (k, shifted));
          Expect.that (tag ^ "-coprime-unit-sum",
            Ideal.add (k, shifted, id2) = Ideal.fromInt (k, z 1));
          Expect.that (tag ^ "-appr-nonzero", approx <> Nf.zero k);
          Expect.that (tag ^ "-appr-quot-integral", isIntegralIdeal (k, quot));
          Expect.eq Int.toString (tag ^ "-appr-val-p2a", 0, fn () => Ideal.valAt (k, quot, p2a));
          Expect.eq Int.toString (tag ^ "-appr-val-p3a", 0, fn () => Ideal.valAt (k, quot, p3a));
          Expect.eq Int.toString (tag ^ "-appr-val-p5a", 0, fn () => Ideal.valAt (k, quot, p5a))
        end

      fun checkChinese (tag : string, k : Nf.t, congs : (Nf.prime_ideal * int * Nf.elt) list,
                        signsOpt : int vector option) =
        let
          val x = Ideal.chinese (k, congs, signsOpt)
        in
          Expect.that (tag ^ "-integral", isIntegralElt x);
          Expect.that (tag ^ "-congruences",
            List.all (fn (pr, e, a) =>
              let
                val diff = Nf.eltSub (k, x, a)
                val prPow = Ideal.pow (k, Ideal.fromPrime (k, pr), z e)
              in
                inIdeal (k, prPow, diff)
              end) congs);
          (case signsOpt of
             NONE => ()
           | SOME s =>
               Expect.that (tag ^ "-arch-signs", Nf.eltSign (k, x) = s))
        end

      (* Coprime with non-principal ideal in Q(sqrt(-5)) *)
      val pr2M5 = hd (Ideal.primeDec (kM5, z 2, NONE))
      val idPr2M5 = Ideal.fromPrime (kM5, pr2M5)
      val betaM5 = Ideal.coprime (kM5, Ideal.inv (kM5, idPr2M5), Ideal.fromInt (kM5, z 6))
      val shiftedM5 = Ideal.mul (kM5, Ideal.hnf (kM5, [betaM5]), Ideal.inv (kM5, idPr2M5))

      (* Chinese congruences *)
      val prs2Ded = Ideal.primeDec (kDed, z 2, NONE)
      val p3Ded = hd (Ideal.primeDec (kDed, z 3, NONE))
      val p5Ded = hd (Ideal.primeDec (kDed, z 5, NONE))
      val congsDed =
        [(List.nth (prs2Ded, 0), 2, Nf.one kDed),
         (List.nth (prs2Ded, 1), 1, Nf.zero kDed),
         (List.nth (prs2Ded, 2), 2, algInt (kDed, [1, 1])),
         (p3Ded, 2, algInt (kDed, [2, 0, 1])),
         (p5Ded, 1, algInt (kDed, [3]))]

      val p2S5 = hd (Ideal.primeDec (kS5, z 2, NONE))
      val p5S5 = hd (Ideal.primeDec (kS5, z 5, NONE))
      val prs11S5 = Ideal.primeDec (kS5, z 11, NONE)
      val congsS5 =
        [(p2S5, 2, algInt (kS5, [1, 1])),
         (p5S5, 3, algInt (kS5, [2])),
         (List.nth (prs11S5, 0), 1, algInt (kS5, [4])),
         (List.nth (prs11S5, 1), 1, algInt (kS5, [7]))]

      val p2Z8 = hd (Ideal.primeDec (kZ8, z 2, NONE))
      val prs3Z8 = Ideal.primeDec (kZ8, z 3, NONE)
      val congsZ8 =
        [(p2Z8, 5, algInt (kZ8, [1, 1, 0, 1])),
         (List.nth (prs3Z8, 0), 2, algInt (kZ8, [2, 1])),
         (List.nth (prs3Z8, 1), 1, algInt (kZ8, [1, 0, 2]))]

      val p2Q = hd (Ideal.primeDec (kQ, z 2, NONE))
      val p3Q = hd (Ideal.primeDec (kQ, z 3, NONE))
      val congsQ = [(p2Q, 3, algInt (kQ, [5])), (p3Q, 2, algInt (kQ, [4]))]
    in
      checkCoprimeAndAppr ("Q", kQ);
      checkCoprimeAndAppr ("Q(sqrt5)", kS5);
      checkCoprimeAndAppr ("Q(i)", kI);
      checkCoprimeAndAppr ("Dedekind", kDed);
      checkCoprimeAndAppr ("Q(zeta8)", kZ8);

      Expect.that ("M5-coprime-integral", isIntegralIdeal (kM5, shiftedM5));
      Expect.that ("M5-coprime-unit",
        Ideal.add (kM5, shiftedM5, Ideal.fromInt (kM5, z 6)) = Ideal.fromInt (kM5, z 1));

      checkChinese ("Q-none", kQ, congsQ, NONE);
      checkChinese ("Q-neg", kQ, congsQ, SOME (Vector.fromList [~1]));
      checkChinese ("Q-pos", kQ, congsQ, SOME (Vector.fromList [1]));

      checkChinese ("QS5-none", kS5, congsS5, NONE);
      checkChinese ("QS5-pp", kS5, congsS5, SOME (Vector.fromList [1, 1]));
      checkChinese ("QS5-pm", kS5, congsS5, SOME (Vector.fromList [1, ~1]));
      checkChinese ("QS5-mp", kS5, congsS5, SOME (Vector.fromList [~1, 1]));
      checkChinese ("QS5-mm", kS5, congsS5, SOME (Vector.fromList [~1, ~1]));

      checkChinese ("Dedekind-none", kDed, congsDed, NONE);
      checkChinese ("Dedekind-pos", kDed, congsDed, SOME (Vector.fromList [1]));
      checkChinese ("Dedekind-neg", kDed, congsDed, SOME (Vector.fromList [~1]));

      checkChinese ("Z8-none", kZ8, congsZ8, NONE)
    end

  (* ---- 5. LLL reduction: min, red, redModPower ---- *)
  fun testLLLReduction () =
    let
      val {kQ, kS5, kI, kM5, kDed, kZ8, ...} = makeFields ()

      fun checkMinAndRed (tag : string, k : Nf.t, idl : Ideal.t, weightsOpt : RB.t vector option) =
        let
          val mElt = Ideal.min (k, idl, weightsOpt)
          val (redIdl, fac) = Ideal.red (k, idl, weightsOpt)
          val nmIdl = Ideal.norm (k, idl)
          val nmElt = R.abs (Nf.eltNorm (k, mElt))
        in
          Expect.that (tag ^ "-min-nonzero", mElt <> Nf.zero k);
          Expect.that (tag ^ "-min-in-ideal", inIdeal (k, idl, mElt));
          Expect.that (tag ^ "-min-norm-ge-ideal", R.>= (nmElt, nmIdl));
          Expect.that (tag ^ "-red-fac-nonzero", fac <> Nf.zero k);
          Expect.that (tag ^ "-red-identity",
            redIdl = Ideal.mul (k, Ideal.hnf (k, [fac]), idl));
          Expect.that (tag ^ "-red-integral", isIntegralIdeal (k, redIdl))
        end

      val wS5 = Vector.fromList [RB.fromRational 128 (q (10, 1)), RB.fromRational 128 (q (1, 10))]
      val wDed = Vector.fromList [RB.fromInt 1, RB.fromInt 4]
      val wZ8 = Vector.fromList [RB.fromInt 2, RB.fromInt 1]

      val idS5Big = Ideal.mul (kS5,
        Ideal.hnf (kS5, [algInt (kS5, [13, 8])]),
        Ideal.pow (kS5, Ideal.fromPrime (kS5, hd (Ideal.primeDec (kS5, z 11, NONE))), z ~2))
      val idIBig = Ideal.mul (kI,
        Ideal.hnf (kI, [algInt (kI, [7, ~4])]),
        Ideal.fromPrime (kI, hd (Ideal.primeDec (kI, z 5, NONE))))
      val idDedBig = Ideal.mul (kDed,
        Ideal.hnf (kDed, [algInt (kDed, [5, ~3, 2])]),
        Ideal.pow (kDed, Ideal.fromPrime (kDed, hd (Ideal.primeDec (kDed, z 2, NONE))), z ~3))
      val idZ8Big = Ideal.mul (kZ8,
        Ideal.hnf (kZ8, [algInt (kZ8, [3, 1, ~2, 1])]),
        Ideal.pow (kZ8, Ideal.fromPrime (kZ8, hd (Ideal.primeDec (kZ8, z 3, NONE))), z ~1))
      val pr2M5 = hd (Ideal.primeDec (kM5, z 2, NONE))
      val idM5Big = Ideal.mul (kM5,
        Ideal.hnf (kM5, [algInt (kM5, [7, 3])]),
        Ideal.fromPrime (kM5, pr2M5))

      (* redModPower tests *)
      fun checkRedModPower (tag : string, k : Nf.t, baseIdl : Ideal.t, bigElt : Nf.elt, n : int) =
        let
          val idl = Ideal.mul (k, baseIdl, Ideal.pow (k, Ideal.hnf (k, [bigElt]), z n))
          val b = Ideal.redModPower (k, idl, n)
          val bPow = Ideal.pow (k, Ideal.hnf (k, [b]), z n)
          val red1 = Ideal.mul (k, idl, bPow)
          val red2 = Ideal.divI (k, idl, bPow)
        in
          Expect.that (tag ^ "-nonzero", b <> Nf.zero k);
          Expect.that (tag ^ "-reduces-ideal",
            (isIntegralIdeal (k, red1) andalso R.<= (Ideal.norm (k, red1), Ideal.norm (k, idl)))
            orelse
            (isIntegralIdeal (k, red2) andalso R.<= (Ideal.norm (k, red2), Ideal.norm (k, idl))))
        end
    in
      checkMinAndRed ("Q", kQ, Ideal.fromInt (kQ, z 12), NONE);
      checkMinAndRed ("QS5-none", kS5, idS5Big, NONE);
      checkMinAndRed ("QS5-weighted", kS5, idS5Big, SOME wS5);
      checkMinAndRed ("Qi-none", kI, idIBig, NONE);
      checkMinAndRed ("Dedekind-none", kDed, idDedBig, NONE);
      checkMinAndRed ("Dedekind-weighted", kDed, idDedBig, SOME wDed);
      checkMinAndRed ("Z8-none", kZ8, idZ8Big, NONE);
      checkMinAndRed ("Z8-weighted", kZ8, idZ8Big, SOME wZ8);
      checkMinAndRed ("M5-nonprinc", kM5, idM5Big, NONE);

      (* Weighted min/red on Q(sqrt(5)) with skewed weights should respect unit ideal *)
      let
        val mWeighted = Ideal.min (kS5, Ideal.fromInt (kS5, z 1), SOME wS5)
      in
        Expect.eq R.toString ("QS5-weighted-min-unit-norm", R.one,
          fn () => R.abs (Nf.eltNorm (kS5, mWeighted)))
      end;

      checkRedModPower ("Q-pow3", kQ, Ideal.fromInt (kQ, z 5), algInt (kQ, [7]), 3);
      checkRedModPower ("QS5-pow2", kS5, Ideal.fromInt (kS5, z 1), algInt (kS5, [4, 3]), 2);
      checkRedModPower ("Qi-pow3", kI,
        Ideal.fromPrime (kI, hd (Ideal.primeDec (kI, z 5, NONE))), algInt (kI, [3, 2]), 3);
      checkRedModPower ("Dedekind-pow2", kDed,
        Ideal.fromPrime (kDed, hd (Ideal.primeDec (kDed, z 2, NONE))), algInt (kDed, [2, 1, ~1]), 2);
      checkRedModPower ("Z8-pow2", kZ8,
        Ideal.fromPrime (kZ8, hd (Ideal.primeDec (kZ8, z 3, NONE))), algInt (kZ8, [2, 1, 1, 0]), 2)
    end

  (* ---- 6a. Ray-modulus units: star, bidGroup, bidGens, log ---- *)
  fun testRayUnits () =
    let
      val {kQ, kS5, kI, kDed, kZ8, ...} = makeFields ()

      fun checkStar (tag : string, k : Nf.t, modl : Ideal.modulus, x : Nf.elt, y : Nf.elt) =
        let
          val (idl, archMask) = modl
          val b = Ideal.star (k, modl)
          val grp = Ideal.bidGroup b
          val cyc = AbelianGroup.invariants grp
          val ord = AbelianGroup.order grp
          val gens = Ideal.bidGens b
          val expOrd = IntInf.* (idealPhi (k, idl), powIntInf (z 2, countTrue archMask))
          val r = List.length cyc
          val lx = Ideal.log (k, x, b)
          val ly = Ideal.log (k, y, b)
          val lxy = Ideal.log (k, Nf.eltMul (k, x, y), b)
          val l1 = Ideal.log (k, Nf.one k, b)
          val r1 = #1 (Nf.sign k)
          val activePlaces = List.filter (fn idx => Vector.sub (archMask, idx))
            (List.tabulate (r1, fn i => i))
        in
          Expect.eq IntInf.toString (tag ^ "-order", expOrd, fn () => ord);
          Expect.eq Int.toString (tag ^ "-gens-len", r, fn () => List.length gens);
          Expect.eq Int.toString (tag ^ "-log1-len", r, fn () => List.length l1);
          Expect.that (tag ^ "-log1-zero", List.all (fn c => c = z 0) l1);
          Expect.that (tag ^ "-gens-coprime",
            List.all (fn g =>
              isIntegralElt g andalso
              Ideal.add (k, Ideal.hnf (k, [g]), idl) = Ideal.fromInt (k, z 1)) gens);
          Expect.that (tag ^ "-gens-order-in-modl",
            List.all (fn (g, d) =>
              let
                val gd = Nf.eltPow (k, g, d)
                val sgd = Nf.eltSign (k, gd)
              in
                inIdeal (k, idl, Nf.eltSub (k, gd, Nf.one k)) andalso
                List.all (fn idx => Vector.sub (sgd, idx) = 1) activePlaces
              end) (ListPair.zip (gens, cyc)));
          Expect.that (tag ^ "-gens-log-basis cyc=[" ^
            String.concatWith "," (List.map IntInf.toString cyc) ^ "] logs=[" ^
            String.concatWith ";" (List.map (fn g =>
              "[" ^ String.concatWith "," (List.map IntInf.toString (Ideal.log (k, g, b))) ^ "]") gens) ^ "]",
            List.all (fn i =>
              let
                val gi = List.nth (gens, i)
                val lgi = Ideal.log (k, gi, b)
                val expVec = List.tabulate (r, fn j => if i = j then z 1 else z 0)
              in
                lgi = expVec
              end) (List.tabulate (r, fn i => i)));
          Expect.that (tag ^ "-log-homomorphism",
            List.all (fn i =>
              intInfMod (IntInf.+ (List.nth (lx, i), List.nth (ly, i)), List.nth (cyc, i)) =
              List.nth (lxy, i)) (List.tabulate (r, fn i => i)));
          Expect.that (tag ^ "-log-reconstructs-x",
            let
              val recon = List.foldl (fn ((g, c), acc) =>
                Nf.eltMul (k, acc, Nf.eltPow (k, g, c))) (Nf.one k) (ListPair.zip (gens, lx))
              val diff = Nf.eltSub (k, x, recon)
              val sx = Nf.eltSign (k, x)
              val sr = Nf.eltSign (k, recon)
            in
              inIdeal (k, idl, diff) andalso
              List.all (fn idx => Vector.sub (sx, idx) = Vector.sub (sr, idx)) activePlaces
            end)
        end
        handle MathError.Error {kind, msg, ...} =>
          Expect.fail (tag ^ ": raised " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")")

      val p2Z8 = hd (Ideal.primeDec (kZ8, z 2, NONE))
    in
      checkStar ("Q-12-signed", kQ, (Ideal.fromInt (kQ, z 12), Vector.fromList [true]),
        algInt (kQ, [5]), algInt (kQ, [~7]));
      checkStar ("Q-12-unsigned", kQ, (Ideal.fromInt (kQ, z 12), Vector.fromList [false]),
        algInt (kQ, [5]), algInt (kQ, [7]));
      checkStar ("Q-1-signed", kQ, (Ideal.fromInt (kQ, z 1), Vector.fromList [true]),
        algInt (kQ, [~1]), algInt (kQ, [1]));
      checkStar ("QS5-archOnly", kS5, (Ideal.fromInt (kS5, z 1), Vector.fromList [true, true]),
        algInt (kS5, [1, 1]), algInt (kS5, [~3, 1]));
      checkStar ("QS5-mod4-mixed", kS5, (Ideal.fromInt (kS5, z 4), Vector.fromList [true, false]),
        algInt (kS5, [3, 2]), algInt (kS5, [1, 2]));
      checkStar ("Qi-mod4", kI, (Ideal.fromInt (kI, z 4), Vector.fromList []),
        algInt (kI, [1, 2]), algInt (kI, [3, 2]));
      checkStar ("Qi-mod5", kI, (Ideal.fromInt (kI, z 5), Vector.fromList []),
        algInt (kI, [1, 1]), algInt (kI, [2, 3]));
      checkStar ("Dedekind-mod2-signed", kDed,
        (Ideal.fromInt (kDed, z 2), Vector.fromList [true]),
        algInt (kDed, [~1]), algInt (kDed, [1, 2, 0]));
      checkStar ("Dedekind-mod4-signed", kDed,
        (Ideal.fromInt (kDed, z 4), Vector.fromList [true]),
        algInt (kDed, [3, 2, 0]), algInt (kDed, [~1, 0, 2]));
      checkStar ("Z8-pr2^4", kZ8,
        (Ideal.pow (kZ8, Ideal.fromPrime (kZ8, p2Z8), z 4), Vector.fromList []),
        algInt (kZ8, [0, 1]), algInt (kZ8, [1, 2, 0, 2]));
      checkStar ("Z8-mod3", kZ8,
        (Ideal.fromInt (kZ8, z 3), Vector.fromList []),
        algInt (kZ8, [1, 1]), algInt (kZ8, [0, 1, 1]));

      (* Verify archimedean sign sensitivity in log on Q(sqrt(5)) *)
      let
        val bS5 = Ideal.star (kS5, (Ideal.fromInt (kS5, z 1), Vector.fromList [true, true]))
        val uNeg = algInt (kS5, [~1])
        val lNeg = Ideal.log (kS5, uNeg, bS5)
      in
        Expect.that ("QS5-log-minus1-nonzero", List.exists (fn c => c <> z 0) lNeg)
      end
    end

  (* ---- 6b. Principal units ---- *)
  fun testPrincipalUnits () =
    let
      val {kS5, kI, kDed, kZ8, ...} = makeFields ()

      fun checkPrincipalUnits (tag : string, k : Nf.t, pr : Nf.prime_ideal, e : int) =
        let
          val (grp, gens) = Ideal.principalUnits (k, pr, e)
          val cyc = AbelianGroup.invariants grp
          val ord = AbelianGroup.order grp
          val expOrd = powIntInf (powIntInf (#p pr, #f pr), e - 1)
          val pr1 = Ideal.fromPrime (k, pr)
          val prE = Ideal.pow (k, pr1, z e)
        in
          Expect.eq IntInf.toString (tag ^ "-order", expOrd, fn () => ord);
          Expect.eq Int.toString (tag ^ "-gens-len", List.length cyc, fn () => List.length gens);
          Expect.that (tag ^ "-gens-in-1+pr",
            List.all (fn g =>
              isIntegralElt g andalso
              inIdeal (k, pr1, Nf.eltSub (k, g, Nf.one k))) gens);
          Expect.that (tag ^ "-gens-pow-in-1+pr^e",
            List.all (fn (g, d) =>
              inIdeal (k, prE, Nf.eltSub (k, Nf.eltPow (k, g, d), Nf.one k)))
              (ListPair.zip (gens, cyc)))
        end

      val p2I = hd (Ideal.primeDec (kI, z 2, NONE))
      val p2S5 = hd (Ideal.primeDec (kS5, z 2, NONE))
      val p5S5 = hd (Ideal.primeDec (kS5, z 5, NONE))
      val p2Z8 = hd (Ideal.primeDec (kZ8, z 2, NONE))
    in
      checkPrincipalUnits ("Qi-pr2-e1", kI, p2I, 1);
      checkPrincipalUnits ("Qi-pr2-e2", kI, p2I, 2);
      checkPrincipalUnits ("Qi-pr2-e4", kI, p2I, 4);
      checkPrincipalUnits ("Z8-pr2-e2", kZ8, p2Z8, 2);
      checkPrincipalUnits ("Z8-pr2-e5", kZ8, p2Z8, 5);
      checkPrincipalUnits ("Z8-pr2-e6", kZ8, p2Z8, 6);
      checkPrincipalUnits ("QS5-pr2-e2", kS5, p2S5, 2);
      checkPrincipalUnits ("QS5-pr5-e3", kS5, p5S5, 3);
      checkPrincipalUnits ("Dedekind-pr2-e3", kDed, hd (Ideal.primeDec (kDed, z 2, NONE)), 3)
    end

  (* ---- 6c. Galois Frobenius & Ramification groups ---- *)
  fun testGalois () =
    let
      val {kS5, kI, kZ8, ...} = makeFields ()

      val galI = Nf.galoisConj kI
      val p2I = hd (Ideal.primeDec (kI, z 2, NONE))
      val p3I = hd (Ideal.primeDec (kI, z 3, NONE))
      val p5I = hd (Ideal.primeDec (kI, z 5, NONE))
      val frob3I = Ideal.frobenius (kI, galI, p3I)
      val frob5I = Ideal.frobenius (kI, galI, p5I)
      val ram2I = Ideal.ramGroups (kI, galI, p2I)
      val ram3I = Ideal.ramGroups (kI, galI, p3I)

      val galS5 = Nf.galoisConj kS5
      val p2S5 = hd (Ideal.primeDec (kS5, z 2, NONE))
      val p5S5 = hd (Ideal.primeDec (kS5, z 5, NONE))
      val p11S5 = hd (Ideal.primeDec (kS5, z 11, NONE))
      val frob2S5 = Ideal.frobenius (kS5, galS5, p2S5)
      val frob11S5 = Ideal.frobenius (kS5, galS5, p11S5)
      val ram5S5 = Ideal.ramGroups (kS5, galS5, p5S5)

      val galZ8 = Nf.galoisConj kZ8
      val p2Z8 = hd (Ideal.primeDec (kZ8, z 2, NONE))
      val p3Z8 = hd (Ideal.primeDec (kZ8, z 3, NONE))
      val p5Z8 = hd (Ideal.primeDec (kZ8, z 5, NONE))
      val p17Z8 = hd (Ideal.primeDec (kZ8, z 17, NONE))
      val frob3Z8 = Ideal.frobenius (kZ8, galZ8, p3Z8)
      val frob5Z8 = Ideal.frobenius (kZ8, galZ8, p5Z8)
      val frob17Z8 = Ideal.frobenius (kZ8, galZ8, p17Z8)
      val ram2Z8 = Ideal.ramGroups (kZ8, galZ8, p2Z8)
      val ram3Z8 = Ideal.ramGroups (kZ8, galZ8, p3Z8)

      fun checkFrobAction (tag : string, k : Nf.t, autos : RatPoly.t list,
                           pr : Nf.prime_ideal, frob : Perm.t, testElt : Nf.elt) =
        let
          val qNorm = powIntInf (#p pr, #f pr)
          val idPr = Ideal.fromPrime (k, pr)
          val rhs = Nf.eltPow (k, testElt, qNorm)
          val hasFrobAuto =
            List.exists (fn sigma =>
              inIdeal (k, idPr, Nf.eltSub (k, Nf.galoisApply (k, sigma, testElt), rhs))) autos
        in
          Expect.eq Int.toString (tag ^ "-perm-order", #f pr,
            fn () => IntInf.toInt (Perm.order frob));
          Expect.that (tag ^ "-frob-auto-exists", hasFrobAuto)
        end
    in
      checkFrobAction ("Qi-p3", kI, galI, p3I, frob3I, algInt (kI, [1, 2]));
      checkFrobAction ("Qi-p5", kI, galI, p5I, frob5I, algInt (kI, [2, 1]));
      checkFrobAction ("QS5-p2", kS5, galS5, p2S5, frob2S5, algInt (kS5, [0, 1]));
      checkFrobAction ("QS5-p11", kS5, galS5, p11S5, frob11S5, algInt (kS5, [1, 1]));
      checkFrobAction ("Z8-p3", kZ8, galZ8, p3Z8, frob3Z8, algInt (kZ8, [1, 1, 0, 0]));
      checkFrobAction ("Z8-p5", kZ8, galZ8, p5Z8, frob5Z8, algInt (kZ8, [1, 0, 1, 0]));
      checkFrobAction ("Z8-p17", kZ8, galZ8, p17Z8, frob17Z8, algInt (kZ8, [0, 1, 0, 0]));
      Expect.that ("Z8-frob3-ne-frob5", frob3Z8 <> frob5Z8);

      (* Qi at p=2: wild ramification e=2 -> |G_0| = 2, |G_1| = 2, sum(|G_i|-1) = 2 = v_2(4) *)
      Expect.that ("Qi-ram2-sizes",
        List.length ram2I >= 2 andalso
        List.length (List.nth (ram2I, 0)) = 2 andalso
        List.length (List.nth (ram2I, 1)) = 2 andalso
        List.foldl (fn (g, acc) => acc + List.length g - 1) 0 ram2I = 2);
      Expect.that ("Qi-ram3-trivial",
        List.all (fn g => List.length g = 1) ram3I);
      (* QS5 at p=5: tame ramification e=2 -> |G_0| = 2, sum(|G_i|-1) = 1 = v_5(5) *)
      Expect.that ("QS5-ram5-tame",
        List.length ram5S5 >= 1 andalso
        List.length (List.nth (ram5S5, 0)) = 2 andalso
        List.foldl (fn (g, acc) => acc + List.length g - 1) 0 ram5S5 = 1);
      (* Z8 at p=2: wild ramification e=4 -> [4, 4, 2, 2], sum(|G_i|-1) = 8 = v_2(256) *)
      Expect.that ("Z8-ram2-wild-chain",
        List.length ram2Z8 >= 4 andalso
        List.length (List.nth (ram2Z8, 0)) = 4 andalso
        List.length (List.nth (ram2Z8, 1)) = 4 andalso
        List.length (List.nth (ram2Z8, 2)) = 2 andalso
        List.length (List.nth (ram2Z8, 3)) = 2 andalso
        List.foldl (fn (g, acc) => acc + List.length g - 1) 0 ram2Z8 = 8);
      Expect.that ("Z8-ram2-descending",
        let
          fun checkChain (g1 :: (rest as g2 :: _)) =
                List.all (fn p => List.exists (fn p2 => p = p2) g1) g2 andalso
                checkChain rest
            | checkChain _ = true
        in
          checkChain ram2Z8
        end);
      Expect.that ("Z8-ram3-trivial",
        List.all (fn g => List.length g = 1) ram3Z8)
    end

  (* ---- 6d. Ideal enumeration: list & listArch ---- *)
  fun testEnumeration () =
    let
      val {kQ, kS5, kI, kDed, kZ8, ...} = makeFields ()

      fun checkList (tag : string, k : Nf.t, bound : int, expCounts : int list) =
        let
          val vec = Ideal.list (k, bound)
          val offset = if Vector.length vec = bound then 1 else 0
        in
          Expect.that (tag ^ "-len",
            Vector.length vec = bound orelse Vector.length vec = bound + 1);
          Expect.that (tag ^ "-counts-and-norms",
            List.all (fn n =>
              let
                val idx = n - offset
                val idls = Vector.sub (vec, idx)
                val expC = List.nth (expCounts, n - 1)
                fun allDistinct [] = true
                  | allDistinct (x :: xs) =
                      not (List.exists (fn y => y = x) xs) andalso allDistinct xs
              in
                List.length idls = expC andalso
                allDistinct idls andalso
                List.all (fn idl =>
                  isIntegralIdeal (k, idl) andalso
                  Ideal.norm (k, idl) = R.fromInt n) idls
              end) (List.tabulate (List.length expCounts, fn i => i + 1)))
        end

      val listS5 = Ideal.list (kS5, 11)
      val archMaskS5 = Vector.fromList [true, false]
      val listArchS5 = Ideal.listArch (kS5, listS5, archMaskS5)
    in
      checkList ("Q-list", kQ, 10, [1, 1, 1, 1, 1, 1, 1, 1, 1, 1]);
      checkList ("Qi-list", kI, 10, [1, 1, 0, 1, 2, 0, 0, 1, 1, 2]);
      checkList ("QS5-list", kS5, 11, [1, 0, 0, 1, 1, 0, 0, 0, 1, 0, 2]);
      checkList ("Dedekind-list", kDed, 4, [1, 3, 0, 6]);
      checkList ("Z8-list", kZ8, 9, [1, 1, 0, 1, 0, 0, 0, 1, 2]);

      Expect.eq Int.toString ("QS5-listArch-len", Vector.length listS5,
        fn () => Vector.length listArchS5);
      Expect.that ("QS5-listArch-valid-bids",
        List.all (fn idx =>
          let
            val origs = Vector.sub (listS5, idx)
            val pairs = Vector.sub (listArchS5, idx)
          in
            List.length origs = List.length pairs andalso
            ListPair.all (fn (idl, (idl2, b)) =>
              idl = idl2 andalso
              AbelianGroup.order (Ideal.bidGroup b) =
              AbelianGroup.order (Ideal.bidGroup (Ideal.star (kS5, (idl, archMaskS5))))) (origs, pairs)
          end) (List.tabulate (Vector.length listS5, fn i => i)))
    end

  (* ---- 7. Error handling ---- *)
  fun testErrors () =
    let
      val {kS5, kI, kDed, ...} = makeFields ()
      val id0 = Ideal.fromInt (kI, z 0)
      val id2 = Ideal.fromInt (kI, z 2)
      val id6 = Ideal.fromInt (kI, z 6)
      val badPrime : Nf.prime_ideal = {
        p = z 4, gen = algInt (kI, [4]), e = 1, f = 1, antiUniformizer = Nf.one kI
      }
      val badPrimeZero : Nf.prime_ideal = {
        p = z 0, gen = Nf.zero kI, e = 1, f = 1, antiUniformizer = Nf.one kI
      }
      val p2I = hd (Ideal.primeDec (kI, z 2, NONE))
      val p3I = hd (Ideal.primeDec (kI, z 3, NONE))
    in
      expectMathError ("err-addToOne-not-coprime", MathError.Domain,
        fn () => Ideal.addToOne (kI, [id2, id6]));
      expectMathError ("err-addToOne-empty", MathError.Domain,
        fn () => Ideal.addToOne (kI, []));

      expectAnyMathError ("err-inv-zero", [MathError.DivByZero, MathError.Domain],
        fn () => Ideal.inv (kI, id0));
      expectAnyMathError ("err-divI-zero", [MathError.DivByZero, MathError.Domain],
        fn () => Ideal.divI (kI, id2, id0));
      expectAnyMathError ("err-pow-zero-neg", [MathError.DivByZero, MathError.Domain],
        fn () => Ideal.pow (kI, id0, z ~1));

      expectAnyMathError ("err-primeDec-composite-4", [MathError.NotPrime, MathError.Domain],
        fn () => Ideal.primeDec (kI, z 4, NONE));
      expectAnyMathError ("err-primeDec-1", [MathError.NotPrime, MathError.Domain],
        fn () => Ideal.primeDec (kI, z 1, NONE));
      expectAnyMathError ("err-primeDec-0", [MathError.NotPrime, MathError.Domain],
        fn () => Ideal.primeDec (kI, z 0, NONE));
      expectAnyMathError ("err-primeDec-neg", [MathError.NotPrime, MathError.Domain],
        fn () => Ideal.primeDec (kI, z ~3, NONE));

      expectAnyMathError ("err-valAt-bad-prime", [MathError.NotPrime, MathError.Domain],
        fn () => Ideal.valAt (kI, id2, badPrime));
      expectAnyMathError ("err-valAt-zero-prime", [MathError.NotPrime, MathError.Domain],
        fn () => Ideal.valAt (kI, id2, badPrimeZero));
      expectAnyMathError ("err-valAt-zero-ideal", [MathError.Domain, MathError.DivByZero],
        fn () => Ideal.valAt (kI, id0, p2I));
      expectAnyMathError ("err-factor-zero-ideal", [MathError.Domain, MathError.DivByZero],
        fn () => Ideal.factor (kI, id0));

      expectMathError ("err-isPower-nonpos-exp", MathError.Domain,
        fn () => Ideal.isPower (kI, id2, 0));
      Expect.that ("isPower-zero-ideal-is-SOME-zero",
        Ideal.isPower (kI, id0, 2) = SOME id0);

      expectAnyMathError ("err-coprime-zero-i2", [MathError.Domain, MathError.DivByZero],
        fn () => Ideal.coprime (kI, id2, id0));
      expectMathError ("err-appr-zero-ideal", MathError.Domain,
        fn () => Ideal.appr (kI, id0));

      expectMathError ("err-chinese-conflict", MathError.Domain,
        fn () => Ideal.chinese (kI, [(p3I, 1, Nf.zero kI), (p3I, 1, Nf.one kI)], NONE));
      expectAnyMathError ("err-chinese-bad-arch-len", [MathError.Domain, MathError.DimensionMismatch],
        fn () => Ideal.chinese (kS5, [(hd (Ideal.primeDec (kS5, z 3, NONE)), 1, Nf.one kS5)],
          SOME (Vector.fromList [1])));

      expectMathError ("err-min-zero", MathError.Domain,
        fn () => Ideal.min (kI, id0, NONE));
      expectAnyMathError ("err-red-zero", [MathError.Domain, MathError.DivByZero],
        fn () => Ideal.red (kI, id0, NONE));

      expectMathError ("err-star-zero-ideal", MathError.Domain,
        fn () => Ideal.star (kI, (id0, Vector.fromList [])));
      expectAnyMathError ("err-star-bad-arch-len", [MathError.Domain, MathError.DimensionMismatch],
        fn () => Ideal.star (kS5, (Ideal.fromInt (kS5, z 3), Vector.fromList [true])));

      expectMathError ("err-principalUnits-e0", MathError.Domain,
        fn () => Ideal.principalUnits (kI, p2I, 0));
      expectMathError ("err-frobenius-ramified", MathError.Domain,
        fn () => Ideal.frobenius (kI, Nf.galoisConj kI, p2I));
      expectMathError ("err-frobenius-non-galois", MathError.Domain,
        fn () => Ideal.frobenius (kDed, Nf.galoisConj kDed, hd (Ideal.primeDec (kDed, z 2, NONE))));
      expectMathError ("err-ramGroups-non-galois", MathError.Domain,
        fn () => Ideal.ramGroups (kDed, Nf.galoisConj kDed, hd (Ideal.primeDec (kDed, z 2, NONE))));
      expectMathError ("err-log-noncoprime", MathError.Domain,
        fn () =>
          let
            val b5 = Ideal.star (kI, (Ideal.fromInt (kI, z 5), Vector.fromList []))
          in
            Ideal.log (kI, algInt (kI, [2, 1]), b5)
          end)
    end

  (* ---- 8. Regressions for 80c05a0e (large CRT/star/log, zero-ideal addToOne, multi-prime twoElt) ---- *)
  fun testRegLargeCrtAndStar () =
    let
      val {kS5, ...} = makeFields ()
      (* Totally real cyclic cubic Q(2 cos(2pi/7)): x^3 - x^2 - 2x + 1, disc = 49, r1 = 3 *)
      val pZeta7Plus = intPoly [1, ~2, ~1, 1]
      val kZ7p = Nf.init {poly = pZeta7Plus, prec = 128, partialMaxOrder = false}
      (* Totally real S3 cubic x^3 - 4x + 1, disc = 229, r1 = 3 *)
      val pCubic229 = intPoly [1, ~4, 0, 1]
      val kC229 = Nf.init {poly = pCubic229, prec = 128, partialMaxOrder = false}

      fun eltPowModIdeal (k : Nf.t, base : Nf.elt, exp : IntInf.int, idl : Ideal.t) : Nf.elt =
        let
          val (m, d) = Ideal.toMatrix idl
          fun red x = if d = z 1 then Nf.eltReduce (k, x, m) else x
          fun go (b, e, acc) =
            if e = z 0 then acc
            else
              let
                val acc' = if IntInf.rem (e, z 2) = z 1 then red (Nf.eltMul (k, acc, b)) else acc
                val e' = IntInf.quot (e, z 2)
              in
                if e' = z 0 then acc'
                else go (red (Nf.eltMul (k, b, b)), e', acc')
              end
        in
          go (red base, exp, Nf.one k)
        end

      fun verifyStarAndLog (tag : string, k : Nf.t, modl : Ideal.modulus, testElts : Nf.elt list) =
        let
          val step = ref "star"
        in
          let
            val (idl, archMask) = modl
            val b = Ideal.star (k, modl)
            val _ = step := "bidGroup"
            val grp = Ideal.bidGroup b
            val cyc = AbelianGroup.invariants grp
            val _ = step := "bidGens"
            val gens = Ideal.bidGens b
            val r = List.length cyc
            val r1 = #1 (Nf.sign k)
            val activePlaces = List.filter (fn idx => Vector.sub (archMask, idx))
              (List.tabulate (r1, fn i => i))
            val expOrd = IntInf.* (idealPhi (k, idl), powIntInf (z 2, countTrue archMask))
          in
            Expect.eq IntInf.toString (tag ^ "-order", expOrd, fn () => AbelianGroup.order grp);
            Expect.eq Int.toString (tag ^ "-gens-len", r, fn () => List.length gens);
            step := "log-basis";
            Expect.that (tag ^ "-gens-log-basis",
              List.all (fn i =>
                Ideal.log (k, List.nth (gens, i), b) =
                List.tabulate (r, fn j => if i = j then z 1 else z 0))
                (List.tabulate (r, fn i => i)));
            step := "log-inversion";
            Expect.that (tag ^ "-log-inversion",
              List.all (fn x =>
                let
                  val lx = Ideal.log (k, x, b)
                  val reconMod = List.foldl (fn ((g, c), acc) =>
                    let
                      val pw = eltPowModIdeal (k, g, c, idl)
                      val (m, d) = Ideal.toMatrix idl
                      val prod = Nf.eltMul (k, acc, pw)
                    in
                      if d = z 1 then Nf.eltReduce (k, prod, m) else prod
                    end) (Nf.one k) (ListPair.zip (gens, lx))
                  val sx = Nf.eltSign (k, x)
                  fun reconSignAt idx =
                    List.foldl (fn ((g, c), accSgn) =>
                      if IntInf.rem (c, z 2) = z 0 then accSgn
                      else accSgn * Vector.sub (Nf.eltSign (k, g), idx))
                      1 (ListPair.zip (gens, lx))
                in
                  List.length lx = r andalso
                  inIdeal (k, idl, Nf.eltSub (k, x, reconMod)) andalso
                  List.all (fn idx => Vector.sub (sx, idx) = reconSignAt idx) activePlaces
                end) testElts)
          end
          handle e => Expect.fail (tag ^ " at " ^ !step ^ ": raised " ^ exnName e ^ " (" ^ exnMessage e ^ ")")
        end

      fun verifyChineseSigns (tag : string, k : Nf.t,
                              congs : (Nf.prime_ideal * int * Nf.elt) list,
                              signs : int vector) =
        let
          val x = Ideal.chinese (k, congs, SOME signs)
        in
          Expect.that (tag ^ "-integral", isIntegralElt x);
          Expect.that (tag ^ "-congs",
            List.all (fn (pr, e, a) =>
              inIdeal (k, Ideal.pow (k, Ideal.fromPrime (k, pr), z e), Nf.eltSub (k, x, a)))
              congs);
          Expect.that (tag ^ "-signs", Nf.eltSign (k, x) = signs)
        end
        handle e => Expect.fail (tag ^ ": raised " ^ exnName e ^ " (" ^ exnMessage e ^ ")")

      val prsBigZ7p = Ideal.primeDec (kZ7p, valOf (IntInf.fromString "1000000033"), NONE)
      val prBigZ7p = hd prsBigZ7p
      val prsBigC229 = Ideal.primeDec (kC229, valOf (IntInf.fromString "1000000007"), NONE)
      val prBigC229 = hd prsBigC229

      val pr2Z7p = hd (Ideal.primeDec (kZ7p, z 2, NONE))
      val pr3Z7p = hd (Ideal.primeDec (kZ7p, z 3, NONE))
      val pr5Z7p = hd (Ideal.primeDec (kZ7p, z 5, NONE))
      val modZ7pBig =
        Ideal.factorBack (kZ7p,
          [(Ideal.fromPrime (kZ7p, pr2Z7p), 10),
           (Ideal.fromPrime (kZ7p, pr3Z7p), 6),
           (Ideal.fromPrime (kZ7p, pr5Z7p), 5)])
      val archAll3 = Vector.fromList [true, true, true]

      val pr5S5 = hd (Ideal.primeDec (kS5, z 5, NONE))
      val archAll2 = Vector.fromList [true, true]
      val modS5Pow12 = Ideal.pow (kS5, Ideal.fromPrime (kS5, pr5S5), z 12)
    in
      Expect.eq Int.toString ("Z7p-big-inert-f3", 3, fn () => #f prBigZ7p);
      verifyChineseSigns ("Z7p-prB^4-signs-1m1p", kZ7p,
        [(prBigZ7p, 4, algInt (kZ7p, [12345, ~6789, 42]))],
        Vector.fromList [1, ~1, 1]);
      verifyChineseSigns ("Z7p-prB^4-signs-m1p1m1", kZ7p,
        [(prBigZ7p, 4, algInt (kZ7p, [987654321, 111, ~222]))],
        Vector.fromList [~1, 1, ~1]);
      verifyChineseSigns ("C229-1e9p7^4-signs-1m1p", kC229,
        [(prBigC229, 4, algInt (kC229, [7, ~11, 13]))],
        Vector.fromList [1, ~1, 1]);

      verifyChineseSigns ("Z7p-composite-signs-1m1p", kZ7p,
        [(pr2Z7p, 10, algInt (kZ7p, [1, 3, 5])),
         (pr3Z7p, 6, algInt (kZ7p, [~2, 1, 4])),
         (pr5Z7p, 5, algInt (kZ7p, [3, ~1, 2]))],
        Vector.fromList [1, ~1, 1]);
      verifyStarAndLog ("Z7p-pr2^10-pr3^6-pr5^5-arch", kZ7p,
        (modZ7pBig, archAll3),
        [algInt (kZ7p, [~1]),
         algInt (kZ7p, [1, 30, 0]),
         algInt (kZ7p, [~7, 0, 30]),
         algInt (kZ7p, [11, ~30, 60])]);

      verifyChineseSigns ("QS5-pr5^30-signs-1m1", kS5,
        [(pr5S5, 30, algInt (kS5, [1234567, ~7654321]))],
        Vector.fromList [1, ~1]);
      verifyChineseSigns ("QS5-pr5^30-signs-m11", kS5,
        [(pr5S5, 30, algInt (kS5, [1234567, ~7654321]))],
        Vector.fromList [~1, 1]);
      verifyStarAndLog ("QS5-pr5^12-arch", kS5,
        (modS5Pow12, archAll2),
        [algInt (kS5, [~1]),
         algInt (kS5, [1, 1]),
         algInt (kS5, [~1, 1]),
         algInt (kS5, [7, 3])])
    end

  fun testRegAddToOneZeroAndTwoElt () =
    let
      val {kS5, kI, kM5, kDed, kZ8, ...} = makeFields ()
      val pZeta7Plus = intPoly [1, ~2, ~1, 1]
      val kZ7p = Nf.init {poly = pZeta7Plus, prec = 128, partialMaxOrder = false}
      val pr2Z7p = hd (Ideal.primeDec (kZ7p, z 2, NONE))
      val pr3Z7p = hd (Ideal.primeDec (kZ7p, z 3, NONE))
      val pr5Z7p = hd (Ideal.primeDec (kZ7p, z 5, NONE))
      val modZ7pBig =
        Ideal.factorBack (kZ7p,
          [(Ideal.fromPrime (kZ7p, pr2Z7p), 10),
           (Ideal.fromPrime (kZ7p, pr3Z7p), 6),
           (Ideal.fromPrime (kZ7p, pr5Z7p), 5)])
      val pr5S5 = hd (Ideal.primeDec (kS5, z 5, NONE))
      val modS5Pow12 = Ideal.pow (kS5, Ideal.fromPrime (kS5, pr5S5), z 12)

      (* 2. addToOne with zero ideals *)
      fun verifyAddToOneZero (tag : string, k : Nf.t, idls : Ideal.t list) =
        let
          val es = Ideal.addToOne (k, idls)
        in
          Expect.eq Int.toString (tag ^ "-len", List.length idls, fn () => List.length es);
          Expect.that (tag ^ "-membership",
            ListPair.all (fn (idl, e) => inIdeal (k, idl, e)) (idls, es));
          Expect.that (tag ^ "-sum-1",
            List.foldl (fn (e, acc) => Nf.eltAdd (k, acc, e)) (Nf.zero k) es = Nf.one k)
        end
        handle e => Expect.fail (tag ^ ": raised " ^ exnName e ^ " (" ^ exnMessage e ^ ")")

      (* 3. twoElt on multi-prime / fractional / CRT-fallback ideals *)
      fun verifyTwoElt (tag : string, k : Nf.t, h : Ideal.t) =
        let
          val (a, b) = Ideal.twoElt (k, h)
          val idA = Ideal.hnf (k, [eltFromRat (k, a)])
          val idB = Ideal.hnf (k, [b])
          val recon = Ideal.add (k, idA, idB)
        in
          Expect.that (tag ^ "-add-hnf=h", recon = h);
          Expect.that (tag ^ "-fromTwoElt=h",
            Ideal.fromTwoElt (k, eltFromRat (k, a), b) = h);
          Expect.eq R.toString (tag ^ "-norm-gcd=norm-h",
            Ideal.norm (k, h), fn () => Ideal.norm (k, recon));
          Expect.that (tag ^ "-a-b-in-h",
            inIdeal (k, h, eltFromRat (k, a)) andalso inIdeal (k, h, b))
        end
        handle e => Expect.fail (tag ^ ": raised " ^ exnName e ^ " (" ^ exnMessage e ^ ")")

      val p2Ded = Ideal.primeDec (kDed, z 2, NONE)
      val p3Ded = hd (Ideal.primeDec (kDed, z 3, NONE))
      val p5Ded = hd (Ideal.primeDec (kDed, z 5, NONE))
      val p7Ded = hd (Ideal.primeDec (kDed, z 7, NONE))
      val hDedMulti = Ideal.factorBack (kDed,
        [(Ideal.fromPrime (kDed, List.nth (p2Ded, 0)), 2),
         (Ideal.fromPrime (kDed, List.nth (p2Ded, 1)), 1),
         (Ideal.fromPrime (kDed, List.nth (p2Ded, 2)), 3),
         (Ideal.fromPrime (kDed, p3Ded), 1),
         (Ideal.fromPrime (kDed, p5Ded), 2)])
      val hDedFrac = Ideal.factorBack (kDed,
        [(Ideal.fromPrime (kDed, List.nth (p2Ded, 0)), 3),
         (Ideal.fromPrime (kDed, p3Ded), ~2),
         (Ideal.fromPrime (kDed, p5Ded), 1),
         (Ideal.fromPrime (kDed, p7Ded), ~1)])

      val p2Z8 = hd (Ideal.primeDec (kZ8, z 2, NONE))
      val p3Z8 = Ideal.primeDec (kZ8, z 3, NONE)
      val p5Z8 = Ideal.primeDec (kZ8, z 5, NONE)
      val p17Z8 = Ideal.primeDec (kZ8, z 17, NONE)
      val hZ8Multi = Ideal.factorBack (kZ8,
        [(Ideal.fromPrime (kZ8, p2Z8), 5),
         (Ideal.fromPrime (kZ8, List.nth (p3Z8, 0)), 2),
         (Ideal.fromPrime (kZ8, List.nth (p5Z8, 1)), 1),
         (Ideal.fromPrime (kZ8, List.nth (p17Z8, 0)), 1),
         (Ideal.fromPrime (kZ8, List.nth (p17Z8, 2)), 2)])
      val hZ8Frac = Ideal.divI (kZ8, hZ8Multi, Ideal.fromInt (kZ8, z 15))

      val p2M5 = hd (Ideal.primeDec (kM5, z 2, NONE))
      val p3M5 = Ideal.primeDec (kM5, z 3, NONE)
      val p7M5 = Ideal.primeDec (kM5, z 7, NONE)
      val hM5Multi = Ideal.factorBack (kM5,
        [(Ideal.fromPrime (kM5, p2M5), 1),
         (Ideal.fromPrime (kM5, List.nth (p3M5, 0)), 2),
         (Ideal.fromPrime (kM5, List.nth (p7M5, 1)), 1)])
      val hM5Frac = Ideal.divI (kM5, hM5Multi, Ideal.fromInt (kM5, z 6))
    in
      verifyAddToOneZero ("Qi-zero-unit", kI, [Ideal.fromInt (kI, z 0), Ideal.fromInt (kI, z 1)]);
      verifyAddToOneZero ("Qi-unit-zero", kI, [Ideal.fromInt (kI, z 1), Ideal.fromInt (kI, z 0)]);
      verifyAddToOneZero ("Ded-zero-p2-p3", kDed,
        [Ideal.fromInt (kDed, z 0),
         Ideal.fromPrime (kDed, List.nth (p2Ded, 0)),
         Ideal.fromPrime (kDed, p3Ded)]);
      verifyAddToOneZero ("Z8-p3a-zero-p5b", kZ8,
        [Ideal.fromPrime (kZ8, List.nth (p3Z8, 0)),
         Ideal.fromInt (kZ8, z 0),
         Ideal.fromPrime (kZ8, List.nth (p5Z8, 1))]);
      expectMathError ("err-addToOne-zero-zero", MathError.Domain,
        fn () => Ideal.addToOne (kI, [Ideal.fromInt (kI, z 0), Ideal.fromInt (kI, z 0)]));
      expectMathError ("err-addToOne-single-zero", MathError.Domain,
        fn () => Ideal.addToOne (kI, [Ideal.fromInt (kI, z 0)]));
      expectMathError ("err-addToOne-zero-nonunit", MathError.Domain,
        fn () => Ideal.addToOne (kI, [Ideal.fromInt (kI, z 0), Ideal.fromInt (kI, z 2)]));
      expectMathError ("err-addToOne-zero-2-6", MathError.Domain,
        fn () => Ideal.addToOne (kI,
          [Ideal.fromInt (kI, z 0), Ideal.fromInt (kI, z 2), Ideal.fromInt (kI, z 6)]));

      verifyTwoElt ("Dedekind-multi", kDed, hDedMulti);
      verifyTwoElt ("Dedekind-frac", kDed, hDedFrac);
      verifyTwoElt ("Z8-multi", kZ8, hZ8Multi);
      verifyTwoElt ("Z8-frac", kZ8, hZ8Frac);
      verifyTwoElt ("M5-multi", kM5, hM5Multi);
      verifyTwoElt ("M5-frac", kM5, hM5Frac);
      verifyTwoElt ("Z7p-big-multi", kZ7p, modZ7pBig);
      verifyTwoElt ("QS5-pr5^12", kS5, modS5Pow12)
    end

  fun testRegPrimeDecSqrtM23Zeta3 () =
    let
      (* Q(sqrt(-23), zeta_3): x^4 - x^3 - 5*x^2 - 6*x + 36, index = 30 *)
      val pSqrtM23Zeta3 = intPoly [36, ~6, ~5, ~1, 1]
      val k = Nf.init {poly = pSqrtM23Zeta3, prec = 128, partialMaxOrder = false}

      fun checkP (pInt : int) =
        let
          val p = z pInt
          val tag = "M23Z3-p" ^ Int.toString pInt
          val prs = Ideal.primeDec (k, p, NONE)
          val sumEF = List.foldl (fn (pr, acc) => acc + #e pr * #f pr) 0 prs
          val pIdl = Ideal.fromInt (k, p)
          val recon = Ideal.factorBack (k,
            List.map (fn pr => (Ideal.fromPrime (k, pr), #e pr)) prs)
          fun allDistinct [] = true
            | allDistinct (x :: xs) =
                not (List.exists (fn y => y = x) xs) andalso allDistinct xs
          val primeIdls = List.map (fn pr => Ideal.fromPrime (k, pr)) prs
        in
          Expect.eq Int.toString (tag ^ "-sum-ef", 4, fn () => sumEF);
          Expect.that (tag ^ "-distinct-primes", allDistinct primeIdls);
          Expect.that (tag ^ "-recon-p*OK", recon = pIdl);
          Expect.that (tag ^ "-all-isMaximal",
            List.all (fn pr =>
              case Ideal.isMaximal (k, Ideal.fromPrime (k, pr)) of
                NONE => false
              | SOME pr2 => primeIdealEq (k, pr, pr2)) prs);
          Expect.that (tag ^ "-all-valAt-p",
            List.all (fn pr => Ideal.valAt (k, pIdl, pr) = #e pr) prs)
        end
    in
      Expect.eq Int.toString ("M23Z3-deg", 4, fn () => Nf.degree k);
      Expect.eq IntInf.toString ("M23Z3-index-30", z 30, fn () => Nf.index k);
      List.app checkP [2, 3, 5, 7, 23]
    end

  fun testAuditRegressions () =
    let
      val {kS5, kDed, ...} = makeFields ()
      val okDed = Ideal.fromInt (kDed, z 1)
      val okS5 = Ideal.fromInt (kS5, z 1)
      val prsDed2 = Ideal.primeDec (kDed, z 2, NONE)
      val p2Elt = algInt (kDed, [2])
      val () =
        (Expect.eq Int.toString ("reg-Ded-p2-count", 3, fn () => List.length prsDed2);
         Expect.that ("reg-Ded-p2-exact-twoElt-and-vals",
           List.all (fn pr =>
             Ideal.fromTwoElt (kDed, p2Elt, #gen pr) = Ideal.fromPrime (kDed, pr)
             andalso Nf.eltVal (kDed, #gen pr, pr) = SOME 1
             andalso List.all (fn other =>
               other = pr orelse Nf.eltVal (kDed, #gen pr, other) = SOME 0) prsDed2)
             prsDed2))

      (* Ideal.pow unit fast path & huge non-unit budget *)
      val pr0 = hd prsDed2
      val pr0Idl = Ideal.fromPrime (kDed, pr0)
      val () =
        (Expect.that ("reg-pow-unit-huge",
           Ideal.pow (kDed, okDed, IntInf.<< (z 1, 0w80)) = okDed);
         expectMathError ("reg-pow-nonunit-budget", MathError.Budget,
           fn () => Ideal.pow (kDed, pr0Idl, z 2000000)))

      (* Int.minInt safety for isPower and redModPower *)
      val () =
        case Int.minInt of
          NONE => ()
        | SOME minI =>
            (Expect.that ("reg-isPower-minInt-unit",
               Ideal.isPower (kDed, okDed, minI) = SOME okDed);
             Expect.that ("reg-isPower-minInt-prime",
               not (Option.isSome (Ideal.isPower (kDed, pr0Idl, minI))));
             Expect.that ("reg-redModPower-minInt-unit",
               Ideal.redModPower (kDed, okDed, minI) = Nf.one kDed))

      (* Ideal.star with idealMod = O_K and archimedean places *)
      val bidArchOnly = Ideal.star (kS5, (okS5, Vector.fromList [true, true]))
      val gensArch = Ideal.bidGens bidArchOnly
      val () =
        (Expect.eq IntInf.toString ("reg-star-archOnly-ord", z 4,
           fn () => AbelianGroup.order (Ideal.bidGroup bidArchOnly));
         Expect.eq Int.toString ("reg-star-archOnly-ngens", 2,
           fn () => List.length gensArch);
         Expect.that ("reg-star-archOnly-gen0-log",
           Ideal.log (kS5, List.nth (gensArch, 0), bidArchOnly) = [z 1, z 0]);
         Expect.that ("reg-star-archOnly-gen1-log",
           Ideal.log (kS5, List.nth (gensArch, 1), bidArchOnly) = [z 0, z 1]))

      (* Budget guards *)
      val () =
        (expectMathError ("reg-principalUnits-budget", MathError.Budget,
           fn () => Ideal.principalUnits (kDed, pr0, 2000));
         expectMathError ("reg-list-budget", MathError.Budget,
           fn () => Ideal.list (kS5, 3000000)))
    in
      ()
    end

  val tests =
    Test.describe "math/nf/ideal"
      [Test.it "construction-and-inspection" testConstructionAndInspection,
       Test.it "arithmetic" testArithmetic,
       Test.it "prime-dec-and-factor" testPrimeDecAndFactor,
       Test.it "crt-and-appr" testCRTAndAppr,
       Test.it "lll-reduction" testLLLReduction,
       Test.it "ray-units" testRayUnits,
       Test.it "principal-units" testPrincipalUnits,
       Test.it "galois-frob-ram" testGalois,
       Test.it "enumeration" testEnumeration,
       Test.it "errors" testErrors,
       Test.it "reg-large-crt-and-star" testRegLargeCrtAndStar,
       Test.it "reg-addToOne-zero-and-twoElt" testRegAddToOneZeroAndTwoElt,
       Test.it "reg-primeDec-sqrtm23-zeta3" testRegPrimeDecSqrtM23Zeta3,
       Test.it "audit-regressions" testAuditRegressions]
end

structure IdealTestMain =
  Main (struct val name = "math/nf/ideal" val tests = IdealTest.tests end)
val () = IdealTestMain.main ()
