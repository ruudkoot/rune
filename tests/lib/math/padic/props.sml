(* libraries: test/unit test/property rational math/algebra math/nt math/poly math/padic *)
(* QuickCheck property laws for lib/math/padic:
   1. Padic field axioms (a * inv a = 1 + O(p^k), add/mul associativity, commutativity, distributivity).
   2. Padic ultrametric inequality v_p(a + b) >= min(v_p(a), v_p(b)).
   3. Padic log(exp(p*x)) = p*x for odd primes p >= 3.
   4. Padic teichmuller(a)^p = teichmuller(a) for odd primes p >= 3.
   5. Q_p[x] Euclidean division (PolyCtx.divRem) and PadicPoly.padicAppr Hensel root lift residual. *)
structure PadicPropsTests =
struct
  structure R = Rational
  structure P = Padic
  structure PP = PadicPoly
  structure PC = PolyCtx
  structure IP = IntPoly

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun absPrec (x : P.t) : int = P.valuation x + P.relPrec x

  fun agrees (f : P.field, a : P.t, b : P.t, minPrec : int) : bool =
    let
      val d = P.sub (f, a, b)
    in
      P.valuation d >= minPrec
    end

  fun evalIntPolyPadic (f : P.field, poly : IP.t, x : P.t, prec : int) : P.t =
    let
      val cs = IP.toCoeffs poly
      val deg = IP.degree poly
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val ci = Vector.sub (cs, i)
            val cPadic = if ci = z 0 then P.zero (f, prec) else P.fromInt (f, ci, prec)
          in
            go (i - 1, P.add (f, P.mul (f, acc, x), cPadic))
          end
    in
      if deg < 0 then P.zero (f, prec)
      else go (deg, P.zero (f, prec))
    end

  (* Law 1: Padic field axioms *)
  fun lawPadicFieldAxioms () =
    let
      val primes = Vector.fromList [2, 3, 5, 7, 11]
      val genQ = Gen.pair (Gen.intRange (~200, 200), Gen.intRange (1, 100))
      val gen = Gen.pair (Gen.elements primes, Gen.triple (genQ, genQ, genQ))
      fun show (p, ((n1, d1), (n2, d2), (n3, d3))) =
        "p=" ^ Int.toString p ^ " (" ^
        Int.toString n1 ^ "/" ^ Int.toString d1 ^ ", " ^
        Int.toString n2 ^ "/" ^ Int.toString d2 ^ ", " ^
        Int.toString n3 ^ "/" ^ Int.toString d3 ^ ")"
    in
      runProp ("padic-field-axioms", 100,
        Prop.forAllGen (gen, show) (fn (pi, ((n1, d1), (n2, d2), (n3, d3))) =>
          let
            val f = P.makeField (z pi)
            val k = 12
            val a = P.fromRat (f, R.make (z n1, z d1), k)
            val b = P.fromRat (f, R.make (z n2, z d2), k)
            val c = P.fromRat (f, R.make (z n3, z d3), k)
            val one = P.fromInt (f, z 1, k)
            fun eqSide (lhs, rhs) =
              agrees (f, lhs, rhs, Int.min (absPrec lhs, absPrec rhs) - 1)
            val addAssoc = eqSide (P.add (f, P.add (f, a, b), c), P.add (f, a, P.add (f, b, c)))
            val addComm = eqSide (P.add (f, a, b), P.add (f, b, a))
            val addInv = P.isZero (P.add (f, a, P.neg (f, a)))
            val mulAssoc = eqSide (P.mul (f, P.mul (f, a, b), c), P.mul (f, a, P.mul (f, b, c)))
            val mulComm = eqSide (P.mul (f, a, b), P.mul (f, b, a))
            val distrib = eqSide (P.mul (f, a, P.add (f, b, c)),
                                  P.add (f, P.mul (f, a, b), P.mul (f, a, c)))
            val invOk =
              P.isZero a orelse
              agrees (f, P.mul (f, a, P.inv (f, a)), one, k)
          in
            Prop.holds (addAssoc andalso addComm andalso addInv andalso
                        mulAssoc andalso mulComm andalso distrib andalso invOk)
          end))
    end

  (* Law 2: Ultrametric inequality v_p(a + b) >= min(v_p(a), v_p(b)) *)
  fun lawPadicUltrametric () =
    let
      val primes = Vector.fromList [2, 3, 5, 7, 11]
      val genQ = Gen.pair (Gen.intRange (~500, 500), Gen.intRange (1, 125))
      val gen = Gen.pair (Gen.elements primes, Gen.pair (genQ, genQ))
      fun show (p, ((n1, d1), (n2, d2))) =
        "p=" ^ Int.toString p ^ " (" ^
        Int.toString n1 ^ "/" ^ Int.toString d1 ^ ", " ^
        Int.toString n2 ^ "/" ^ Int.toString d2 ^ ")"
    in
      runProp ("padic-ultrametric", 120,
        Prop.forAllGen (gen, show) (fn (pi, ((n1, d1), (n2, d2))) =>
          let
            val f = P.makeField (z pi)
            val k = 12
            val a = P.fromRat (f, R.make (z n1, z d1), k)
            val b = P.fromRat (f, R.make (z n2, z d2), k)
            val sum = P.add (f, a, b)
            val va = P.valuation a
            val vb = P.valuation b
            val vs = P.valuation sum
            val minV = Int.min (va, vb)
            val strictOk =
              if P.isZero a orelse P.isZero b orelse va = vb then true
              else if Int.abs (va - vb) < k then vs = minV
              else true
          in
            Prop.holds (vs >= minV andalso strictOk)
          end))
    end

  (* Law 3: log(exp(p*x)) = p*x for p >= 3 *)
  fun lawPadicLogExp () =
    let
      val oddPrimes = Vector.fromList [3, 5, 7, 11, 13]
      val gen = Gen.pair (Gen.elements oddPrimes, Gen.pair (Gen.intRange (~200, 200), Gen.intRange (1, 60)))
      fun show (p, (n, d)) =
        "p=" ^ Int.toString p ^ " x=" ^ Int.toString n ^ "/" ^ Int.toString d
    in
      runProp ("padic-log-exp", 80,
        Prop.forAllGen (gen, show) (fn (pi, (n, d)) =>
          let
            val p = z pi
            val f = P.makeField p
            val k = 12
            val dSafe = if IntInf.rem (z d, p) = z 0 then z d + z 1 else z d
            val x = P.fromRat (f, R.make (z n, dSafe), k)
            val px = P.mul (f, P.fromInt (f, p, k), x)
            val rt = P.log (f, P.exp (f, px))
          in
            Prop.holds (agrees (f, rt, px, k))
          end))
    end

  (* Law 4: teichmuller(a)^p = teichmuller(a) for p >= 3 *)
  fun lawPadicTeichmuller () =
    let
      val oddPrimes = Vector.fromList [3, 5, 7, 11, 13]
      val gen = Gen.pair (Gen.elements oddPrimes, Gen.intRange (~200, 200))
      fun show (p, a) = "p=" ^ Int.toString p ^ " a=" ^ Int.toString a
    in
      runProp ("padic-teichmuller", 80,
        Prop.forAllGen (gen, show) (fn (pi, ai) =>
          let
            val p = z pi
            val f = P.makeField p
            val k = 10
            val a0 = if IntInf.rem (z ai, p) = z 0 then z ai + z 1 else z ai
            val a = P.fromInt (f, a0, k)
            val t = P.teichmuller (f, a)
            val one = P.fromInt (f, z 1, k)
            val tp = P.pow (f, t, p)
            val tpm1 = P.pow (f, t, IntInf.- (p, z 1))
          in
            Prop.holds (agrees (f, tp, t, k) andalso agrees (f, tpm1, one, k))
          end))
    end

  (* Law 5: Q_p[x] Euclidean division and PadicPoly.padicAppr Hensel lift residual *)
  fun lawQpPolyDivAndHensel () =
    let
      val primes = Vector.fromList [3, 5, 7, 11]
      val genCoeffs = Gen.listOf (Gen.intRange (1, 4)) (Gen.intRange (~15, 15))
      val gen = Gen.triple (
        Gen.elements primes,
        Gen.pair (genCoeffs, genCoeffs),
        Gen.triple (Gen.intRange (~10, 10), Gen.intRange (~10, 10), Gen.intRange (~10, 10))
      )
      fun show (p, (cs1, cs2), (r0, c0, c1)) =
        "p=" ^ Int.toString p ^ " r0=" ^ Int.toString r0 ^
        " c=(" ^ Int.toString c0 ^ "," ^ Int.toString c1 ^ ")"
    in
      runProp ("padic-poly-div-hensel", 60,
        Prop.forAllGen (gen, show) (fn (pi, (cs1, cs2), (r0i, c0i, c1i)) =>
          let
            val p = z pi
            val f = P.makeField p
            val prec = 12
            val vf = P.valuedFieldCtx (f, prec)
            val fctx = #field vf
            val rctx = #ring fctx
            fun toQpPoly cs =
              PC.normalize rctx (Vector.fromList (List.map (fn n => P.fromInt (f, z n, prec)) cs))
            val pa = toQpPoly cs1
            val pbRaw = toQpPoly (cs2 @ [1])
            val (q, r) = PC.divRem fctx (pa, pbRaw)
            val recon = PC.add rctx (PC.mul rctx (q, pbRaw), r)
            val maxLen = Int.max (Vector.length pa, Vector.length recon)
            fun getCoeff (v, idx) =
              if idx < Vector.length v then Vector.sub (v, idx) else P.zero (f, prec)
            val divOk =
              PC.degree r < PC.degree pbRaw andalso
              List.all (fn idx =>
                agrees (f, getCoeff (pa, idx), getCoeff (recon, idx), prec - 3))
                (List.tabulate (maxLen, fn idx => idx))

            val r0 = z r0i
            val g0Val = IntInf.+ (IntInf.+ (z c0i, IntInf.* (z c1i, r0)), IntInf.* (r0, r0))
            val c0Adj = if IntInf.rem (g0Val, p) = z 0 then z c0i + z 1 else z c0i
            val gPoly = IP.fromCoeffs (Vector.fromList [c0Adj, z c1i, z 1])
            val linPoly = IP.fromCoeffs (Vector.fromList [IntInf.~ r0, z 1])
            val fPoly = IP.mul (linPoly, gPoly)
            val approxRoot = P.fromInt (f, r0, 1)
            val lifted = PP.padicAppr (f, fPoly, approxRoot, prec)
            val henselOk =
              not (List.null lifted) andalso
              List.all (fn rt =>
                P.valuation (evalIntPolyPadic (f, fPoly, rt, prec)) >= prec) lifted
          in
            Prop.holds (divOk andalso henselOk)
          end))
    end

  val tests =
    Test.describe "math/padic/props"
      [Test.it "law-padic-field-axioms" lawPadicFieldAxioms,
       Test.it "law-padic-ultrametric" lawPadicUltrametric,
       Test.it "law-padic-log-exp" lawPadicLogExp,
       Test.it "law-padic-teichmuller" lawPadicTeichmuller,
       Test.it "law-qppoly-div-hensel" lawQpPolyDivAndHensel]
end

structure PadicPropsTestsMain =
  Main (struct val name = "math/padic/props" val tests = PadicPropsTests.tests end)
val () = PadicPropsTestsMain.main ()
