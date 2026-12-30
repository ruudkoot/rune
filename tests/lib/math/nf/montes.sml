(* libraries: test/unit rational random math/algebra math/nt math/poly math/linalg math/realinf math/nf *)
(* Pillar 5 acceptance tests for Montes OM algorithm & non-maximal orders (Magma V2.30 H39). *)

structure MontesTest =
struct
  structure R = Rational
  structure M = Montes

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun descPoly (cs : int list) : IntPoly.t =
    IntPoly.fromDescCoeffs (List.map z cs)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.that (label ^ ": wrong error kind (" ^ MathError.kindToString kind ^ ": " ^ msg ^ ")", false)

  fun sortEF (ps : (int * int) list) : (int * int) list =
    let
      fun cmp ((e1, f1), (e2, f2)) =
        case Int.compare (e1, e2) of
          EQUAL => Int.compare (f1, f2)
        | ord => ord
      fun insert (x, []) = [x]
        | insert (x, y :: ys) = if cmp (x, y) = GREATER then y :: insert (x, ys) else x :: y :: ys
    in
      List.foldl insert [] ps
    end

  fun efListToString (ps : (int * int) list) : string =
    "[" ^ String.concatWith ", " (List.map (fn (e, f) => "(" ^ Int.toString e ^ "," ^ Int.toString f ^ ")") ps) ^ "]"

  fun testDedekindNonMonogenicCubic () =
    (* Dedekind's famous non-monogenic cubic: x^3 - x^2 - 2x - 8, essential disc divisor p = 2 *)
    let
      val f = descPoly [1, ~1, ~2, ~8]
      val dec2 = M.primeDecomposition (f, z 2)
      val ef2 = sortEF (List.map (fn e => (#ramIndex e, #inertiaDeg e)) dec2)
      val () = Expect.eq efListToString ("dedekind-p2-dec", [(1, 1), (1, 1), (1, 1)], fn () => ef2)

      val pmax2 = M.pMaximalOrder (f, z 2)
      val () = Expect.that ("dedekind-p2-certified", #certified pmax2)
      val () = Expect.eq IntInf.toString ("dedekind-p2-index", z 2, fn () => #index pmax2)
      val () = Expect.eq IntInf.toString ("dedekind-p2-disc", z ~503, fn () => #disc pmax2)
      val () = Expect.eq IntInf.toString ("dedekind-p2-poldisc", z ~2012, fn () => #polyDisc pmax2)

      val gmax = M.maximalOrder f
      val () = Expect.that ("dedekind-global-certified", #certified gmax)
      val () = Expect.eq IntInf.toString ("dedekind-global-index", z 2, fn () => #index gmax)
      val () = Expect.eq IntInf.toString ("dedekind-global-disc", z ~503, fn () => #disc gmax)

      (* Cross-check primeDecompositionNf: product of prime ideals = 2*O_K *)
      val k = Nf.init {poly = f, prec = 128, partialMaxOrder = false}
      val decNf = M.primeDecompositionNf (k, z 2)
      val () = Expect.eq Int.toString ("dedekind-nf-count", 3, fn () => List.length decNf)
      val prodIdl = List.foldl (fn (entry, acc) =>
        case #ideal entry of
          SOME idl => Ideal.mul (k, acc, idl)
        | NONE => acc) (Ideal.fromInt (k, z 1)) decNf
      val () = Expect.that ("dedekind-prod-is-2", prodIdl = Ideal.fromInt (k, z 2))
      val () = Expect.that ("dedekind-all-matched-nf-primes",
        List.all (fn e => Option.isSome (#primeIdeal e)) decNf)
    in
      ()
    end

  fun testHighIndexAndHigherOrderMontes () =
    (* Cross-checked directly against live PARI/GP 2.15.4 *)
    let
      (* 1. x^4 + 4x^2 + 1: monogenic, disc = 2304, index = 1 *)
      val f1 = descPoly [1, 0, 4, 0, 1]
      val m1 = M.maximalOrder f1
      val () = Expect.that ("f1-certified", #certified m1)
      val () = Expect.eq IntInf.toString ("f1-disc", z 2304, fn () => #disc m1)
      val () = Expect.eq IntInf.toString ("f1-index", z 1, fn () => #index m1)

      (* 2. x^3 - 19 at p = 3: dec = [(1,1),(2,1)], disc = ~1083, index = 3 *)
      val f2 = descPoly [1, 0, 0, ~19]
      val dec2 = M.primeDecomposition (f2, z 3)
      val ef2 = sortEF (List.map (fn e => (#ramIndex e, #inertiaDeg e)) dec2)
      val () = Expect.eq efListToString ("x3-19-p3-dec", [(1, 1), (2, 1)], fn () => ef2)
      val m2 = M.maximalOrder f2
      val () = Expect.that ("x3-19-certified", #certified m2)
      val () = Expect.eq IntInf.toString ("x3-19-disc", z ~1083, fn () => #disc m2)
      val () = Expect.eq IntInf.toString ("x3-19-index", z 3, fn () => #index m2)

      (* 3. x^4 - 2*7^4 at p = 7: huge index 7^6 = 117649, disc = ~2048 *)
      val f3 = IntPoly.fromDescCoeffs [z 1, z 0, z 0, z 0, IntInf.~ (IntInf.* (z 2, IntInf.pow (z 7, 4)))]
      val dec3 = M.primeDecomposition (f3, z 7)
      val ef3 = sortEF (List.map (fn e => (#ramIndex e, #inertiaDeg e)) dec3)
      val () = Expect.eq efListToString ("x4-2*7^4-p7-dec", [(1, 1), (1, 1), (1, 2)], fn () => ef3)
      val pm3 = M.pMaximalOrder (f3, z 7)
      val () = Expect.that ("x4-2*7^4-p7-certified", #certified pm3)
      val () = Expect.eq IntInf.toString ("x4-2*7^4-p7-index", IntInf.pow (z 7, 6), fn () => #index pm3)
      val () = Expect.eq IntInf.toString ("x4-2*7^4-p7-disc", z ~2048, fn () => #disc pm3)

      (* 4. Order-2 Newton polygon splitting: (x^2 + 3)^2 + 3^5 at p = 3 *)
      val x2p3 = descPoly [1, 0, 3]
      val f4 = IntPoly.add (IntPoly.mul (x2p3, x2p3), IntPoly.const (IntInf.pow (z 3, 5)))
      val dec4 = M.primeDecomposition (f4, z 3)
      val ef4 = sortEF (List.map (fn e => (#ramIndex e, #inertiaDeg e)) dec4)
      val () = Expect.eq efListToString ("ord2-p3-dec", [(2, 1), (2, 1)], fn () => ef4)
      val () = Expect.that ("ord2-p3-depth-ge-2",
        List.all (fn e => #omOrder (#omType e) >= 2) dec4)
      val pm4 = M.pMaximalOrder (f4, z 3)
      val () = Expect.that ("ord2-p3-certified", #certified pm4)
      val () = Expect.eq IntInf.toString ("ord2-p3-index", IntInf.pow (z 3, 5), fn () => #index pm4)
      val g4 = M.maximalOrder f4
      val () = Expect.that ("ord2-global-certified", #certified g4)
      val () = Expect.eq IntInf.toString ("ord2-global-index", z 972, fn () => #index g4)
      val () = Expect.eq IntInf.toString ("ord2-global-disc", z 4032, fn () => #disc g4)

      (* 5. Order-3 wild ramification at p = 2: (x^2 + 2)^2 + 2^5 *)
      val x2p2 = descPoly [1, 0, 2]
      val f5 = IntPoly.add (IntPoly.mul (x2p2, x2p2), IntPoly.const (IntInf.pow (z 2, 5)))
      val dec5 = M.primeDecomposition (f5, z 2)
      val ef5 = sortEF (List.map (fn e => (#ramIndex e, #inertiaDeg e)) dec5)
      val () = Expect.eq efListToString ("ord3-p2-dec", [(4, 1)], fn () => ef5)
      val () = Expect.that ("ord3-p2-depth-ge-2",
        List.all (fn e => #omOrder (#omType e) >= 2) dec5)
      val g5 = M.maximalOrder f5
      val () = Expect.that ("ord3-global-certified", #certified g5)
      val () = Expect.eq IntInf.toString ("ord3-global-index", z 192, fn () => #index g5)

      (* 6. Order-2 huge index 5^13: (x^2 + 5)^3 + 5^7 at p = 5 (PARI index = 4 * 5^13 = 4882812500) *)
      val x2p5 = descPoly [1, 0, 5]
      val f6 = IntPoly.add (IntPoly.pow (x2p5, 3), IntPoly.const (IntInf.pow (z 5, 7)))
      val dec6 = M.primeDecomposition (f6, z 5)
      val ef6 = sortEF (List.map (fn e => (#ramIndex e, #inertiaDeg e)) dec6)
      val () = Expect.eq efListToString ("ord2-5^13-p5-dec", [(6, 1)], fn () => ef6)
      val pm6 = M.pMaximalOrder (f6, z 5)
      val () = Expect.that ("ord2-5^13-certified", #certified pm6)
      val () = Expect.eq IntInf.toString ("ord2-5^13-index", IntInf.pow (z 5, 13), fn () => #index pm6)

      (* 7. Inert prime: x^2 + 1 at p = 3 *)
      val f7 = descPoly [1, 0, 1]
      val dec7 = M.primeDecomposition (f7, z 3)
      val ef7 = sortEF (List.map (fn e => (#ramIndex e, #inertiaDeg e)) dec7)
      val () = Expect.eq efListToString ("inert-p3-dec", [(1, 2)], fn () => ef7)
    in
      ()
    end

  fun testNonMaximalOrdersAndPicard () =
    (* Cross-checked against PARI quadclassunit *)
    let
      (* 1. Z[sqrt(-23)] <= O_{Q(sqrt(-23))}, index 2, disc = -92, |Pic| = 3 *)
      val bnf23 = Bnf.certify (Bnf.init {poly = descPoly [1, 0, 23], prec = 128, tech = NONE})
      val k23 = Bnf.nf bnf23
      val ord23 = M.equationOrder k23
      val () = Expect.eq IntInf.toString ("zsqrt-23-index", z 2, fn () => M.orderIndex ord23)
      val () = Expect.eq IntInf.toString ("zsqrt-23-disc", z ~92, fn () => M.orderDisc ord23)
      val {maxIdeal = f23, ...} = M.conductor ord23
      val () = Expect.that ("zsqrt-23-cond-is-2", f23 = Ideal.fromInt (k23, z 2))
      val pic23 = M.picardGroup (bnf23, ord23)
      val () = Expect.eq IntInf.toString ("zsqrt-23-pic-order", z 3, fn () => AbelianGroup.order (#group pic23))
      val g23 = List.hd (#gens pic23)
      val () = Expect.that ("zsqrt-23-gen-inv", M.isInvertibleIdeal (ord23, g23))
      val () = Expect.that ("zsqrt-23-gen-not-princ", not (Option.isSome (#isPrincipal pic23 g23)))
      val g23Cube = M.ordIdealMul (ord23, g23, M.ordIdealMul (ord23, g23, g23))
      val () =
        case #isPrincipal pic23 g23Cube of
          SOME alpha =>
            Expect.that ("zsqrt-23-cube-witness",
              M.ordIdealEqual (M.ordIdealFromGens (ord23, [alpha]), g23Cube))
        | NONE => Expect.that ("zsqrt-23-cube-should-be-princ", false)

      (* 2. Z[2*sqrt(-5)] <= Z[sqrt(-5)], index 2, disc = -80, |Pic| = 4 (PARI quadclassunit(-80)=4) *)
      val bnf5 = Bnf.certify (Bnf.init {poly = descPoly [1, 0, 5], prec = 128, tech = NONE})
      val k5 = Bnf.nf bnf5
      val ord80 = M.orderFromConductor (k5, z 2)
      val () = Expect.eq IntInf.toString ("z2sqrt-5-index", z 2, fn () => M.orderIndex ord80)
      val () = Expect.eq IntInf.toString ("z2sqrt-5-disc", z ~80, fn () => M.orderDisc ord80)
      val pic80 = M.picardGroup (bnf5, ord80)
      val () = Expect.eq IntInf.toString ("z2sqrt-5-pic-order", z 4, fn () => AbelianGroup.order (#group pic80))
      (* Singular prime P = (2, 2*sqrt(-5)) is non-invertible with multiplicator ring O_K *)
      val twoElt = Nf.algToBasis (k5, RatPoly.const (R.fromInt 2))
      val twoSq5 = Nf.algToBasis (k5, RatPoly.fromCoeffs (Vector.fromList [R.zero, R.fromInt 2]))
      val singP = M.ordIdealFromGens (ord80, [twoElt, twoSq5])
      val () = Expect.that ("z2sqrt-5-sing-not-inv", not (M.isInvertibleIdeal (ord80, singP)))
      val multRing = M.multiplicatorRing (ord80, singP)
      val () = Expect.that ("z2sqrt-5-mult-is-max", M.isMaximalOrder multRing)

      (* 3. Z[3*i] <= Z[i], index 3, disc = -36, |Pic| = 2 (PARI quadclassunit(-36)=2) *)
      val bnfI = Bnf.certify (Bnf.init {poly = descPoly [1, 0, 1], prec = 128, tech = NONE})
      val kI = Bnf.nf bnfI
      val threeI = Nf.algToBasis (kI, RatPoly.fromCoeffs (Vector.fromList [R.zero, R.fromInt 3]))
      val ord36 = M.suborder (kI, [threeI])
      val () = Expect.eq IntInf.toString ("z3i-index", z 3, fn () => M.orderIndex ord36)
      val () = Expect.eq IntInf.toString ("z3i-disc", z ~36, fn () => M.orderDisc ord36)
      val pic36 = M.picardGroup (bnfI, ord36)
      val () = Expect.eq IntInf.toString ("z3i-pic-order", z 2, fn () => AbelianGroup.order (#group pic36))
      val g36 = List.hd (#gens pic36)
      val () = Expect.that ("z3i-gen-inv", M.isInvertibleIdeal (ord36, g36))
      val () = Expect.that ("z3i-gen-not-princ", not (Option.isSome (#isPrincipal pic36 g36)))
      val g36Sq = M.ordIdealMul (ord36, g36, g36)
      val () =
        case #isPrincipal pic36 g36Sq of
          SOME alpha =>
            Expect.that ("z3i-sq-witness",
              M.ordIdealEqual (M.ordIdealFromGens (ord36, [alpha]), g36Sq))
        | NONE => Expect.that ("z3i-sq-should-be-princ", false)

      (* 4. Real quadratic non-maximal order Z[2*sqrt(2)] (infinite unit group!): |Pic| = 1 *)
      val bnf2 = Bnf.certify (Bnf.init {poly = descPoly [1, 0, ~2], prec = 128, tech = NONE})
      val k2 = Bnf.nf bnf2
      val ord32 = M.orderFromConductor (k2, z 2)
      val pic32 = M.picardGroup (bnf2, ord32)
      val () = Expect.eq IntInf.toString ("z2sqrt2-pic-order", z 1, fn () => AbelianGroup.order (#group pic32))

      (* 5. Non-monogenic cubic equation order Z[theta] <= O_K for Dedekind's cubic x^3 - x^2 - 2x - 8 *)
      val bnfDed = Bnf.certify (Bnf.init {poly = descPoly [1, ~1, ~2, ~8], prec = 128, tech = NONE})
      val kDed = Bnf.nf bnfDed
      val ordDed = M.equationOrder kDed
      val () = Expect.eq IntInf.toString ("ded-eq-index", z 2, fn () => M.orderIndex ordDed)
      val () = Expect.eq IntInf.toString ("ded-eq-disc", z ~2012, fn () => M.orderDisc ordDed)
      val picDed = M.picardGroup (bnfDed, ordDed)
      val () = Expect.eq IntInf.toString ("ded-eq-pic-order", z 1, fn () => AbelianGroup.order (#group picDed))
    in
      ()
    end

  fun testErrors () =
    let
      val red = descPoly [1, 0, ~1]
      val irr = descPoly [1, 0, 1]
      val () = expectMathError ("not-prime", MathError.NotPrime, fn () => M.omTypes (irr, z 4))
      val () = expectMathError ("reducible", MathError.NotIrreducible, fn () => M.maximalOrder red)
      val () = expectMathError ("non-monic", MathError.Domain, fn () => M.maximalOrder (descPoly [2, 0, 1]))
    in
      ()
    end

  val tests =
    Test.describe "math/nf/montes"
      [Test.it "dedekind-non-monogenic-cubic" testDedekindNonMonogenicCubic,
       Test.it "high-index-and-higher-order-montes" testHighIndexAndHigherOrderMontes,
       Test.it "non-maximal-orders-and-picard" testNonMaximalOrdersAndPicard,
       Test.it "errors" testErrors]
end

structure MontesTestMain =
  Main (struct val name = "math/nf/montes" val tests = MontesTest.tests end)
val () = MontesTestMain.main ()
