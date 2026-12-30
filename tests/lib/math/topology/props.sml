(* libraries: test/unit test/property collections random rational math/algebra math/nt math/poly math/realinf sparse/exact math/linalg math/topology *)
(* QuickCheck property laws for lib/math/topology (`SimplicialCpx`). *)

structure TopologyPropsTests =
struct
  structure SC = SimplicialCpx
  structure AG = AbelianGroup
  structure VS = VecSpace
  structure RC = RingCtx
  structure SEC = SparseExactCore
  structure CC = ChainComplex

  val qCtx = RC.ratFieldCtx
  val f2Ctx = #field RC.gf2FiniteFieldCtx
  val f3Ctx = Option.valOf (Zn.fieldCtxOpt (Zn.make (IntInf.fromInt 3)))

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 64,
        maxDiscards = cases * 5,
        maxShrinks = 500,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun altSum (xs : int list) : int =
    let
      fun go ([], _, acc) = acc
        | go (x :: rest, k, acc) =
            go (rest, k + 1, if Int.mod (k, 2) = 0 then acc + x else acc - x)
    in
      go (xs, 0, 0)
    end

  (* Generator for small random simplicial complexes on vertices 0 .. n-1 *)
  fun genComplex (nVerts : int, maxFacets : int, maxFacetSize : int) : SC.t Gen.gen =
    let
      val genFacet = Gen.listOf (Gen.intRange (1, maxFacetSize)) (Gen.intRange (0, nVerts - 1))
      val genFacetList = Gen.listOf (Gen.intRange (1, maxFacets)) genFacet
    in
      Gen.map SC.fromFacets genFacetList
    end

  fun showComplex (c : SC.t) : string =
    let
      fun showS xs = "[" ^ String.concatWith "," (List.map Int.toString xs) ^ "]"
    in
      "[" ^ String.concatWith "; " (List.map showS (SC.facets c)) ^ "]"
    end

  (* Law 1: d_{k+1} * d_k = 0, Euler-Poincare across Z/Q/F_2/F_3, beta_0 = #components,
     and sparse homologyZ matches ChainComplex.homologyZ. *)
  fun lawBoundaryEulerAndBridge () =
    runProp ("topology-boundary-euler-bridge", 80,
      Prop.forAllGen (genComplex (6, 8, 4), showComplex) (fn c =>
        let
          val d = SC.dimension c
          val chi = SC.eulerCharacteristic c
          val bz = SC.bettiNumbersZ c
          val bf2 = SC.bettiNumbersField f2Ctx c
          val bf3 = SC.bettiNumbersField f3Ctx c
          val cc = SC.chainComplexZ c
          fun checkBoundary k =
            if k > d then true
            else
              let
                val prod = SEC.mul RC.intRingCtx (SC.boundarySparseZ (c, k), SC.boundarySparseZ (c, k - 1))
              in
                SEC.nnz prod = 0 andalso checkBoundary (k + 1)
              end
          fun checkHom k =
            if k > d then true
            else
              SC.homologyZ (c, k) = CC.homologyZ (cc, k) andalso checkHom (k + 1)
          val compOk = List.length (SC.connectedComponents c) = SC.bettiNumberZ (c, 0)
        in
          Prop.holds (
            checkBoundary 2 andalso
            altSum bz = chi andalso
            altSum bf2 = chi andalso
            altSum bf3 = chi andalso
            compOk andalso
            checkHom 0)
        end))

  (* Law 2: Universal Coefficient Theorem for cohomologyZ and F_p Betti numbers *)
  fun lawUniversalCoefficients () =
    let
      fun countDivisible (p : IntInf.int, invs : IntInf.int list) : int =
        List.length (List.filter (fn d => IntInf.mod (d, p) = IntInf.fromInt 0) invs)
      val p2 = IntInf.fromInt 2
      val p3 = IntInf.fromInt 3
    in
      runProp ("topology-universal-coefficients", 60,
        Prop.forAllGen (genComplex (6, 9, 4), showComplex) (fn c =>
          let
            val d = SC.dimension c
            fun checkDeg k =
              if k > d then true
              else
                let
                  val hk = SC.homologyZ (c, k)
                  val hkm1 = SC.homologyZ (c, k - 1)
                  val cohk = SC.cohomologyZ (c, k)
                  val bQ = AG.freeRank hk
                  val torsK = AG.invariants hk
                  val torsKm1 = AG.invariants hkm1
                  val uctZ = AG.freeRank cohk = bQ andalso AG.invariants cohk = torsKm1
                  val uctF2 =
                    SC.bettiNumberField f2Ctx (c, k) = bQ + countDivisible (p2, torsK) + countDivisible (p2, torsKm1)
                    andalso VS.dimension (SC.cohomologyField f2Ctx (c, k)) = SC.bettiNumberField f2Ctx (c, k)
                  val uctF3 =
                    SC.bettiNumberField f3Ctx (c, k) = bQ + countDivisible (p3, torsK) + countDivisible (p3, torsKm1)
                    andalso VS.dimension (SC.cohomologyField f3Ctx (c, k)) = SC.bettiNumberField f3Ctx (c, k)
                in
                  uctZ andalso uctF2 andalso uctF3 andalso checkDeg (k + 1)
                end
          in
            Prop.holds (checkDeg 0)
          end))
    end

  (* Law 3: Suspension isomorphism, cone contractibility, and star/deletion/link decomposition *)
  fun lawSuspensionConeAndDecomposition () =
    runProp ("topology-suspension-cone-decomp", 60,
      Prop.forAllGen (genComplex (5, 7, 3), showComplex) (fn c =>
        let
          val d = SC.dimension c
          val susp = SC.suspension c
          val cn = SC.cone c
          fun checkSusp k =
            if k > d then true
            else
              SC.reducedHomologyZ (susp, k + 1) = SC.reducedHomologyZ (c, k)
              andalso checkSusp (k + 1)
          fun checkCone k =
            if k > d + 1 then true
            else
              let val hk = SC.reducedHomologyZ (cn, k) in
                AG.freeRank hk = 0 andalso List.null (AG.invariants hk) andalso checkCone (k + 1)
              end
          val decompOk =
            case SC.vertices c of
              [] => true
            | v :: _ =>
                let
                  val st = SC.star (c, [v])
                  val del = SC.deletion (c, [v])
                  val lk = SC.link (c, [v])
                in
                  SC.equal (SC.union (st, del), c) andalso
                  SC.equal (SC.intersection (st, del), lk) andalso
                  SC.equal (SC.join (SC.fromFacets [[v]], lk), st)
                end
        in
          Prop.holds (checkSusp ~1 andalso checkCone ~1 andalso decompOk)
        end))

  (* Law 4: Alexander duality involution & homological isomorphism on ground set V = [0..4] *)
  fun lawAlexanderDuality () =
    let
      val v5 = [0, 1, 2, 3, 4]
      val full5 = SC.simplex 4
    in
      runProp ("topology-alexander-duality", 60,
        Prop.forAllGen (genComplex (5, 7, 3), showComplex) (fn c =>
          let
            val dual = SC.alexanderDual (c, v5)
            val dual2 = SC.alexanderDual (dual, v5)
            val involOk = SC.equal (dual2, c)
            val homDualityOk =
              if SC.equal (c, full5) then SC.isVoid dual
              else
                let
                  fun checkI i =
                    if i > 3 then true
                    else
                      SC.reducedHomologyZ (dual, i) = SC.reducedCohomologyZ (c, 5 - i - 3)
                      andalso checkI (i + 1)
                in
                  checkI ~1
                end
          in
            Prop.holds (involOk andalso homDualityOk)
          end))
    end

  (* Law 5: Barycentric subdivision invariance + Kunneth product formula over Q *)
  fun lawSubdivisionAndKunneth () =
    let
      val genPair = Gen.pair (genComplex (4, 5, 3), genComplex (4, 5, 2))
      fun showPair (c1, c2) = showComplex c1 ^ " x " ^ showComplex c2
    in
      runProp ("topology-subdivision-kunneth", 45,
        Prop.forAllGen (genPair, showPair) (fn (c1, c2) =>
          let
            val sd1 = SC.barycentricSubdivision c1
            val d1 = SC.dimension c1
            fun checkSd k =
              if k > d1 then true
              else SC.homologyZ (sd1, k) = SC.homologyZ (c1, k) andalso checkSd (k + 1)
            val sdOk = SC.isFlagComplex sd1 andalso SC.dimension sd1 = d1 andalso checkSd 0

            val prod = SC.product (c1, c2)
            val b1 = Vector.fromList (SC.bettiNumbersZ c1)
            val b2 = Vector.fromList (SC.bettiNumbersZ c2)
            val bp = SC.bettiNumbersZ prod
            val n1 = Vector.length b1
            val n2 = Vector.length b2
            fun kunnethAt k =
              let
                fun sumI (i, acc) =
                  if i > k then acc
                  else
                    let
                      val j = k - i
                      val term =
                        if i < n1 andalso j < n2 then Vector.sub (b1, i) * Vector.sub (b2, j)
                        else 0
                    in
                      sumI (i + 1, acc + term)
                    end
              in
                sumI (0, 0)
              end
            fun checkKunneth ([], _) = true
              | checkKunneth (bk :: rest, k) = bk = kunnethAt k andalso checkKunneth (rest, k + 1)
            val chiProdOk =
              SC.eulerCharacteristic prod = SC.eulerCharacteristic c1 * SC.eulerCharacteristic c2
          in
            Prop.holds (sdOk andalso chiProdOk andalso checkKunneth (bp, 0))
          end))
    end

  val tests =
    Test.describe "math/topology/props"
      [Test.it "law-boundary-euler-bridge" lawBoundaryEulerAndBridge,
       Test.it "law-universal-coefficients" lawUniversalCoefficients,
       Test.it "law-suspension-cone-decomp" lawSuspensionConeAndDecomposition,
       Test.it "law-alexander-duality" lawAlexanderDuality,
       Test.it "law-subdivision-kunneth" lawSubdivisionAndKunneth]
end

structure TopologyPropsTestsMain =
  Main (struct val name = "math/topology/props" val tests = TopologyPropsTests.tests end)
val () = TopologyPropsTestsMain.main ()
