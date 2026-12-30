(* libraries: test/unit test/property rational random collections math/algebra math/nt math/poly math/realinf math/linalg sparse/exact math/commalg math/funfield math/polytope math/scheme *)
(* QuickCheck property laws for `lib/math/scheme` across:
   1. `Scheme` (H122): set algebra (meet/join/difference), degree additivity,
      and affine-projective closure/patch roundtrip with arithmetic genus.
   2. `SchemeMap` & `LinearSystem` (H122): composition-evaluation homomorphism,
      invertibility of unimodular PGL(3) shears, pullback contravariance, and
      linear-system point constraints.
   3. `Sheaf` (H123): Serre duality `h^i(P^n, O(k)) = h^{n-i}(P^n, O(-n-1-k))`,
      Euler characteristic binomial law, ACM, and local freeness of `O(k)`.
   4. `AlgCurve` (H124): smooth conics and elliptic curves over finite fields,
      exact geometric/arithmetic genus, point counts, and Hasse-Weil L-poly law.
   5. `ResGraph` (H125): blowup/contraction invariance of delta-invariant,
      Milnor number, Cartan determinant, normal crossings, regular splice
      diagrams, and `fromCurveAtPoint` translation invariance on `AlgCurve.curve`.
   6. `ToricVar` (H129): Hirzebruch surfaces `F_r` smoothness/Picard/Betti laws,
      exact trapezoid Riemann-Roch & self-intersection formulas, and projective
      embeddings `toProjectiveScheme : ... -> Scheme.scheme`.
   7. `PolarisedVar` (H128): Gorenstein orbifold K3 baskets, palindromic Hilbert
      series symmetry, and independent orbifold Riemann-Roch consistency checks.

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure SchemePropsTests =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure MP = MPoly
  structure PC = PolyCtx
  structure PF = PolyFactor
  structure RP = RatPoly
  structure IP = IntPoly
  structure AC = AlgClosure
  structure SC = Scheme
  structure SM = SchemeMap
  structure LS = LinearSystem
  structure SH = Sheaf
  structure CV = AlgCurve
  structure RG = ResGraph
  structure TV = ToricVar
  structure PV = PolarisedVar
  structure SB = SchemeBudget
  structure Poly = Polytope
  structure E = MathError

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : R.t = R.fromInt n

  val qF : R.t RC.field_ctx = RC.ratFieldCtx
  val qR : R.t RC.ring_ctx = #ring qF

  val ff5Obj : FF.field = FF.init (z 5, 1)
  val ff5 : FF.elt RC.finite_field_ctx = FF.finiteFieldCtx ff5Obj
  val f5F : FF.elt RC.field_ctx = #field ff5
  val f5R : FF.elt RC.ring_ctx = #ring f5F

  val ff7Obj : FF.field = FF.init (z 7, 1)
  val ff7 : FF.elt RC.finite_field_ctx = FF.finiteFieldCtx ff7Obj
  val f7F : FF.elt RC.field_ctx = #field ff7
  val f7R : FF.elt RC.ring_ctx = #ring f7F

  val bdg : SB.t = SB.strict16MiB

  fun mkSpec (vs : string list) : MP.ring_spec = {vars = Vector.fromList vs}
  fun mkM (es : int list) : MP.mono = Vector.fromList es

  fun mpQ (sp : MP.ring_spec, terms : (int * int list) list) : R.t MP.mpoly =
    MP.fromTerms qR (sp, List.map (fn (c, es) => (qi c, mkM es)) terms)

  fun mpF (fObj : FF.field) (sp : MP.ring_spec, terms : (int * int list) list) : FF.elt MP.mpoly =
    let
      val rCtx = #ring (#field (FF.finiteFieldCtx fObj))
    in
      MP.fromTerms rCtx (sp, List.map (fn (c, es) => (FF.ofInt (fObj, z c), mkM es)) terms)
    end

  fun projPtEqQ (u : R.t vector, v : R.t vector) : bool =
    let
      val n = Vector.length u
      fun findNZ i =
        if i >= n then NONE
        else if not (R.isZero (Vector.sub (u, i))) then SOME i
        else findNZ (i + 1)
    in
      n = Vector.length v
      andalso
      (case findNZ 0 of
         NONE => false
       | SOME idx =>
           let
             val ui = Vector.sub (u, idx)
             val vi = Vector.sub (v, idx)
           in
             not (R.isZero vi)
             andalso
             let
               fun chk k =
                 if k >= n then true
                 else
                   R.* (Vector.sub (u, k), vi) = R.* (Vector.sub (v, k), ui)
                   andalso chk (k + 1)
             in
               chk 0
             end
           end)
    end

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 60,
        maxDiscards = cases * 5,
        maxShrinks = 200,
        exhaustiveBelow = 0,
        smallScope = 24
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  (* Law 1: Scheme set algebra (meet, join, difference) and degree additivity over F_7 *)
  fun lawSchemeSetAlgebra () =
    let
      val p2 = SC.projectiveSpace (f7F, Vector.fromList ["x", "y", "z"])
      val sp = SC.ambientRingSpec p2
      val genNZ = Gen.intRange (1, 6)
      val gen = Gen.pair (Gen.pair (genNZ, Gen.intRange (0, 6)),
                          Gen.pair (genNZ, Gen.intRange (0, 6)))
      fun show ((a, b), (c, d)) =
        "L1=(x+" ^ Int.toString a ^ "y+" ^ Int.toString b ^ "z) L2=(" ^
        Int.toString c ^ "x+y+" ^ Int.toString d ^ "z)"
    in
      runProp ("scheme-set-algebra", 20,
        Prop.forAllGen (gen, show) (fn ((a, b), (c, d)) =>
          let
            (* Ensure two distinct lines: a*c <> 1 mod 7 or b <> a*d mod 7 *)
            val distinct = ((a * c) mod 7 <> 1) orelse (((b - a * d) mod 7 + 7) mod 7 <> 0)
          in
            Prop.==> (distinct, fn () =>
              let
                val l1 = mpF ff7Obj (sp, [(1, [1, 0, 0]), (a, [0, 1, 0]), (b, [0, 0, 1])])
                val l2 = mpF ff7Obj (sp, [(c, [1, 0, 0]), (1, [0, 1, 0]), (d, [0, 0, 1])])
                val s1 = SC.hypersurface (p2, l1)
                val s2 = SC.hypersurface (p2, l2)
                val ok =
                  case (SC.intersection bdg (s1, s2),
                        SC.intersection bdg (s2, s1),
                        SC.union bdg (s1, s2),
                        SC.union bdg (s2, s1)) of
                    (E.Decided m12, E.Decided m21, E.Decided u12, E.Decided u21) =>
                      SC.equal bdg (m12, m21)
                      andalso SC.equal bdg (u12, u21)
                      andalso SC.isSubscheme bdg (m12, s1)
                      andalso SC.isSubscheme bdg (m12, s2)
                      andalso SC.isSubscheme bdg (s1, u12)
                      andalso SC.isSubscheme bdg (s2, u12)
                      andalso
                      (case (SC.dimension bdg m12, SC.degree bdg m12,
                             SC.dimension bdg u12, SC.degree bdg u12,
                             SC.difference bdg (u12, s2)) of
                         (E.Decided dm, E.Decided degm, E.Decided du, E.Decided degu, E.Decided diff) =>
                           dm = 0 andalso degm = z 1
                           andalso du = 1 andalso degu = z 2
                           andalso SC.equal bdg (diff, s1)
                       | _ => false)
                  | _ => false
              in
                Prop.holds ok
              end)
          end))
    end

  (* Law 2: Affine -> projectiveClosure -> affinePatch roundtrip and plane arithmetic genus *)
  fun lawSchemeAffineProjectiveRoundtrip () =
    let
      val a2 = SC.affineSpace (qF, Vector.fromList ["x", "y"])
      val spA = SC.ambientRingSpec a2
      val genC = Gen.intRange (~2, 2)
      val genNZ = Gen.map (fn k => if k >= 0 then k + 1 else k) (Gen.intRange (~2, 1))
      val gen = Gen.pair (Gen.intRange (1, 3), Gen.triple (genNZ, genC, genC))
      fun show (d, (a, b, c)) =
        "deg=" ^ Int.toString d ^ " coeffs=(" ^ Int.toString a ^ "," ^
        Int.toString b ^ "," ^ Int.toString c ^ ")"
    in
      runProp ("scheme-affine-projective-roundtrip", 18,
        Prop.forAllGen (gen, show) (fn (d, (a, b, c)) =>
          let
            (* Irreducible/clean affine hypersurface of exact degree d: y - a*x^d - b*x - c = 0
               for d=1,2,3 (Wait: for d=1 ensure nonzero coeff on y or x: y + a*x + c) *)
            val f =
              if d = 1 then mpQ (spA, [(1, [0, 1]), (a, [1, 0]), (c, [0, 0])])
              else if d = 2 then mpQ (spA, [(1, [0, 1]), (a, [2, 0]), (b, [1, 0]), (c, [0, 0])])
              else mpQ (spA, [(1, [0, 2]), (a, [3, 0]), (b, [1, 0]), (c, [0, 0])])
            val xAff = SC.hypersurface (a2, f)
            val expectedPa = ((d - 1) * (d - 2)) div 2
            val ok =
              case SC.projectiveClosure bdg xAff of
                E.Decided xProj =>
                  let
                    val patch = SC.affinePatch (xProj, 2)
                  in
                    (case (SC.dimension bdg xProj, SC.degree bdg xProj, SC.arithmeticGenus bdg xProj) of
                       (E.Decided dimP, E.Decided degP, E.Decided paP) =>
                         dimP = 1 andalso degP = z d andalso paP = expectedPa
                         andalso SC.equal bdg (#patchScheme patch, xAff)
                     | _ => false)
                  end
              | E.Undetermined _ => false
          in
            Prop.holds ok
          end))
    end

  (* Law 3: SchemeMap composition, PGL(3) invertibility, pullback contravariance, LinearSystem *)
  fun lawSchemeMapAndLinearSystem () =
    let
      val p2 = SC.projectiveSpace (qF, Vector.fromList ["x", "y", "z"])
      val p2S = SC.ambientAsScheme p2
      val sp = SC.ambientRingSpec p2
      val xV = MP.var qR (sp, 0)
      val yV = MP.var qR (sp, 1)
      val zV = MP.var qR (sp, 2)
      val genC = Gen.intRange (~2, 2)
      val gen = Gen.pair (Gen.triple (genC, genC, genC), Gen.triple (genC, genC, genC))
      fun show ((a, b, c), (p0, p1, p2i)) =
        "shears=(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ ") pt=(" ^
        Int.toString p0 ^ "," ^ Int.toString p1 ^ "," ^ Int.toString p2i ^ ")"
    in
      runProp ("schememap-compose-invert-linsys", 20,
        Prop.forAllGen (gen, show) (fn ((a, b, c), (p0, p1, p2i)) =>
          let
            (* Two upper-triangular unimodular shears in PGL(3, Q) *)
            val phi = SM.create (p2S, p2S, Vector.fromList [
              MP.add qR (xV, MP.scale qR (qi a, yV)),
              MP.add qR (yV, MP.scale qR (qi b, zV)),
              zV
            ])
            val psi = SM.create (p2S, p2S, Vector.fromList [
              MP.add qR (xV, MP.scale qR (qi c, zV)),
              yV,
              zV
            ])
            val comp = SM.compose (phi, psi)
            val pt = Vector.fromList [qi p0, qi p1, qi (if p0 = 0 andalso p1 = 0 andalso p2i = 0 then 1 else p2i)]
            val evalOk =
              case (SM.evaluate (comp, pt), SM.evaluate (phi, pt)) of
                (SOME qComp, SOME q1) =>
                  (case SM.evaluate (psi, q1) of
                     SOME qSeq => projPtEqQ (qComp, qSeq)
                   | NONE => false)
              | _ => false
            val testF = mpQ (sp, [(1, [1, 0, 0]), (2, [0, 1, 0]), (~1, [0, 0, 1])])
            val pbComp = SM.pullbackPoly (comp, testF)
            val pbSeq = SM.pullbackPoly (phi, SM.pullbackPoly (psi, testF))
            val pbOk = MP.equal qR (pbComp, pbSeq)
            val invOk =
              case SM.isInvertible bdg phi of
                E.Decided (true, SOME invPhi) =>
                  (case SM.evaluate (SM.compose (phi, invPhi), pt) of
                     SOME qId => projPtEqQ (qId, pt)
                   | NONE => false)
              | _ => false
            (* LinearSystem |O(2)| through pt *)
            val ls2 = LS.complete (p2, 2)
            val lsPt = LS.throughPoints (ls2, [pt])
            val secs = LS.sections lsPt
            val lsOk =
              LS.vectorSpaceDim ls2 = 6
              andalso LS.vectorSpaceDim lsPt = 5
              andalso Vector.all (fn s => R.isZero (MP.eval qR (s, pt))) secs
          in
            Prop.holds (evalOk andalso pbOk andalso invOk andalso lsOk)
          end))
    end

  (* Law 4: Sheaf Serre duality, Euler characteristic binomial law, ACM & locally free *)
  fun lawSheafSerreDualityAndEuler () =
    let
      val p1 = SC.ambientAsScheme (SC.projectiveSpace (qF, Vector.fromList ["x", "y"]))
      val p2 = SC.ambientAsScheme (SC.projectiveSpace (qF, Vector.fromList ["x", "y", "z"]))
      val oP1 = SH.structureSheaf p1
      val oP2 = SH.structureSheaf p2
      val gen = Gen.pair (Gen.intRange (1, 2), Gen.intRange (~4, 4))
      fun show (n, k) = "P^" ^ Int.toString n ^ " twist=" ^ Int.toString k
      fun chiExact (n : int, k : int) : int =
        if n = 1 then k + 1
        else ((k + 2) * (k + 1)) div 2
    in
      runProp ("sheaf-serre-duality-euler", 18,
        Prop.forAllGen (gen, show) (fn (n, k) =>
          let
            val oPn = if n = 1 then oP1 else oP2
            val dualK = ~n - 1 - k
            fun checkAllI i accChi =
              if i > n then SOME accChi
              else
                case (SH.cohomologyDim bdg (oPn, i, k),
                      SH.cohomologyDim bdg (oPn, n - i, dualK)) of
                  (E.Decided hi, E.Decided hDual) =>
                    if hi <> hDual then NONE
                    else
                      let val sgn = if i mod 2 = 0 then 1 else ~1 in
                        checkAllI (i + 1) (accChi + sgn * hi)
                      end
                | _ => NONE
            val shTw = SH.serreTwist (oPn, k)
            val ok =
              case (checkAllI 0 0,
                    SH.eulerCharacteristic bdg (oPn, k),
                    SH.isLocallyFree bdg shTw,
                    SH.isArithmeticallyCohenMacaulay bdg shTw) of
                (SOME altSum, E.Decided chiVal, E.Decided lf, E.Decided acm) =>
                  altSum = chiVal
                  andalso chiVal = chiExact (n, k)
                  andalso lf = (true, SOME 1)
                  andalso acm
              | _ => false
          in
            Prop.holds ok
          end))
    end

  (* Law 5: AlgCurve smooth conics & elliptic curves over F_5 (genus, points, Hasse-Weil L-poly) *)
  fun lawAlgCurveGenusAndHasseWeil () =
    let
      val p2F5 = SC.projectiveSpace (f5F, Vector.fromList ["x", "y", "z"])
      val sp = SC.ambientRingSpec p2F5
      val genNZ = Gen.intRange (1, 4)
      val genF5 = Gen.intRange (0, 4)
      val gen = Gen.pair (Gen.triple (genNZ, genNZ, genNZ), Gen.pair (genF5, genF5))
      fun show ((a, b, c), (ea, eb)) =
        "conic=(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^
        ") ell=(" ^ Int.toString ea ^ "," ^ Int.toString eb ^ ")"
    in
      runProp ("algcurve-genus-hasse-weil", 16,
        Prop.forAllGen (gen, show) (fn ((a, b, c), (ea, eb)) =>
          let
            (* Smooth conic a*x^2 + b*y^2 + c*z^2 = 0 over F_5 *)
            val fConic = mpF ff5Obj (sp, [(a, [2, 0, 0]), (b, [0, 2, 0]), (c, [0, 0, 2])])
            val conic = CV.planeCurve (p2F5, fConic)
            val conicOk =
              CV.isNonsingular bdg conic
              andalso
              (case (CV.degree bdg conic, CV.arithmeticGenus bdg conic,
                     CV.geometricGenus bdg conic, CV.rationalPoints bdg ff5 conic,
                     CV.zetaNumerator bdg ff5 conic) of
                 (E.Decided deg, E.Decided pa, E.Decided g, E.Decided pts, E.Decided lpol) =>
                   deg = z 2 andalso pa = 0 andalso g = 0
                   andalso List.length pts = 6
                   andalso IP.degree lpol = 0 andalso IP.coeff (lpol, 0) = z 1
               | _ => false)
            (* Smooth elliptic curve y^2*z - x^3 - ea*x*z^2 - eb*z^3 = 0 when disc <> 0 mod 5 *)
            val discMod5 = ((4 * ea * ea * ea + 27 * eb * eb) mod 5 + 5) mod 5
            val ellOk =
              if discMod5 = 0 then true
              else
                let
                  val fEll = mpF ff5Obj (sp, [
                    (1, [0, 2, 1]), (4, [3, 0, 0]),
                    ((5 - ea) mod 5, [1, 0, 2]), ((5 - eb) mod 5, [0, 0, 3])
                  ])
                  val ell = CV.planeCurve (p2F5, fEll)
                in
                  CV.isNonsingular bdg ell
                  andalso
                  (case (CV.degree bdg ell, CV.arithmeticGenus bdg ell,
                         CV.geometricGenus bdg ell, CV.rationalPoints bdg ff5 ell,
                         CV.zetaNumerator bdg ff5 ell) of
                     (E.Decided deg, E.Decided pa, E.Decided g, E.Decided pts, E.Decided lpol) =>
                       let
                         val nPts = List.length pts
                         val a5 = 6 - nPts
                       in
                         deg = z 3 andalso pa = 1 andalso g = 1
                         andalso a5 * a5 <= 20
                         andalso IP.degree lpol = 2
                         andalso IP.coeff (lpol, 0) = z 1
                         andalso IP.coeff (lpol, 1) = z (~a5)
                         andalso IP.coeff (lpol, 2) = z 5
                       end
                   | _ => false)
                end
          in
            Prop.holds (conicOk andalso ellOk)
          end))
    end

  (* Law 6: ResGraph blowup/contraction invariance, Milnor-Jung, splice regularity, AlgCurve shift *)
  fun lawResGraphInvariantsAndCurveBridge () =
    let
      val sp2 = mkSpec ["x", "y"]
      val gen = Gen.triple (Gen.intRange (2, 5), Gen.intRange (~2, 2), Gen.intRange (~2, 2))
      fun show (m, x0, y0) =
        "y^2-x^" ^ Int.toString m ^ " shift=(" ^ Int.toString x0 ^ "," ^ Int.toString y0 ^ ")"
    in
      runProp ("resgraph-blowup-splice-curve", 16,
        Prop.forAllGen (gen, show) (fn (m, x0, y0) =>
          let
            val f0 = mpQ (sp2, [(1, [0, 2]), (~1, [m, 0])])
            val ac0 = AC.init (#math bdg, qF)
            val expDelta = m div 2
            val expBranches = if m mod 2 = 0 then 2 else 1
            val expMilnor = m - 1
            val ok =
              case RG.fromBivariateAtOrigin bdg (ac0, {poly = f0, xVar = 0, yVar = 1}) of
                E.Decided (_, g) =>
                  let
                    val nv = RG.numVertices g
                    val vIdx = Int.abs (x0 + y0) mod nv
                    val gBv = RG.blowupVertex (g, vIdx)
                    val gMin1 = RG.makeMinimal gBv
                    val gEdgeOk =
                      case RG.edges g of
                        [] => true
                      | e0 :: _ =>
                          let
                            val gBe = RG.blowupEdge (g, #src e0, #dst e0)
                            val gMin2 = RG.makeMinimal gBe
                          in
                            RG.deltaInvariant gBe = expDelta
                            andalso RG.milnorNumber gBe = expMilnor
                            andalso RG.cartanDeterminant gBe = z 1
                            andalso RG.isNormalCrossings gBe
                            andalso RG.equal (gMin2, g)
                          end
                    val spDiag = RG.spliceDiagram g
                    (* Shifted AlgCurve.curve bridge check *)
                    val xS = MP.sub qR (MP.var qR (sp2, 0), MP.const qR (sp2, qi x0))
                    val yS = MP.sub qR (MP.var qR (sp2, 1), MP.const qR (sp2, qi y0))
                    val fShift = MP.sub qR (MP.pow qR (yS, 2), MP.pow qR (xS, m))
                    val crv = CV.affinePlaneCurve (qF, #vars sp2, fShift)
                    val curveOk =
                      case RG.fromCurveAtPoint bdg (AC.init (#math bdg, qF), crv, Vector.fromList [qi x0, qi y0]) of
                        E.Decided (_, gShift) =>
                          RG.deltaInvariant gShift = expDelta
                          andalso RG.milnorNumber gShift = expMilnor
                          andalso RG.equal (RG.makeMinimal gShift, g)
                      | E.Undetermined _ => false
                  in
                    RG.deltaInvariant g = expDelta
                    andalso RG.numBranches g = expBranches
                    andalso RG.milnorNumber g = expMilnor
                    andalso RG.milnorNumber g = 2 * RG.deltaInvariant g - RG.numBranches g + 1
                    andalso RG.cartanDeterminant g = z 1
                    andalso RG.isNormalCrossings g
                    andalso RG.deltaInvariant gBv = expDelta
                    andalso RG.milnorNumber gBv = expMilnor
                    andalso RG.equal (gMin1, g)
                    andalso gEdgeOk
                    andalso RG.isRegularSplice spDiag
                    andalso curveOk
                  end
              | E.Undetermined _ => false
          in
            Prop.holds ok
          end))
    end

  (* Law 7: ToricVar Hirzebruch F_r trapezoid Riemann-Roch, self-intersection, and Scheme embedding *)
  fun lawToricHirzebruchAndSchemeEmbed () =
    let
      val gen = Gen.triple (Gen.intRange (0, 4), Gen.intRange (1, 3), Gen.intRange (1, 3))
      fun show (r, a, b) =
        "F_" ^ Int.toString r ^ " D=" ^ Int.toString a ^ "*F+" ^ Int.toString b ^ "*D1"
    in
      runProp ("toric-hirzebruch-rr-volume", 20,
        Prop.forAllGen (gen, show) (fn (r, a, b) =>
          let
            val fr = TV.hirzebruchSurface r
            val pi = TV.picardInfo fr
            (* Sorted rays of F_r are (-1,r), (0,-1), (0,1), (1,0); D = b*D_1 + a*D_3 is ample *)
            val dAmple = TV.divisorFromCoeffs (fr, Vector.fromList [z 0, z b, z 0, z a])
            val polyD = TV.sectionPolytope bdg dAmple
            val rrDim = TV.riemannRochDim bdg dAmple
            val expPts = (b + 1) * (a + 1) + (r * b * (b + 1)) div 2
            val selfInt = TV.selfIntersection bdg dAmple
            val expSelfInt = R.fromInt (2 * a * b + r * b * b)
            val normVol = Poly.normalizedVolume polyD
            val baseOk =
              TV.isSmooth fr
              andalso TV.isSimplicial fr
              andalso TV.isComplete fr
              andalso TV.isProjective bdg fr
              andalso TV.isGorenstein fr
              andalso TV.eulerCharacteristic fr = 4
              andalso TV.bettiNumbers fr = [1, 2, 1]
              andalso #picardRank pi = 2 andalso #classRank pi = 2
              andalso TV.isCartier dAmple
              andalso TV.isNef bdg dAmple
              andalso TV.isAmple bdg dAmple
              andalso rrDim = expPts
              andalso rrDim = List.length (Poly.points polyD)
              andalso selfInt = expSelfInt
              andalso selfInt = normVol
            (* Check ToricVar.toProjectiveScheme unified with Scheme.scheme on small F_0 Segre (r=0,a=1,b=1) *)
            val embedOk =
              if r = 0 andalso a = 1 andalso b = 1 then
                case TV.toProjectiveScheme bdg qF dAmple of
                  E.Decided sch =>
                    (case (SC.dimension bdg sch, SC.degree bdg sch) of
                       (E.Decided dimS, E.Decided degS) => dimS = 2 andalso degS = z 2
                     | _ => false)
                | E.Undetermined _ => false
              else true
          in
            Prop.holds (baseOk andalso embedOk)
          end))
    end

  (* Law 8: PolarisedVar Gorenstein orbifold K3 Hilbert series and Riemann-Roch consistency *)
  fun lawPolarisedK3Orbifold () =
    let
      val gen = Gen.pair (Gen.intRange (2, 7), Gen.intRange (0, 3))
      fun show (g, bIdx) = "K3 genus=" ^ Int.toString g ^ " basketCase=" ^ Int.toString bIdx
    in
      runProp ("polarised-k3-orbifold-gorenstein", 20,
        Prop.forAllGen (gen, show) (fn (g, bIdx) =>
          let
            val b =
              case bIdx of
                0 => PV.emptyBasket
              | 1 => PV.basketFromPoints [(2, [1, 1])]
              | 2 => PV.basketFromPoints [(3, [1, 2])]
              | _ => PV.basketFromPoints [(2, [1, 1]), (3, [1, 2])]
            val hs = PV.k3HilbertSeries bdg {genus = g, basket = b}
            val cs = PV.hilbertCoeffs bdg (hs, 6)
            val smoothOk =
              if bIdx = 0 then
                let
                  fun chk n =
                    if n > 6 then true
                    else
                      Vector.sub (cs, n) = z (n * n * (g - 1) + 2)
                      andalso chk (n + 1)
                in
                  chk 1
                end
              else true
            val v = PV.create bdg {
              family = PV.K3Surface,
              dim = 2,
              canonicalWeight = 0,
              weights = #weights hs,
              hilbert = hs,
              basket = b
            }
          in
            Prop.holds
              (PV.isGorensteinBasket b
               andalso PV.isGorensteinSeries hs
               andalso Vector.sub (cs, 0) = z 1
               andalso Vector.sub (cs, 1) = z (g + 1)
               andalso smoothOk
               andalso PV.checkHilbertConsistency bdg (v, 6))
          end))
    end

  val tests =
    Test.describe "math/scheme/props"
      [Test.it "law-scheme-set-algebra" lawSchemeSetAlgebra,
       Test.it "law-scheme-affine-projective-roundtrip" lawSchemeAffineProjectiveRoundtrip,
       Test.it "law-schememap-and-linear-system" lawSchemeMapAndLinearSystem,
       Test.it "law-sheaf-serre-duality-euler" lawSheafSerreDualityAndEuler,
       Test.it "law-algcurve-genus-hasse-weil" lawAlgCurveGenusAndHasseWeil,
       Test.it "law-resgraph-invariants-curve-bridge" lawResGraphInvariantsAndCurveBridge,
       Test.it "law-toric-hirzebruch-rr-volume" lawToricHirzebruchAndSchemeEmbed,
       Test.it "law-polarised-k3-orbifold" lawPolarisedK3Orbifold]
end

structure SchemePropsTestsMain =
  Main (struct val name = "math/scheme/props" val tests = SchemePropsTests.tests end)
val () = SchemePropsTestsMain.main ()
