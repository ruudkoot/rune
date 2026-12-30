(* libraries: test/unit rational random collections math/algebra math/nt math/poly math/realinf math/linalg sparse/exact math/commalg math/funfield math/polytope *)
(* Comprehensive verification suite for Pillar 6 Milestone P6.M5b:
   - `ResGraph` (H125): embedded desingularization, dual resolution graphs,
     intersection matrices, Milnor/delta invariants, Castelnuovo contraction,
     toric Newton-polygon resolution, Puiseux branch analysis, and
     Eisenbud-Neumann splice diagrams (cross-checked against Singular 4.3.2).
   - `RiemannSurf` (H127): Christian Neurohr's certified numerical Riemann
     surfaces over `ComplexBall`/`RealBall`, monodromy, Tretkoff-Tretkoff
     canonical symplectic homology, certified period matrices & Riemann
     relations (elliptic CM, genus-2 CM, non-hyperelliptic genus-3 Fermat
     quartic and Picard curve), Abel-Jacobi map, endomorphism rings, Rosati
     involution, isogeny, and symplectic isomorphism testing (cross-checked
     against PARI/GP 2.15.4). *)

structure ResRiemannTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure MP = MPoly
  structure RP = RatPoly
  structure NP = NewtonPoly
  structure AC = AlgClosure
  structure IM = IntMat
  structure RB = RealBall
  structure CB = ComplexBall
  structure BF = BigFloat
  structure M = Mag
  structure BLA = BallLinAlg
  structure P = Perm
  structure RG = ResGraph
  structure RS = RiemannSurf
  structure E = MathError
  structure T = Test
  structure X = Expect

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1

  val bdg : RG.budget = {
    math = MathBudget.default,
    maxAmbientDim = 8,
    maxDegree = 24,
    maxBasisSize = 256,
    maxBlowupSteps = 128,
    maxTwistRange = 16,
    maxPoints = 1024,
    maxPrecisionBits = 512,
    maxQuadratureNodes = 96,
    maxFanCones = 256
  }

  val ratR = #ring RC.ratFieldCtx
  val intR = RC.intRingCtx
  val xySpec : MP.ring_spec = {vars = Vector.fromList ["x", "y"]}
  val xyzSpec : MP.ring_spec = {vars = Vector.fromList ["X", "Y", "Z"]}

  fun qi (n : int) : R.t = R.fromInt n
  fun mkM (es : int list) : MP.mono = Vector.fromList es

  fun mpQ (sp : MP.ring_spec, terms : (int * int list) list) : R.t MP.mpoly =
    MP.fromTerms ratR (sp, List.map (fn (c, es) => (qi c, mkM es)) terms)

  fun mpZ (sp : MP.ring_spec, terms : (int * int list) list) : IntInf.int MP.mpoly =
    MP.fromTerms intR (sp, List.map (fn (c, es) => (IntInf.fromInt c, mkM es)) terms)

  fun rpInts (cs : int list) : RP.t =
    RP.fromCoeffs (Vector.fromList (List.map qi cs))

  fun newAcQ () : R.t AC.closure = AC.init (MathBudget.default, RC.ratFieldCtx)

  fun sortInts (xs : int list) : int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if x <= y then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun vecToList (v : 'a vector) : 'a list = Vector.foldr (op ::) [] v

  fun isNegDefMat (m : IM.t) : bool =
    let
      val n = IM.rows m
      val negM = IM.neg m
      fun chk k =
        if k > n then true
        else
          let val sub = IM.tabulate (k, k, fn (i, j) => IM.sub (negM, i, j)) in
            IntInf.> (IM.det sub, z0) andalso chk (k + 1)
          end
    in
      IM.rows m = IM.cols m andalso m = IM.transpose m andalso chk 1
    end

  fun resolveOriginQ (f : R.t MP.mpoly) : RG.res_graph =
    case RG.fromBivariateAtOrigin bdg (newAcQ (), {poly = f, xVar = 0, yVar = 1}) of
      E.Decided (_, g) => g
    | E.Undetermined {reason, ...} => X.fail ("unexpected Undetermined: " ^ reason)

  fun puiseuxOriginQ (f : R.t MP.mpoly, precTerms : int) : R.t RG.puiseux_summary =
    case RG.puiseuxAnalysis bdg (newAcQ (), {poly = f, xVar = 0, yVar = 1, precTerms = precTerms}) of
      E.Decided (_, s) => s
    | E.Undetermined {reason, ...} => X.fail ("unexpected Undetermined: " ^ reason)

  fun expectErr (label : string, expectedKind : E.kind, f : unit -> 'a) : unit =
    X.raises (label, fn E.Error {kind, ...} => kind = expectedKind | _ => false, f)

  (* ---- Section 1: ResGraph (H125) Tests ---- *)

  fun testResGraphNode () : unit =
    let
      (* Ordinary node: y^2 - x^2*(x + 1) = y^2 - x^3 - x^2 *)
      val f = mpQ (xySpec, [(1, [0, 2]), (~1, [3, 0]), (~1, [2, 0])])
      val g = resolveOriginQ f
      val ps = puiseuxOriginQ (f, 8)
      val sd = RG.spliceDiagram g
      val im = RG.intersectionMatrix g
    in
      X.eq Int.toString ("node numVertices", 1, fn () => RG.numVertices g);
      X.eq Int.toString ("node delta", 1, fn () => RG.deltaInvariant g);
      X.eq Int.toString ("node milnor", 1, fn () => RG.milnorNumber g);
      X.eq Int.toString ("node branches", 2, fn () => RG.numBranches g);
      X.that ("node self-int [-1]", vecToList (RG.selfIntersections g) = [~1]);
      X.that ("node mult [2]", vecToList (RG.multiplicities g) = [2]);
      X.that ("node canon [1]", vecToList (RG.canonicalMultiplicities g) = [1]);
      X.that ("node cartan det 1", RG.cartanDeterminant g = z1);
      X.that ("node neg-def symmetric", isNegDefMat im);
      X.that ("node normal crossings", RG.isNormalCrossings g);
      X.that ("node minimal", RG.isMinimal g);
      X.that ("node makeMinimal idempotent", RG.equal (RG.makeMinimal g, g));
      X.eq Int.toString ("node puiseux delta", 1, fn () => #deltaInvariant ps);
      X.eq Int.toString ("node puiseux milnor", 1, fn () => #milnorNumber ps);
      X.eq Int.toString ("node puiseux branches", 2, fn () => List.length (#branches ps));
      X.that ("node puiseux inter(0,1)=1", IM.sub (#branchIntersectionMat ps, 0, 1) = z1);
      X.that ("node splice regular", RG.isRegularSplice sd);
      X.that ("node splice linking=1", RG.linkingNumber (sd, 0, 1) = z1);
      X.that ("node toString non-empty", String.size (RG.toString g) > 0);
      X.that ("node spliceToString non-empty", String.size (RG.spliceToString sd) > 0)
    end

  fun testResGraphCusp () : unit =
    let
      (* Ordinary cusp: y^2 - x^3 *)
      val f = mpQ (xySpec, [(1, [0, 2]), (~1, [3, 0])])
      val g = resolveOriginQ f
      val ps = puiseuxOriginQ (f, 8)
      val np = NP.fromBivariate ratR {poly = f, xVar = 0, yVar = 1}
      val gToric = RG.fromNewtonPolygon bdg np
      val sd =
        case RG.spliceFromBivariate bdg (newAcQ (), {poly = f, xVar = 0, yVar = 1}) of
          E.Decided (_, s) => s
        | E.Undetermined _ => X.fail "cusp spliceFromBivariate undetermined"
      (* Vertical cusp: x^2 - y^3 *)
      val fVert = mpQ (xySpec, [(1, [2, 0]), (~1, [0, 3])])
      val gVert = resolveOriginQ fVert
      (* Extract weights adjacent to the unique node of cusp splice diagram *)
      val nodeVerts = List.filter #isNode (RG.spliceVertices sd)
      val nodeId = #id (hd nodeVerts)
      val nodeWeights =
        sortInts (List.mapPartial (fn e =>
          if #src e = nodeId then SOME (#nearWeight e)
          else if #dst e = nodeId then SOME (#farWeight e)
          else NONE) (RG.spliceEdges sd))
      (* Verify strict branch sits on the (-1)-curve *)
      val minus1Strict =
        List.foldl (fn (v, acc) => if #selfIntersection v = ~1 then acc + #strictBranches v else acc)
          0 (RG.vertices g)
    in
      X.eq Int.toString ("cusp numVertices", 3, fn () => RG.numVertices g);
      X.eq Int.toString ("cusp delta", 1, fn () => RG.deltaInvariant g);
      X.eq Int.toString ("cusp milnor", 2, fn () => RG.milnorNumber g);
      X.eq Int.toString ("cusp branches", 1, fn () => RG.numBranches g);
      X.that ("cusp selfInts [-3,-2,-1]", sortInts (vecToList (RG.selfIntersections g)) = [~3, ~2, ~1]);
      X.that ("cusp mults [2,3,6]", sortInts (vecToList (RG.multiplicities g)) = [2, 3, 6]);
      X.that ("cusp strict on (-1)", minus1Strict = 1);
      X.that ("cusp cartan det 1", RG.cartanDeterminant g = z1);
      X.that ("cusp neg-def", isNegDefMat (RG.intersectionMatrix g));
      X.that ("cusp minimal", RG.isMinimal g);
      X.eq Int.toString ("cusp toric numVertices", 3, fn () => RG.numVertices gToric);
      X.eq Int.toString ("cusp toric delta", 1, fn () => RG.deltaInvariant gToric);
      X.eq Int.toString ("cusp toric milnor", 2, fn () => RG.milnorNumber gToric);
      X.that ("cusp toric selfInts [-3,-2,-1]",
        sortInts (vecToList (RG.selfIntersections gToric)) = [~3, ~2, ~1]);
      X.eq Int.toString ("cusp splice 1 node", 1, fn () => List.length nodeVerts);
      X.that ("cusp splice weights [1,2,3]", nodeWeights = [1, 2, 3]);
      X.that ("cusp splice regular", RG.isRegularSplice sd);
      X.eq Int.toString ("cusp puiseux delta", 1, fn () => #deltaInvariant ps);
      X.eq Int.toString ("cusp puiseux milnor", 2, fn () => #milnorNumber ps);
      X.eq Int.toString ("vertical cusp delta", 1, fn () => RG.deltaInvariant gVert);
      X.eq Int.toString ("vertical cusp milnor", 2, fn () => RG.milnorNumber gVert);
      X.that ("vertical cusp selfInts [-3,-2,-1]",
        sortInts (vecToList (RG.selfIntersections gVert)) = [~3, ~2, ~1])
    end

  fun testResGraphTacnodeCusp25D4 () : unit =
    let
      (* Tacnode: y^2 - x^4 (delta = 2, mu = 3, 2 smooth tangent branches) *)
      val fTac = mpQ (xySpec, [(1, [0, 2]), (~1, [4, 0])])
      val gTac = resolveOriginQ fTac
      val sdTac = RG.spliceDiagram gTac
      val psTac = puiseuxOriginQ (fTac, 8)
      val arrowsTac = List.filter #isArrowhead (RG.spliceVertices sdTac)
      val a0 = #id (List.nth (arrowsTac, 0))
      val a1 = #id (List.nth (arrowsTac, 1))

      (* (2, 5) cusp: y^2 - x^5 (delta = 2, mu = 4, splice weights (2, 5)) *)
      val f25 = mpQ (xySpec, [(1, [0, 2]), (~1, [5, 0])])
      val g25 = resolveOriginQ f25
      val sd25 = RG.spliceDiagram g25
      val g25Toric = RG.fromNewtonPolygon bdg (NP.fromBivariate ratR {poly = f25, xVar = 0, yVar = 1})
      val n25 = #id (hd (List.filter #isNode (RG.spliceVertices sd25)))
      val w25 =
        sortInts (List.mapPartial (fn e =>
          if #src e = n25 then SOME (#nearWeight e)
          else if #dst e = n25 then SOME (#farWeight e)
          else NONE) (RG.spliceEdges sd25))

      (* D4 ordinary triple point: x^3 + y^3 (delta = 3, mu = 4, 3 branches) *)
      val fD4 = mpQ (xySpec, [(1, [3, 0]), (1, [0, 3])])
      val gD4 = resolveOriginQ fD4
      val sdD4 = RG.spliceDiagram gD4
    in
      (* Tacnode checks *)
      X.eq Int.toString ("tacnode numVertices", 2, fn () => RG.numVertices gTac);
      X.eq Int.toString ("tacnode delta", 2, fn () => RG.deltaInvariant gTac);
      X.eq Int.toString ("tacnode milnor", 3, fn () => RG.milnorNumber gTac);
      X.eq Int.toString ("tacnode branches", 2, fn () => RG.numBranches gTac);
      X.that ("tacnode selfInts [-2,-1]", sortInts (vecToList (RG.selfIntersections gTac)) = [~2, ~1]);
      X.that ("tacnode neg-def", isNegDefMat (RG.intersectionMatrix gTac));
      X.that ("tacnode minimal", RG.isMinimal gTac);
      X.that ("tacnode splice linking=2", RG.linkingNumber (sdTac, a0, a1) = IntInf.fromInt 2);
      X.eq Int.toString ("tacnode puiseux delta", 2, fn () => #deltaInvariant psTac);
      X.eq Int.toString ("tacnode puiseux milnor", 3, fn () => #milnorNumber psTac);
      X.that ("tacnode puiseux inter=2", IM.sub (#branchIntersectionMat psTac, 0, 1) = IntInf.fromInt 2);

      (* (2, 5) cusp checks *)
      X.eq Int.toString ("(2,5) numVertices", 4, fn () => RG.numVertices g25);
      X.eq Int.toString ("(2,5) delta", 2, fn () => RG.deltaInvariant g25);
      X.eq Int.toString ("(2,5) milnor", 4, fn () => RG.milnorNumber g25);
      X.eq Int.toString ("(2,5) branches", 1, fn () => RG.numBranches g25);
      X.that ("(2,5) selfInts [-3,-2,-2,-1]",
        sortInts (vecToList (RG.selfIntersections g25)) = [~3, ~2, ~2, ~1]);
      X.that ("(2,5) splice weights [1,2,5]", w25 = [1, 2, 5]);
      X.that ("(2,5) neg-def", isNegDefMat (RG.intersectionMatrix g25));
      X.eq Int.toString ("(2,5) toric milnor", 4, fn () => RG.milnorNumber g25Toric);

      (* D4 checks *)
      X.eq Int.toString ("D4 numVertices", 1, fn () => RG.numVertices gD4);
      X.eq Int.toString ("D4 delta", 3, fn () => RG.deltaInvariant gD4);
      X.eq Int.toString ("D4 milnor", 4, fn () => RG.milnorNumber gD4);
      X.eq Int.toString ("D4 branches", 3, fn () => RG.numBranches gD4);
      X.that ("D4 neg-def", isNegDefMat (RG.intersectionMatrix gD4));
      X.that ("D4 splice regular", RG.isRegularSplice sdD4)
    end

  fun testResGraphHigherPuiseux () : unit =
    let
      (* Two Puiseux pairs (3,2) and (7,2): (y^2 - x^3)^2 - x^5*y
         = y^4 - 2*x^3*y^2 + x^6 - x^5*y. Singular ground truth: delta=8, mu=16! *)
      val f6 = mpQ (xySpec, [(1, [0, 4]), (~2, [3, 2]), (1, [6, 0]), (~1, [5, 1])])
      val g6 = resolveOriginQ f6
      val sd6 = RG.spliceDiagram g6
      val ps6 = puiseuxOriginQ (f6, 12)
      val nodes6 = List.filter #isNode (RG.spliceVertices sd6)
      val arrows6 = List.filter #isArrowhead (RG.spliceVertices sd6)
      val intEdges6 =
        List.filter (fn e =>
          List.exists (fn v => #id v = #src e) nodes6
          andalso List.exists (fn v => #id v = #dst e) nodes6) (RG.spliceEdges sd6)
      val intE = hd intEdges6
      val eDet = RG.edgeDeterminant (sd6, #src intE, #dst intE)
      val arrId = #id (hd arrows6)
      val linkMults =
        sortInts (List.map (fn v => IntInf.toInt (RG.linkingNumber (sd6, #id v, arrId)))
          (List.filter (fn v => not (#isArrowhead v)) (RG.spliceVertices sd6)))

      (* Two transverse cusps: (y^2 - x^3)*(x^2 - y^3)
         = x^2*y^2 - y^5 - x^5 + x^3*y^3. Singular ground truth: delta=6, mu=11! *)
      val f2c = mpQ (xySpec, [(1, [2, 2]), (~1, [0, 5]), (~1, [5, 0]), (1, [3, 3])])
      val g2c = resolveOriginQ f2c
      val sd2c = RG.spliceDiagram g2c
      val arrows2c = List.filter #isArrowhead (RG.spliceVertices sd2c)
      val intEdges2c =
        let val ns = List.filter #isNode (RG.spliceVertices sd2c) in
          List.filter (fn e =>
            List.exists (fn v => #id v = #src e) ns
            andalso List.exists (fn v => #id v = #dst e) ns) (RG.spliceEdges sd2c)
        end

      (* Conjugate complex cusps over Q(i): (y^2 + x^2)^2 - x^5
         = y^4 + 2*x^2*y^2 + x^4 - x^5. Singular ground truth: delta=6, mu=11! *)
      val fConj = mpQ (xySpec, [(1, [0, 4]), (2, [2, 2]), (1, [4, 0]), (~1, [5, 0])])
      val gConj = resolveOriginQ fConj
    in
      (* f6 checks *)
      X.eq Int.toString ("f6 numVertices", 5, fn () => RG.numVertices g6);
      X.eq Int.toString ("f6 delta", 8, fn () => RG.deltaInvariant g6);
      X.eq Int.toString ("f6 milnor", 16, fn () => RG.milnorNumber g6);
      X.eq Int.toString ("f6 branches", 1, fn () => RG.numBranches g6);
      X.that ("f6 selfInts [-3,-3,-2,-2,-1]",
        sortInts (vecToList (RG.selfIntersections g6)) = [~3, ~3, ~2, ~2, ~1]);
      X.that ("f6 mults [4,6,12,13,26]",
        sortInts (vecToList (RG.multiplicities g6)) = [4, 6, 12, 13, 26]);
      X.that ("f6 cartan det 1", RG.cartanDeterminant g6 = z1);
      X.that ("f6 neg-def", isNegDefMat (RG.intersectionMatrix g6));
      X.that ("f6 minimal", RG.isMinimal g6);
      X.eq Int.toString ("f6 splice 2 nodes", 2, fn () => List.length nodes6);
      X.eq Int.toString ("f6 splice 1 internal edge", 1, fn () => List.length intEdges6);
      X.that ("f6 internal edge weights (1,13)",
        sortInts [#nearWeight intE, #farWeight intE] = [1, 13]);
      X.that ("f6 internal edgeDet = 1", eDet = z1);
      X.that ("f6 splice regular", RG.isRegularSplice sd6);
      X.that ("f6 splice linking recovers mults [4,6,12,13,26]", linkMults = [4, 6, 12, 13, 26]);
      X.eq Int.toString ("f6 puiseux delta", 8, fn () => #deltaInvariant ps6);
      X.eq Int.toString ("f6 puiseux milnor", 16, fn () => #milnorNumber ps6);
      X.eq Int.toString ("f6 puiseux ram=4", 4, fn () => #ramification (hd (#branches ps6)));

      (* Two transverse cusps checks *)
      X.eq Int.toString ("2-cusps delta", 6, fn () => RG.deltaInvariant g2c);
      X.eq Int.toString ("2-cusps milnor", 11, fn () => RG.milnorNumber g2c);
      X.eq Int.toString ("2-cusps branches", 2, fn () => RG.numBranches g2c);
      X.that ("2-cusps neg-def", isNegDefMat (RG.intersectionMatrix g2c));
      X.that ("2-cusps splice regular", RG.isRegularSplice sd2c);
      X.that ("2-cusps internal edgeDet = 5",
        RG.edgeDeterminant (sd2c, #src (hd intEdges2c), #dst (hd intEdges2c)) = IntInf.fromInt 5);
      X.that ("2-cusps arrowhead linking = 4",
        RG.linkingNumber (sd2c, #id (List.nth (arrows2c, 0)), #id (List.nth (arrows2c, 1)))
        = IntInf.fromInt 4);

      (* Conjugate complex cusps over Q(i) *)
      X.eq Int.toString ("conj-cusps delta", 6, fn () => RG.deltaInvariant gConj);
      X.eq Int.toString ("conj-cusps milnor", 11, fn () => RG.milnorNumber gConj);
      X.eq Int.toString ("conj-cusps branches", 2, fn () => RG.numBranches gConj);
      X.that ("conj-cusps neg-def", isNegDefMat (RG.intersectionMatrix gConj))
    end

  fun testResGraphOpsAndCurves () : unit =
    let
      val fCusp = mpQ (xySpec, [(1, [0, 2]), (~1, [3, 0])])
      val g = resolveOriginQ fCusp
      (* Blowup vertex and edge, then contract back to minimal *)
      val gBv = RG.blowupVertex (g, 0)
      val e0 = hd (RG.edges g)
      val gBe = RG.blowupEdge (g, #src e0, #dst e0)
      val gBvMin = RG.makeMinimal gBv
      val gBeMin = RG.makeMinimal gBe
      (* Connect two resolution graphs *)
      val gConn = RG.connectGraphs (g, g, 0, 0)

      (* Affine shifted cusp: (y - 2)^2 - (x - 3)^3 = 0 at (3, 2) *)
      val xS = MP.sub ratR (MP.var ratR (xySpec, 0), MP.const ratR (xySpec, qi 3))
      val yS = MP.sub ratR (MP.var ratR (xySpec, 1), MP.const ratR (xySpec, qi 2))
      val fShifted = MP.sub ratR (MP.pow ratR (yS, 2), MP.pow ratR (xS, 3))
      val cShifted = AlgCurve.affinePlaneCurve (RC.ratFieldCtx, #vars xySpec, fShifted)
      val gShifted =
        case RG.fromCurveAtPoint bdg (newAcQ (), cShifted, Vector.fromList [qi 3, qi 2]) of
          E.Decided (_, r) => r
        | E.Undetermined _ => X.fail "shifted cusp undetermined"

      (* Projective cuspidal cubic: Y^2*Z - X^3 = 0 at [0 : 0 : 1] *)
      val fProj = mpQ (xyzSpec, [(1, [0, 2, 1]), (~1, [3, 0, 0])])
      val cProj = AlgCurve.projectivePlaneCurve (RC.ratFieldCtx, #vars xyzSpec, fProj)
      val gProj =
        case RG.fromCurveAtPoint bdg (newAcQ (), cProj, Vector.fromList [qi 0, qi 0, qi 1]) of
          E.Decided (_, r) => r
        | E.Undetermined _ => X.fail "projective cusp undetermined"

      (* Tight blowup budget yields Undetermined cleanly *)
      val tightBdg : RG.budget = {
        math = MathBudget.default,
        maxAmbientDim = 8, maxDegree = 24, maxBasisSize = 64,
        maxBlowupSteps = 1, maxTwistRange = 4, maxPoints = 64,
        maxPrecisionBits = 128, maxQuadratureNodes = 32, maxFanCones = 32
      }
      val underRes = RG.fromBivariateAtOrigin tightBdg (newAcQ (), {poly = fCusp, xVar = 0, yVar = 1})
    in
      X.that ("blowupVertex non-minimal", not (RG.isMinimal gBv));
      X.that ("blowupVertex preserves delta", RG.deltaInvariant gBv = 1);
      X.that ("blowupVertex preserves milnor", RG.milnorNumber gBv = 2);
      X.that ("blowupVertex preserves cartan det 1", RG.cartanDeterminant gBv = z1);
      X.that ("makeMinimal undoes blowupVertex", RG.equal (gBvMin, g));

      X.that ("blowupEdge non-minimal", not (RG.isMinimal gBe));
      X.that ("blowupEdge preserves delta", RG.deltaInvariant gBe = 1);
      X.that ("blowupEdge preserves milnor", RG.milnorNumber gBe = 2);
      X.that ("blowupEdge preserves cartan det 1", RG.cartanDeterminant gBe = z1);
      X.that ("makeMinimal undoes blowupEdge", RG.equal (gBeMin, g));

      X.eq Int.toString ("connectGraphs vertices", 6, fn () => RG.numVertices gConn);
      X.eq Int.toString ("connectGraphs edges", 5, fn () => List.length (RG.edges gConn));
      X.that ("connectGraphs normal crossings", RG.isNormalCrossings gConn);

      X.eq Int.toString ("fromCurveAtPoint affine delta", 1, fn () => RG.deltaInvariant gShifted);
      X.eq Int.toString ("fromCurveAtPoint affine milnor", 2, fn () => RG.milnorNumber gShifted);
      X.eq Int.toString ("fromCurveAtPoint proj delta", 1, fn () => RG.deltaInvariant gProj);
      X.eq Int.toString ("fromCurveAtPoint proj milnor", 2, fn () => RG.milnorNumber gProj);

      X.that ("blowup budget yields Undetermined",
        case underRes of E.Undetermined _ => true | E.Decided _ => false);

      expectErr ("point not on curve raises Domain", E.Domain, fn () =>
        RG.fromCurveAtPoint bdg (newAcQ (), cShifted, Vector.fromList [qi 0, qi 0]));
      expectErr ("fromGraphData non-negative selfInt raises Domain", E.Domain, fn () =>
        RG.fromGraphData {
          vertices = [{id = 0, selfIntersection = 0, multiplicity = 1, canonicalMult = 1,
                       strictBranches = 1, blowupLevel = 1}],
          edges = []
        });
      expectErr ("fromGraphData duplicate edge raises Domain", E.Domain, fn () =>
        RG.fromGraphData {
          vertices = [
            {id = 0, selfIntersection = ~2, multiplicity = 1, canonicalMult = 1, strictBranches = 0, blowupLevel = 1},
            {id = 1, selfIntersection = ~2, multiplicity = 1, canonicalMult = 1, strictBranches = 0, blowupLevel = 2}
          ],
          edges = [{src = 0, dst = 1, weight = 1}, {src = 1, dst = 0, weight = 1}]
        })
    end

  (* ---- Section 2: RiemannSurf (H127) Helpers & Tests ---- *)

  (* Reduce a genus-1 upper-half-plane point tau in H to the standard SL_2(Z) fundamental domain:
     |Re(tau)| <= 1/2, |tau| >= 1. Returns certified ball equivalent to tau under SL_2(Z). *)
  fun reduceTauSL2Z (prec : int, tau0 : CB.t) : CB.t =
    let
      fun loop (k, t) =
        if k >= 32 then t
        else
          let
            val nShift = BF.roundInt (RB.mid (CB.re t))
            val t1 = if nShift = z0 then t else CB.sub prec (t, CB.fromIntInf nShift)
            val normSq = CB.absSq prec t1
          in
            if RB.provablyLt (normSq, RB.one) then
              loop (k + 1, CB.neg (CB.inv prec t1))
            else t1
          end
    in
      loop (0, tau0)
    end

  fun maxDiffFromSym (prec : int, tau : BLA.complex_mat) : real =
    let
      val g = BLA.complexRows tau
      fun scan (i, j, mx) =
        if i >= g then mx
        else if j >= g then scan (i + 1, i + 2, mx)
        else
          let
            val d = CB.sub prec (BLA.complexSub (tau, i, j), BLA.complexSub (tau, j, i))
            val mg = RB.toReal (CB.abs prec d)
          in
            scan (i, j + 1, Real.max (mx, mg))
          end
    in
      scan (0, 1, 0.0)
    end

  fun vecZeroWithin (prec : int, v : CB.t vector, tol : real) : bool =
    Vector.foldl (fn (z, ok) =>
      ok andalso CB.containsZero z andalso RB.toReal (CB.abs prec z) < tol) true v

  fun testRiemannEllipticCM1 () : unit =
    let
      (* E1: y^2 = x^3 - x (j = 1728, tau = i, End(E1) = Z[i], PARI omega_1 = 2.62205755429211981...) *)
      val p = rpInts [0, ~1, 0, 1]
      val prec = 80
      val rs = RS.fromHyperelliptic bdg {poly = p, prec = prec}
      val bps = RS.branchPoints rs
      val finPerms = RS.monodromyRepresentation rs
      val infPerm = RS.infiniteMonodromy rs
      val prodAll =
        P.compose (List.foldl (fn (q, a) => P.compose (a, q)) (P.identity 2) finPerms, infPerm)
      val hb = RS.homologyBasis rs
      val pm = RS.periodMatrices rs
      val rels = RS.verifyRiemannRelations rs
      val tau = BLA.complexSub (#smallPeriod pm, 0, 0)
      val tauFund = reduceTauSL2Z (prec, tau)
      val errI = RB.toReal (CB.abs prec (CB.sub prec (tauFund, CB.i)))

      (* Verify big period matches PARI ellinit([0,0,0,-1,0]).omega[1] = 2.62205755429211981046483958989 *)
      val om1 = BLA.complexSub (#omega1 pm, 0, 0)
      val om1Abs = RB.toReal (CB.abs prec om1)
      val pariOmega1 = 2.62205755429211981046483958989
      val om1Err = Real.abs (om1Abs - pariOmega1)

      (* Endomorphism ring Z[i] *)
      val endo = RS.endomorphismRing bdg rs
      val m0 = hd (#homologyReps endo)
      val m0Ros = RS.rosatiInvolution (endo, m0)
      val m0RosRos = RS.rosatiInvolution (endo, m0Ros)

      (* Abel-Jacobi tests: conjugate points (2, +/- sqrt(6)) and (3, +/- sqrt(24)) and P_0=(0,0) and P_oo *)
      val pts2 = RS.pointsOver (rs, CB.fromInt 2)
      val pts3 = RS.pointsOver (rs, CB.fromInt 3)
      val pts0 = RS.pointsOver (rs, CB.zero)
      val ptsInf = RS.pointsOver (rs, CB.indeterminate)
      val p1 = List.nth (pts2, 0)
      val p2 = List.nth (pts2, 1)
      val q1 = List.nth (pts3, 0)
      val q2 = List.nth (pts3, 1)
      val w0 = hd pts0
      val pInf = hd ptsInf
      val ajConjInf = RS.abelJacobiDivisor (rs, [(p1, 1), (p2, 1), (pInf, ~2)])
      val ajConjPair = RS.abelJacobiDivisor (rs, [(p1, 1), (p2, 1), (q1, ~1), (q2, ~1)])
      val ajConjW0 = RS.abelJacobiDivisor (rs, [(p1, 1), (p2, 1), (w0, ~2)])
      val aj2Tors = RS.abelJacobiDivisor (rs, [(w0, 2), (pInf, ~2)])
      val ajHalf = RS.abelJacobi (rs, pInf, w0)
      val (x2c, _) = RS.pointCoords p1
    in
      print ("  [E1 y^2=x^3-x] tau_fund = " ^ CB.toString {digits = 22, mode = RB.FmtMidpoint} tauFund
             ^ " (|tau_fund - i| = " ^ Real.toString errI ^ ")\n");
      X.eq Int.toString ("E1 precision", prec, fn () => RS.precision rs);
      X.eq Int.toString ("E1 genus", 1, fn () => RS.genus rs);
      X.eq Int.toString ("E1 degree", 2, fn () => RS.degree rs);
      X.eq Int.toString ("E1 sheetValuesAtBase len", 2, fn () => Vector.length (RS.sheetValuesAtBase rs));
      X.eq Int.toString ("E1 branchPoints count", 4, fn () => List.length bps);
      X.that ("E1 monodromy product = id", P.isIdentity prodAll);
      X.that ("E1 verifySymplecticBasis", RS.verifySymplecticBasis hb);
      X.that ("E1 rigor Certified", #rigor pm = E.Certified);
      X.that ("E1 Riemann symmetric", #isSymmetric rels = RB.SurelyTrue);
      X.that ("E1 Riemann Im(tau) > 0", #isImPositiveDefinite rels = RB.SurelyTrue);
      X.that ("E1 |tau_fund - i| < 1e-18", errI < 1.0e~18);
      X.that ("E1 tau_fund contains i", CB.contains (tauFund, CB.i));
      X.that ("E1 |omega1| matches PARI ellperiods to 1e-15", om1Err < 1.0e~15);
      X.eq Int.toString ("E1 End(J) rank = 2 (Z[i])", 2, fn () => #rank endo);
      X.that ("E1 End(J) commutative", #isCommutative endo);
      X.that ("E1 Rosati Gram det = 4", IM.det (#rosatiMatrix endo) = IntInf.fromInt 4);
      X.that ("E1 Rosati involution is order 2", m0RosRos = m0);
      X.that ("E1 pointCoords x=2", CB.contains (x2c, CB.fromInt 2));
      X.eq Int.toString ("E1 pointsOver(2) count", 2, fn () => List.length pts2);
      X.eq Int.toString ("E1 pointsOver(oo) count", 1, fn () => List.length ptsInf);
      X.that ("E1 AJ(P1 + P2 - 2*P_oo) = 0 mod Lambda", vecZeroWithin (prec, ajConjInf, 1.0e~16));
      X.that ("E1 AJ(P1 + P2 - Q1 - Q2) = 0 mod Lambda", vecZeroWithin (prec, ajConjPair, 1.0e~16));
      X.that ("E1 AJ(P1 + P2 - 2*P0) = 0 mod Lambda", vecZeroWithin (prec, ajConjW0, 1.0e~16));
      X.that ("E1 AJ(2*P0 - 2*P_oo) = 0 mod Lambda", vecZeroWithin (prec, aj2Tors, 1.0e~16));
      X.that ("E1 AJ(P0 - P_oo) != 0 mod Lambda (2-torsion)", not (CB.containsZero (Vector.sub (ajHalf, 0))))
    end

  fun testRiemannEllipticCM2AndIsogeny () : unit =
    let
      (* E2: y^2 - x^3 + 1 = 0 via fromIntPoly (j = 0, tau_fund = 1/2 + i*sqrt(3)/2 or -1/2 + i*sqrt(3)/2) *)
      val fE2 = mpZ (xySpec, [(1, [0, 2]), (~1, [3, 0]), (1, [0, 0])])
      val prec = 80
      val rsE2 = RS.fromIntPoly bdg {poly = fE2, xVar = 0, yVar = 1, prec = prec}
      val rels2 = RS.verifyRiemannRelations rsE2
      val tau2 = BLA.complexSub (RS.smallPeriodMatrix rsE2, 0, 0)
      val tau2Fund = reduceTauSL2Z (prec, tau2)
      (* Fundamental domain point is +/- 1/2 + i*sqrt(3)/2; check tau2Fund^2 +/- tau2Fund + 1 = 0 *)
      val sq = CB.sqr prec tau2Fund
      val pPlus = CB.add prec (CB.add prec (sq, tau2Fund), CB.one)
      val pMinus = CB.add prec (CB.sub prec (sq, tau2Fund), CB.one)
      val errZ3 = Real.min (RB.toReal (CB.abs prec pPlus), RB.toReal (CB.abs prec pMinus))
      val endo2 = RS.endomorphismRing bdg rsE2

      (* Isogeny & Isomorphism cross-checks *)
      val rsE1 = RS.fromHyperelliptic bdg {poly = rpInts [0, ~1, 0, 1], prec = 72}
      (* Isomorphic twist over C: y^2 = x^3 - 4*x *)
      val rsE1Twist = RS.fromHyperelliptic bdg {poly = rpInts [0, ~4, 0, 1], prec = 72}
      (* 2-isogenous but NOT isomorphic over C: y^2 = x^3 - 11*x + 14 (j = 287496, tau = 2i) *)
      val rsE2i = RS.fromHyperelliptic bdg {poly = rpInts [14, ~11, 0, 1], prec = 72}

      val isogTwist = RS.isIsogenous bdg (rsE1, rsE1Twist)
      val isomTwist = RS.isIsomorphic bdg (rsE1, rsE1Twist)
      val isog2i = RS.isIsogenous bdg (rsE1, rsE2i)
      val isom2i = RS.isIsomorphic bdg (rsE1, rsE2i)
      val isogE1E2 = RS.isIsogenous bdg (rsE1, rsE2)
      val isomE1E2 = RS.isIsomorphic bdg (rsE1, rsE2)

      (* Also test fromComplexBallPoly directly on y^2 - x^3 + x *)
      val cbSpec : MP.ring_spec = xySpec
      val cbRing : CB.t RC.ring_ctx = {
        name = "CB", isCommutative = true, characteristic = z0,
        zero = CB.zero, one = CB.one, isZero = CB.isZero,
        equal = fn (a, b) => CB.eq (a, b) = RB.SurelyTrue,
        compare = fn _ => EQUAL,
        toString = fn z => CB.toString {digits = 8, mode = RB.FmtMidpoint} z,
        add = CB.add 80, sub = CB.sub 80, neg = CB.neg, mul = CB.mul 80,
        fromInt = CB.fromIntInf, invOpt = fn z => SOME (CB.inv 80 z)
      }
      val fCB = MP.fromTerms cbRing (cbSpec, [
        (CB.one, mkM [0, 2]),
        (CB.neg CB.one, mkM [3, 0]),
        (CB.one, mkM [1, 0])
      ])
      val rsCB = RS.fromComplexBallPoly bdg {poly = fCB, xVar = 0, yVar = 1, prec = 64}
      val tauCBFund = reduceTauSL2Z (64, BLA.complexSub (RS.smallPeriodMatrix rsCB, 0, 0))
    in
      print ("  [E2 y^2=x^3-1] tau_fund = " ^ CB.toString {digits = 22, mode = RB.FmtMidpoint} tau2Fund
             ^ " (|tau^2 +/- tau + 1| = " ^ Real.toString errZ3 ^ ")\n");
      X.eq Int.toString ("E2 genus", 1, fn () => RS.genus rsE2);
      X.that ("E2 Riemann symmetric", #isSymmetric rels2 = RB.SurelyTrue);
      X.that ("E2 Riemann Im(tau) > 0", #isImPositiveDefinite rels2 = RB.SurelyTrue);
      X.that ("E2 |tau^2 +/- tau + 1| < 1e-18", errZ3 < 1.0e~18);
      X.eq Int.toString ("E2 End(J) rank = 2 (Z[zeta_3])", 2, fn () => #rank endo2);
      X.that ("E2 End(J) commutative", #isCommutative endo2);
      X.that ("E2 Rosati Gram det = 3", IM.det (#rosatiMatrix endo2) = IntInf.fromInt 3);

      X.that ("E1 ~ E1_twist isogenous", Option.isSome isogTwist);
      X.that ("E1 ~= E1_twist isomorphic (Sp(2,Z))",
        case isomTwist of
          SOME m => IntInf.abs (IM.det m) = z1
        | NONE => false);
      X.that ("E1 ~ E2i 2-isogenous",
        case isog2i of
          SOME m => IM.det m <> z0
        | NONE => false);
      X.that ("E1 !~= E2i NOT isomorphic over C", not (Option.isSome isom2i));
      X.that ("E1 !~ E2 NOT isogenous", not (Option.isSome isogE1E2));
      X.that ("E1 !~= E2 NOT isomorphic", not (Option.isSome isomE1E2));
      X.eq Int.toString ("fromComplexBallPoly E1 genus", 1, fn () => RS.genus rsCB);
      X.that ("fromComplexBallPoly E1 tau_fund contains i", CB.contains (tauCBFund, CB.i))
    end

  fun testRiemannGenus2CM () : unit =
    let
      (* Genus-2 CM curve: y^2 = x^5 - 1 (End(J) = Z[zeta_5], rank 4!) *)
      val p = rpInts [~1, 0, 0, 0, 0, 1]
      val prec = 72
      val rs = RS.fromHyperelliptic bdg {poly = p, prec = prec}
      val hb = RS.homologyBasis rs
      val tau = RS.smallPeriodMatrix rs
      val rels = RS.verifyRiemannRelations rs
      val symErr = maxDiffFromSym (prec, tau)
      val endo = RS.endomorphismRing bdg rs

      (* Abel-Jacobi check on genus-2 curve: (2, +/- sqrt(31)) + (-2)*P_oo = 0 mod Lambda *)
      val pts2 = RS.pointsOver (rs, CB.fromInt 2)
      val ptsInf = RS.pointsOver (rs, CB.indeterminate)
      val ajRes = RS.abelJacobiDivisor (rs, [(List.nth (pts2, 0), 1), (List.nth (pts2, 1), 1), (hd ptsInf, ~2)])
    in
      print ("  [G2 y^2=x^5-1] |tau - tau^T|_inf = " ^ Real.toString symErr
             ^ ", End rank = " ^ Int.toString (#rank endo) ^ "\n");
      X.eq Int.toString ("G2 genus", 2, fn () => RS.genus rs);
      X.eq Int.toString ("G2 degree", 2, fn () => RS.degree rs);
      X.eq Int.toString ("G2 branchPoints count", 6, fn () => List.length (RS.branchPoints rs));
      X.that ("G2 verifySymplecticBasis", RS.verifySymplecticBasis hb);
      X.that ("G2 Riemann symmetric", #isSymmetric rels = RB.SurelyTrue);
      X.that ("G2 Riemann Im(tau) > 0", #isImPositiveDefinite rels = RB.SurelyTrue);
      X.that ("G2 |tau - tau^T| < 1e-14", symErr < 1.0e~14);
      X.eq Int.toString ("G2 End(J) rank = 4 (Z[zeta_5])", 4, fn () => #rank endo);
      X.that ("G2 End(J) commutative", #isCommutative endo);
      X.that ("G2 AJ(P1 + P2 - 2*P_oo) = 0 mod Lambda", vecZeroWithin (prec, ajRes, 1.0e~13))
    end

  fun testRiemannGenus3NonHyperelliptic () : unit =
    let
      (* 1. Non-hyperelliptic genus-3 Fermat quartic: x^4 + y^4 - 1 = 0 (degree 4, unramified at oo!) *)
      val fFermat = mpQ (xySpec, [(1, [4, 0]), (1, [0, 4]), (~1, [0, 0])])
      val precF = 56
      val rsF = RS.fromRatPoly bdg {poly = fFermat, xVar = 0, yVar = 1, prec = precF}
      val hbF = RS.homologyBasis rsF
      val tauF = RS.smallPeriodMatrix rsF
      val relsF = RS.verifyRiemannRelations rsF
      val symErrF = maxDiffFromSym (precF, tauF)

      (* 2. Non-hyperelliptic genus-3 Picard curve: y^3 - (x^4 - 1) = 0 (degree 3, ramified at oo!) *)
      val fPicard = mpQ (xySpec, [(1, [0, 3]), (~1, [4, 0]), (1, [0, 0])])
      val precP = 56
      val rsP = RS.fromRatPoly bdg {poly = fPicard, xVar = 0, yVar = 1, prec = precP}
      val hbP = RS.homologyBasis rsP
      val tauP = RS.smallPeriodMatrix rsP
      val relsP = RS.verifyRiemannRelations rsP
      val symErrP = maxDiffFromSym (precP, tauP)

      (* 3. Non-superelliptic non-CM curve y^2 + x*y - x^3 - 1 = 0 (exercises general all-sheets path!
            PARI ellinit([1,0,0,0,1]): j = -1/433, tau_fund = +/-0.5 + 0.869729226614210807...*i, End = Z rank 1) *)
      val fNonSuper = mpQ (xySpec, [(1, [0, 2]), (1, [1, 1]), (~1, [3, 0]), (~1, [0, 0])])
      val precNS = 64
      val rsNS = RS.fromRatPoly bdg {poly = fNonSuper, xVar = 0, yVar = 1, prec = precNS}
      val tauNSFund = reduceTauSL2Z (precNS, BLA.complexSub (RS.smallPeriodMatrix rsNS, 0, 0))
      val imNS = RB.toReal (CB.im tauNSFund)
      val reNS = Real.abs (RB.toReal (CB.re tauNSFund))
      val pariImNS = 0.869729226614210807253021414113
      val endoNS = RS.endomorphismRing bdg rsNS
    in
      print ("  [G3 Fermat x^4+y^4=1] |tau - tau^T|_inf = " ^ Real.toString symErrF ^ "\n");
      print ("  [G3 Picard y^3=x^4-1] |tau - tau^T|_inf = " ^ Real.toString symErrP ^ "\n");
      print ("  [Non-superelliptic y^2+xy=x^3+1] tau_fund = "
             ^ CB.toString {digits = 18, mode = RB.FmtMidpoint} tauNSFund
             ^ ", End rank = " ^ Int.toString (#rank endoNS) ^ "\n");
      X.eq Int.toString ("Fermat genus", 3, fn () => RS.genus rsF);
      X.eq Int.toString ("Fermat degree", 4, fn () => RS.degree rsF);
      X.eq Int.toString ("Fermat finite branchPoints", 4, fn () => List.length (RS.branchPoints rsF));
      X.that ("Fermat unramified at oo", P.isIdentity (RS.infiniteMonodromy rsF));
      X.that ("Fermat verifySymplecticBasis", RS.verifySymplecticBasis hbF);
      X.that ("Fermat Riemann symmetric", #isSymmetric relsF = RB.SurelyTrue);
      X.that ("Fermat Riemann Im(tau) > 0", #isImPositiveDefinite relsF = RB.SurelyTrue);
      X.that ("Fermat |tau - tau^T| < 1e-14", symErrF < 1.0e~14);

      X.eq Int.toString ("Picard genus", 3, fn () => RS.genus rsP);
      X.eq Int.toString ("Picard degree", 3, fn () => RS.degree rsP);
      X.eq Int.toString ("Picard branchPoints (4 fin + oo)", 5, fn () => List.length (RS.branchPoints rsP));
      X.that ("Picard ramified at oo", not (P.isIdentity (RS.infiniteMonodromy rsP)));
      X.that ("Picard verifySymplecticBasis", RS.verifySymplecticBasis hbP);
      X.that ("Picard Riemann symmetric", #isSymmetric relsP = RB.SurelyTrue);
      X.that ("Picard Riemann Im(tau) > 0", #isImPositiveDefinite relsP = RB.SurelyTrue);
      X.that ("Picard |tau - tau^T| < 1e-14", symErrP < 1.0e~14);

      X.eq Int.toString ("non-superelliptic genus", 1, fn () => RS.genus rsNS);
      X.that ("non-superelliptic |Re(tau_fund)| = 0.5", Real.abs (reNS - 0.5) < 1.0e~14);
      X.that ("non-superelliptic Im(tau_fund) matches PARI to 1e-14", Real.abs (imNS - pariImNS) < 1.0e~14);
      X.eq Int.toString ("non-superelliptic non-CM End(E) rank = 1 (Z)", 1, fn () => #rank endoNS)
    end

  fun testRiemannErrors () : unit =
    let
      val rs1 = RS.fromHyperelliptic bdg {poly = rpInts [0, ~1, 0, 1], prec = 64}
      val rs2 = RS.fromHyperelliptic bdg {poly = rpInts [~1, 0, 0, 1], prec = 64}
      val p1 = hd (RS.pointsOver (rs1, CB.fromInt 2))
      val p2 = hd (RS.pointsOver (rs2, CB.fromInt 2))
      val endo1 = RS.endomorphismRing bdg rs1
    in
      expectErr ("hyperelliptic degree < 3 raises Domain", E.Domain, fn () =>
        RS.fromHyperelliptic bdg {poly = rpInts [~1, 0, 1], prec = 64});
      expectErr ("hyperelliptic repeated root raises Domain", E.Domain, fn () =>
        RS.fromHyperelliptic bdg {poly = rpInts [0, 0, ~1, 1], prec = 64});
      expectErr ("abelJacobiDivisor nonzero degree raises Domain", E.Domain, fn () =>
        RS.abelJacobiDivisor (rs1, [(p1, 1)]));
      expectErr ("abelJacobi cross-surface points raises Domain", E.Domain, fn () =>
        RS.abelJacobi (rs1, p1, p2));
      expectErr ("rosatiInvolution wrong matrix dim raises DimensionMismatch", E.DimensionMismatch, fn () =>
        RS.rosatiInvolution (endo1, IM.identity 4))
    end

  val tests : T.test =
    T.describe "P6.M5b ResGraph & RiemannSurf" [
      T.describe "ResGraph (H125)" [
        T.it "ordinary node y^2 - x^2(x+1)" testResGraphNode,
        T.it "ordinary cusp y^2 - x^3 & toric & vertical cusp" testResGraphCusp,
        T.it "tacnode, (2,5) cusp, and D4 triple point" testResGraphTacnodeCusp25D4,
        T.it "higher Puiseux (y^2-x^3)^2-x^5*y, two cusps, and conjugate cusps" testResGraphHigherPuiseux,
        T.it "graph blowup/contraction, fromCurveAtPoint, and error guards" testResGraphOpsAndCurves
      ],
      T.describe "RiemannSurf (H127)" [
        T.it "elliptic CM curve y^2 = x^3 - x (tau = i, Z[i], Abel-Jacobi)" testRiemannEllipticCM1,
        T.it "elliptic CM curve y^2 = x^3 - 1, isogeny, isomorphism, ComplexBallPoly" testRiemannEllipticCM2AndIsogeny,
        T.it "genus-2 CM curve y^2 = x^5 - 1 (Z[zeta_5], Riemann relations, AJ)" testRiemannGenus2CM,
        T.it "non-hyperelliptic genus-3 Fermat quartic & Picard curve" testRiemannGenus3NonHyperelliptic,
        T.it "error and domain guards" testRiemannErrors
      ]
    ]
end

val () = Suite.main ResRiemannTest.tests
