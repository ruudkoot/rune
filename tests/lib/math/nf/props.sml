(* libraries: test/unit test/property rational math/algebra math/nt math/poly math/linalg math/realinf math/nf *)
(* QuickCheck property laws for lib/math/nf:
   1. Nf trace linearity & norm multiplicativity N(a*b) = N(a)*N(b).
   2. Ideal norm multiplicativity N(I*J) = N(I)*N(J) & I*J = (I+J)*(I cap J).
   3. Bnf.isPrincipal reconstructs principal generator up to units.
   4. Galois.group subgroup Lagrange order & character orthogonality <chi_i, chi_j> = delta_{ij}. *)
structure NfPropsTests =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 60,
        maxDiscards = cases * 5,
        maxShrinks = 500,
        exhaustiveBelow = 0,
        smallScope = 12
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun intPoly (cs : int list) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.fromList (List.map z cs))

  fun intPolyDesc (cs : int list) : IntPoly.t =
    IntPoly.fromDescCoeffs (List.map z cs)

  val nfFields : Nf.t vector = Vector.fromList [
    Nf.init {poly = intPoly [5, 0, 1], prec = 64, partialMaxOrder = false},
    Nf.init {poly = intPoly [~2, 0, 1], prec = 64, partialMaxOrder = false},
    Nf.init {poly = intPoly [~2, 0, 0, 1], prec = 64, partialMaxOrder = false},
    Nf.init {poly = intPoly [~1, ~1, 0, 1], prec = 64, partialMaxOrder = false}
  ]

  val bnfFields : Bnf.t vector = Vector.fromList [
    Bnf.init {poly = intPoly [5, 0, 1], prec = 64, tech = NONE},
    Bnf.init {poly = intPoly [23, 0, 1], prec = 64, tech = NONE},
    Bnf.init {poly = intPoly [~2, 0, 1], prec = 64, tech = NONE},
    Bnf.init {poly = intPoly [~2, 0, 0, 1], prec = 64, tech = NONE}
  ]

  fun mkElt (k : Nf.t, seed : int, denMax : int, forceNonZero : bool) : Nf.elt =
    let
      val d = Nf.degree k
      val cs = Vector.tabulate (d, fn i =>
        let
          val num = ((seed * (i + 7) + i * 31 + 13) mod 11) - 5
          val den = ((seed + i * 17) mod denMax) + 1
        in
          q (num, den)
        end)
      val allZero = Vector.all R.isZero cs
      val csFinal =
        if forceNonZero andalso allZero then
          Vector.tabulate (d, fn i => if i = 0 then R.one else R.zero)
        else cs
    in
      Nf.fromCoords csFinal
    end

  (* Law 1: Nf trace linearity, norm multiplicativity, and algToBasis/basisToAlg roundtrip *)
  fun lawNfTraceNorm () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length nfFields - 1),
                            Gen.pair (Gen.intRange (1, 10000), Gen.intRange (1, 10000)),
                            Gen.pair (Gen.intRange (~6, 6), Gen.intRange (1, 4)))
      fun show (fi, (sa, sb), (cn, cd)) =
        "fi=" ^ Int.toString fi ^ " sa=" ^ Int.toString sa ^ " sb=" ^ Int.toString sb ^
        " c=" ^ Int.toString cn ^ "/" ^ Int.toString cd
    in
      runProp ("nf-trace-norm", 60,
        Prop.forAllGen (gen, show) (fn (fi, (sa, sb), (cn, cd)) =>
          let
            val k = Vector.sub (nfFields, fi)
            val a = mkElt (k, sa, 3, false)
            val b = mkElt (k, sb, 3, false)
            val cRat = q (cn, cd)
            val cElt = Nf.algToBasis (k, RatPoly.const cRat)
            val trAddOk =
              Nf.eltTrace (k, Nf.eltAdd (k, a, b)) = R.+ (Nf.eltTrace (k, a), Nf.eltTrace (k, b))
            val trScaleOk =
              Nf.eltTrace (k, Nf.eltMul (k, cElt, a)) = R.* (cRat, Nf.eltTrace (k, a))
            val normMulOk =
              Nf.eltNorm (k, Nf.eltMul (k, a, b)) = R.* (Nf.eltNorm (k, a), Nf.eltNorm (k, b))
            val roundtripOk =
              Nf.algToBasis (k, Nf.basisToAlg (k, a)) = a
          in
            Prop.holds (trAddOk andalso trScaleOk andalso normMulOk andalso roundtripOk)
          end))
    end

  (* Law 2: Ideal norm multiplicativity N(I*J) = N(I)*N(J) and I*J = (I+J)*(I cap J) *)
  fun lawIdealNormAndGcdLcm () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length nfFields - 1),
                            Gen.pair (Gen.intRange (1, 10000), Gen.intRange (1, 10000)),
                            Gen.pair (Gen.intRange (1, 10000), Gen.intRange (1, 10000)))
      fun show (fi, (sa1, sa2), (sb1, sb2)) =
        "fi=" ^ Int.toString fi ^ " sa=(" ^ Int.toString sa1 ^ "," ^ Int.toString sa2 ^
        ") sb=(" ^ Int.toString sb1 ^ "," ^ Int.toString sb2 ^ ")"
    in
      runProp ("nf-ideal-norm-gcd-lcm", 50,
        Prop.forAllGen (gen, show) (fn (fi, (sa1, sa2), (sb1, sb2)) =>
          let
            val k = Vector.sub (nfFields, fi)
            val a1 = mkElt (k, sa1, 2, true)
            val a2 = mkElt (k, sa2, 2, true)
            val b1 = mkElt (k, sb1, 2, true)
            val b2 = mkElt (k, sb2, 2, true)
            val i1 = Ideal.hnf (k, [a1, a2])
            val i2 = Ideal.hnf (k, [b1, b2])
            val prod = Ideal.mul (k, i1, i2)
            val sumI = Ideal.add (k, i1, i2)
            val intI = Ideal.intersect (k, i1, i2)
            val normOk =
              Ideal.norm (k, prod) = R.* (Ideal.norm (k, i1), Ideal.norm (k, i2))
            val gcdLcmOk =
              prod = Ideal.mul (k, sumI, intI)
            val commOk =
              sumI = Ideal.add (k, i2, i1) andalso intI = Ideal.intersect (k, i2, i1)
          in
            Prop.holds (normOk andalso gcdLcmOk andalso commOk)
          end))
    end

  (* Law 3: Bnf.isPrincipal reconstructs principal generator up to units *)
  fun lawBnfIsPrincipal () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length bnfFields - 1),
                            Gen.intRange (1, 10000),
                            Gen.intRange (0, 5))
      fun show (bi, s, clPow) =
        "bi=" ^ Int.toString bi ^ " seed=" ^ Int.toString s ^ " clPow=" ^ Int.toString clPow
    in
      runProp ("nf-bnf-isPrincipal", 40,
        Prop.forAllGen (gen, show) (fn (bi, s, clPow) =>
          let
            val b = Vector.sub (bnfFields, bi)
            val k = Bnf.nf b
            val alpha = mkElt (k, s, 2, true)
            val princIdl = Ideal.hnf (k, [alpha])
            val res = Bnf.isPrincipal (b, princIdl)
            val princOk =
              List.all (fn c => c = z 0) (#classCoords res) andalso
              (case #generator res of
                 NONE => false
               | SOME g =>
                   Ideal.hnf (k, [g]) = princIdl andalso
                   Option.isSome (Bnf.isUnit (b, Nf.eltDiv (k, g, alpha))))
            val {group = clGrp, gens = clGens} = Bnf.classGroup b
            val cyc = AbelianGroup.invariants clGrp
            val nonPrincOk =
              case (clGens, cyc) of
                (g0 :: _, c0 :: _) =>
                  let
                    val e = IntInf.rem (z clPow, c0)
                    val idl = Ideal.mul (k, princIdl, Ideal.pow (k, g0, e))
                    val r2 = Bnf.isPrincipal (b, idl)
                  in
                    if e = z 0 then
                      Option.isSome (#generator r2) andalso List.all (fn x => x = z 0) (#classCoords r2)
                    else
                      #generator r2 = NONE andalso not (List.all (fn x => x = z 0) (#classCoords r2))
                  end
              | _ => true
          in
            Prop.holds (princOk andalso nonPrincOk)
          end))
    end

  (* Law 4: Galois subgroup Lagrange orders & character orthogonality <chi_i, chi_j> = delta_{ij} *)
  val galEntries : {g : Galois.t, ct : Galois.char_table, subs : Galois.subgroup list} vector =
    let
      fun mkEntry gOpt =
        let
          val ct = Galois.charTable 128 gOpt
          val subs = Galois.subgroups gOpt
        in
          {g = gOpt, ct = ct, subs = subs}
        end
      val gC5 = Option.valOf (Galois.init (intPolyDesc [1, 1, ~4, ~3, 3, 1], NONE))
      val gV4 = Option.valOf (Galois.init (intPolyDesc [1, 0, 0, 0, 1], NONE))
      val gS3 = Option.valOf (Galois.init (intPolyDesc [1, 0, 0, 0, 0, 0, 108], NONE))
      val gD4 = Galois.splittingInit (intPolyDesc [1, 0, 0, 0, ~2], NONE)
      val gA4 = Galois.splittingInit (intPolyDesc [1, 0, 0, 8, 12], NONE)
    in
      Vector.fromList [mkEntry gC5, mkEntry gV4, mkEntry gS3, mkEntry gD4, mkEntry gA4]
    end

  fun lawGaloisSubgroupAndCharOrtho () =
    let
      val prec = 128
      val tol = RB.fromRational prec (q (1, 1000000000))
      val gen = Gen.triple (Gen.intRange (0, Vector.length galEntries - 1),
                            Gen.intRange (0, 20),
                            Gen.intRange (0, 20))
      fun show (gi, ri, rj) =
        "gi=" ^ Int.toString gi ^ " i=" ^ Int.toString ri ^ " j=" ^ Int.toString rj
    in
      runProp ("nf-galois-subgroup-char-ortho", 60,
        Prop.forAllGen (gen, show) (fn (gi, ri, rj) =>
          let
            val entry = Vector.sub (galEntries, gi)
            val g = #g entry
            val ct = #ct entry
            val subs = #subs entry
            val ord = Galois.order g
            val classes = #conjClasses ct
            val tbl = #table ct
            val k = List.length classes
            val i = ri mod k
            val j = rj mod k
            val classSizes = Vector.fromList (List.map List.length classes)
            val rowI = Vector.sub (tbl, i)
            val rowJ = Vector.sub (tbl, j)
            fun innerProd () =
              let
                fun go (c, acc) =
                  if c >= k then acc
                  else
                    let
                      val sz = CB.fromInt (Vector.sub (classSizes, c))
                      val term = CB.mul prec (sz, CB.mul prec (Vector.sub (rowI, c), CB.conj (Vector.sub (rowJ, c))))
                    in
                      go (c + 1, CB.add prec (acc, term))
                    end
              in
                CB.divide prec (go (0, CB.zero), CB.fromInt ord)
              end
            val ip = innerProd ()
            val expected = if i = j then CB.one else CB.zero
            val orthoOk = RB.provablyLt (CB.abs prec (CB.sub prec (ip, expected)), tol)
            val subOk =
              if List.null subs then false
              else
                let
                  val sub = List.nth (subs, (ri + rj) mod List.length subs)
                  val subOrd = List.foldl (fn (x, acc) => x * acc) 1 (#orders sub)
                in
                  subOrd > 0 andalso (ord mod subOrd = 0)
                end
            val grpLenOk = List.length (Galois.group g) = ord
          in
            Prop.holds (orthoOk andalso subOk andalso grpLenOk)
          end))
    end

  val tests =
    Test.describe "math/nf/props"
      [Test.it "law-nf-trace-norm" lawNfTraceNorm,
       Test.it "law-ideal-norm-gcd-lcm" lawIdealNormAndGcdLcm,
       Test.it "law-bnf-isPrincipal" lawBnfIsPrincipal,
       Test.it "law-galois-subgroup-char-ortho" lawGaloisSubgroupAndCharOrtho]
end

structure NfPropsTestsMain =
  Main (struct val name = "math/nf/props" val tests = NfPropsTests.tests end)
val () = NfPropsTestsMain.main ()
