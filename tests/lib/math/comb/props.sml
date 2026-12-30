(* libraries: test/unit test/property collections random rational graph graph/exact math/algebra math/nt math/poly math/linalg sparse/exact math/comb *)
(* QuickCheck property laws for lib/math/comb (`Tableau` and `SymFn`). *)

structure CombPropsTests =
struct
  structure T = Tableau
  structure S = SymFn
  structure R = Rational

  val zCtx = RingCtx.intRingCtx
  val qCtx = #ring RingCtx.ratFieldCtx

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 64,
        maxDiscards = cases * 5,
        maxShrinks = 1000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun wordShow (w : int list) : string =
    "[" ^ String.concatWith "," (List.map Int.toString w) ^ "]"

  (* Law 1: RSK round-trip bijection and reading-word recovery on random words *)
  fun lawRskBijection () =
    let
      val genWord = Gen.listOf (Gen.intRange (0, 16)) (Gen.intRange (1, 7))
    in
      runProp ("comb-rsk-bijection", 120,
        Prop.forAllGen (genWord, wordShow) (fn w =>
          let
            val wCap = if List.length w > 18 then List.take (w, 18) else w
            val (p, q) = T.rsk wCap
            val wBack = T.rskInverse (p, q)
            val rwOk = #1 (T.rsk (T.readingWord p)) = p
            val cwOk = T.knuthEquivalent (T.readingWord p, T.columnWord p)
          in
            Prop.holds (
              T.isStraight p andalso T.isSemistandard p andalso
              T.isStraight q andalso T.isStandard q andalso
              T.shape p = T.shape q andalso
              wBack = wCap andalso rwOk andalso cwOk)
          end))
    end

  (* Law 2: Plactic monoid associativity and evacuation involution on random words *)
  fun lawPlacticAndEvacuation () =
    let
      val genSmallWord = Gen.listOf (Gen.intRange (0, 7)) (Gen.intRange (1, 5))
      val genTriple = Gen.triple (genSmallWord, genSmallWord, genSmallWord)
      fun showTriple (u, v, w) = wordShow u ^ " | " ^ wordShow v ^ " | " ^ wordShow w
    in
      runProp ("comb-plactic-evac", 100,
        Prop.forAllGen (genTriple, showTriple) (fn (u, v, w) =>
          let
            val tu = #1 (T.rsk u)
            val tv = #1 (T.rsk v)
            val tw = #1 (T.rsk w)
            val lhs = T.placticProduct (T.placticProduct (tu, tv), tw)
            val rhs = T.placticProduct (tu, T.placticProduct (tv, tw))
            val evacInvol = T.evacuation (T.evacuation tu) = tu
            val devacInvol = T.dualEvacuation (T.dualEvacuation tu) = tu
            val shapePres = T.shape (T.evacuation tu) = T.shape tu
            val concatOk = T.placticProduct (tu, tv) = #1 (T.rsk (u @ v))
          in
            Prop.holds (lhs = rhs andalso evacInvol andalso devacInvol andalso shapePres andalso concatOk)
          end))
    end

  (* Law 3: Jeu de Taquin confluence on random skew tableaux *)
  fun lawJdtConfluence () =
    let
      val skewShapes = Vector.fromList [
        ([3, 2, 1], [1]),
        ([4, 3, 2], [2, 1]),
        ([4, 3, 1], [2, 1]),
        ([3, 3, 2], [2, 1]),
        ([4, 2, 2], [2, 1])
      ]
      val gen = Gen.pair (Gen.elements skewShapes, Gen.intRange (1, 1000))
      fun show ((outer, inner), seed) =
        wordShow outer ^ "/" ^ wordShow inner ^ " seed=" ^ Int.toString seed
      fun buildRandomSkew (outer, inner, seed) =
        let
          val nRows = List.length outer
          fun innerAt r = if r < List.length inner then List.nth (inner, r) else 0
          (* Fill row by row with valid SSYT entries deterministically from seed *)
          val maxCol = List.hd outer
          val grid = Array.tabulate (nRows, fn _ => Array.array (maxCol, 0))
          fun step (r, c, st) =
            if r >= nRows then ()
            else if c >= List.nth (outer, r) then step (r + 1, if r + 1 < nRows then innerAt (r + 1) else 0, st)
            else
              let
                val offR = innerAt r
                val loLeft = if c > offR then Array.sub (Array.sub (grid, r), c - 1) else 1
                val loTop =
                  if r > 0 andalso c >= innerAt (r - 1) andalso c < List.nth (outer, r - 1) then
                    Array.sub (Array.sub (grid, r - 1), c) + 1
                  else 1
                val lo = Int.max (loLeft, loTop)
                val st' = (st * 1103515245 + 12345) mod 2147483647
                val v = lo + (st' mod 3)
              in
                Array.update (Array.sub (grid, r), c, v);
                step (r, c + 1, st')
              end
          val () = step (0, innerAt 0, seed)
          val rows =
            List.tabulate (nRows, fn r =>
              let val off = innerAt r val out = List.nth (outer, r)
              in List.tabulate (out - off, fn i => Array.sub (Array.sub (grid, r), off + i)) end)
        in
          T.fromSkew {inner = inner, rows = rows}
        end
      fun rectifyTopFirst (t : T.t) : T.t =
        let
          val inn = T.innerShape t
          val len = List.length inn
          fun firstCorner r =
            if r >= len then NONE
            else
              let
                val c = List.nth (inn, r) - 1
                val nextIn = if r + 1 < len then List.nth (inn, r + 1) else 0
              in
                if nextIn <= c then SOME (r, c) else firstCorner (r + 1)
              end
        in
          case firstCorner 0 of
            NONE => t
          | SOME corner => rectifyTopFirst (T.jeuDeTaquin (t, corner))
        end
    in
      runProp ("comb-jdt-confluence", 80,
        Prop.forAllGen (gen, show) (fn ((outer, inner), seed) =>
          let
            val sk = buildRandomSkew (outer, inner, seed)
            val rBottom = T.rectify sk
            val rTop = rectifyTopFirst sk
            val rRsk = #1 (T.rsk (T.readingWord sk))
          in
            Prop.holds (T.isSemistandard sk andalso rBottom = rTop andalso rBottom = rRsk)
          end))
    end

  (* Law 4: SymFn basis round-trips, ring axioms, omega involution, Hall symmetry, evalPoly hom *)
  fun lawSymFnAlgebra () =
    let
      val smallPartsPool = Vector.fromList [[], [1], [2], [1, 1], [3], [2, 1], [1, 1, 1]]
      val basesPool = Vector.fromList [S.Schur, S.Elem, S.Homog, S.Power, S.Mono]
      val genTerm = Gen.pair (Gen.elements smallPartsPool, Gen.intRange (~3, 3))
      val genSF =
        Gen.pair (Gen.elements basesPool, Gen.listOf (Gen.intRange (0, 3)) genTerm)
      val gen = Gen.triple (genSF, genSF, Gen.elements basesPool)
      fun show (_, _, _) = "symfn-case"
      val spec3 : MPoly.ring_spec = {vars = Vector.fromList ["x", "y", "z"]}
      fun buildQ (b, ts) =
        S.fromTerms qCtx (b, List.map (fn (p, c) => (p, R.fromInt c)) ts)
    in
      runProp ("comb-symfn-algebra", 80,
        Prop.forAllGen (gen, show) (fn (sf1Spec, sf2Spec, targetB) =>
          let
            val f = buildQ sf1Spec
            val g = buildQ sf2Spec
            val rtOk = S.equal qCtx (f, S.toBasis qCtx (S.basisOf f) (S.toBasis qCtx targetB f))
            val commMul = S.equal qCtx (S.mul qCtx (f, g), S.mul qCtx (g, f))
            val omegaInvol = S.equal qCtx (S.omega qCtx (S.omega qCtx f), f)
            val omegaMul = S.equal qCtx (S.omega qCtx (S.mul qCtx (f, g)),
                                         S.mul qCtx (S.omega qCtx f, S.omega qCtx g))
            val hallSym = S.innerProduct qCtx (f, g) = S.innerProduct qCtx (g, f)
            val hallOmega = S.innerProduct qCtx (S.omega qCtx f, S.omega qCtx g) = S.innerProduct qCtx (f, g)
            val evMulOk =
              MPoly.equal qCtx
                (S.evalPolynomial qCtx (S.mul qCtx (f, g), spec3),
                 MPoly.mul qCtx (S.evalPolynomial qCtx (f, spec3), S.evalPolynomial qCtx (g, spec3)))
          in
            Prop.holds (rtOk andalso commMul andalso omegaInvol andalso omegaMul andalso
                        hallSym andalso hallOmega andalso evMulOk)
          end))
    end

  val tests =
    Test.describe "math/comb/props"
      [Test.it "law-rsk-bijection" lawRskBijection,
       Test.it "law-plactic-and-evacuation" lawPlacticAndEvacuation,
       Test.it "law-jdt-confluence" lawJdtConfluence,
       Test.it "law-symfn-algebra" lawSymFnAlgebra]
end

structure CombPropsTestsMain =
  Main (struct val name = "math/comb/props" val tests = CombPropsTests.tests end)
val () = CombPropsTestsMain.main ()
