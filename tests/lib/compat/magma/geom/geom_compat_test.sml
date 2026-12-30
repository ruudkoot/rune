(* libraries: test/unit rational random collections math/algebra math/data math/nt math/poly math/realinf math/linalg sparse/exact math/commalg math/funfield math/topology math/polytope math/scheme compat/magma/geom *)
(* End-to-end acceptance tests for ALL 12 typed Magma V2.30 compatibility
   facades in `lib/compat/magma/geom`:
   1. MagmaScheme (`H122`)
   2. MagmaSheaf (`H123`)
   3. MagmaCrv (`H124`)
   4. MagmaGrphRes (`H125`)
   5. MagmaAlgSrf (`H126`)
   6. MagmaRieSrf (`H127`)
   7. MagmaGrdRng (`H128`)
   8. MagmaToric (`H129`)
   9. MagmaSmpCpx (`H153`)
   10. MagmaPlane (`H154`)
   11. MagmaIncGeom (`H155`)
   12. MagmaPolyhedra (`H156`)

   Exercises every facade end-to-end plus cross-facade type sharing
   (`MagmaScheme` <-> `MagmaSheaf` <-> `MagmaCrv` <-> `MagmaAlgSrf`,
   `MagmaPolyhedra` <-> `MagmaToric`) and `MathTables.polytopeHook` database
   bridging inside a 16 MiB fixed-heap VM.

   Pure SML '97; zero mutable refs, strictly ASCII, ZERO compat/pari imports. *)
structure GeomCompatTest =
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
  structure SB = SchemeBudget
  structure PM = PModule
  structure NP = NewtonPoly
  structure RB = RealBall
  structure CB = ComplexBall
  structure IM = IntMat
  structure MD = MathData
  structure E = MathError

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : R.t = R.fromInt n
  fun qr (a : int, b : int) : R.t = R.make (z a, z b)
  fun iv (xs : int list) : IntInf.int vector = Vector.fromList (List.map z xs)
  fun qv (xs : int list) : R.t vector = Vector.fromList (List.map qi xs)
  fun sv (xs : string list) : string vector = Vector.fromList xs

  val qF : R.t RC.field_ctx = RC.ratFieldCtx
  val qR : R.t RC.ring_ctx = #ring qF

  val ff5Obj : FF.field = FF.init (z 5, 1)
  val ff5 : FF.elt RC.finite_field_ctx = FF.finiteFieldCtx ff5Obj
  val f5F : FF.elt RC.field_ctx = #field ff5
  val f5R : FF.elt RC.ring_ctx = #ring f5F

  val bdg : SB.t = {
    math = MathBudget.default,
    maxAmbientDim = 16,
    maxDegree = 32,
    maxBasisSize = 128,
    maxBlowupSteps = 32,
    maxTwistRange = 32,
    maxPoints = 4096,
    maxPrecisionBits = 256,
    maxQuadratureNodes = 64,
    maxFanCones = 256
  }

  fun factorUniQ (p : R.t PC.poly) : R.t * (R.t PC.poly * int) list =
    let val (lc, facs) = PF.factorRatPoly (RP.fromCoeffs p) in
      (lc, List.map (fn (g, e) => (RP.toCoeffs g, e)) facs)
    end

  fun mkSpec (vs : string list) : MP.ring_spec = {vars = Vector.fromList vs}
  fun mkM (es : int list) : MP.mono = Vector.fromList es

  fun mpQ (sp : MP.ring_spec, terms : (int * int list) list) : R.t MP.mpoly =
    MP.fromTerms qR (sp, List.map (fn (c, es) => (qi c, mkM es)) terms)

  fun mpF5 (sp : MP.ring_spec, terms : (int * int list) list) : FF.elt MP.mpoly =
    MP.fromTerms f5R (sp, List.map (fn (c, es) => (FF.ofInt (ff5Obj, z c), mkM es)) terms)

  fun unwrap (label : string, d : ('a, 'p) E.decision) : 'a =
    case d of
      E.Decided v => v
    | E.Undetermined {reason, ...} => Expect.fail (label ^ " undetermined: " ^ reason)

  fun expectInt (label : string, expected : int, actual : int) : unit =
    Expect.eq Int.toString (label, expected, fn () => actual)

  fun expectIntInf (label : string, expected : IntInf.int, actual : IntInf.int) : unit =
    Expect.eq IntInf.toString (label, expected, fn () => actual)

  (* ---- 1. MagmaScheme (H122) ---- *)
  fun testMagmaScheme () =
    let
      val a2 = MagmaScheme.AffineSpace (qF, sv ["x", "y"])
      val p2 = MagmaScheme.ProjectiveSpace (qF, sv ["x", "y", "z"])
      val wp2 = MagmaScheme.WeightedProjectiveSpace (qF, sv ["x", "y", "z"], Vector.fromList [1, 1, 2])
      val pp = MagmaScheme.ProductProjectiveSpace (qF, sv ["x0", "x1", "y0", "y1"], Vector.fromList [1, 1])
      val spP2 = Scheme.ambientRingSpec p2
      val spA2 = Scheme.ambientRingSpec a2

      (* Smooth conic x^2 + y^2 - z^2 = 0 and line x = 0 in P^2 *)
      val fConic = mpQ (spP2, [(1, [2, 0, 0]), (1, [0, 2, 0]), (~1, [0, 0, 2])])
      val fLine = mpQ (spP2, [(1, [1, 0, 0])])
      val conic = MagmaScheme.Scheme (p2, [fConic])
      val line = MagmaScheme.Scheme (p2, [fLine])
      val _ = (wp2, pp, MagmaScheme.AmbientSpace conic)

      val () = expectInt ("MagmaScheme.DefiningEquations len", 1, List.length (MagmaScheme.DefiningEquations conic))
      val () = expectInt ("MagmaScheme.Dimension conic", 1, unwrap ("dim conic", MagmaScheme.Dimension (bdg, conic)))
      val () = expectIntInf ("MagmaScheme.Degree conic", z 2, unwrap ("deg conic", MagmaScheme.Degree (bdg, conic)))
      val () = expectInt ("MagmaScheme.ArithmeticGenus conic", 0, unwrap ("pa conic", MagmaScheme.ArithmeticGenus (bdg, conic)))
      val () = Expect.that ("MagmaScheme.IsReduced conic", MagmaScheme.IsReduced (bdg, factorUniQ, conic))
      val () = Expect.that ("MagmaScheme.IsIrreducible conic", MagmaScheme.IsIrreducible (bdg, factorUniQ, conic))
      val () = Expect.that ("MagmaScheme.IsNonsingular conic", MagmaScheme.IsNonsingular (bdg, conic))

      (* Reducible nodal union x * y = 0 in P^2 *)
      val fUnion = mpQ (spP2, [(1, [1, 1, 0])])
      val twoLines = MagmaScheme.Scheme (p2, [fUnion])
      val comps = unwrap ("comps", MagmaScheme.IrreducibleComponents (bdg, factorUniQ, twoLines))
      val () = expectInt ("MagmaScheme.IrreducibleComponents count", 2, List.length comps)
      val sing = unwrap ("sing", MagmaScheme.SingularSubscheme (bdg, twoLines))
      val () = expectInt ("MagmaScheme.SingularSubscheme dim", 0, unwrap ("dim sing", MagmaScheme.Dimension (bdg, sing)))

      (* Meet, Join, Difference *)
      val inter = unwrap ("meet", MagmaScheme.Meet (bdg, conic, line))
      val () = expectInt ("MagmaScheme.Meet dim", 0, unwrap ("dim meet", MagmaScheme.Dimension (bdg, inter)))
      val () = expectIntInf ("MagmaScheme.Meet deg", z 2, unwrap ("deg meet", MagmaScheme.Degree (bdg, inter)))
      val joined = unwrap ("join", MagmaScheme.Join (bdg, conic, line))
      val () = expectIntInf ("MagmaScheme.Join deg", z 3, unwrap ("deg join", MagmaScheme.Degree (bdg, joined)))
      val diff = unwrap ("diff", MagmaScheme.Difference (bdg, joined, line))
      val () = Expect.that ("MagmaScheme.Difference recovers conic", Scheme.equal bdg (diff, conic))

      (* Blowup A^2 at origin *)
      val a2Sch = MagmaScheme.Scheme (a2, [])
      val originSch = MagmaScheme.Scheme (a2, [mpQ (spA2, [(1, [1, 0])]), mpQ (spA2, [(1, [0, 1])])])
      val bl = unwrap ("blowup", MagmaScheme.Blowup (bdg, a2Sch, originSch))
      val () = expectInt ("MagmaScheme.Blowup dim", 2, unwrap ("dim bl", MagmaScheme.Dimension (bdg, #blownUp bl)))

      (* RationalPoints over F_5, PointSearch over Q, PointsOverAlgebraicClosure *)
      val p2F5 = MagmaScheme.ProjectiveSpace (f5F, sv ["x", "y", "z"])
      val lineF5 = MagmaScheme.Scheme (p2F5, [mpF5 (Scheme.ambientRingSpec p2F5, [(1, [1, 0, 0])])])
      val ptsF5 = unwrap ("pts F5", MagmaScheme.RationalPoints (bdg, ff5, lineF5))
      val () = expectInt ("MagmaScheme.RationalPoints line/F_5 = 6", 6, List.length ptsF5)

      val ptsQ = unwrap ("ptSearch", MagmaScheme.PointSearch (bdg, z 2, conic))
      val () = Expect.that ("MagmaScheme.PointSearch finds Q-points on conic", List.length ptsQ >= 4)

      val ac0 = AC.init (#math bdg, qF)
      val (_, algPts) = unwrap ("algPts", MagmaScheme.PointsOverAlgebraicClosure (bdg, ac0, inter))
      val () = expectInt ("MagmaScheme.PointsOverAlgebraicClosure conic cap line = 2", 2, List.length algPts)

      (* SchemeMap: Map, Evaluate, Compose, Image, Pullback, IsInvertible, Graph, BaseScheme *)
      val p2S = MagmaScheme.Scheme (p2, [])
      val xV = MP.var qR (spP2, 0)
      val yV = MP.var qR (spP2, 1)
      val zV = MP.var qR (spP2, 2)
      val phi = MagmaScheme.Map (p2S, p2S, Vector.fromList [yV, zV, xV])
      val phi2 = MagmaScheme.Compose (phi, phi)
      val evOpt = MagmaScheme.Evaluate (phi, qv [1, 2, 3])
      val () = Expect.that ("MagmaScheme.Evaluate permutes coords", Option.isSome evOpt)
      val img = unwrap ("image", MagmaScheme.Image (bdg, phi))
      val () = expectInt ("MagmaScheme.Image dim", 2, unwrap ("dim img", MagmaScheme.Dimension (bdg, img)))
      val pb = unwrap ("pullback", MagmaScheme.Pullback (bdg, phi, line))
      val () = expectInt ("MagmaScheme.Pullback dim", 1, unwrap ("dim pb", MagmaScheme.Dimension (bdg, pb)))
      val (invFlag, invOpt) = unwrap ("isInv", MagmaScheme.IsInvertible (bdg, phi2))
      val () = Expect.that ("MagmaScheme.IsInvertible", invFlag andalso Option.isSome invOpt)
      val gr = unwrap ("graph", MagmaScheme.Graph (bdg, phi))
      val () = expectInt ("MagmaScheme.Graph dim", 2, unwrap ("dim gr", MagmaScheme.Dimension (bdg, gr)))
      val bs = unwrap ("baseScheme", MagmaScheme.BaseScheme (bdg, phi))
      val () = Expect.that ("MagmaScheme.BaseScheme empty for iso", Scheme.isEmpty bdg bs)

      (* LinearSystem *)
      val ls = MagmaScheme.LinearSystem (p2, 2)
      val () = expectInt ("MagmaScheme.LinearSystem |O(2)| sections", 6, Vector.length (MagmaScheme.Sections ls))
      val ls1 = MagmaScheme.LinearSystemThroughPoints (ls, [(qv [1, 0, 0], 1)])
      val () = expectInt ("MagmaScheme.LinearSystemThroughPoints sections", 5, Vector.length (MagmaScheme.Sections ls1))
      val lsMap = MagmaScheme.LinearSystemMap (ls, conic)
      val () = Expect.that ("MagmaScheme.LinearSystemMap evaluates on conic pt",
        Option.isSome (MagmaScheme.Evaluate (lsMap, qv [1, 0, 1])))
    in
      ()
    end

  (* ---- 2. MagmaSheaf (H123) ---- *)
  fun testMagmaSheaf () =
    let
      (* Directly reuse MagmaScheme.sch inside MagmaSheaf via where-type sharing! *)
      val p2 = MagmaScheme.ProjectiveSpace (qF, sv ["x", "y", "z"])
      val p2S = MagmaScheme.Scheme (p2, [])
      val oP2 = MagmaSheaf.StructureSheaf (p2S, 0)
      val oP2_1 = MagmaSheaf.Twist (oP2, 1)

      val freeM = PM.free (qF, Scheme.ambientRingSpec p2, PM.TOP GroebnerCtx.GrevLex, Vector.fromList [0])
      val shFromM = MagmaSheaf.Sheaf (freeM, p2S)
      val sat = unwrap ("sat", MagmaSheaf.SaturateSheaf (bdg, shFromM))

      val secs = unwrap ("secs", MagmaSheaf.GlobalSections (bdg, oP2_1, 0))
      val () = expectInt ("MagmaSheaf.GlobalSections H^0(P^2, O(1)) = 3", 3, List.length secs)
      val h2m3 = unwrap ("h2(-3)", MagmaSheaf.CohomologyDimension (bdg, oP2, 2, ~3))
      val () = expectInt ("MagmaSheaf.CohomologyDimension h^2(P^2, O(-3)) = 1", 1, h2m3)
      val tbl = unwrap ("cohTable", MagmaSheaf.CohomologyTable (bdg, sat, ~3, 1))
      val () = expectInt ("MagmaSheaf.CohomologyTable h^0(O(1)) = 3", 3,
        Vector.sub (Vector.sub (#entries tbl, 0), 4))
      val chi2 = unwrap ("chi(2)", MagmaSheaf.EulerCharacteristic (bdg, oP2, 2))
      val () = expectInt ("MagmaSheaf.EulerCharacteristic chi(P^2, O(2)) = 6", 6, chi2)

      val omegaP2 = unwrap ("omegaP2", MagmaSheaf.CanonicalSheaf (bdg, p2S))
      val () = expectInt ("MagmaSheaf.CanonicalSheaf h^2(omega_P2) = 1", 1,
        unwrap ("h2 omega", MagmaSheaf.CohomologyDimension (bdg, omegaP2, 2, 0)))

      val homSh = unwrap ("sheafHom", MagmaSheaf.SheafHom (bdg, oP2, oP2_1))
      val () = expectInt ("MagmaSheaf.SheafHom h^0(Hom(O, O(1))) = 3", 3,
        unwrap ("h0 hom", MagmaSheaf.CohomologyDimension (bdg, homSh, 0, 0)))

      val line = MagmaScheme.Scheme (p2, [mpQ (Scheme.ambientRingSpec p2, [(1, [1, 0, 0])])])
      val divSh = unwrap ("divToSheaf", MagmaSheaf.DivisorToSheaf (bdg, p2S, [(line, 1)]))
      val () = expectInt ("MagmaSheaf.DivisorToSheaf O(H) h^0 = 3", 3,
        unwrap ("h0 divSh", MagmaSheaf.CohomologyDimension (bdg, divSh, 0, 0)))

      val lf = unwrap ("isLF", MagmaSheaf.IsLocallyFree (bdg, oP2_1))
      val () = Expect.that ("MagmaSheaf.IsLocallyFree O(1) = (true, SOME 1)", lf = (true, SOME 1))
      val acm = unwrap ("isACM", MagmaSheaf.IsArithmeticallyCohenMacaulay (bdg, oP2_1))
      val () = Expect.that ("MagmaSheaf.IsArithmeticallyCohenMacaulay O(1)", acm)
    in
      ()
    end

  (* ---- 3. MagmaCrv (H124) ---- *)
  fun testMagmaCrv () =
    let
      (* Conic over Q: x^2 + y^2 - z^2 = 0 *)
      val p2Q = MagmaScheme.ProjectiveSpace (qF, sv ["x", "y", "z"])
      val spQ = Scheme.ambientRingSpec p2Q
      val fConic = mpQ (spQ, [(1, [2, 0, 0]), (1, [0, 2, 0]), (~1, [0, 0, 2])])
      val conic = MagmaCrv.Curve (p2Q, fConic)
      val () = expectIntInf ("MagmaCrv.Degree conic", z 2, unwrap ("deg conic", MagmaCrv.Degree (bdg, conic)))
      val () = expectInt ("MagmaCrv.Genus conic", 0, unwrap ("g conic", MagmaCrv.Genus (bdg, conic)))
      val () = expectInt ("MagmaCrv.ArithmeticGenus conic", 0, unwrap ("pa conic", MagmaCrv.ArithmeticGenus (bdg, conic)))
      val paramOpt = unwrap ("param conic", MagmaCrv.Parametrization (bdg, conic, SOME (qv [1, 0, 1])))
      val () = Expect.that ("MagmaCrv.Parametrization conic SOME", Option.isSome paramOpt)

      (* Nodal cubic over Q: y^2*z - x^3 - x^2*z = 0 *)
      val fNode = mpQ (spQ, [(1, [0, 2, 1]), (~1, [3, 0, 0]), (~1, [2, 0, 1])])
      val nodal = MagmaCrv.Curve (p2Q, fNode)
      val sings = unwrap ("sings nodal", MagmaCrv.SingularPoints (bdg, factorUniQ, nodal))
      val () = expectInt ("MagmaCrv.SingularPoints nodal count", 1, List.length sings)
      val () = Expect.that ("MagmaCrv.SingularPoints node flag", #isNode (hd sings))

      (* Elliptic curve over F_5: y^2*z - x^3 - x*z^2 = 0 *)
      val p2F5 = MagmaScheme.ProjectiveSpace (f5F, sv ["x", "y", "z"])
      val sp5 = Scheme.ambientRingSpec p2F5
      val fEll5 = mpF5 (sp5, [(1, [0, 2, 1]), (4, [3, 0, 0]), (4, [1, 0, 2])])
      val ell5 = MagmaCrv.Curve (p2F5, fEll5)
      val _ = unwrap ("ff ell5", MagmaCrv.FunctionField (bdg, ell5))
      val pls1 = unwrap ("places deg 1", MagmaCrv.Places (bdg, ell5, 1))
      val () = expectInt ("MagmaCrv.Places deg 1 on y^2=x^3+x/F_5", 4, List.length pls1)
      val dg = unwrap ("dg ell5", AlgCurve.divisorGroup bdg ell5)
      val (rrDim, rrBas, _) =
        unwrap ("rr ell5", MagmaCrv.RiemannRochSpace (bdg, ell5, AlgCurve.divisorFromPlaces (dg, [(hd pls1, 3)])))
      val () = expectInt ("MagmaCrv.RiemannRochSpace l(3P) = 3", 3, rrDim)
      val () = expectInt ("MagmaCrv.RiemannRochSpace basis len = 3", 3, Vector.length rrBas)
      val pts5 = unwrap ("ratPts ell5", MagmaCrv.RationalPoints (bdg, ff5, ell5))
      val () = expectInt ("MagmaCrv.RationalPoints ell5", 4, List.length pts5)
      val lpol5 = unwrap ("LPoly ell5", MagmaCrv.LPolynomial (bdg, ff5, ell5))
      val () = expectInt ("MagmaCrv.LPolynomial deg = 2", 2, IP.degree lpol5)

      (* Fermat quartic over Q (genus 3): CanonicalMap, CanonicalImage, IsHyperelliptic, Aut, IsIso *)
      val fQ4 = mpQ (spQ, [(1, [4, 0, 0]), (1, [0, 4, 0]), (1, [0, 0, 4])])
      val q4 = MagmaCrv.Curve (p2Q, fQ4)
      val _ = unwrap ("cmap q4", MagmaCrv.CanonicalMap (bdg, q4))
      val (canImg, _) = unwrap ("cimg q4", MagmaCrv.CanonicalImage (bdg, q4))
      val () = expectIntInf ("MagmaCrv.CanonicalImage deg = 4", z 4, unwrap ("cimg deg", MagmaCrv.Degree (bdg, canImg)))
      val (isHypQ4, _) = unwrap ("isHyp q4", MagmaCrv.IsHyperelliptic (bdg, q4))
      val () = Expect.that ("MagmaCrv.IsHyperelliptic Fermat quartic = false", not isHypQ4)
      val (autOrd, perms, maps) = unwrap ("aut q4", MagmaCrv.AutomorphismGroup (bdg, q4))
      val () = expectIntInf ("MagmaCrv.AutomorphismGroup |Aut(Fermat4/Q)| = 24", z 24, autOrd)
      val () = Expect.that ("MagmaCrv.AutomorphismGroup gens non-empty",
        not (List.null perms) andalso not (List.null maps))
      val (isoFlag, isoOpt) = unwrap ("isIso self", MagmaCrv.IsIsomorphic (bdg, q4, q4))
      val () = Expect.that ("MagmaCrv.IsIsomorphic self", isoFlag andalso Option.isSome isoOpt)

      (* Hyperelliptic genus-2 curve over F_5: y^2 = x^5 - x -> 6 Weierstrass points *)
      val a2F5 = MagmaScheme.AffineSpace (f5F, sv ["x", "y"])
      val fH2 = mpF5 (Scheme.ambientRingSpec a2F5, [(1, [0, 2]), (4, [5, 0]), (1, [1, 0])])
      val h2 = MagmaCrv.Curve (a2F5, fH2)
      val wps = unwrap ("wps h2", MagmaCrv.WeierstrassPoints (bdg, h2))
      val () = expectInt ("MagmaCrv.WeierstrassPoints y^2=x^5-x/F_5 count = 6", 6, List.length wps)
    in
      ()
    end

  (* ---- 4. MagmaGrphRes (H125) ---- *)
  fun testMagmaGrphRes () =
    let
      val sp2 = mkSpec ["x", "y"]
      val fCusp = mpQ (sp2, [(1, [0, 2]), (~1, [3, 0])])
      val ac0 = AC.init (#math bdg, qF)
      val (_, g) = unwrap ("resGraph cusp", MagmaGrphRes.ResolutionGraph (bdg, ac0, {poly = fCusp, xVar = 0, yVar = 1}))

      val () = expectInt ("MagmaGrphRes.DeltaInvariant cusp", 1, MagmaGrphRes.DeltaInvariant g)
      val () = expectInt ("MagmaGrphRes.MilnorNumber cusp", 2, MagmaGrphRes.MilnorNumber g)
      val () = expectInt ("MagmaGrphRes.Selfintersections len", 3, Vector.length (MagmaGrphRes.Selfintersections g))
      val () = expectInt ("MagmaGrphRes.Multiplicities len", 3, Vector.length (MagmaGrphRes.Multiplicities g))
      val () = expectInt ("MagmaGrphRes.CanonicalClass len", 3, Vector.length (MagmaGrphRes.CanonicalClass g))
      val () = expectInt ("MagmaGrphRes.CartanMatrix rows", 3, IM.rows (MagmaGrphRes.CartanMatrix g))
      val () = Expect.that ("MagmaGrphRes.IsMinimal cusp", MagmaGrphRes.IsMinimal g)

      val gBv = MagmaGrphRes.BlowupVertex (g, 0)
      val () = Expect.that ("MagmaGrphRes.BlowupVertex non-minimal", not (MagmaGrphRes.IsMinimal gBv))
      val gMin = MagmaGrphRes.MakeMinimal gBv
      val () = Expect.that ("MagmaGrphRes.MakeMinimal restores minimal", MagmaGrphRes.IsMinimal gMin)

      val e0 = hd (ResGraph.edges g)
      val gBe = MagmaGrphRes.BlowupEdge (g, #src e0, #dst e0)
      val () = expectInt ("MagmaGrphRes.BlowupEdge preserves milnor", 2, MagmaGrphRes.MilnorNumber gBe)

      val np = NP.fromPoints [(qi 0, qi 2), (qi 3, qi 0)]
      val gNp = MagmaGrphRes.ResolutionGraphFromNewtonPolygon (bdg, np)
      val () = Expect.that ("MagmaGrphRes.ResolutionGraphFromNewtonPolygon nonempty",
        Vector.length (MagmaGrphRes.Selfintersections gNp) >= 1)

      val sp = MagmaGrphRes.SpliceDiagram g
      val () = Expect.that ("MagmaGrphRes.IsRegular cusp splice", MagmaGrphRes.IsRegular sp)
      val se0 = hd (ResGraph.spliceEdges sp)
      val _ = MagmaGrphRes.EdgeDeterminant (sp, #src se0, #dst se0)
      val _ = MagmaGrphRes.Linking (sp, 0, 1)
    in
      ()
    end

  (* ---- 5. MagmaAlgSrf (H126) ---- *)
  fun testMagmaAlgSrf () =
    let
      val p3 = MagmaScheme.ProjectiveSpace (qF, sv ["x", "y", "z", "w"])
      val sp3 = Scheme.ambientRingSpec p3
      (* Smooth cubic surface (Del Pezzo of degree 3): x^3 + y^3 + z^3 + w^3 = 0 *)
      val fCubic = mpQ (sp3, [(1, [3, 0, 0, 0]), (1, [0, 3, 0, 0]), (1, [0, 0, 3, 0]), (1, [0, 0, 0, 3])])
      val sCubicSch = MagmaScheme.Scheme (p3, [fCubic])
      val sCubic = unwrap ("Surface cubic", MagmaAlgSrf.Surface (bdg, sCubicSch))
      val () = expectInt ("MagmaAlgSrf.GeometricGenus cubic", 0, unwrap ("pg cubic", MagmaAlgSrf.GeometricGenus (bdg, sCubic)))
      val () = expectInt ("MagmaAlgSrf.Irregularity cubic", 0, unwrap ("q cubic", MagmaAlgSrf.Irregularity (bdg, sCubic)))
      val () = expectInt ("MagmaAlgSrf.CanonicalSelfIntersection cubic", 3,
        unwrap ("K^2 cubic", MagmaAlgSrf.CanonicalSelfIntersection (bdg, sCubic)))
      val () = expectInt ("MagmaAlgSrf.Plurigenus P_2 cubic", 0, unwrap ("P2 cubic", MagmaAlgSrf.Plurigenus (bdg, sCubic, 2)))
      val keCubic = unwrap ("ke cubic", MagmaAlgSrf.KodairaEnriquesType (bdg, sCubic))
      val () = Expect.that ("MagmaAlgSrf.KodairaEnriquesType cubic is Rational",
        case #classification keCubic of MagmaAlgSrf.Rational => true | _ => false)
      val () = Expect.that ("MagmaAlgSrf.IsRational cubic", unwrap ("isRat cubic", MagmaAlgSrf.IsRational (bdg, sCubic)))
      val () = Expect.that ("MagmaAlgSrf.IsDelPezzo cubic = (true, SOME 3)",
        unwrap ("isDP cubic", MagmaAlgSrf.IsDelPezzo (bdg, sCubic)) = (true, SOME 3))

      (* Del Pezzo degree 3 constructor, lines, parametrization, minimal model *)
      val dp3 = unwrap ("dp3", MagmaAlgSrf.DelPezzoSurface (bdg, qF, 3, [fCubic]))
      val (_, lines) = unwrap ("dp3 lines", MagmaAlgSrf.DelPezzoLines (bdg, AC.init (#math bdg, qF), dp3))
      val () = expectInt ("MagmaAlgSrf.DelPezzoLines cubic = 27", 27, List.length lines)
      val _ = unwrap ("param dp3", MagmaAlgSrf.ParametrizeDelPezzo (bdg, dp3))
      val _ = unwrap ("minModel dp3", MagmaAlgSrf.MinimalModel (bdg, dp3))

      (* Smooth quartic K3 surface: x^4 + y^4 + z^4 + w^4 = 0 *)
      val fQuartic = mpQ (sp3, [(1, [4, 0, 0, 0]), (1, [0, 4, 0, 0]), (1, [0, 0, 4, 0]), (1, [0, 0, 0, 4])])
      val sK3 = unwrap ("K3Surface", MagmaAlgSrf.K3Surface (bdg, qF, [fQuartic]))
      val () = Expect.that ("MagmaAlgSrf.IsK3Surface quartic", unwrap ("isK3", MagmaAlgSrf.IsK3Surface (bdg, sK3)))
      val keK3 = unwrap ("ke K3", MagmaAlgSrf.KodairaEnriquesType (bdg, sK3))
      val () = Expect.that ("MagmaAlgSrf.KodairaEnriquesType quartic is K3",
        case #classification keK3 of MagmaAlgSrf.K3 => true | _ => false)
      val _ = unwrap ("homAdj K3", MagmaAlgSrf.HomAdjoints (bdg, sK3, 0, 1))
      val _ = unwrap ("canMap K3", MagmaAlgSrf.CanonicalMap (bdg, sK3))

      (* Singular cubic cone: x^3 + y^3 + z^3 = 0 -> ResolveSingFormal *)
      val fCone = mpQ (sp3, [(1, [3, 0, 0, 0]), (1, [0, 3, 0, 0]), (1, [0, 0, 3, 0])])
      val sCone = MagmaAlgSrf.HypersurfaceP3 (qF, sv ["x", "y", "z", "w"], fCone)
      val _ = unwrap ("resolveSing cone", MagmaAlgSrf.ResolveSingFormal (bdg, sCone))
    in
      ()
    end

  (* ---- 6. MagmaRieSrf (H127) ---- *)
  fun testMagmaRieSrf () =
    let
      (* Elliptic CM curve y^2 = x^3 - x at 64-bit certified precision *)
      val poly1 = RP.fromCoeffs (Vector.fromList [qi 0, qi ~1, qi 0, qi 1])
      val rs1 = MagmaRieSrf.RiemannSurfaceHyperelliptic (bdg, poly1, 64)
      val () = expectInt ("MagmaRieSrf.Precision", 64, MagmaRieSrf.Precision rs1)
      val () = expectInt ("MagmaRieSrf.Genus", 1, MagmaRieSrf.Genus rs1)
      val () = expectInt ("MagmaRieSrf.Degree", 2, MagmaRieSrf.Degree rs1)
      val _ = MagmaRieSrf.BasePoint rs1
      val () = expectInt ("MagmaRieSrf.BranchPoints count = 4", 4, List.length (MagmaRieSrf.BranchPoints rs1))
      val () = expectInt ("MagmaRieSrf.MonodromyRepresentation count = 3", 3,
        List.length (MagmaRieSrf.MonodromyRepresentation rs1))
      val hb = MagmaRieSrf.HomologyBasis rs1
      val () = expectInt ("MagmaRieSrf.HomologyBasis genus", 1, #genus hb)

      val bigP = MagmaRieSrf.BigPeriodMatrix rs1
      val smallP = MagmaRieSrf.SmallPeriodMatrix rs1
      val () = expectInt ("MagmaRieSrf.BigPeriodMatrix rows", 1, BallLinAlg.complexRows bigP)
      val () = expectInt ("MagmaRieSrf.SmallPeriodMatrix rows", 1, BallLinAlg.complexRows smallP)
      val rel = MagmaRieSrf.VerifyRiemannRelations rs1
      val () = Expect.that ("MagmaRieSrf.VerifyRiemannRelations symmetric and Im(tau) > 0",
        #isSymmetric rel = RB.SurelyTrue andalso #isImPositiveDefinite rel = RB.SurelyTrue)

      val pts2 = MagmaRieSrf.PointsOver (rs1, CB.fromInt 2)
      val () = expectInt ("MagmaRieSrf.PointsOver degree 2", 2, List.length pts2)
      val p0 = hd pts2
      val p1 = hd (tl pts2)
      val aj = MagmaRieSrf.AbelJacobi (rs1, p0, p1)
      val () = expectInt ("MagmaRieSrf.AbelJacobi dim", 1, Vector.length aj)
      val ajDiv = MagmaRieSrf.AbelJacobiDivisor (rs1, [(p0, 1), (p1, ~1)])
      val () = expectInt ("MagmaRieSrf.AbelJacobiDivisor dim", 1, Vector.length ajDiv)

      val endo = MagmaRieSrf.EndomorphismRepresentation (bdg, rs1)
      val () = expectInt ("MagmaRieSrf.EndomorphismRepresentation Z[i] rank = 2", 2, #rank endo)
      val ros = MagmaRieSrf.RosatiInvolution (endo, IM.identity 2)
      val () = Expect.that ("MagmaRieSrf.RosatiInvolution id = id", ros = IM.identity 2)

      (* General bivariate constructor y^2 - (x^3 - x) = 0 *)
      val sp2 = mkSpec ["x", "y"]
      val fBiv = mpQ (sp2, [(1, [0, 2]), (~1, [3, 0]), (1, [1, 0])])
      val rs2 = MagmaRieSrf.RiemannSurface (bdg, {poly = fBiv, xVar = 0, yVar = 1, prec = 64})
      val () = Expect.that ("MagmaRieSrf.IsIsogenous self", Option.isSome (MagmaRieSrf.IsIsogenous (bdg, rs1, rs2)))
      val () = Expect.that ("MagmaRieSrf.IsIsomorphic self", Option.isSome (MagmaRieSrf.IsIsomorphic (bdg, rs1, rs2)))
    in
      ()
    end

  (* ---- 7. MagmaGrdRng (H128) ---- *)
  fun testMagmaGrdRng () =
    let
      val pt = MagmaGrdRng.Point (2, [1, 1])
      val b = MagmaGrdRng.Basket [(2, [1, 1])]
      val () = Expect.that ("MagmaGrdRng.IsCanonical (1/2)(1,1)", MagmaGrdRng.IsCanonical pt)
      val () = Expect.that ("MagmaGrdRng.IsGorensteinBasket (1/2)(1,1)", MagmaGrdRng.IsGorensteinBasket b)
      val pt3 = MagmaGrdRng.Point (3, [1, 1, 2])
      val () = Expect.that ("MagmaGrdRng.IsTerminal (1/3)(1,1,2)", MagmaGrdRng.IsTerminal pt3)

      val hsK3 = MagmaGrdRng.K3HilbertSeries (bdg, 3, PolarisedVar.emptyBasket)
      val numK3 = MagmaGrdRng.HilbertNumerator (hsK3, [1, 1, 1, 1])
      val () = expectInt ("MagmaGrdRng.HilbertNumerator K3 quartic deg = 4", 4, IP.degree numK3)
      val csK3 = MagmaGrdRng.HilbertCoefficients (bdg, hsK3, 4)
      val () = expectIntInf ("MagmaGrdRng.HilbertCoefficients P_1(K3_4) = 4", z 4, Vector.sub (csK3, 1))
      val gensK3 = MagmaGrdRng.FindFirstGenerators (bdg, hsK3, 3)
      val () = Expect.that ("MagmaGrdRng.FindFirstGenerators K3_4 = [1,1,1,1]", gensK3 = [1, 1, 1, 1])

      val hsGen = MagmaGrdRng.HilbertSeries (bdg, {
        dim = 2, canonicalWeight = 0, initialGenera = [z 1, z 4], basket = PolarisedVar.emptyBasket
      })
      val () = expectIntInf ("MagmaGrdRng.HilbertSeries matches K3", z 4,
        Vector.sub (MagmaGrdRng.HilbertCoefficients (bdg, hsGen, 2), 1))

      val _ = MagmaGrdRng.FanoHilbertSeries (bdg, 1, [z 1, z 4], PolarisedVar.emptyBasket)
      val _ = MagmaGrdRng.CalabiYauHilbertSeries (bdg, {
        h0 = 5, degree = qi 5, c2DotD = qi 50, basket = PolarisedVar.emptyBasket
      })

      val vK3 = PolarisedVar.create bdg {
        family = PolarisedVar.K3Surface, dim = 2, canonicalWeight = 0,
        weights = [1, 1, 1, 1], hilbert = hsK3, basket = PolarisedVar.emptyBasket
      }
      val () = expectInt ("MagmaGrdRng.Dimension", 2, MagmaGrdRng.Dimension vK3)
      val () = expectInt ("MagmaGrdRng.Codimension", 1, MagmaGrdRng.Codimension vK3)
      val () = Expect.that ("MagmaGrdRng.Weights", MagmaGrdRng.Weights vK3 = [1, 1, 1, 1])
      val () = Expect.that ("MagmaGrdRng.Degree", MagmaGrdRng.Degree vK3 = qi 4)

      val k3Db = MagmaGrdRng.K3Database (bdg, 1, 5)
      val fanoDb = MagmaGrdRng.FanoDatabase (bdg, 1, 1)
      val cyDb = MagmaGrdRng.CalabiYauDatabase (bdg, 1)
      val () = Expect.that ("MagmaGrdRng.K3Database nonempty", not (List.null k3Db))
      val () = Expect.that ("MagmaGrdRng.FanoDatabase nonempty", not (List.null fanoDb))
      val () = Expect.that ("MagmaGrdRng.CalabiYauDatabase nonempty", not (List.null cyDb))
    in
      ()
    end

  (* ---- 8. MagmaToric (H129) ---- *)
  fun testMagmaToric () =
    let
      val p2 = MagmaToric.ProjectiveSpace 2
      val wp = MagmaToric.WeightedProjectiveSpace (Vector.fromList [1, 1, 2])
      val f1 = MagmaToric.HirzebruchSurface 1
      val fanP2 = MagmaToric.Fan p2
      val p2FromFan = MagmaToric.ToricVariety (fanP2, sv ["u", "v", "w"])
      val pFromPol = MagmaToric.ToricVarietyFromPolytope (MagmaPolyhedra.StandardSimplex 2, sv ["a", "b", "c"])
      val pFromFano = MagmaToric.ToricVarietyFromFanoPolytope (MagmaPolyhedra.ReflexivePolygon 1, sv ["x", "y", "z"])

      val () = expectInt ("MagmaToric.Dimension P^2", 2, MagmaToric.Dimension p2)
      val () = expectInt ("MagmaToric.Rays P^2", 3, List.length (MagmaToric.Rays p2FromFan))
      val () = Expect.that ("MagmaToric.IsNonsingular P^2", MagmaToric.IsNonsingular p2)
      val () = Expect.that ("MagmaToric.IsSimplicial P(1,1,2)", MagmaToric.IsSimplicial wp)
      val () = Expect.that ("MagmaToric.IsComplete F_1", MagmaToric.IsComplete f1)
      val () = Expect.that ("MagmaToric.IsProjective F_1", MagmaToric.IsProjective (bdg, f1))
      val () = Expect.that ("MagmaToric.IsFano P^2", MagmaToric.IsFano (bdg, pFromPol))
      val () = Expect.that ("MagmaToric.IsFano ReflexivePolygon 1", MagmaToric.IsFano (bdg, pFromFano))

      val cox = MagmaToric.CoxRing p2
      val () = expectInt ("MagmaToric.CoxRing vars", 3, Vector.length (#vars (#ringSpec cox)))

      val dH = MagmaToric.Divisor (p2, iv [1, 0, 0])
      val dK = MagmaToric.CanonicalDivisor p2
      val () = Expect.that ("MagmaToric.IsCartier H", MagmaToric.IsCartier dH)
      val () = Expect.that ("MagmaToric.IsQCartier K", MagmaToric.IsQCartier dK)
      val () = Expect.that ("MagmaToric.IsNef H", MagmaToric.IsNef (bdg, dH))
      val () = Expect.that ("MagmaToric.IsAmple H", MagmaToric.IsAmple (bdg, dH))
      val secP = MagmaToric.Polyhedron (bdg, dH)
      val () = expectInt ("MagmaToric.Polyhedron dim", 2, MagmaPolyhedra.Dimension secP)
      val rr = MagmaToric.RiemannRochBasis (bdg, dH)
      val () = expectInt ("MagmaToric.RiemannRochBasis h^0(O(1)) = 3", 3, List.length rr)

      val clP2 = MagmaToric.DivisorClassGroup p2
      val picP2 = MagmaToric.PicardGroup p2
      val () = expectInt ("MagmaToric.DivisorClassGroup rank = 1", 1, AbelianGroup.freeRank clP2)
      val () = expectInt ("MagmaToric.PicardGroup rank = 1", 1, AbelianGroup.freeRank picP2)

      val nef = MagmaToric.NefCone (bdg, f1)
      val mori = MagmaToric.MoriCone (bdg, f1)
      val () = expectInt ("MagmaToric.NefCone F_1 dim = 2", 2, Cone.dimension nef)
      val () = expectInt ("MagmaToric.MoriCone F_1 dim = 2", 2, Cone.dimension mori)

      val (resWp, piWp) = MagmaToric.Resolution (bdg, wp)
      val () = Expect.that ("MagmaToric.Resolution P(1,1,2) smooth", MagmaToric.IsNonsingular resWp)
      val idMap = MagmaToric.ToricMap (p2, p2, IM.identity 2)
      val () = Expect.that ("MagmaToric.ToricMap birational",
        ToricVar.isBirationalMap idMap andalso ToricVar.isBirationalMap piWp)

      (* Database hook returns NONE cleanly when no external data directory is configured *)
      val emptyCfg : MD.config = {dataDir = SOME "/nonexistent_rune_math_data_dir", budget = MathBudget.default}
      val () = Expect.that ("MagmaToric.ToricVarietyFromDatabase missing -> NONE",
        not (Option.isSome (MagmaToric.ToricVarietyFromDatabase (emptyCfg, 2, 1))))
    in
      ()
    end

  (* ---- 9. MagmaSmpCpx (H153) ---- *)
  fun testMagmaSmpCpx () =
    let
      val tri = MagmaSmpCpx.SimplicialComplex [[0, 1, 2]]
      val () = expectInt ("MagmaSmpCpx.Dimension triangle", 2, MagmaSmpCpx.Dimension tri)
      val () = expectInt ("MagmaSmpCpx.Facets count", 1, List.length (MagmaSmpCpx.Facets tri))
      val () = Expect.that ("MagmaSmpCpx.Vertices", MagmaSmpCpx.Vertices tri = [0, 1, 2])
      val () = expectInt ("MagmaSmpCpx.Faces edges", 3, List.length (MagmaSmpCpx.Faces (tri, 1)))
      val () = Expect.that ("MagmaSmpCpx.fVector", MagmaSmpCpx.fVector tri = [3, 3, 1])
      val () = Expect.that ("MagmaSmpCpx.hVector", MagmaSmpCpx.hVector tri = [1, 0, 0, 0])
      val () = expectInt ("MagmaSmpCpx.EulerCharacteristic", 1, MagmaSmpCpx.EulerCharacteristic tri)
      val () = Expect.that ("MagmaSmpCpx.IsPure", MagmaSmpCpx.IsPure tri)
      val () = Expect.that ("MagmaSmpCpx.IsFlagComplex", MagmaSmpCpx.IsFlagComplex tri)
      val () = Expect.that ("MagmaSmpCpx.IsCohenMacaulay", MagmaSmpCpx.IsCohenMacaulay tri)

      val s1 = MagmaSmpCpx.Sphere 1
      val _ = (MagmaSmpCpx.Link (s1, [0]), MagmaSmpCpx.Star (s1, [0]), MagmaSmpCpx.Prune (s1, [0, 1]))
      val () = expectInt ("MagmaSmpCpx.Cone euler = 1", 1, MagmaSmpCpx.EulerCharacteristic (MagmaSmpCpx.Cone s1))
      val () = expectInt ("MagmaSmpCpx.Suspension S^1 -> S^2 euler = 2", 2,
        MagmaSmpCpx.EulerCharacteristic (MagmaSmpCpx.Suspension s1))
      val () = expectInt ("MagmaSmpCpx.Join dim", 1,
        MagmaSmpCpx.Dimension (MagmaSmpCpx.Join (MagmaSmpCpx.Simplex 0, MagmaSmpCpx.Simplex 0)))
      val () = expectInt ("MagmaSmpCpx.Product S^1 x S^1 euler = 0", 0,
        MagmaSmpCpx.EulerCharacteristic (MagmaSmpCpx.Product (s1, s1)))
      val () = expectInt ("MagmaSmpCpx.BarycentricSubdivision preserves euler", 0,
        MagmaSmpCpx.EulerCharacteristic (MagmaSmpCpx.BarycentricSubdivision s1))
      val _ = MagmaSmpCpx.AlexanderDual (s1, [0, 1, 2])

      val () = expectInt ("MagmaSmpCpx.Torus euler = 0", 0, MagmaSmpCpx.EulerCharacteristic MagmaSmpCpx.Torus)
      val () = expectInt ("MagmaSmpCpx.RealProjectivePlane euler = 1", 1,
        MagmaSmpCpx.EulerCharacteristic MagmaSmpCpx.RealProjectivePlane)
      val () = expectInt ("MagmaSmpCpx.KleinBottle euler = 0", 0,
        MagmaSmpCpx.EulerCharacteristic MagmaSmpCpx.KleinBottle)
      val l2 = MagmaSmpCpx.LensSpace 2
      val () = Expect.that ("MagmaSmpCpx.LensSpace 2 H_1 torsion Z/2Z",
        AbelianGroup.invariants (MagmaSmpCpx.Homology (l2, 1)) = [z 2])

      val ord = MagmaSmpCpx.OrderComplex {elements = [1, 2, 3], relations = [(1, 2), (2, 3)]}
      val () = expectInt ("MagmaSmpCpx.OrderComplex dim = 2", 2, MagmaSmpCpx.Dimension ord)
      val flg = MagmaSmpCpx.FlagComplex [(0, [1, 2]), (1, [0, 2]), (2, [0, 1])]
      val () = expectInt ("MagmaSmpCpx.FlagComplex K_3 dim = 2", 2, MagmaSmpCpx.Dimension flg)

      val () = expectInt ("MagmaSmpCpx.BoundaryMatrix rows", 3, IM.rows (MagmaSmpCpx.BoundaryMatrix (s1, 1)))
      val () = expectInt ("MagmaSmpCpx.SparseBoundaryMatrix rows", 3,
        SparseExactCore.rows (MagmaSmpCpx.SparseBoundaryMatrix (s1, 1)))
      val () = expectInt ("MagmaSmpCpx.ReducedHomology S^1 H~_1 rank = 1", 1,
        AbelianGroup.freeRank (MagmaSmpCpx.ReducedHomology (s1, 1)))
      val () = expectInt ("MagmaSmpCpx.Cohomology RP^2 H^2 torsion Z/2Z", 1,
        List.length (AbelianGroup.invariants (MagmaSmpCpx.Cohomology (MagmaSmpCpx.RealProjectivePlane, 2))))
      val hf = MagmaSmpCpx.HomologyField (qF, MagmaSmpCpx.Torus, 1)
      val () = expectInt ("MagmaSmpCpx.HomologyField T^2 dim H_1 = 2", 2, VecSpace.dimension hf)
      val () = Expect.that ("MagmaSmpCpx.BettiNumbers T^2 = [1, 2, 1]",
        MagmaSmpCpx.BettiNumbers MagmaSmpCpx.Torus = [1, 2, 1])

      val smap = MagmaSmpCpx.SimplicialMap {src = s1, dst = s1, vertexMap = [(0, 0), (1, 1), (2, 2)]}
      val _ = MagmaSmpCpx.InducedHomology (smap, 1)
    in
      ()
    end

  (* ---- 10. MagmaPlane (H154) ---- *)
  fun testMagmaPlane () =
    let
      val pg2 = MagmaPlane.FiniteProjectivePlane 2
      val ag2 = MagmaPlane.FiniteAffinePlane 2
      val ff2 = FF.init (z 2, 1)
      val pg2f = MagmaPlane.ProjectivePlaneOverField ff2
      val ag2f = MagmaPlane.AffinePlaneOverField ff2

      val () = expectInt ("MagmaPlane.Order PG(2,2)", 2, MagmaPlane.Order pg2)
      val () = expectInt ("MagmaPlane.NumberOfPoints PG(2,2)", 7, MagmaPlane.NumberOfPoints pg2)
      val () = expectInt ("MagmaPlane.NumberOfLines PG(2,2)", 7, MagmaPlane.NumberOfLines pg2)
      val () = expectInt ("MagmaPlane.Support line size = 3", 3, List.length (MagmaPlane.Support (pg2, 1)))
      val () = expectInt ("MagmaPlane.Pencil point size = 3", 3, List.length (MagmaPlane.Pencil (pg2, 1)))
      val l12 = MagmaPlane.Line (pg2, 1, 2)
      val () = Expect.that ("MagmaPlane.Meet distinct lines", Option.isSome (MagmaPlane.Meet (pg2, 1, 2)))
      val () = Expect.that ("MagmaPlane.IsParallel AG(2,2) self", MagmaPlane.IsParallel (ag2, 1, 1))
      val () = expectInt ("MagmaPlane.IncidenceMatrix rows", 7, IM.rows (MagmaPlane.IncidenceMatrix pg2))
      val () = Expect.that ("MagmaPlane.IsDesarguesian PG(2,2)", MagmaPlane.IsDesarguesian pg2)
      val () = Expect.that ("MagmaPlane.IsIsomorphic PG(2,2) ~ overField",
        #1 (MagmaPlane.IsIsomorphic (pg2, pg2f)))
      val () = Expect.that ("MagmaPlane.ProjectiveEmbedding AG(2,2) ~ PG(2,2)",
        #1 (MagmaPlane.IsIsomorphic (MagmaPlane.ProjectiveEmbedding ag2f, pg2)))
      val () = expectInt ("MagmaPlane.AffineRestriction PG(2,2) pts = 4", 4,
        MagmaPlane.NumberOfPoints (MagmaPlane.AffineRestriction (pg2, l12)))
      val () = Expect.that ("MagmaPlane.Dual PG(2,2) ~ PG(2,2)",
        #1 (MagmaPlane.IsIsomorphic (MagmaPlane.Dual pg2, pg2)))

      (* Arc, Oval, Hyperoval in PG(2,2) and BaerSubplane / Unital in PG(2,4) *)
      val pg4 = MagmaPlane.FiniteProjectivePlane 4
      val () = Expect.that ("MagmaPlane.BaerSubplane in PG(2,4)", Option.isSome (MagmaPlane.BaerSubplane pg4))
      val () = Expect.that ("MagmaPlane.IsArc 3 non-collinear",
        let
          val ptsOnL12 = MagmaPlane.Support (pg2, l12)
          val p3 = hd (List.filter (fn p => not (List.exists (fn q => q = p) ptsOnL12)) [1, 2, 3, 4, 5, 6, 7])
        in
          MagmaPlane.IsArc (pg2, [1, 2, p3]) andalso MagmaPlane.IsOval (pg2, [1, 2, p3])
        end)
      val _ = MagmaPlane.IsHyperoval (pg2, [1, 2, 3])
      val _ = MagmaPlane.IsUnital (pg4, [1, 2, 3])

      val ccs = MagmaPlane.CentralCollineations (pg2, 1, 1)
      val () = Expect.that ("MagmaPlane.CentralCollineations nonempty", not (List.null ccs))
      val aut = MagmaPlane.CollineationGroup pg2
      val () = expectIntInf ("MagmaPlane.CollineationGroup |PGL(3,2)| = 168", z 168, #order aut)

      (* Non-Desarguesian planes: TranslationPlane, HughesPlane, HallPlane *)
      val tr3 = MagmaPlane.TranslationPlane (NearField.dickson (z 3, 1))
      val () = Expect.that ("MagmaPlane.TranslationPlane DN(3,1) Desarguesian", MagmaPlane.IsDesarguesian tr3)
      val hughes9 = MagmaPlane.HughesPlane 3
      val hall9 = MagmaPlane.HallPlane 3
      val () = Expect.that ("MagmaPlane.HughesPlane 3 non-Desarguesian", not (MagmaPlane.IsDesarguesian hughes9))
      val () = Expect.that ("MagmaPlane.HallPlane 3 non-Desarguesian", not (MagmaPlane.IsDesarguesian hall9))
    in
      ()
    end

  (* ---- 11. MagmaIncGeom (H155) ---- *)
  fun testMagmaIncGeom () =
    let
      (* Fano plane as rank-2 point-line geometry *)
      val fanoBlocks = [
        [1, 2, 3], [1, 4, 5], [1, 6, 7],
        [2, 4, 6], [2, 5, 7], [3, 4, 7], [3, 5, 6]
      ]
      val g = MagmaIncGeom.PointLineGeometry (7, fanoBlocks)
      val () = expectInt ("MagmaIncGeom.Rank Fano", 2, MagmaIncGeom.Rank g)
      val () = expectInt ("MagmaIncGeom.NumberOfElements Fano", 14, MagmaIncGeom.NumberOfElements g)
      val () = expectInt ("MagmaIncGeom.Type elem 1", 1, MagmaIncGeom.Type (g, 1))
      val () = expectInt ("MagmaIncGeom.Elements type 1 = 7", 7, List.length (MagmaIncGeom.Elements (g, 1)))
      val () = Expect.that ("MagmaIncGeom.IsIncident (1, 8)", MagmaIncGeom.IsIncident (g, 1, 8))
      val () = expectInt ("MagmaIncGeom.IncidenceMatrix 7x7", 7, IM.rows (MagmaIncGeom.IncidenceMatrix (g, 1, 2)))
      val () = Expect.that ("MagmaIncGeom.IsFlag [1, 8]", MagmaIncGeom.IsFlag (g, [1, 8]))
      val () = Expect.that ("MagmaIncGeom.IsChamber [1, 8]", MagmaIncGeom.IsChamber (g, [1, 8]))
      val () = expectInt ("MagmaIncGeom.Chambers Fano = 21", 21, List.length (MagmaIncGeom.Chambers g))
      val () = Expect.that ("MagmaIncGeom.IsThin Fano = false", not (MagmaIncGeom.IsThin g))
      val () = Expect.that ("MagmaIncGeom.IsFirm Fano", MagmaIncGeom.IsFirm g)
      val () = Expect.that ("MagmaIncGeom.IsThick Fano", MagmaIncGeom.IsThick g)
      val () = Expect.that ("MagmaIncGeom.IsConnected Fano", MagmaIncGeom.IsConnected g)
      val () = Expect.that ("MagmaIncGeom.IsResiduallyConnected Fano", MagmaIncGeom.IsResiduallyConnected g)
      val () = Expect.that ("MagmaIncGeom.IsFlagTransitive Fano", MagmaIncGeom.IsFlagTransitive g)

      val diag = MagmaIncGeom.Diagram g
      val () = expectInt ("MagmaIncGeom.Diagram rank = 2", 2, #rank diag)
      val aut = MagmaIncGeom.AutomorphismGroup g
      val cor = MagmaIncGeom.CorrelationGroup g
      val () = expectIntInf ("MagmaIncGeom.AutomorphismGroup |PSL(3,2)| = 168", z 168, #order aut)
      val () = expectIntInf ("MagmaIncGeom.CorrelationGroup |Aut| = 336", z 336, #order cor)

      val res = MagmaIncGeom.Residue (g, [1])
      val () = expectInt ("MagmaIncGeom.Residue rank = 1", 1, MagmaIncGeom.Rank res)
      val trunc = MagmaIncGeom.Truncation (g, [1])
      val () = expectInt ("MagmaIncGeom.Truncation rank = 1", 1, MagmaIncGeom.Rank trunc)

      (* Direct IncidenceGeometry + CosetGeometry (S_3 triangle) *)
      val gTri = MagmaIncGeom.IncidenceGeometry {
        numTypes = 2,
        typeOf = Vector.fromList [1, 1, 1, 2, 2, 2],
        incidences = [(1, 4), (2, 4), (2, 5), (3, 5), (3, 6), (1, 6)]
      }
      val () = Expect.that ("MagmaIncGeom.IsThin triangle", MagmaIncGeom.IsThin gTri)
      val s12 = Perm.fromCycles (3, [[1, 2]])
      val s23 = Perm.fromCycles (3, [[2, 3]])
      val gCoset = MagmaIncGeom.CosetGeometry {
        groupGens = [s12, s23],
        parabolicGens = [[s12], [s23]]
      }
      val () = Expect.that ("MagmaIncGeom.IsIsomorphic triangle ~ CosetGeometry(S_3)",
        #1 (MagmaIncGeom.IsIsomorphic (gTri, gCoset)))
    in
      ()
    end

  (* ---- 12. MagmaPolyhedra (H156) ---- *)
  fun testMagmaPolyhedra () =
    let
      (* Cones & Fans *)
      val cPos = MagmaPolyhedra.Cone (2, [qv [1, 0], qv [0, 1]])
      val cIneq = MagmaPolyhedra.ConeWithInequalities (2, [qv [1, 0], qv [0, 1]])
      val cDual = MagmaPolyhedra.DualCone cPos
      val () = expectInt ("MagmaPolyhedra.ConeRays len = 2", 2, List.length (MagmaPolyhedra.ConeRays cPos))
      val () = expectInt ("MagmaPolyhedra.ConeInequalities len = 2", 2,
        List.length (MagmaPolyhedra.ConeInequalities cIneq))
      val () = Expect.that ("MagmaPolyhedra.IsPointed", MagmaPolyhedra.IsPointed cDual)
      val () = Expect.that ("MagmaPolyhedra.IsSimplicialCone", MagmaPolyhedra.IsSimplicialCone cPos)
      val () = Expect.that ("MagmaPolyhedra.IsSmoothCone", MagmaPolyhedra.IsSmoothCone cPos)
      val () = Expect.that ("MagmaPolyhedra.IsGorensteinCone", MagmaPolyhedra.IsGorensteinCone cPos)
      val () = expectInt ("MagmaPolyhedra.HilbertBasis smooth cone = 2", 2,
        List.length (MagmaPolyhedra.HilbertBasis cPos))

      val c1 = MagmaPolyhedra.Cone (2, [qv [1, 0], qv [0, 1]])
      val c2 = MagmaPolyhedra.Cone (2, [qv [0, 1], qv [~1, ~1]])
      val c3 = MagmaPolyhedra.Cone (2, [qv [~1, ~1], qv [1, 0]])
      val fan = MagmaPolyhedra.Fan (2, [c1, c2, c3])
      val () = Expect.that ("MagmaPolyhedra.IsCompleteFan P^2", MagmaPolyhedra.IsCompleteFan fan)
      val fanSub = MagmaPolyhedra.StarSubdivision (fan, iv [1, 1])
      val () = Expect.that ("MagmaPolyhedra.StarSubdivision remains complete",
        MagmaPolyhedra.IsCompleteFan fanSub)

      (* Polytopes & Ehrhart *)
      val sq = MagmaPolyhedra.Hypercube 2
      val simp2 = MagmaPolyhedra.StandardSimplex 2
      val cross2 = MagmaPolyhedra.CrossPolytope 2
      val polSq = MagmaPolyhedra.Polytope (2, [qv [0, 0], qv [1, 0], qv [0, 1], qv [1, 1]])
      val polH = MagmaPolyhedra.PolytopeWithInequalities {
        ambientDim = 2,
        inequalities = [
          {normal = qv [1, 0], bound = qi 0},
          {normal = qv [0, 1], bound = qi 0},
          {normal = qv [~1, ~1], bound = qi ~1}
        ],
        equations = []
      }
      val () = expectInt ("MagmaPolyhedra.Vertices sq = 4", 4, List.length (MagmaPolyhedra.Vertices polSq))
      val () = expectInt ("MagmaPolyhedra.Facets sq = 4", 4, List.length (MagmaPolyhedra.Facets sq))
      val () = expectInt ("MagmaPolyhedra.Inequalities simp = 3", 3, List.length (MagmaPolyhedra.Inequalities polH))
      val () = expectInt ("MagmaPolyhedra.Equations full-dim = 0", 0, List.length (MagmaPolyhedra.Equations simp2))
      val () = expectInt ("MagmaPolyhedra.Dimension sq = 2", 2, MagmaPolyhedra.Dimension sq)
      val () = Expect.that ("MagmaPolyhedra.fVector sq = [4, 4]", MagmaPolyhedra.fVector sq = [4, 4])
      val () = Expect.that ("MagmaPolyhedra.IsSimplicial simp2", MagmaPolyhedra.IsSimplicial simp2)
      val () = Expect.that ("MagmaPolyhedra.IsSimple sq", MagmaPolyhedra.IsSimple sq)
      val () = Expect.that ("MagmaPolyhedra.IsSmooth sq", MagmaPolyhedra.IsSmooth sq)
      val () = Expect.that ("MagmaPolyhedra.IsReflexive cross2", MagmaPolyhedra.IsReflexive cross2)
      val () = Expect.that ("MagmaPolyhedra.IsCanonical cross2", MagmaPolyhedra.IsCanonical cross2)
      val () = Expect.that ("MagmaPolyhedra.IsTerminal cross2", MagmaPolyhedra.IsTerminal cross2)

      val dualCross = MagmaPolyhedra.Polar cross2
      val () = Expect.that ("MagmaPolyhedra.Polar cross2 vol = 4",
        MagmaPolyhedra.Volume dualCross = qi 4)
      val msum = MagmaPolyhedra.MinkowskiSum (sq, sq)
      val () = Expect.that ("MagmaPolyhedra.MinkowskiSum 2*[0,1]^2 vol = 4",
        MagmaPolyhedra.Volume msum = qi 4)
      val met = MagmaPolyhedra.Meet (sq, simp2)
      val () = Expect.that ("MagmaPolyhedra.Meet sq cap simp2 vol = 1/2",
        MagmaPolyhedra.Volume met = qr (1, 2))
      val () = Expect.that ("MagmaPolyhedra.NormalFan complete",
        MagmaPolyhedra.IsCompleteFan (MagmaPolyhedra.NormalFan sq))
      val () = expectInt ("MagmaPolyhedra.Triangulation sq = 2 triangles", 2,
        List.length (MagmaPolyhedra.Triangulation sq))

      val () = expectInt ("MagmaPolyhedra.Points cross2 = 5", 5, List.length (MagmaPolyhedra.Points cross2))
      val () = expectInt ("MagmaPolyhedra.InteriorPoints cross2 = 1", 1,
        List.length (MagmaPolyhedra.InteriorPoints cross2))
      val () = expectInt ("MagmaPolyhedra.BoundaryPoints cross2 = 4", 4,
        List.length (MagmaPolyhedra.BoundaryPoints cross2))

      val ehrP = MagmaPolyhedra.EhrhartPolynomial sq
      val () = Expect.that ("MagmaPolyhedra.EhrhartPolynomial sq = 1 + 2t + t^2",
        Vector.sub (ehrP, 0) = qi 1
        andalso Vector.sub (ehrP, 1) = qi 2
        andalso Vector.sub (ehrP, 2) = qi 1)
      val hStar = MagmaPolyhedra.EhrhartDeltaVector sq
      val () = Expect.that ("MagmaPolyhedra.EhrhartDeltaVector sq = [1, 1, 0]",
        Vector.sub (hStar, 0) = z 1 andalso Vector.sub (hStar, 1) = z 1 andalso Vector.sub (hStar, 2) = z 0)
      val ehrSer = MagmaPolyhedra.EhrhartSeries sq
      val () = expectInt ("MagmaPolyhedra.EhrhartSeries denomPower = 3", 3, #denominatorPower ehrSer)

      val rp1 = MagmaPolyhedra.ReflexivePolygon 1
      val () = Expect.that ("MagmaPolyhedra.ReflexivePolygon 1 is reflexive", MagmaPolyhedra.IsReflexive rp1)

      val emptyCfg : MD.config = {dataDir = SOME "/nonexistent_rune_math_data_dir", budget = MathBudget.default}
      val () = Expect.that ("MagmaPolyhedra.ReflexivePolytopeFromDatabase missing -> NONE",
        not (Option.isSome (MagmaPolyhedra.ReflexivePolytopeFromDatabase (emptyCfg, 2, 1))))

      (* Unbounded Polyhedra *)
      val phV = MagmaPolyhedra.Polyhedron {
        ambientDim = 2, vertices = [qv [0, 0]], rays = [qv [1, 0], qv [0, 1]], lineality = []
      }
      val phH = MagmaPolyhedra.PolyhedronWithInequalities {
        ambientDim = 2,
        inequalities = [{normal = qv [1, 0], bound = qi 0}, {normal = qv [0, 1], bound = qi 0}],
        equations = []
      }
      val () = Expect.that ("MagmaPolyhedra.Polyhedron V=H", phV = phH)
      val phProj = MagmaPolyhedra.Projection (phV, [0])
      val () = expectInt ("MagmaPolyhedra.Projection dim = 1", 1, Polyhedron.dimension phProj)
    in
      ()
    end

  val tests =
    Test.describe "compat/magma/geom"
      [Test.it "H122-MagmaScheme" testMagmaScheme,
       Test.it "H123-MagmaSheaf" testMagmaSheaf,
       Test.it "H124-MagmaCrv" testMagmaCrv,
       Test.it "H125-MagmaGrphRes" testMagmaGrphRes,
       Test.it "H126-MagmaAlgSrf" testMagmaAlgSrf,
       Test.it "H127-MagmaRieSrf" testMagmaRieSrf,
       Test.it "H128-MagmaGrdRng" testMagmaGrdRng,
       Test.it "H129-MagmaToric" testMagmaToric,
       Test.it "H153-MagmaSmpCpx" testMagmaSmpCpx,
       Test.it "H154-MagmaPlane" testMagmaPlane,
       Test.it "H155-MagmaIncGeom" testMagmaIncGeom,
       Test.it "H156-MagmaPolyhedra" testMagmaPolyhedra]
end

structure GeomCompatTestMain =
  Main (struct val name = "compat/magma/geom" val tests = GeomCompatTest.tests end)
val () = GeomCompatTestMain.main ()
