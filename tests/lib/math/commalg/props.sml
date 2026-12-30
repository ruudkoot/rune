(* libraries: test/unit test/property rational random collections math/algebra math/nt math/poly math/linalg sparse/exact math/commalg *)
(* QuickCheck property laws for lib/math/commalg across all 10 engines:
   1. F4: reduced basis matches Buchberger and satisfies S-polynomial criterion over Q and F_7.
   2. Fglm: zero-dimensional GrevLex -> Lex matches F4 Lex and multiplication matrices commute.
   3. GbWalk: positive-dimensional GrevLex -> Lex via Standard/Perturbed/Fractal walk matches F4 Lex.
   4. HilbertGb: Bayer-Stillman Hilbert series invariance across orders and Hilbert-driven GB matches F4.
   5. PolyIdeal: intersection, colon, saturation, and radical ideal lattice laws.
   6. LocalPoly: local unit invertibility, <g*u>_0 = <g>_0, and Mora normal form idempotence.
   7. AffineAlg: quotient ring laws, minimal polynomial annihilation, and representation homomorphism.
   8. PModule: syzygy annihilation, exactness of minimal free resolution, and Auslander-Buchsbaum.
   9. InvarRing: Reynolds operator invariance, idempotence, and invariant-module linearity.
   10. DiffRing: Ore left/right division, adjoint involution/anti-homomorphism, and GCRD/LCLM divisibility.

   Pure SML '97; zero mutable refs, strictly ASCII. *)
structure CommAlgPropsTests =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure MP = MPoly
  structure GC = GroebnerCtx
  structure PC = PolyCtx
  structure PF = PolyFactor
  structure RP = RatPoly
  structure IP = IntPoly
  structure RF = RatFunc
  structure MC = MatCtx
  structure PI = PolyIdeal
  structure LP = LocalPoly
  structure AA = AffineAlg
  structure PM = PModule
  structure IR = InvarRing
  structure DR = DiffRing

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : R.t = R.fromInt n

  val qF : R.t RC.field_ctx = RC.ratFieldCtx
  val qR : R.t RC.ring_ctx = #ring qF

  val ff7Obj : FF.field = FF.init (z 7, 1)
  val ff7 : FF.elt RC.finite_field_ctx = FF.finiteFieldCtx ff7Obj
  val f7F : FF.elt RC.field_ctx = #field ff7
  val f7R : FF.elt RC.ring_ctx = #ring f7F

  val ff11Obj : FF.field = FF.init (z 11, 1)
  val ff11 : FF.elt RC.finite_field_ctx = FF.finiteFieldCtx ff11Obj
  val f11F : FF.elt RC.field_ctx = #field ff11
  val f11R : FF.elt RC.ring_ctx = #ring f11F

  val bdg : CommAlgBudget.t = CommAlgBudget.strict16MiB
  val gBdg : GC.budget = CommAlgBudget.toGroebnerBudget bdg

  fun factorUniQ (p : R.t PC.poly) : R.t * (R.t PC.poly * int) list =
    let
      val (lc, facs) = PF.factorRatPoly (RP.fromCoeffs p)
    in
      (lc, List.map (fn (g, e) => (RP.toCoeffs g, e)) facs)
    end

  fun mkSpec (vs : string list) : MP.ring_spec = {vars = Vector.fromList vs}
  fun mkM (es : int list) : MP.mono = Vector.fromList es

  fun mpFromInts (fctx : 'a RC.field_ctx) (sp : MP.ring_spec, terms : (int * int list) list)
        : 'a MP.mpoly =
    let val rCtx = #ring fctx in
      MP.fromTerms rCtx (sp, List.map (fn (c, es) => (#fromInt rCtx (z c), mkM es)) terms)
    end

  fun gcFromInts (fctx : 'a RC.field_ctx) (r : GC.ring, terms : (int * int list) list)
        : 'a GC.poly =
    let val rCtx = #ring fctx in
      GC.fromTerms rCtx (r, List.map (fn (c, es) => (#fromInt rCtx (z c), mkM es)) terms)
    end

  fun sameBasis (rCtx : 'a RC.ring_ctx) (a : 'a GC.poly list, b : 'a GC.poly list) : bool =
    List.length a = List.length b
    andalso ListPair.all (fn (x, y) => GC.equal rCtx (x, y)) (a, b)

  fun matEq (rCtx : 'a RC.ring_ctx) (a : 'a MC.mat, b : 'a MC.mat) : bool =
    Vector.length a = Vector.length b
    andalso
    let
      val rows = Vector.length a
      fun checkRow i =
        if i >= rows then true
        else
          let
            val ra = Vector.sub (a, i)
            val rb = Vector.sub (b, i)
            val cols = Vector.length ra
            fun checkCol j =
              j >= cols
              orelse (#equal rCtx (Vector.sub (ra, j), Vector.sub (rb, j)) andalso checkCol (j + 1))
          in
            cols = Vector.length rb andalso checkCol 0 andalso checkRow (i + 1)
          end
    in
      checkRow 0
    end

  fun verifyBuchberger (fctx : 'a RC.field_ctx, gens : 'a GC.poly list, gb : 'a GC.poly list) : bool =
    let
      val rCtx = #ring fctx
      val gensOk = List.all (fn g => GC.isZero (GC.normalFormField fctx (g, gb))) gens
      val v = Vector.fromList gb
      val m = Vector.length v
      fun monoLcm (a : MP.mono, b : MP.mono) =
        Vector.tabulate (Vector.length a, fn i => Int.max (Vector.sub (a, i), Vector.sub (b, i)))
      fun monoDiv (a : MP.mono, b : MP.mono) =
        Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) - Vector.sub (b, i))
      fun checkPairs i =
        if i >= m then true
        else
          let
            val gi = Vector.sub (v, i)
            val ri = GC.ringOf gi
            val lmi = valOf (GC.leadMono gi)
            fun inner j =
              if j >= m then checkPairs (i + 1)
              else
                let
                  val gj = Vector.sub (v, j)
                  val lmj = valOf (GC.leadMono gj)
                  val l = monoLcm (lmi, lmj)
                  val ti = GC.fromTerms rCtx (ri, [(#one rCtx, monoDiv (l, lmi))])
                  val tj = GC.fromTerms rCtx (ri, [(#one rCtx, monoDiv (l, lmj))])
                  val sp = GC.sub rCtx (GC.mul rCtx (ti, gi), GC.mul rCtx (tj, gj))
                in
                  GC.isZero (GC.normalFormField fctx (sp, gb)) andalso inner (j + 1)
                end
          in
            inner (i + 1)
          end
    in
      gensOk andalso checkPairs 0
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

  (* Law 1: F4 matches Buchberger and satisfies S-polynomial criterion over Q and F_7 *)
  fun lawF4MatchesBuchberger () =
    let
      val sp2 = mkSpec ["x", "y"]
      val rGrev : GC.ring = {spec = sp2, order = GC.GrevLex}
      val genTerm = Gen.pair (Gen.intRange (~3, 3), Gen.pair (Gen.intRange (0, 2), Gen.intRange (0, 2)))
      val genPoly = Gen.listOf (Gen.intRange (1, 3)) genTerm
      val gen = Gen.pair (genPoly, genPoly)
      fun show (t1, t2) =
        "terms=(" ^ Int.toString (List.length t1) ^ "," ^ Int.toString (List.length t2) ^ ")"
      fun mkTerms ts = List.map (fn (c, (e0, e1)) => (c, [e0, e1])) ts
    in
      runProp ("commalg-f4-matches-buchberger", 25,
        Prop.forAllGen (gen, show) (fn (t1, t2) =>
          let
            val gQ = [gcFromInts qF (rGrev, mkTerms t1), gcFromInts qF (rGrev, mkTerms t2)]
            val okQ =
              case (F4.groebnerQ bdg F4.defaultOptions (rGrev, gQ),
                    GC.groebnerField gBdg qF (rGrev, gQ)) of
                (MathError.Decided st, MathError.Decided bi) =>
                  sameBasis qR (#basis st, #basis bi)
                  andalso verifyBuchberger (qF, gQ, #basis st)
              | _ => false
            val gF = [gcFromInts f7F (rGrev, mkTerms t1), gcFromInts f7F (rGrev, mkTerms t2)]
            val okF =
              case (F4.groebnerFiniteField bdg F4.defaultOptions ff7 (rGrev, gF),
                    GC.groebnerField gBdg f7F (rGrev, gF)) of
                (MathError.Decided st, MathError.Decided bi) =>
                  sameBasis f7R (#basis st, #basis bi)
                  andalso verifyBuchberger (f7F, gF, #basis st)
              | _ => false
          in
            Prop.holds (okQ andalso okF)
          end))
    end

  (* Law 2: Fglm zero-dimensional GrevLex -> Lex matches F4 Lex and M_x * M_y = M_y * M_x *)
  fun lawFglmConversionAndCommutingMatrices () =
    let
      val sp2 = mkSpec ["x", "y"]
      val rGrev : GC.ring = {spec = sp2, order = GC.GrevLex}
      val rLex : GC.ring = {spec = sp2, order = GC.Lex}
      val genC = Gen.intRange (~3, 3)
      val gen = Gen.pair (Gen.triple (genC, genC, genC), Gen.triple (genC, genC, genC))
      fun show ((a, b, c), (d, e, f)) =
        "(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ ";" ^
        Int.toString d ^ "," ^ Int.toString e ^ "," ^ Int.toString f ^ ")"
    in
      runProp ("commalg-fglm-lex-and-mult-mats", 20,
        Prop.forAllGen (gen, show) (fn ((a, b, c), (d, e, f)) =>
          let
            val g1Terms = [(1, [2, 0]), (a, [1, 0]), (b, [0, 1]), (c, [0, 0])]
            val g2Terms = [(1, [0, 2]), (d, [1, 0]), (e, [0, 1]), (f, [0, 0])]
            val gensGrev = [gcFromInts f11F (rGrev, g1Terms), gcFromInts f11F (rGrev, g2Terms)]
            val gensLex = [gcFromInts f11F (rLex, g1Terms), gcFromInts f11F (rLex, g2Terms)]
            val ok =
              case (F4.groebner bdg F4.defaultOptions f11F (rGrev, gensGrev),
                    F4.groebner bdg F4.defaultOptions f11F (rLex, gensLex)) of
                (MathError.Decided stG, MathError.Decided stL) =>
                  Fglm.isZeroDimensional (#basis stG)
                  andalso
                  (case Fglm.convertToLex bdg f11F (#basis stG) of
                     MathError.Decided fr =>
                       let
                         val mx = Vector.sub (#multMatrices fr, 0)
                         val my = Vector.sub (#multMatrices fr, 1)
                         val comm =
                           if #quotientDim fr = 0 then true
                           else matEq f11R (MC.mul f11R (mx, my), MC.mul f11R (my, mx))
                       in
                         sameBasis f11R (#basis fr, #basis stL)
                         andalso #quotientDim fr = List.length (#normalMonos fr)
                         andalso comm
                       end
                   | _ => false)
              | _ => false
          in
            Prop.holds ok
          end))
    end

  (* Law 3: GbWalk positive-dimensional GrevLex -> Lex matches F4 Lex across walk modes *)
  fun lawGbWalkPositiveDim () =
    let
      val sp3 = mkSpec ["x", "y", "z"]
      val rGrev : GC.ring = {spec = sp3, order = GC.GrevLex}
      val rLex : GC.ring = {spec = sp3, order = GC.Lex}
      val genC = Gen.intRange (~2, 2)
      val modes = Vector.fromList [GbWalk.StandardWalk, GbWalk.PerturbedWalk, GbWalk.FractalWalk]
      val gen = Gen.pair (Gen.elements modes, Gen.triple (genC, genC, genC))
      fun show (_, (a, b, c)) =
        "(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ ")"
    in
      runProp ("commalg-gbwalk-pos-dim", 20,
        Prop.forAllGen (gen, show) (fn (mode, (a, b, c)) =>
          let
            val t1 = [(1, [1, 0, 0]), (a, [0, 2, 0]), (b, [0, 0, 1])]
            val t2 = [(1, [0, 1, 0]), (c, [0, 0, 2]), (1, [0, 0, 0])]
            val gensGrev = [gcFromInts f7F (rGrev, t1), gcFromInts f7F (rGrev, t2)]
            val gensLex = [gcFromInts f7F (rLex, t1), gcFromInts f7F (rLex, t2)]
            val ok =
              case (F4.groebner bdg F4.defaultOptions f7F (rGrev, gensGrev),
                    F4.groebner bdg F4.defaultOptions f7F (rLex, gensLex)) of
                (MathError.Decided stG, MathError.Decided stL) =>
                  (case GbWalk.walk bdg f7F
                          {sourceGb = #basis stG, targetOrder = GC.Lex, mode = mode} of
                     MathError.Decided wr => sameBasis f7R (#basis wr, #basis stL)
                   | _ => false)
              | _ => false
          in
            Prop.holds ok
          end))
    end

  (* Law 4: HilbertGb Hilbert series invariance across orders and Hilbert-driven GB matches F4 *)
  fun lawHilbertGbInvariance () =
    let
      val sp3 = mkSpec ["x", "y", "z"]
      val rGrev : GC.ring = {spec = sp3, order = GC.GrevLex}
      val rGrLex : GC.ring = {spec = sp3, order = GC.GrLex}
      val genC = Gen.intRange (~2, 2)
      val gen = Gen.pair (Gen.triple (genC, genC, genC), Gen.triple (genC, genC, genC))
      fun show ((a, b, c), (d, e, f)) =
        "(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ ";" ^
        Int.toString d ^ "," ^ Int.toString e ^ "," ^ Int.toString f ^ ")"
    in
      runProp ("commalg-hilbert-gb-invariance", 20,
        Prop.forAllGen (gen, show) (fn ((a, b, c), (d, e, f)) =>
          let
            (* Homogeneous degree-2 forms in F_7[x, y, z] *)
            val t1 = [(1, [2, 0, 0]), (a, [1, 1, 0]), (b, [0, 2, 0]), (c, [0, 1, 1])]
            val t2 = [(1, [0, 2, 0]), (d, [1, 0, 1]), (e, [0, 1, 1]), (f, [0, 0, 2])]
            val gensGrev = [gcFromInts f7F (rGrev, t1), gcFromInts f7F (rGrev, t2)]
            val gensGrLex = [gcFromInts f7F (rGrLex, t1), gcFromInts f7F (rGrLex, t2)]
            val ok =
              case (F4.groebner bdg F4.defaultOptions f7F (rGrev, gensGrev),
                    F4.groebner bdg F4.defaultOptions f7F (rGrLex, gensGrLex)) of
                (MathError.Decided stG, MathError.Decided stT) =>
                  let
                    val lmsG = List.mapPartial GC.leadMono (#basis stG)
                    val lmsT = List.mapPartial GC.leadMono (#basis stT)
                    val hsG = HilbertGb.monomialHilbertSeries (3, lmsG)
                    val hsT = HilbertGb.monomialHilbertSeries (3, lmsT)
                    val hsMatch =
                      #numerator hsG = #numerator hsT
                      andalso #denominatorExp hsG = #denominatorExp hsT
                    val drivenOk =
                      case HilbertGb.groebnerDriven bdg f7F
                             {ring = rGrLex, gens = gensGrLex, knownHilbert = hsG} of
                        MathError.Decided hr => sameBasis f7R (#basis hr, #basis stT)
                      | _ => false
                    val changeOk =
                      case HilbertGb.changeOrderDriven bdg f7F
                             {sourceGb = #basis stG, targetOrder = GC.GrLex} of
                        MathError.Decided hr => sameBasis f7R (#basis hr, #basis stT)
                      | _ => false
                  in
                    hsMatch andalso drivenOk andalso changeOk
                  end
              | _ => false
          in
            Prop.holds ok
          end))
    end

  (* Law 5: PolyIdeal lattice laws: intersect, colon, saturation, radical *)
  fun lawPolyIdealLattice () =
    let
      val sp2 = mkSpec ["x", "y"]
      val rGrev : GC.ring = {spec = sp2, order = GC.GrevLex}
      val genC = Gen.intRange (~2, 2)
      val gen = Gen.triple (genC, genC, genC)
      fun show (a, b, c) =
        "(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ ")"
    in
      runProp ("commalg-polyideal-lattice", 20,
        Prop.forAllGen (gen, show) (fn (a, b, c) =>
          let
            val f = mpFromInts qF (sp2, [(1, [1, 0]), (a, [0, 1]), (b, [0, 0])])
            val g = mpFromInts qF (sp2, [(1, [0, 1]), (c, [0, 0])])
            val f2 = MP.mul qR (f, f)
            val f2g = MP.mul qR (f2, g)
            val fg = MP.mul qR (f, g)
            val idI = PI.fromGens qF (rGrev, [f2g])
            val idJ = PI.fromGens qF (rGrev, [f])
            val idK = PI.fromGens qF (rGrev, [g])
            val interOk =
              case PI.intersect bdg qF (idJ, idK) of
                MathError.Decided inter =>
                  PI.isSubset bdg qF (inter, idJ)
                  andalso PI.isSubset bdg qF (inter, idK)
                  andalso PI.equal bdg qF (inter, PI.fromGens qF (rGrev, [fg]))
              | _ => false
            val colonOk =
              case PI.colon bdg qF (idI, idJ) of
                MathError.Decided col =>
                  PI.isSubset bdg qF (PI.mul qF (col, idJ), idI)
                  andalso PI.isSubset bdg qF (idI, col)
              | _ => false
            val satOk =
              case PI.saturation bdg qF (idI, idJ) of
                MathError.Decided (sat, k) =>
                  k >= 1 andalso PI.isSubset bdg qF (idI, sat)
                  andalso PI.equal bdg qF (sat, idK)
              | _ => false
            val radOk =
              case PI.radical bdg qF factorUniQ idI of
                MathError.Decided rad =>
                  PI.isSubset bdg qF (idI, rad)
                  andalso PI.equal bdg qF (rad, PI.fromGens qF (rGrev, [fg]))
              | _ => false
          in
            Prop.holds (interOk andalso colonOk andalso satOk andalso radOk)
          end))
    end

  (* Law 6: LocalPoly unit invertibility, <g*u>_0 = <g>_0, Mora normal form idempotence *)
  fun lawLocalPolyUnitsAndMoraNF () =
    let
      val sp2 = mkSpec ["x", "y"]
      val lr = LP.init (qF, sp2, GC.NegGrevLex)
      val genNZ = Gen.map (fn k => if k >= 0 then k + 1 else k) (Gen.intRange (~3, 2))
      val genC = Gen.intRange (~2, 2)
      val gen = Gen.pair (Gen.triple (genNZ, genC, genC), Gen.triple (genC, genC, genC))
      fun show ((c0, c1, c2), (a, b, d)) =
        "u=(" ^ Int.toString c0 ^ "," ^ Int.toString c1 ^ "," ^ Int.toString c2 ^ ") (" ^
        Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString d ^ ")"
    in
      runProp ("commalg-localpoly-units-mora", 20,
        Prop.forAllGen (gen, show) (fn ((c0, c1, c2), (a, b, d)) =>
          let
            val unitPoly = mpFromInts qF (sp2, [(c0, [0, 0]), (c1, [1, 0]), (c2, [0, 1])])
            val g = mpFromInts qF (sp2, [(1, [2, 0]), (a, [1, 1]), (1, [0, 2])])
            val h = mpFromInts qF (sp2, [(1, [3, 0]), (b, [1, 1]), (d, [0, 1])])
            val idUnit = LP.ideal (lr, [unitPoly])
            val idGu = LP.ideal (lr, [MP.mul qR (g, unitPoly)])
            val idG = LP.ideal (lr, [g])
            val unitOk = LP.isUnit bdg idUnit
            val eqOk = LP.isMember bdg (idGu, g) andalso LP.equal bdg (idGu, idG)
            val nfOk =
              case LP.moraNormalForm bdg (idG, h) of
                MathError.Decided nf1 =>
                  (case LP.moraNormalForm bdg (idG, nf1) of
                     MathError.Decided nf2 =>
                       MP.equal qR (nf1, nf2)
                       andalso LP.isMember bdg (idG, MP.sub qR (h, nf1))
                   | _ => false)
              | _ => false
          in
            Prop.holds (unitOk andalso eqOk andalso nfOk)
          end))
    end

  (* Law 7: AffineAlg ring laws, minimal polynomial annihilation, and representation hom *)
  fun lawAffineAlgQuotientAndRep () =
    let
      val sp2 = mkSpec ["x", "y"]
      val rGrev : GC.ring = {spec = sp2, order = GC.GrevLex}
      val genC = Gen.intRange (~2, 2)
      val gen = Gen.pair (Gen.pair (genC, genC), Gen.triple (genC, genC, genC))
      fun show ((a, b), (c, d, e)) =
        "(" ^ Int.toString a ^ "," ^ Int.toString b ^ ";" ^
        Int.toString c ^ "," ^ Int.toString d ^ "," ^ Int.toString e ^ ")"
      fun evalPolyInAlg (alg : R.t AA.alg, p : R.t PC.poly, x : R.t AA.elt) : R.t AA.elt =
        let
          val n = Vector.length p
          fun loop (i, acc) =
            if i < 0 then acc
            else
              let
                val ci = AA.scale (alg, Vector.sub (p, i), AA.one alg)
              in
                loop (i - 1, AA.add (alg, AA.mul (alg, acc, x), ci))
              end
        in
          loop (n - 1, AA.zero alg)
        end
    in
      runProp ("commalg-affinealg-quotient-rep", 20,
        Prop.forAllGen (gen, show) (fn ((a, b), (c, d, e)) =>
          let
            val rel1 = mpFromInts qF (sp2, [(1, [2, 0]), (a, [1, 0]), (b, [0, 0])])
            val rel2 = mpFromInts qF (sp2, [(1, [0, 2]), (c, [0, 1]), (1, [0, 0])])
          in
            case AA.init bdg qF (rGrev, [rel1, rel2]) of
              MathError.Decided alg =>
                let
                  val u = AA.fromMPoly (alg, mpFromInts qF (sp2, [(1, [1, 0]), (d, [0, 1]), (e, [0, 0])]))
                  val v = AA.fromMPoly (alg, mpFromInts qF (sp2, [(e, [1, 0]), (1, [0, 1]), (1, [0, 0])]))
                  val w = AA.fromMPoly (alg, mpFromInts qF (sp2, [(1, [1, 1]), (d, [0, 0])]))
                  val dimOk = AA.isFiniteDimensional alg andalso AA.dimension alg = 0
                  val ringOk =
                    AA.equal (alg, AA.add (alg, u, v), AA.add (alg, v, u))
                    andalso AA.equal (alg,
                              AA.mul (alg, u, AA.add (alg, v, w)),
                              AA.add (alg, AA.mul (alg, u, v), AA.mul (alg, u, w)))
                  val minPolyOk =
                    case AA.minimalPolynomial (alg, u) of
                      SOME mp => PC.degree mp >= 1 andalso AA.isZero (alg, evalPolyInAlg (alg, mp, u))
                    | NONE => false
                  val repOk =
                    case (AA.representationMatrix (alg, u),
                          AA.representationMatrix (alg, v),
                          AA.representationMatrix (alg, AA.mul (alg, u, v))) of
                      (SOME mu, SOME mv, SOME muv) => matEq qR (MC.mul qR (mu, mv), muv)
                    | _ => false
                in
                  Prop.holds (dimOk andalso ringOk andalso minPolyOk andalso repOk)
                end
            | _ => Prop.holds false
          end))
    end

  (* Law 8: PModule syzygy annihilation, exact minimal free resolution, Auslander-Buchsbaum *)
  fun lawPModuleSyzygyAndAuslanderBuchsbaum () =
    let
      val sp3 = mkSpec ["x", "y", "z"]
      val f3 = PM.free (qF, sp3, PM.TOP GC.GrevLex, Vector.fromList [0])
      val genNZ = Gen.map (fn k => if k >= 0 then k + 1 else k) (Gen.intRange (~2, 1))
      val genC = Gen.intRange (~2, 2)
      val gen = Gen.triple (genNZ, genC, genC)
      fun show (a, b, c) =
        "(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ ")"
    in
      runProp ("commalg-pmodule-syz-ab", 15,
        Prop.forAllGen (gen, show) (fn (a, b, c) =>
          let
            val g1 = mpFromInts qF (sp3, [(a, [1, 0, 0]), (b, [0, 1, 0])])
            val g2 = mpFromInts qF (sp3, [(1, [0, 2, 0]), (c, [0, 1, 1]), (1, [0, 0, 2])])
            val mSub = PM.submodule (f3, [Vector.fromList [g1], Vector.fromList [g2]])
            val mQuo = PM.quotient (f3, [Vector.fromList [g1], Vector.fromList [g2]])
            val syzOk =
              case PM.syzygyModule bdg mSub of
                MathError.Decided syzM =>
                  List.all (fn sv =>
                    Vector.length sv = 2
                    andalso
                    let
                      val s0 = Vector.sub (sv, 0)
                      val s1 = Vector.sub (sv, 1)
                      val comb = MP.add qR (MP.mul qR (s0, g1), MP.mul qR (s1, g2))
                    in
                      MP.isZero comb
                    end) (PM.gens syzM)
              | _ => false
            val resAndAbOk =
              case (PM.minimalFreeResolution bdg mQuo,
                    PM.projectiveDimension bdg mQuo,
                    PM.depth bdg mQuo) of
                (MathError.Decided res, MathError.Decided pd, MathError.Decided dp) =>
                  #isMinimal res
                  andalso PM.verifyResolutionExact bdg (qF, res)
                  andalso pd + dp = 3
              | _ => false
          in
            Prop.holds (syzOk andalso resAndAbOk)
          end))
    end

  (* Law 9: InvarRing Reynolds operator invariance, idempotence, and invariant-module linearity *)
  fun lawInvarRingReynolds () =
    let
      val sp3 = mkSpec ["x", "y", "z"]
      val s3Gens = [Perm.fromCycles (3, [[1, 2]]), Perm.fromCycles (3, [[1, 2, 3]])]
      val c3Gens = [Perm.fromCycles (3, [[1, 2, 3]])]
      val irS3 = IR.init (qF, sp3, IR.PermGroup s3Gens)
      val irC3 = IR.init (qF, sp3, IR.PermGroup c3Gens)
      val e1 = mpFromInts qF (sp3, [(1, [1, 0, 0]), (1, [0, 1, 0]), (1, [0, 0, 1])])
      val genTerm = Gen.pair (Gen.intRange (~3, 3),
        Gen.triple (Gen.intRange (0, 2), Gen.intRange (0, 2), Gen.intRange (0, 1)))
      val gen = Gen.pair (Gen.elements (Vector.fromList [0, 1]), Gen.listOf (Gen.intRange (0, 4)) genTerm)
      fun show (grpIdx, ts) =
        "grp=" ^ Int.toString grpIdx ^ " terms=" ^ Int.toString (List.length ts)
    in
      runProp ("commalg-invarring-reynolds", 25,
        Prop.forAllGen (gen, show) (fn (grpIdx, ts) =>
          let
            val ir = if grpIdx = 0 then irS3 else irC3
            val f = mpFromInts qF (sp3, List.map (fn (c, (i, j, k)) => (c, [i, j, k])) ts)
            val hf = MP.mul qR (e1, f)
          in
            case IR.reynoldsOperator bdg (ir, f) of
              MathError.Decided rf =>
                let
                  val invOk = IR.isInvariant (ir, rf)
                  val idemOk =
                    case IR.reynoldsOperator bdg (ir, rf) of
                      MathError.Decided rrf => MP.equal qR (rf, rrf)
                    | _ => false
                  val linOk =
                    case IR.reynoldsOperator bdg (ir, hf) of
                      MathError.Decided rhf => MP.equal qR (rhf, MP.mul qR (e1, rf))
                    | _ => false
                in
                  Prop.holds (invOk andalso idemOk andalso linOk)
                end
            | _ => Prop.holds false
          end))
    end

  (* Law 10: DiffRing Ore left/right division, adjoint involution/anti-hom, GCRD/LCLM *)
  fun lawDiffRingOreAlgebra () =
    let
      val df = DR.ratFuncDiffField qF
      fun rfFromInts (cs : int list) : R.t RF.rfrac =
        let
          val num = PC.normalize qR (Vector.fromList (List.map qi cs))
          val den = Vector.fromList [R.one]
        in
          RF.make qF (num, den)
        end
      val genC = Gen.intRange (~2, 2)
      val genNZ = Gen.map (fn k => if k >= 0 then k + 1 else k) (Gen.intRange (~2, 1))
      val gen = Gen.pair (Gen.triple (genC, genC, genNZ), Gen.triple (genC, genC, genNZ))
      fun show ((a0, a1, a2), (b0, b1, b2)) =
        "A=(" ^ Int.toString a0 ^ "," ^ Int.toString a1 ^ "," ^ Int.toString a2 ^ ") B=(" ^
        Int.toString b0 ^ "," ^ Int.toString b1 ^ "," ^ Int.toString b2 ^ ")"
    in
      runProp ("commalg-diffring-ore-algebra", 25,
        Prop.forAllGen (gen, show) (fn ((a0, a1, a2), (b0, b1, b2)) =>
          let
            val opA = DR.opFromCoeffs (df, Vector.fromList [
              rfFromInts [a0, a1], rfFromInts [a1, a2], rfFromInts [a2]
            ])
            val opB = DR.opFromCoeffs (df, Vector.fromList [
              rfFromInts [b0, b1], rfFromInts [b2]
            ])
            val (qr, rr) = DR.rightDivRem (df, opA, opB)
            val rightOk =
              DR.opOrder rr < DR.opOrder opB
              andalso DR.opEqual (df, opA, DR.opAdd (df, DR.opMul (df, qr, opB), rr))
            val (ql, rl) = DR.leftDivRem (df, opA, opB)
            val leftOk =
              DR.opOrder rl < DR.opOrder opB
              andalso DR.opEqual (df, opA, DR.opAdd (df, DR.opMul (df, opB, ql), rl))
            val adjA = DR.adjoint (df, opA)
            val adjB = DR.adjoint (df, opB)
            val adjInvOk = DR.opEqual (df, DR.adjoint (df, adjA), opA)
            val adjAntiOk =
              DR.opEqual (df, DR.adjoint (df, DR.opMul (df, opA, opB)),
                DR.opMul (df, adjB, adjA))
            val g = DR.gcrd (df, opA, opB)
            val l = DR.lclm (df, opA, opB)
            val gcrdOk =
              DR.opIsZero (#2 (DR.rightDivRem (df, opA, g)))
              andalso DR.opIsZero (#2 (DR.rightDivRem (df, opB, g)))
            val lclmOk =
              DR.opIsZero (#2 (DR.rightDivRem (df, l, opA)))
              andalso DR.opIsZero (#2 (DR.rightDivRem (df, l, opB)))
          in
            Prop.holds (rightOk andalso leftOk andalso adjInvOk andalso adjAntiOk
                        andalso gcrdOk andalso lclmOk)
          end))
    end

  val tests =
    Test.describe "math/commalg/props"
      [Test.it "law-f4-matches-buchberger" lawF4MatchesBuchberger,
       Test.it "law-fglm-lex-and-mult-mats" lawFglmConversionAndCommutingMatrices,
       Test.it "law-gbwalk-pos-dim" lawGbWalkPositiveDim,
       Test.it "law-hilbert-gb-invariance" lawHilbertGbInvariance,
       Test.it "law-polyideal-lattice" lawPolyIdealLattice,
       Test.it "law-localpoly-units-mora" lawLocalPolyUnitsAndMoraNF,
       Test.it "law-affinealg-quotient-rep" lawAffineAlgQuotientAndRep,
       Test.it "law-pmodule-syz-ab" lawPModuleSyzygyAndAuslanderBuchsbaum,
       Test.it "law-invarring-reynolds" lawInvarRingReynolds,
       Test.it "law-diffring-ore-algebra" lawDiffRingOreAlgebra]
end

structure CommAlgPropsTestsMain =
  Main (struct val name = "math/commalg/props" val tests = CommAlgPropsTests.tests end)
val () = CommAlgPropsTestsMain.main ()
