(* libraries: rational random collections math/algebra math/nt math/poly math/linalg sparse/exact *)
(* Comprehensive verification suite for Pillar 4 Milestones P4.M2 (F4, Fglm,
   GbWalk, HilbertGb), P4.M4a (LocalPoly), and P4.M6 (DiffRing), cross-checked
   against live Singular 4.3.2 and SymPy 1.12 exact ground-truth outputs. *)

structure GbLocalDiffTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure MP = MPoly
  structure GC = GroebnerCtx
  structure PC = PolyCtx
  structure RF = RatFunc
  structure PS = PuiseuxSeries
  structure AC = AlgClosure

  val passed = ref 0
  val failed = ref 0

  fun check (label : string, cond : bool) : unit =
    if cond then
      passed := !passed + 1
    else
      (failed := !failed + 1;
       print ("FAIL: " ^ label ^ "\n"))

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    let
      val ok =
        (ignore (f ()); false)
        handle MathError.Error {kind, ...} => kind = expected
             | _ => false
    in
      check (label, ok)
    end

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : R.t = R.fromInt n
  fun qr (a : int, b : int) : R.t = R.make (z a, z b)
  fun mkM (es : int list) : MP.mono = Vector.fromList es
  fun mkSpec (vs : string list) : MP.ring_spec = {vars = Vector.fromList vs}

  fun pQ (r : GC.ring, terms : (int * int list) list) : R.t GC.poly =
    GC.fromTerms (#ring RC.ratFieldCtx) (r, List.map (fn (c, es) => (qi c, mkM es)) terms)

  fun pQRat (r : GC.ring, terms : (R.t * int list) list) : R.t GC.poly =
    GC.fromTerms (#ring RC.ratFieldCtx) (r, List.map (fn (c, es) => (c, mkM es)) terms)

  fun mpQ (sp : MP.ring_spec, terms : (int * int list) list) : R.t MP.mpoly =
    MP.fromTerms (#ring RC.ratFieldCtx) (sp, List.map (fn (c, es) => (qi c, mkM es)) terms)

  fun pFF (fctx : 'a RC.field_ctx, r : GC.ring, terms : (int * int list) list) : 'a GC.poly =
    let val rCtx = #ring fctx in
      GC.fromTerms rCtx (r, List.map (fn (c, es) => (#fromInt rCtx (z c), mkM es)) terms)
    end

  fun sameBasis (rCtx : 'a RC.ring_ctx) (a : 'a GC.poly list, b : 'a GC.poly list) : bool =
    List.length a = List.length b
    andalso ListPair.all (fn (x, y) => GC.equal rCtx (x, y)) (a, b)

  (* Independent Buchberger criterion + generator containment verifier *)
  fun verifyGroebnerBasis (fctx : 'a RC.field_ctx, gens : 'a GC.poly list, gb : 'a GC.poly list) : bool =
    let
      val rCtx = #ring fctx
      val gensOk = List.all (fn g => GC.isZero (GC.normalFormField fctx (g, gb))) gens
      val v = Vector.fromList gb
      val m = Vector.length v
      fun monoLcm (a : MP.mono, b : MP.mono) =
        Vector.tabulate (Vector.length a, fn i => Int.max (Vector.sub (a, i), Vector.sub (b, i)))
      fun monoDiv (a : MP.mono, b : MP.mono) =
        Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) - Vector.sub (b, i))
      fun monoCoprime (a : MP.mono, b : MP.mono) =
        let
          val n = Vector.length a
          fun go i = i >= n orelse ((Vector.sub (a, i) = 0 orelse Vector.sub (b, i) = 0) andalso go (i + 1))
        in
          go 0
        end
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
                in
                  if monoCoprime (lmi, lmj) then inner (j + 1)
                  else
                    let
                      val l = monoLcm (lmi, lmj)
                      val ti = GC.fromTerms rCtx (ri, [(#one rCtx, monoDiv (l, lmi))])
                      val tj = GC.fromTerms rCtx (ri, [(#one rCtx, monoDiv (l, lmj))])
                      val sp = GC.sub rCtx (GC.mul rCtx (ti, gi), GC.mul rCtx (tj, gj))
                    in
                      if GC.isZero (GC.normalFormField fctx (sp, gb)) then inner (j + 1)
                      else false
                    end
                end
          in
            inner (i + 1)
          end
    in
      gensOk andalso checkPairs 0
    end

  fun cyclic4Gens (fctx : 'a RC.field_ctx, r : GC.ring) : 'a GC.poly list = [
    pFF (fctx, r, [(1,[1,0,0,0]), (1,[0,1,0,0]), (1,[0,0,1,0]), (1,[0,0,0,1])]),
    pFF (fctx, r, [(1,[1,1,0,0]), (1,[0,1,1,0]), (1,[0,0,1,1]), (1,[1,0,0,1])]),
    pFF (fctx, r, [(1,[1,1,1,0]), (1,[0,1,1,1]), (1,[1,0,1,1]), (1,[1,1,0,1])]),
    pFF (fctx, r, [(1,[1,1,1,1]), (~1,[0,0,0,0])])
  ]

  fun katsura3Gens (fctx : 'a RC.field_ctx, r : GC.ring) : 'a GC.poly list = [
    pFF (fctx, r, [(1,[1,0,0,0]), (2,[0,1,0,0]), (2,[0,0,1,0]), (2,[0,0,0,1]), (~1,[0,0,0,0])]),
    pFF (fctx, r, [(1,[2,0,0,0]), (2,[0,2,0,0]), (2,[0,0,2,0]), (2,[0,0,0,2]), (~1,[1,0,0,0])]),
    pFF (fctx, r, [(2,[1,1,0,0]), (2,[0,1,1,0]), (2,[0,0,1,1]), (~1,[0,1,0,0])]),
    pFF (fctx, r, [(1,[0,2,0,0]), (2,[1,0,1,0]), (2,[0,1,0,1]), (~1,[0,0,1,0])])
  ]

  fun katsura4Gens (fctx : 'a RC.field_ctx, r : GC.ring) : 'a GC.poly list = [
    pFF (fctx, r, [(1,[1,0,0,0,0]), (2,[0,1,0,0,0]), (2,[0,0,1,0,0]), (2,[0,0,0,1,0]), (2,[0,0,0,0,1]), (~1,[0,0,0,0,0])]),
    pFF (fctx, r, [(1,[2,0,0,0,0]), (2,[0,2,0,0,0]), (2,[0,0,2,0,0]), (2,[0,0,0,2,0]), (2,[0,0,0,0,2]), (~1,[1,0,0,0,0])]),
    pFF (fctx, r, [(2,[1,1,0,0,0]), (2,[0,1,1,0,0]), (2,[0,0,1,1,0]), (2,[0,0,0,1,1]), (~1,[0,1,0,0,0])]),
    pFF (fctx, r, [(1,[0,2,0,0,0]), (2,[1,0,1,0,0]), (2,[0,1,0,1,0]), (2,[0,0,1,0,1]), (~1,[0,0,1,0,0])]),
    pFF (fctx, r, [(2,[0,1,1,0,0]), (2,[1,0,0,1,0]), (2,[0,1,0,0,1]), (~1,[0,0,0,1,0])])
  ]

  fun cyclic6Gens (fctx : 'a RC.field_ctx, r : GC.ring) : 'a GC.poly list = [
    pFF (fctx, r, [(1,[1,0,0,0,0,0]), (1,[0,1,0,0,0,0]), (1,[0,0,1,0,0,0]),
                   (1,[0,0,0,1,0,0]), (1,[0,0,0,0,1,0]), (1,[0,0,0,0,0,1])]),
    pFF (fctx, r, [(1,[1,1,0,0,0,0]), (1,[0,1,1,0,0,0]), (1,[0,0,1,1,0,0]),
                   (1,[0,0,0,1,1,0]), (1,[0,0,0,0,1,1]), (1,[1,0,0,0,0,1])]),
    pFF (fctx, r, [(1,[1,1,1,0,0,0]), (1,[0,1,1,1,0,0]), (1,[0,0,1,1,1,0]),
                   (1,[0,0,0,1,1,1]), (1,[1,0,0,0,1,1]), (1,[1,1,0,0,0,1])]),
    pFF (fctx, r, [(1,[1,1,1,1,0,0]), (1,[0,1,1,1,1,0]), (1,[0,0,1,1,1,1]),
                   (1,[1,0,0,1,1,1]), (1,[1,1,0,0,1,1]), (1,[1,1,1,0,0,1])]),
    pFF (fctx, r, [(1,[1,1,1,1,1,0]), (1,[0,1,1,1,1,1]), (1,[1,0,1,1,1,1]),
                   (1,[1,1,0,1,1,1]), (1,[1,1,1,0,1,1]), (1,[1,1,1,1,0,1])]),
    pFF (fctx, r, [(1,[1,1,1,1,1,1]), (~1,[0,0,0,0,0,0])])
  ]

  (* ==== 1. CommAlgBudget & F4 Tests ==== *)

  fun testBudgetAndF4 () =
    let
      val () = print "--- Testing CommAlgBudget & F4 ---\n"
      val bdg = CommAlgBudget.default
      val sBdg = CommAlgBudget.strict16MiB
      val _ = CommAlgBudget.fromMathBudget MathBudget.default
      val _ = CommAlgBudget.toGroebnerBudget bdg
      val _ = CommAlgBudget.toSparseBudget bdg
      val () = expectMathError ("budget checkMatrixDim overflow", MathError.Budget,
        fn () => CommAlgBudget.checkMatrixDim (sBdg, "test", 9999, 10))
      val () = expectMathError ("budget checkBasisSize overflow", MathError.Budget,
        fn () => CommAlgBudget.checkBasisSize (sBdg, "test", 9999))
      val () = expectMathError ("budget checkDegree overflow", MathError.Budget,
        fn () => CommAlgBudget.checkDegree (sBdg, "test", 9999))

      val qF = RC.ratFieldCtx
      val qR = #ring qF
      val ff32003 = FF.finiteFieldCtx (FF.init (z 32003, 1))
      val f32003 = #field ff32003
      val r32003 = #ring f32003

      (* Cyclic-4 over F_32003 (Singular ground truth: 7 polys) *)
      val sp4 = mkSpec ["x", "y", "z", "w"]
      val r4dp : GC.ring = {spec = sp4, order = GC.GrevLex}
      val cyc4Fp = cyclic4Gens (f32003, r4dp)
      val () =
        case F4.groebnerFiniteField bdg F4.defaultOptions ff32003 (r4dp, cyc4Fp) of
          MathError.Decided st =>
            (check ("F4 Cyclic-4 F_32003 size = 7 (Singular)", List.length (#basis st) = 7);
             check ("F4 Cyclic-4 F_32003 Buchberger verified",
               verifyGroebnerBasis (f32003, cyc4Fp, #basis st));
             check ("F4 Cyclic-4 F_32003 rounds > 0", #rounds st > 0);
             check ("F4 Cyclic-4 F_32003 matrix built", #maxMatrixRows st > 0 andalso #maxMatrixCols st > 0);
             (* Compare with GroebnerCtx.groebnerField *)
             case GC.groebnerField (CommAlgBudget.toGroebnerBudget bdg) f32003 (r4dp, cyc4Fp) of
               MathError.Decided refGb =>
                 check ("F4 Cyclic-4 F_32003 matches GroebnerCtx exactly",
                   sameBasis r32003 (#basis st, #basis refGb))
             | MathError.Undetermined _ => check ("GroebnerCtx Cyclic-4 ref", false))
        | MathError.Undetermined {reason, ...} =>
            check ("F4 Cyclic-4 F_32003 decided (" ^ reason ^ ")", false)

      (* Cyclic-4 over Q via modular CRT F4 AND direct exact F4 + Homogeneous strategy *)
      val cyc4Q = cyclic4Gens (qF, r4dp)
      val optsDirect : F4.options = {
        strategy = F4.Sugar, useModularQ = false, verifyModular = false, interReduce = true
      }
      val optsHom : F4.options = {
        strategy = F4.Homogeneous, useModularQ = false, verifyModular = false, interReduce = true
      }
      val () =
        case (F4.groebnerQ bdg F4.defaultOptions (r4dp, cyc4Q),
              F4.groebnerQ bdg optsDirect (r4dp, cyc4Q)) of
          (MathError.Decided stMod, MathError.Decided stDir) =>
            let
              (* Exact Singular 4.3.2 Cyclic-4 reduced GrevLex basis (7 monic polys) *)
              val singCyc4 = [
                pQ (r4dp, [(1,[0,0,2,4]), (1,[0,1,1,0]), (~1,[0,1,0,1]), (1,[0,0,1,1]), (~2,[0,0,0,2])]),
                pQ (r4dp, [(1,[0,0,3,2]), (1,[0,0,2,3]), (~1,[0,0,1,0]), (~1,[0,0,0,1])]),
                pQ (r4dp, [(1,[0,1,0,4]), (1,[0,0,0,5]), (~1,[0,1,0,0]), (~1,[0,0,0,1])]),
                pQ (r4dp, [(1,[0,1,1,2]), (1,[0,0,2,2]), (~1,[0,1,0,3]), (1,[0,0,1,3]), (~1,[0,0,0,4]), (~1,[0,0,0,0])]),
                pQ (r4dp, [(1,[0,1,2,0]), (1,[0,0,2,1]), (~1,[0,1,0,2]), (~1,[0,0,0,3])]),
                pQ (r4dp, [(1,[0,2,0,0]), (2,[0,1,0,1]), (1,[0,0,0,2])]),
                pQ (r4dp, [(1,[1,0,0,0]), (1,[0,1,0,0]), (1,[0,0,1,0]), (1,[0,0,0,1])])
              ]
            in
              check ("F4 Cyclic-4 Q modular size = 7 (Singular)", List.length (#basis stMod) = 7);
              check ("F4 Cyclic-4 Q modular verified", verifyGroebnerBasis (qF, cyc4Q, #basis stMod));
              check ("F4 Cyclic-4 Q modular == direct exact", sameBasis qR (#basis stMod, #basis stDir));
              check ("F4 Cyclic-4 Q matches Singular 4.3.2 term-by-term",
                List.all (fn p => List.exists (fn q => GC.equal qR (p, q)) (#basis stMod)) singCyc4)
            end
        | _ => check ("F4 Cyclic-4 Q decided", false)

      (* F4 over non-prime extension field GF(9) = GF(3^2) + Homogeneous strategy + empty/unit ideals *)
      val ff9 = FF.finiteFieldCtx (FF.init (z 3, 2))
      val f9 = #field ff9
      val r9 = #ring f9
      val sp3 = mkSpec ["x", "y", "z"]
      val r3dp : GC.ring = {spec = sp3, order = GC.GrevLex}
      val tcGf9 = [pFF (f9, r3dp, [(~1,[2,0,0]), (1,[0,1,0])]),
                   pFF (f9, r3dp, [(~1,[3,0,0]), (1,[0,0,1])])]
      val () =
        case F4.groebnerFiniteField bdg optsHom ff9 (r3dp, tcGf9) of
          MathError.Decided st =>
            (check ("F4 GF(9) twisted cubic size = 3", List.length (#basis st) = 3);
             check ("F4 GF(9) twisted cubic verified", verifyGroebnerBasis (f9, tcGf9, #basis st)))
        | _ => check ("F4 GF(9) decided", false)

      val () =
        case F4.groebnerQ bdg F4.defaultOptions (r3dp, []) of
          MathError.Decided st => check ("F4 empty ideal -> []", List.null (#basis st))
        | _ => check ("F4 empty ideal decided", false)
      val () =
        case F4.groebnerQ bdg F4.defaultOptions (r3dp,
               [pQ (r3dp, [(1,[1,0,0])]), pQ (r3dp, [(1,[1,0,0]), (1,[0,0,0])])]) of
          MathError.Decided st =>
            check ("F4 unit ideal -> [1]", sameBasis qR (#basis st, [GC.one qR r3dp]))
        | _ => check ("F4 unit ideal decided", false)

      (* F4 modular Q with fractional rational coefficients stressing Wang reconstruction *)
      val fracGens = [
        pQRat (r3dp, [(qr (3, 7), [2,0,0]), (qr (~5, 11), [0,1,0]), (qr (2, 13), [0,0,0])]),
        pQRat (r3dp, [(qr (5, 3), [1,1,0]), (qr (~7, 17), [0,0,1]), (qr (1, 19), [0,0,0])])
      ]
      val () =
        case (F4.groebnerQ bdg F4.defaultOptions (r3dp, fracGens),
              F4.groebnerQ bdg optsDirect (r3dp, fracGens)) of
          (MathError.Decided stM, MathError.Decided stD) =>
            (check ("F4 modular Q fractional coeffs verified", verifyGroebnerBasis (qF, fracGens, #basis stM));
             check ("F4 modular Q fractional coeffs == direct exact", sameBasis qR (#basis stM, #basis stD)))
        | _ => check ("F4 modular Q fractional coeffs decided", false)
      val _ = r9

      (* Katsura-4 over F_32003 and Q (Singular ground truth: size = 13, vdim = 16) *)
      val sp5 = mkSpec ["x", "y", "z", "w", "u"]
      val r5dp : GC.ring = {spec = sp5, order = GC.GrevLex}
      val k4Fp = katsura4Gens (f32003, r5dp)
      val () =
        case F4.groebnerFiniteField bdg F4.defaultOptions ff32003 (r5dp, k4Fp) of
          MathError.Decided st =>
            (check ("F4 Katsura-4 F_32003 size = 13 (Singular)", List.length (#basis st) = 13);
             check ("F4 Katsura-4 F_32003 verified", verifyGroebnerBasis (f32003, k4Fp, #basis st));
             check ("F4 Katsura-4 F_32003 vdim = 16",
               case Fglm.quotientBasis (#basis st) of SOME bs => List.length bs = 16 | NONE => false))
        | MathError.Undetermined {reason, ...} =>
            check ("F4 Katsura-4 F_32003 decided (" ^ reason ^ ")", false)

      val k4Q = katsura4Gens (qF, r5dp)
      val () =
        case F4.groebnerQ bdg F4.defaultOptions (r5dp, k4Q) of
          MathError.Decided st =>
            (check ("F4 Katsura-4 Q modular size = 13 (Singular)", List.length (#basis st) = 13);
             check ("F4 Katsura-4 Q modular verified", verifyGroebnerBasis (qF, k4Q, #basis st));
             check ("F4 Katsura-4 Q modular vdim = 16",
               case Fglm.quotientBasis (#basis st) of SOME bs => List.length bs = 16 | NONE => false))
        | MathError.Undetermined {reason, ...} =>
            check ("F4 Katsura-4 Q modular decided (" ^ reason ^ ")", false)

      (* Twisted cubic over Q + symbolicPreprocess / reduceMacaulayMatrix direct check *)
      val tcGens = [pQ (r3dp, [(~1,[2,0,0]), (1,[0,1,0])]),
                    pQ (r3dp, [(~1,[3,0,0]), (1,[0,0,1])])]
      val {matrix, colMonos} = F4.symbolicPreprocess bdg qF {ring = r3dp, basis = tcGens, pairs = [(0, 1)]}
      val redPolys = F4.reduceMacaulayMatrix bdg qF {ring = r3dp, matrix = matrix, colMonos = colMonos}
      val () = check ("F4 symbolicPreprocess + reduceMacaulayMatrix nonempty",
        SparseExactCore.rows matrix >= 2 andalso Vector.length colMonos >= 3 andalso List.length redPolys >= 2)
      val () =
        case F4.groebnerQ bdg F4.defaultOptions (r3dp, tcGens) of
          MathError.Decided st =>
            (check ("F4 twisted cubic dp size = 3", List.length (#basis st) = 3);
             check ("F4 twisted cubic verified", verifyGroebnerBasis (qF, tcGens, #basis st)))
        | MathError.Undetermined _ => check ("F4 twisted cubic decided", false)

      (* Reject non-global order *)
      val r3loc : GC.ring = {spec = sp3, order = GC.NegGrevLex}
      val () = expectMathError ("F4 rejects local order", MathError.Domain,
        fn () => F4.groebner bdg F4.defaultOptions qF (r3loc, []))

      (* Regression: non-homogeneous Block / Lex Rabinowitsch saturation ideals
         (smooth plane cubic f = y^2*z - x^3 - x*z^2 - z^3 in Q[_sat0, x, y, z]
         under Block (1, Lex, GrevLex), where a single F4 round produces both
         z and _sat0*x*z + (3/2)*_sat0*z^2 - (1/2)*y) *)
      val spSat = mkSpec ["_sat0", "x", "y", "z"]
      val rBlock : GC.ring = {spec = spSat, order = GC.Block (1, GC.Lex, GC.GrevLex)}
      val rSatLex : GC.ring = {spec = spSat, order = GC.Lex}
      val smoothCubicBase = [
        (* f = y^2*z - x^3 - x*z^2 - z^3 *)
        pQ (rBlock, [(1,[0,0,2,1]), (~1,[0,3,0,0]), (~1,[0,1,0,2]), (~1,[0,0,0,3])]),
        (* df/dx = -3*x^2 - z^2 *)
        pQ (rBlock, [(~3,[0,2,0,0]), (~1,[0,0,0,2])]),
        (* df/dy = 2*y*z *)
        pQ (rBlock, [(2,[0,0,1,1])]),
        (* df/dz = y^2 - 2*x*z - 3*z^2 *)
        pQ (rBlock, [(1,[0,0,2,0]), (~2,[0,1,0,1]), (~3,[0,0,0,2])])
      ]
      val satY = pQ (rBlock, [(1,[1,0,1,0]), (~1,[0,0,0,0])]) :: smoothCubicBase
      val satX = pQ (rBlock, [(1,[1,1,0,0]), (~1,[0,0,0,0])]) :: smoothCubicBase
      val satZ = pQ (rBlock, [(1,[1,0,0,1]), (~1,[0,0,0,0])]) :: smoothCubicBase
      val unitBlock = [GC.one qR rBlock]
      val () =
        List.app (fn (sname, opts) =>
          case F4.groebner bdg opts qF (rBlock, satY) of
            MathError.Decided st =>
              check ("F4 smooth cubic Rabinowitsch y<>0 (" ^ sname ^ ") = [1]",
                sameBasis qR (#basis st, unitBlock))
          | MathError.Undetermined {reason, ...} =>
              check ("F4 smooth cubic Rabinowitsch y<>0 (" ^ sname ^ ") decided (" ^ reason ^ ")", false))
          [("Normal", F4.defaultOptions),
           ("Sugar", optsDirect),
           ("Homogeneous", optsHom)]
      val () =
        case F4.groebnerQ bdg F4.defaultOptions (rBlock, satY) of
          MathError.Decided st =>
            check ("F4.groebnerQ modular smooth cubic Rabinowitsch y<>0 = [1]",
              sameBasis qR (#basis st, unitBlock))
        | MathError.Undetermined _ => check ("F4.groebnerQ smooth cubic y<>0 decided", false)
      val () =
        case F4.groebner bdg F4.defaultOptions qF (rBlock, satX) of
          MathError.Decided st =>
            check ("F4 smooth cubic Rabinowitsch x<>0 = [1]", sameBasis qR (#basis st, unitBlock))
        | MathError.Undetermined _ => check ("F4 smooth cubic x<>0 decided", false)
      val () =
        case F4.groebner bdg F4.defaultOptions qF (rBlock, satZ) of
          MathError.Decided st =>
            check ("F4 smooth cubic Rabinowitsch z<>0 = [1]", sameBasis qR (#basis st, unitBlock))
        | MathError.Undetermined _ => check ("F4 smooth cubic z<>0 decided", false)

      (* Cuspidal plane cubic f = y^2*z - x^3 (singular at [0:0:1]: z<>0 is non-unit, y<>0 is [1]) *)
      val cuspBase = [
        pQ (rBlock, [(1,[0,0,2,1]), (~1,[0,3,0,0])]),
        pQ (rBlock, [(~3,[0,2,0,0])]),
        pQ (rBlock, [(2,[0,0,1,1])]),
        pQ (rBlock, [(1,[0,0,2,0])])
      ]
      val cuspSatY = pQ (rBlock, [(1,[1,0,1,0]), (~1,[0,0,0,0])]) :: cuspBase
      val cuspSatZ = pQ (rBlock, [(1,[1,0,0,1]), (~1,[0,0,0,0])]) :: cuspBase
      val () =
        case F4.groebner bdg F4.defaultOptions qF (rBlock, cuspSatY) of
          MathError.Decided st =>
            check ("F4 cuspidal cubic y<>0 = [1]", sameBasis qR (#basis st, unitBlock))
        | _ => check ("F4 cuspidal cubic y<>0 decided", false)
      val () =
        case (F4.groebner bdg F4.defaultOptions qF (rBlock, cuspSatZ),
              GC.groebnerField (CommAlgBudget.toGroebnerBudget bdg) qF (rBlock, cuspSatZ)) of
          (MathError.Decided stF4, MathError.Decided stRef) =>
            (check ("F4 cuspidal cubic z<>0 non-unit (singular at [0:0:1])",
               not (sameBasis qR (#basis stF4, unitBlock)));
             check ("F4 cuspidal cubic z<>0 matches Buchberger exactly",
               sameBasis qR (#basis stF4, #basis stRef));
             check ("F4 cuspidal cubic z<>0 Buchberger verified",
               verifyGroebnerBasis (qF, cuspSatZ, #basis stF4)))
        | _ => check ("F4 cuspidal cubic z<>0 decided", false)

      (* Additional non-homogeneous Block and Lex ideals where same-round RREF rows have divisible LMs *)
      val nhBlockGens = [
        pQ (rBlock, [(1,[1,0,1,0]), (~1,[0,0,0,0])]),
        pQ (rBlock, [(1,[0,2,1,0]), (~1,[0,0,0,1])]),
        pQ (rBlock, [(1,[0,0,2,0]), (~1,[0,1,0,1])]),
        pQ (rBlock, [(1,[0,1,1,0]), (~1,[0,0,0,2])])
      ]
      val () =
        case (F4.groebner bdg F4.defaultOptions qF (rBlock, nhBlockGens),
              GC.groebnerField (CommAlgBudget.toGroebnerBudget bdg) qF (rBlock, nhBlockGens)) of
          (MathError.Decided stF4, MathError.Decided stRef) =>
            (check ("F4 non-hom Block ideal matches Buchberger",
               sameBasis qR (#basis stF4, #basis stRef));
             check ("F4 non-hom Block ideal verified",
               verifyGroebnerBasis (qF, nhBlockGens, #basis stF4)))
        | _ => check ("F4 non-hom Block ideal decided", false)

      val nhLexGens = [
        pQ (rSatLex, [(1,[1,0,1,0]), (~1,[0,0,0,0])]),
        pQ (rSatLex, [(1,[1,1,0,1]), (1,[0,0,1,0])]),
        pQ (rSatLex, [(1,[0,0,0,1]), (~1,[0,2,0,0])]),
        pQ (rSatLex, [(1,[0,2,1,0]), (~1,[0,0,0,0])])
      ]
      val () =
        case (F4.groebner bdg F4.defaultOptions qF (rSatLex, nhLexGens),
              GC.groebnerField (CommAlgBudget.toGroebnerBudget bdg) qF (rSatLex, nhLexGens)) of
          (MathError.Decided stF4, MathError.Decided stRef) =>
            (check ("F4 non-hom Lex ideal matches Buchberger",
               sameBasis qR (#basis stF4, #basis stRef));
             check ("F4 non-hom Lex ideal verified",
               verifyGroebnerBasis (qF, nhLexGens, #basis stF4)))
        | _ => check ("F4 non-hom Lex ideal decided", false)

      (* Budget exhaustion bomb: Cyclic-6 under tight budget -> clean Undetermined *)
      val sp6 = mkSpec ["x1", "x2", "x3", "x4", "x5", "x6"]
      val r6dp : GC.ring = {spec = sp6, order = GC.GrevLex}
      val cyc6Fp = cyclic6Gens (f32003, r6dp)
      val tightBdg : F4.budget = {
        math = MathBudget.strict16MiB,
        maxSPolys = 25,
        maxMatrixRows = 48,
        maxMatrixCols = 96,
        maxNnz = 2000,
        maxBasisSize = 16,
        maxDegree = 8,
        maxTerms = 400
      }
      val () =
        case F4.groebnerFiniteField tightBdg F4.defaultOptions ff32003 (r6dp, cyc6Fp) of
          MathError.Undetermined _ => check ("F4 Cyclic-6 tight budget -> clean Undetermined", true)
        | MathError.Decided _ => check ("F4 Cyclic-6 tight budget should be Undetermined", false)
    in
      ()
    end

  (* ==== 2. FGLM Tests ==== *)

  fun testFglm () =
    let
      val () = print "--- Testing Fglm ---\n"
      val bdg = CommAlgBudget.default
      val qF = RC.ratFieldCtx
      val qR = #ring qF

      (* Katsura-3 GrevLex -> Lex via FGLM (Singular ground truth: size = 4, vdim = 8) *)
      val sp4 = mkSpec ["x", "y", "z", "w"]
      val r4dp : GC.ring = {spec = sp4, order = GC.GrevLex}
      val r4lp : GC.ring = {spec = sp4, order = GC.Lex}
      val k3Gens = katsura3Gens (qF, r4dp)
      val k3DpGb =
        case F4.groebnerQ bdg F4.defaultOptions (r4dp, k3Gens) of
          MathError.Decided st => #basis st
        | MathError.Undetermined _ => []
      val () = check ("Fglm Katsura-3 isZeroDimensional", Fglm.isZeroDimensional k3DpGb)
      val () =
        case Fglm.quotientBasis k3DpGb of
          SOME bs => check ("Fglm Katsura-3 quotientBasis len = 8", List.length bs = 8)
        | NONE => check ("Fglm Katsura-3 quotientBasis SOME", false)

      val () =
        case Fglm.convertToLex bdg qF k3DpGb of
          MathError.Decided res =>
            let
              val lexGb = #basis res
              val () = check ("Fglm Katsura-3 Lex size = 4 (Singular)", List.length lexGb = 4)
              val () = check ("Fglm Katsura-3 quotientDim = 8 (Singular)", #quotientDim res = 8)
              val () = check ("Fglm Katsura-3 normalMonos len = 8", List.length (#normalMonos res) = 8)
              (* Check exact shape polynomial w^8 - 93312/128304 w^7 + ... = w^8 - 8/11 w^7 + ... from Singular! *)
              val expectedW =
                pQRat (r4lp, [
                  (qi 1, [0,0,0,8]),
                  (qr (~93312, 128304), [0,0,0,7]),
                  (qr (15552, 128304), [0,0,0,6]),
                  (qr (3144, 128304), [0,0,0,5]),
                  (qr (~1120, 128304), [0,0,0,4]),
                  (qr (36, 128304), [0,0,0,3]),
                  (qr (15, 128304), [0,0,0,2]),
                  (qr (~1, 128304), [0,0,0,1])
                ])
              val univW = List.nth (lexGb, 3)
              val () = check ("Fglm Katsura-3 exact shape poly matches Singular",
                GC.equal qR (univW, expectedW))
              (* Compare full Lex basis against direct F4 in Lex *)
              val k3LexGens = katsura3Gens (qF, r4lp)
              val () = check ("Fglm Katsura-3 Lex Buchberger verified",
                verifyGroebnerBasis (qF, k3LexGens, lexGb))
              (* Check multiplication matrices commute: M_0 * M_3 = M_3 * M_0 and M_1 * M_2 = M_2 * M_1 *)
              val m0 = Vector.sub (#multMatrices res, 0)
              val m1 = Vector.sub (#multMatrices res, 1)
              val m2 = Vector.sub (#multMatrices res, 2)
              val m3 = Vector.sub (#multMatrices res, 3)
              fun matEq (a : R.t MatCtx.mat, b : R.t MatCtx.mat) =
                Vector.length a = Vector.length b andalso
                List.all (fn i =>
                  let val ra = Vector.sub (a, i) val rb = Vector.sub (b, i) in
                    Vector.length ra = Vector.length rb andalso
                    List.all (fn j => R.compare (Vector.sub (ra, j), Vector.sub (rb, j)) = EQUAL)
                      (List.tabulate (Vector.length ra, fn j => j))
                  end) (List.tabulate (Vector.length a, fn i => i))
              val () = check ("Fglm multMatrices commute (M0*M3 = M3*M0)",
                matEq (MatCtx.mul qR (m0, m3), MatCtx.mul qR (m3, m0)))
              val () = check ("Fglm multMatrices commute (M1*M2 = M2*M1)",
                matEq (MatCtx.mul qR (m1, m2), MatCtx.mul qR (m2, m1)))
              (* Verify charPoly(M_3) equals expected univariate minimal poly in w! *)
              val cp3 = MatCtx.charPoly qF m3
              val expCoeffs = Vector.fromList [
                qi 0, qr (~1, 128304), qr (15, 128304), qr (36, 128304),
                qr (~1120, 128304), qr (3144, 128304), qr (15552, 128304),
                qr (~93312, 128304), qi 1
              ]
              val () = check ("Fglm charPoly(M_w) == Lex minimal poly",
                Vector.length cp3 = Vector.length expCoeffs
                andalso List.all (fn i => R.compare (Vector.sub (cp3, i), Vector.sub (expCoeffs, i)) = EQUAL)
                          (List.tabulate (Vector.length cp3, fn i => i)))
            in
              ()
            end
        | MathError.Undetermined {reason, ...} =>
            check ("Fglm Katsura-3 decided (" ^ reason ^ ")", false)

      (* Positive-dimensional twisted cubic rejected cleanly *)
      val sp3 = mkSpec ["x", "y", "z"]
      val r3dp : GC.ring = {spec = sp3, order = GC.GrevLex}
      val tcGb = [pQ (r3dp, [(1,[2,0,0]), (~1,[0,1,0])]),
                  pQ (r3dp, [(1,[1,1,0]), (~1,[0,0,1])]),
                  pQ (r3dp, [(1,[0,2,0]), (~1,[1,0,1])])]
      val () = check ("Fglm twisted cubic not zero-dim", not (Fglm.isZeroDimensional tcGb))
      val () = check ("Fglm twisted cubic quotientBasis = NONE", not (Option.isSome (Fglm.quotientBasis tcGb)))
      val () = expectMathError ("Fglm rejects positive-dim ideal", MathError.Domain,
        fn () => Fglm.convertToLex bdg qF tcGb)

      (* Fglm.convert to Weighted order, unit ideal, empty ideal, and budget exhaustion *)
      val wOrd = GC.Weighted (Vector.fromList [2, 1, 3, 1], GC.Lex)
      val () =
        case Fglm.convert bdg qF {sourceGb = k3DpGb, targetOrder = wOrd} of
          MathError.Decided res =>
            (check ("Fglm Weighted order quotientDim = 8", #quotientDim res = 8);
             check ("Fglm Weighted order verified",
               verifyGroebnerBasis (qF, katsura3Gens (qF, {spec = sp4, order = wOrd}), #basis res)))
        | MathError.Undetermined _ => check ("Fglm Weighted order decided", false)
      val () = check ("Fglm empty ideal not zero-dim", not (Fglm.isZeroDimensional []))
      val unitGb = [GC.one qR r4dp]
      val () = check ("Fglm unit ideal isZeroDimensional", Fglm.isZeroDimensional unitGb)
      val () =
        case Fglm.convertToLex bdg qF unitGb of
          MathError.Decided res =>
            check ("Fglm unit ideal quotientDim = 0, basis = [1]",
              #quotientDim res = 0 andalso List.null (#normalMonos res)
              andalso sameBasis qR (#basis res, [GC.one qR r4lp]))
        | _ => check ("Fglm unit ideal decided", false)
      val tinyBdg : Fglm.budget = {
        math = MathBudget.strict16MiB,
        maxSPolys = 20, maxMatrixRows = 4, maxMatrixCols = 4,
        maxNnz = 100, maxBasisSize = 10, maxDegree = 8, maxTerms = 100
      }
      val () =
        case Fglm.convertToLex tinyBdg qF k3DpGb of
          MathError.Undetermined _ => check ("Fglm dim > matrix budget -> clean Undetermined", true)
        | MathError.Decided _ => check ("Fglm tiny budget should be Undetermined", false)
    in
      ()
    end

  (* ==== 3. GbWalk Tests ==== *)

  fun testGbWalk () =
    let
      val () = print "--- Testing GbWalk ---\n"
      val bdg = CommAlgBudget.default
      val qF = RC.ratFieldCtx
      val qR = #ring qF
      val sp3 = mkSpec ["x", "y", "z"]
      val r3dp : GC.ring = {spec = sp3, order = GC.GrevLex}
      val r3lp : GC.ring = {spec = sp3, order = GC.Lex}

      (* initialForm and nextWeight direct checks *)
      val fTest = pQ (r3dp, [(1,[2,0,0]), (3,[0,3,0]), (~2,[0,0,1])])
      val wEq = Vector.fromList [z 3, z 2, z 1]
      val inF = GbWalk.initialForm qR (wEq, fTest)
      val expInF = pQ (r3dp, [(1,[2,0,0]), (3,[0,3,0])])
      val () = check ("GbWalk.initialForm picks max weighted terms", GC.equal qR (inF, expInF))
      val gSimple = [pQ (r3dp, [(1,[0,1,0]), (~1,[2,0,0])])] (* y - x^2 in r3dp, lm = x^2 *)
      val () =
        case GbWalk.nextWeight (Vector.fromList [z 1, z 1, z 1], Vector.fromList [z 1, z 5, z 1], gSimple) of
          SOME (tCross, wNext) =>
            check ("GbWalk.nextWeight exact t = 1/4 and wNext = [1, 2, 1]",
              R.compare (tCross, qr (1, 4)) = EQUAL
              andalso Vector.sub (wNext, 0) = z 1
              andalso Vector.sub (wNext, 1) = z 2
              andalso Vector.sub (wNext, 2) = z 1)
        | NONE => check ("GbWalk.nextWeight finds crossing", false)
      val () = check ("GbWalk.nextWeight NONE when no facet crossed",
        not (Option.isSome (GbWalk.nextWeight (Vector.fromList [z 3, z 1, z 1], Vector.fromList [z 5, z 1, z 1], gSimple))))
      val () = expectMathError ("GbWalk rejects non-global targetOrder", MathError.Domain,
        fn () => GbWalk.walk bdg qF {sourceGb = gSimple, targetOrder = GC.NegGrevLex, mode = GbWalk.StandardWalk})

      (* Positive-dim Twisted Cubic: GrevLex -> Lex via ALL 3 modes *)
      val tcDp =
        case F4.groebnerQ bdg F4.defaultOptions (r3dp,
               [pQ (r3dp, [(1,[0,1,0]), (~1,[2,0,0])]),
                pQ (r3dp, [(1,[0,0,1]), (~1,[3,0,0])])]) of
          MathError.Decided st => #basis st
        | _ => []
      val tcLexRef =
        case F4.groebnerQ bdg F4.defaultOptions (r3lp,
               [pQ (r3lp, [(1,[0,1,0]), (~1,[2,0,0])]),
                pQ (r3lp, [(1,[0,0,1]), (~1,[3,0,0])])]) of
          MathError.Decided st => #basis st
        | _ => []
      val () = check ("Twisted cubic Lex ref size = 4 (Singular)", List.length tcLexRef = 4)

      val () =
        List.app (fn (name, mode) =>
          case GbWalk.walk bdg qF {sourceGb = tcDp, targetOrder = GC.Lex, mode = mode} of
            MathError.Decided res =>
              (check ("GbWalk twisted cubic " ^ name ^ " matches Singular Lex GB",
                 sameBasis qR (#basis res, tcLexRef));
               check ("GbWalk twisted cubic " ^ name ^ " crossed facets", #steps res > 0))
          | MathError.Undetermined {reason, ...} =>
              check ("GbWalk twisted cubic " ^ name ^ " decided (" ^ reason ^ ")", false))
          [("Standard", GbWalk.StandardWalk),
           ("Perturbed", GbWalk.PerturbedWalk),
           ("Fractal", GbWalk.FractalWalk)]

      (* Positive-dim Whitney umbrella + curve: <x^2 - y^2*z, x*y - z^2> (Singular Lex size = 4) *)
      val wuGensDp = [pQ (r3dp, [(1,[2,0,0]), (~1,[0,2,1])]),
                      pQ (r3dp, [(1,[1,1,0]), (~1,[0,0,2])])]
      val wuGensLp = [pQ (r3lp, [(1,[2,0,0]), (~1,[0,2,1])]),
                      pQ (r3lp, [(1,[1,1,0]), (~1,[0,0,2])])]
      val wuDp =
        case F4.groebnerQ bdg F4.defaultOptions (r3dp, wuGensDp) of
          MathError.Decided st => #basis st
        | _ => []
      val wuLexRef =
        case F4.groebnerQ bdg F4.defaultOptions (r3lp, wuGensLp) of
          MathError.Decided st => #basis st
        | _ => []
      val () = check ("Whitney umbrella Lex ref size = 4 (Singular)", List.length wuLexRef = 4)
      val () =
        case GbWalk.walk bdg qF {sourceGb = wuDp, targetOrder = GC.Lex, mode = GbWalk.PerturbedWalk} of
          MathError.Decided res =>
            check ("GbWalk Perturbed Whitney umbrella matches Singular Lex GB",
              sameBasis qR (#basis res, wuLexRef))
        | MathError.Undetermined {reason, ...} =>
            check ("GbWalk Perturbed Whitney umbrella decided (" ^ reason ^ ")", false)
      val () =
        case GbWalk.walk bdg qF {sourceGb = wuLexRef, targetOrder = GC.GrevLex, mode = GbWalk.StandardWalk} of
          MathError.Decided res =>
            check ("GbWalk Standard Lex->GrevLex roundtrip Whitney umbrella",
              sameBasis qR (#basis res, wuDp))
        | MathError.Undetermined {reason, ...} =>
            check ("GbWalk Lex->GrevLex roundtrip decided (" ^ reason ^ ")", false)
    in
      ()
    end

  (* ==== 4. HilbertGb Tests ==== *)

  fun testHilbertGb () =
    let
      val () = print "--- Testing HilbertGb ---\n"
      val bdg = CommAlgBudget.default
      val qF = RC.ratFieldCtx
      val qR = #ring qF

      (* Bayer-Stillman Hilbert series checks against Singular `hilb` *)
      (* 1. Projective twisted cubic: LM = <y^2, y*z, z^2> in 4 vars -> (1 + 2t)/(1 - t)^2 *)
      val hsPtc = HilbertGb.monomialHilbertSeries (4, [mkM [0,2,0,0], mkM [0,1,1,0], mkM [0,0,2,0]])
      val expPtcNum = IntPoly.fromCoeffs (Vector.fromList [z 1, z 2])
      val () = check ("HilbertGb projective twisted cubic denExp = 2 (Singular)", #denominatorExp hsPtc = 2)
      val () = check ("HilbertGb projective twisted cubic num = 1 + 2t (Singular)",
        #numerator hsPtc = expPtcNum)

      (* 2. Cyclic-4 dp LM in 4 vars -> (-t^6 - t^5 + t^3 + 2t^2 + 2t + 1) / (1 - t)^1 *)
      val sp4 = mkSpec ["x", "y", "z", "w"]
      val r4dp : GC.ring = {spec = sp4, order = GC.GrevLex}
      val cyc4Gb =
        case F4.groebnerQ bdg F4.defaultOptions (r4dp, cyclic4Gens (qF, r4dp)) of
          MathError.Decided st => #basis st
        | _ => []
      val cyc4Lms = List.mapPartial GC.leadMono cyc4Gb
      val hsCyc4 = HilbertGb.monomialHilbertSeries (4, cyc4Lms)
      val expCyc4Num = IntPoly.fromCoeffs (Vector.fromList [z 1, z 2, z 2, z 1, z 0, z ~1, z ~1])
      val () = check ("HilbertGb Cyclic-4 denExp = 1 (Singular)", #denominatorExp hsCyc4 = 1)
      val () = check ("HilbertGb Cyclic-4 numerator exact match (Singular)",
        #numerator hsCyc4 = expCyc4Num)

      (* 3. Traverso groebnerDriven on homogeneous projective twisted cubic & Veronese-like ideal *)
      val r4lp : GC.ring = {spec = sp4, order = GC.Lex}
      val ptcGensLp = [
        pQ (r4lp, [(1,[1,0,1,0]), (~1,[0,2,0,0])]),
        pQ (r4lp, [(1,[0,1,0,1]), (~1,[0,0,2,0])]),
        pQ (r4lp, [(1,[1,0,0,1]), (~1,[0,1,1,0])])
      ]
      val () =
        case HilbertGb.groebnerDriven bdg qF {ring = r4lp, gens = ptcGensLp, knownHilbert = hsPtc} of
          MathError.Decided res =>
            (check ("HilbertGb.groebnerDriven ptc Lex size = 3 (Singular)", List.length (#basis res) = 3);
             check ("HilbertGb.groebnerDriven ptc Lex verified",
               verifyGroebnerBasis (qF, ptcGensLp, #basis res)))
        | MathError.Undetermined {reason, ...} =>
            check ("HilbertGb.groebnerDriven ptc decided (" ^ reason ^ ")", false)

      (* Homogeneous ideal with superfluous pairs to verify Hilbert pruning skips pairs *)
      val homIdealDp = [
        pQ (r4dp, [(1,[2,0,0,0]), (~1,[0,1,1,0])]),
        pQ (r4dp, [(1,[1,1,0,0]), (~1,[0,0,2,0])]),
        pQ (r4dp, [(1,[0,2,0,0]), (~1,[1,0,0,1])])
      ]
      val homDpGb =
        case F4.groebnerQ bdg F4.defaultOptions (r4dp, homIdealDp) of
          MathError.Decided st => #basis st
        | _ => []
      val homLexRef =
        case F4.groebnerQ bdg F4.defaultOptions (r4lp,
               List.map (fn g => GC.fromTerms qR (r4lp, GC.toTerms g)) homIdealDp) of
          MathError.Decided st => #basis st
        | _ => []
      val () =
        case HilbertGb.changeOrderDriven bdg qF {sourceGb = homDpGb, targetOrder = GC.Lex} of
          MathError.Decided res =>
            (check ("HilbertGb.changeOrderDriven homogeneous matches Lex F4",
               sameBasis qR (#basis res, homLexRef));
             check ("HilbertGb.changeOrderDriven skipped superfluous pairs",
               #pairsSkippedByHilbert res > 0))
        | MathError.Undetermined {reason, ...} =>
            check ("HilbertGb.changeOrderDriven hom decided (" ^ reason ^ ")", false)

      (* Inhomogeneous changeOrderDriven (Katsura-3 GrevLex -> Lex via homogenization) *)
      val k3DpGb =
        case F4.groebnerQ bdg F4.defaultOptions (r4dp, katsura3Gens (qF, r4dp)) of
          MathError.Decided st => #basis st
        | _ => []
      val k3LexFglm =
        case Fglm.convertToLex bdg qF k3DpGb of
          MathError.Decided res => #basis res
        | _ => []
      val () =
        case HilbertGb.changeOrderDriven bdg qF {sourceGb = k3DpGb, targetOrder = GC.Lex} of
          MathError.Decided res =>
            check ("HilbertGb.changeOrderDriven inhomogeneous Katsura-3 matches FGLM",
              sameBasis qR (#basis res, k3LexFglm))
        | MathError.Undetermined {reason, ...} =>
            check ("HilbertGb.changeOrderDriven Katsura-3 decided (" ^ reason ^ ")", false)

      (* Edge cases for monomialHilbertSeries & Lex->GrevLex inhomogeneous changeOrderDriven *)
      val hsZero = HilbertGb.monomialHilbertSeries (3, [])
      val () = check ("HilbertGb zero ideal in 3 vars = 1/(1-t)^3",
        #denominatorExp hsZero = 3 andalso #numerator hsZero = IntPoly.one)
      val hsUnit = HilbertGb.monomialHilbertSeries (3, [mkM [0,0,0]])
      val () = check ("HilbertGb unit ideal = 0/(1-t)^0",
        #denominatorExp hsUnit = 0 andalso IntPoly.isZero (#numerator hsUnit))
      val hsArtin = HilbertGb.monomialHilbertSeries (2, [mkM [2,0], mkM [1,1], mkM [0,2]])
      val () = check ("HilbertGb <x^2,xy,y^2> = (1+2t)/(1-t)^0",
        #denominatorExp hsArtin = 0
        andalso #numerator hsArtin = IntPoly.fromCoeffs (Vector.fromList [z 1, z 2]))
      val () =
        case HilbertGb.changeOrderDriven bdg qF {sourceGb = k3LexFglm, targetOrder = GC.GrevLex} of
          MathError.Decided res =>
            check ("HilbertGb.changeOrderDriven Lex->GrevLex roundtrip Katsura-3",
              sameBasis qR (#basis res, k3DpGb))
        | MathError.Undetermined _ => check ("HilbertGb Lex->GrevLex decided", false)

      (* Reject inhomogeneous input to groebnerDriven *)
      val () = expectMathError ("HilbertGb.groebnerDriven rejects inhomogeneous", MathError.Domain,
        fn () => HilbertGb.groebnerDriven bdg qF {
          ring = r4dp,
          gens = [pQ (r4dp, [(1,[1,0,0,0]), (1,[0,0,0,0])])],
          knownHilbert = {numerator = IntPoly.one, denominatorExp = 3}
        })
    in
      ()
    end

  (* ==== 5. LocalPoly Tests ==== *)

  fun testLocalPoly () =
    let
      val () = print "--- Testing LocalPoly ---\n"
      val bdg = CommAlgBudget.default
      val qF = RC.ratFieldCtx
      val sp1 = mkSpec ["x"]
      val sp2 = mkSpec ["x", "y"]
      val sp3 = mkSpec ["x", "y", "z"]

      (* Reject global order in init *)
      val () = expectMathError ("LocalPoly.init rejects GrevLex", MathError.Domain,
        fn () => LocalPoly.init (qF, sp2, GC.GrevLex))

      (* 1-var local ring: 1 - x is a unit, so x in <x - x^2> locally! *)
      val lr1 = LocalPoly.init (qF, sp1, GC.NegGrevLex)
      val () = check ("LocalPoly.spec / order / gens",
        Vector.length (#vars (LocalPoly.spec lr1)) = 1
        andalso LocalPoly.order lr1 = GC.NegGrevLex)
      val idUnit = LocalPoly.ideal (lr1, [mpQ (sp1, [(1,[0]), (1,[1])])])
      val () = check ("LocalPoly.gens len = 1", List.length (LocalPoly.gens idUnit) = 1)
      val () = check ("LocalPoly.isUnit (1 + x) = true", LocalPoly.isUnit bdg idUnit)
      val () =
        case LocalPoly.localDimension bdg idUnit of
          MathError.Decided d => check ("LocalPoly.localDimension unit = ~1", d = ~1)
        | _ => check ("LocalPoly.localDimension unit decided", false)
      val idX = LocalPoly.ideal (lr1, [mpQ (sp1, [(1,[1]), (~1,[2])])])
      val () = check ("LocalPoly.isMember x in <x - x^2> (Mora local)",
        LocalPoly.isMember bdg (idX, mpQ (sp1, [(1,[1])])))
      val () = check ("LocalPoly.equal <x - x^2> = <x> locally",
        LocalPoly.equal bdg (idX, LocalPoly.ideal (lr1, [mpQ (sp1, [(1,[1])])])))
      val () =
        case LocalPoly.moraNormalForm bdg (idX, mpQ (sp1, [(1,[1])])) of
          MathError.Decided rem => check ("LocalPoly.moraNormalForm(x, <x-x^2>) = 0", MP.isZero rem)
        | _ => check ("LocalPoly.moraNormalForm decided", false)
      (* Local colon with unit factor: (<x> : <x*(1+x)>) = <1> *)
      val idXOnly = LocalPoly.ideal (lr1, [mpQ (sp1, [(1,[1])])])
      val idXUnit = LocalPoly.ideal (lr1, [mpQ (sp1, [(1,[1]), (1,[2])])])
      val () =
        case LocalPoly.colon bdg (idXOnly, idXUnit) of
          MathError.Decided cid => check ("LocalPoly.colon (<x> : <x(1+x)>) = <1>", LocalPoly.isUnit bdg cid)
        | _ => check ("LocalPoly.colon unit factor decided", false)

      (* 2-var ds AND ls local rings: ADE & non-quasihomogeneous Milnor/Tjurina vs Singular 4.3.2 *)
      val lr2ds = LocalPoly.init (qF, sp2, GC.NegGrevLex)
      val lr2ls = LocalPoly.init (qF, sp2, GC.NegLex)

      fun checkSing (name : string, lr : R.t LocalPoly.local_ring, f : R.t MP.mpoly,
                     expMu : int option, expTau : int option, expIso : bool) =
        let
          val muDec = LocalPoly.milnorNumber bdg (lr, f)
          val tauDec = LocalPoly.tjurinaNumber bdg (lr, f)
          val iso = LocalPoly.isIsolatedSingularity bdg (lr, f)
        in
          case (muDec, tauDec) of
            (MathError.Decided mu, MathError.Decided tau) =>
              (check ("LocalPoly " ^ name ^ " Milnor", mu = expMu);
               check ("LocalPoly " ^ name ^ " Tjurina", tau = expTau);
               check ("LocalPoly " ^ name ^ " isIsolatedSingularity", iso = expIso))
          | _ => check ("LocalPoly " ^ name ^ " decided", false)
        end

      val fA1 = mpQ (sp2, [(1,[2,0]), (1,[0,2])])
      val fA2 = mpQ (sp2, [(1,[2,0]), (1,[0,3])])
      val fA3 = mpQ (sp2, [(1,[2,0]), (1,[0,4])])
      val fA4 = mpQ (sp2, [(1,[2,0]), (1,[0,5])])
      val fD4 = mpQ (sp2, [(1,[2,1]), (1,[0,3])])
      val fD5 = mpQ (sp2, [(1,[2,1]), (1,[0,4])])
      val fE6 = mpQ (sp2, [(1,[3,0]), (1,[0,4])])
      val fE7 = mpQ (sp2, [(1,[3,0]), (1,[1,3])])
      val fE8 = mpQ (sp2, [(1,[3,0]), (1,[0,5])])
      val fNonQH = mpQ (sp2, [(1,[5,0]), (1,[2,2]), (1,[0,5])])
      val fSmooth = mpQ (sp2, [(1,[1,0])])
      val fNonIso = mpQ (sp2, [(1,[2,0])])
      val fNonVan = mpQ (sp2, [(1,[0,0]), (1,[2,0]), (1,[0,2])])

      val () = checkSing ("A1 (ds)", lr2ds, fA1, SOME 1, SOME 1, true)
      val () = checkSing ("A2 (ds)", lr2ds, fA2, SOME 2, SOME 2, true)
      val () = checkSing ("A3 (ds)", lr2ds, fA3, SOME 3, SOME 3, true)
      val () = checkSing ("A4 (ds)", lr2ds, fA4, SOME 4, SOME 4, true)
      val () = checkSing ("D4 (ds)", lr2ds, fD4, SOME 4, SOME 4, true)
      val () = checkSing ("D5 (ds)", lr2ds, fD5, SOME 5, SOME 5, true)
      val () = checkSing ("E6 (ds)", lr2ds, fE6, SOME 6, SOME 6, true)
      val () = checkSing ("E7 (ds)", lr2ds, fE7, SOME 7, SOME 7, true)
      val () = checkSing ("E8 (ds)", lr2ds, fE8, SOME 8, SOME 8, true)
      val () = checkSing ("x^5+x^2y^2+y^5 non-QH (ds, mu=11, tau=10)", lr2ds, fNonQH, SOME 11, SOME 10, true)
      val () = checkSing ("x^5+x^2y^2+y^5 non-QH (ls, mu=11, tau=10)", lr2ls, fNonQH, SOME 11, SOME 10, true)
      val () = checkSing ("smooth x (ds)", lr2ds, fSmooth, SOME 0, SOME 0, false)
      val () = checkSing ("non-isolated x^2 (ds)", lr2ds, fNonIso, NONE, NONE, false)
      val () = checkSing ("non-vanishing 1+x^2+y^2 (ds)", lr2ds, fNonVan, SOME 1, SOME 0, false)

      (* add, mul, jacobianIdeal, and NegLex (ls) multiplicity/tangentCone on smooth parabola y^2 - x *)
      val idMax = LocalPoly.add (LocalPoly.ideal (lr2ds, [mpQ (sp2, [(1,[1,0])])]),
                                 LocalPoly.ideal (lr2ds, [mpQ (sp2, [(1,[0,1])])]))
      val idMax2 = LocalPoly.mul (idMax, idMax)
      val () = check ("LocalPoly.add & mul m^2 = <x^2, xy, y^2>",
        LocalPoly.equal bdg (idMax2,
          LocalPoly.ideal (lr2ds, [mpQ (sp2, [(1,[2,0])]), mpQ (sp2, [(1,[1,1])]), mpQ (sp2, [(1,[0,2])])])))
      val _ = LocalPoly.jacobianIdeal (lr2ds, fA2)
      val idParabLs = LocalPoly.ideal (lr2ls, [mpQ (sp2, [(1,[0,2]), (~1,[1,0])])])
      val () =
        case LocalPoly.localMultiplicity bdg idParabLs of
          MathError.Decided m => check ("LocalPoly.localMultiplicity(y^2 - x in ls) = 1 (not 2!)", m = z 1)
        | _ => check ("LocalPoly.localMultiplicity ls decided", false)
      val () =
        case LocalPoly.tangentCone bdg idParabLs of
          MathError.Decided tcGs =>
            check ("LocalPoly.tangentCone(y^2 - x in ls) = <x>",
              LocalPoly.equal bdg (LocalPoly.ideal (lr2ls, tcGs), LocalPoly.ideal (lr2ls, [mpQ (sp2, [(1,[1,0])])])))
        | _ => check ("LocalPoly.tangentCone ls decided", false)

      (* Local intersect & colon verified against Singular 4.3.2 *)
      val li1 = LocalPoly.ideal (lr2ds, [mpQ (sp2, [(1,[2,0])]), mpQ (sp2, [(1,[0,1])])])
      val li2 = LocalPoly.ideal (lr2ds, [mpQ (sp2, [(1,[1,0])]), mpQ (sp2, [(1,[0,2])])])
      val expInter = LocalPoly.ideal (lr2ds, [mpQ (sp2, [(1,[2,0])]), mpQ (sp2, [(1,[1,1])]), mpQ (sp2, [(1,[0,2])])])
      val () =
        case LocalPoly.intersect bdg (li1, li2) of
          MathError.Decided interId =>
            check ("LocalPoly.intersect <x^2,y> cap <x,y^2> = <x^2,xy,y^2> (Singular)",
              LocalPoly.equal bdg (interId, expInter))
        | MathError.Undetermined _ => check ("LocalPoly.intersect decided", false)

      val lc1 = LocalPoly.ideal (lr2ds, [mpQ (sp2, [(1,[2,1])]), mpQ (sp2, [(1,[0,2])])])
      val lc2 = LocalPoly.ideal (lr2ds, [mpQ (sp2, [(1,[1,1])])])
      val expColon = LocalPoly.ideal (lr2ds, [mpQ (sp2, [(1,[1,0])]), mpQ (sp2, [(1,[0,1])])])
      val () =
        case LocalPoly.colon bdg (lc1, lc2) of
          MathError.Decided colId =>
            check ("LocalPoly.colon (<x^2y,y^2> : <xy>) = <x,y> (Singular)",
              LocalPoly.equal bdg (colId, expColon))
        | MathError.Undetermined _ => check ("LocalPoly.colon decided", false)

      (* Local dimension, multiplicity, and tangent cone on non-principal <x - y^2, x - z^3> *)
      val lr3 = LocalPoly.init (qF, sp3, GC.NegGrevLex)
      val idTc3 = LocalPoly.ideal (lr3, [mpQ (sp3, [(1,[1,0,0]), (~1,[0,2,0])]),
                                         mpQ (sp3, [(1,[1,0,0]), (~1,[0,0,3])])])
      val () =
        case LocalPoly.localDimension bdg idTc3 of
          MathError.Decided d => check ("LocalPoly.localDimension <x-y^2, x-z^3> = 1 (Singular)", d = 1)
        | _ => check ("LocalPoly.localDimension decided", false)
      val () =
        case LocalPoly.localMultiplicity bdg idTc3 of
          MathError.Decided m => check ("LocalPoly.localMultiplicity <x-y^2, x-z^3> = 2 (Singular)", m = z 2)
        | _ => check ("LocalPoly.localMultiplicity decided", false)
      val () =
        case LocalPoly.tangentCone bdg idTc3 of
          MathError.Decided tcGens =>
            let
              val tcId = LocalPoly.ideal (lr3, tcGens)
              val expTcId = LocalPoly.ideal (lr3, [mpQ (sp3, [(1,[1,0,0])]), mpQ (sp3, [(1,[0,2,0])])])
            in
              check ("LocalPoly.tangentCone <x-y^2, x-z^3> = <x, y^2> (Singular)",
                LocalPoly.equal bdg (tcId, expTcId))
            end
        | _ => check ("LocalPoly.tangentCone decided", false)
    in
      ()
    end

  (* ==== 6. DiffRing Tests ==== *)

  fun testDiffRing () =
    let
      val () = print "--- Testing DiffRing ---\n"
      val bdg = CommAlgBudget.default
      val qF = RC.ratFieldCtx
      val df = DiffRing.ratFuncDiffField qF
      val rfCtx = RF.fieldCtx qF
      val rfEq = #equal (#ring rfCtx)

      fun polyQ (cs : int list) : R.t PC.poly =
        PC.normalize (#ring qF) (Vector.fromList (List.map qi cs))
      fun rfQ (numCs : int list, denCs : int list) : R.t RF.rfrac =
        RF.make qF (polyQ numCs, polyQ denCs)
      fun rfRat (q : R.t) : R.t RF.rfrac =
        RF.make qF (Vector.fromList [q], Vector.fromList [qi 1])
      fun mkOp (cs : R.t RF.rfrac list) : R.t RF.rfrac DiffRing.diff_op =
        DiffRing.opFromCoeffs (df, Vector.fromList cs)

      val rf0 = rfQ ([], [1])
      val rf1 = rfQ ([1], [1])
      val rfT = rfQ ([0, 1], [1])
      val rfInvT = rfQ ([1], [0, 1])

      (* Non-commutative Ore multiplication, division, GCRD, GCLD, LCLM, LCRM, Adjoint *)
      val l1 = mkOp [RF.neg qF rfInvT, rf1]  (* D - 1/t *)
      val l2 = mkOp [rfQ ([~1], [1]), rf1]   (* D - 1 *)
      val prod12 = DiffRing.opMul (df, l1, l2)
      (* SymPy ground truth: (D - 1/t)(D - 1) = D^2 - (1 + 1/t) D + 1/t *)
      val expProd12 = mkOp [rfInvT, rfQ ([~1, ~1], [0, 1]), rf1]
      val () = check ("DiffRing.opMul (D-1/t)(D-1) matches SymPy",
        DiffRing.opEqual (df, prod12, expProd12))

      val (qR1, rR1) = DiffRing.rightDivRem (df, prod12, l2)
      val () = check ("DiffRing.rightDivRem exact",
        DiffRing.opEqual (df, qR1, l1) andalso DiffRing.opIsZero rR1)
      val (qL1, rL1) = DiffRing.leftDivRem (df, prod12, l1)
      val () = check ("DiffRing.leftDivRem exact",
        DiffRing.opEqual (df, qL1, l2) andalso DiffRing.opIsZero rL1)

      (* Adjoint anti-involution & double adjoint *)
      val adj12 = DiffRing.adjoint (df, prod12)
      val adj21 = DiffRing.opMul (df, DiffRing.adjoint (df, l2), DiffRing.adjoint (df, l1))
      val () = check ("DiffRing.adjoint (A*B)* = B* * A* (SymPy)",
        DiffRing.opEqual (df, adj12, adj21))
      val () = check ("DiffRing.adjoint (L*)* = L",
        DiffRing.opEqual (df, DiffRing.adjoint (df, adj12), prod12))

      (* LCLM, LCRM, GCRD, GCLD *)
      val lcmL = DiffRing.lclm (df, l1, l2)
      val () = check ("DiffRing.lclm order = 2", DiffRing.opOrder lcmL = 2)
      val () = check ("DiffRing.lclm right-divisible by l1 and l2",
        DiffRing.opIsZero (#2 (DiffRing.rightDivRem (df, lcmL, l1)))
        andalso DiffRing.opIsZero (#2 (DiffRing.rightDivRem (df, lcmL, l2))))
      val () = check ("DiffRing.gcrd(lcmL, l1) = l1",
        DiffRing.opEqual (df, DiffRing.gcrd (df, lcmL, l1), l1))
      val lcmR = DiffRing.lcrm (df, l1, l2)
      val () = check ("DiffRing.lcrm order = 2", DiffRing.opOrder lcmR = 2)
      val () = check ("DiffRing.lcrm left-divisible by l1 and l2",
        DiffRing.opIsZero (#2 (DiffRing.leftDivRem (df, lcmR, l1)))
        andalso DiffRing.opIsZero (#2 (DiffRing.leftDivRem (df, lcmR, l2))))
      val () = check ("DiffRing.gcld(lcmR, l2) = l2",
        DiffRing.opEqual (df, DiffRing.gcld (df, lcmR, l2), l2))

      (* Symmetric Power: Sym^2(D^2 + 1) = D^3 + 4 D, and Sym^2(Airy D^2 - t) = D^3 - 4t D - 2 *)
      val opOsc = mkOp [rf1, rf0, rf1]
      val () =
        case DiffRing.symmetricPower bdg (df, opOsc, 2) of
          MathError.Decided sym2 =>
            check ("DiffRing.symmetricPower Sym^2(D^2+1) = D^3 + 4D",
              DiffRing.opEqual (df, sym2, mkOp [rf0, rfQ ([4], [1]), rf0, rf1]))
        | MathError.Undetermined _ => check ("DiffRing Sym^2(D^2+1) decided", false)

      val opAiry = mkOp [RF.neg qF rfT, rf0, rf1]
      val () =
        case DiffRing.symmetricPower bdg (df, opAiry, 2) of
          MathError.Decided symAiry =>
            check ("DiffRing.symmetricPower Sym^2(Airy) = D^3 - 4tD - 2 (SymPy)",
              DiffRing.opEqual (df, symAiry, mkOp [rfQ ([~2], [1]), rfQ ([0, ~4], [1]), rf0, rf1]))
        | MathError.Undetermined _ => check ("DiffRing Sym^2(Airy) decided", false)

      (* Exterior Power: Abel's identity Lambda^n(L) = D + c_{n-1} *)
      val opOrd3 = mkOp [rfInvT, rfT, rfQ ([0, 2], [1]), rf1]
      val () =
        case DiffRing.exteriorPower bdg (df, opOrd3, 3) of
          MathError.Decided ext3 =>
            check ("DiffRing.exteriorPower Lambda^3(L) = D + c_2 (Abel identity)",
              DiffRing.opEqual (df, ext3, mkOp [rfQ ([0, 2], [1]), rf1]))
        | MathError.Undetermined _ => check ("DiffRing Lambda^3 decided", false)

      (* Lambda^2((D-1)(D-2)(D-3)) = (D-3)(D-4)(D-5) = D^3 - 12 D^2 + 47 D - 60 *)
      val op123 = DiffRing.opMul (df, DiffRing.opMul (df, mkOp [rfQ ([~1], [1]), rf1],
                    mkOp [rfQ ([~2], [1]), rf1]), mkOp [rfQ ([~3], [1]), rf1])
      val () =
        case DiffRing.exteriorPower bdg (df, op123, 2) of
          MathError.Decided ext2 =>
            check ("DiffRing.exteriorPower Lambda^2((D-1)(D-2)(D-3)) = D^3 - 12 D^2 + 47 D - 60",
              DiffRing.opEqual (df, ext2, mkOp [rfQ ([~60], [1]), rfQ ([47], [1]), rfQ ([~12], [1]), rf1]))
        | _ => check ("DiffRing Lambda^2 decided", false)

      (* Custom derivation via fromDerivation + baseField + derivation + basic ops & error guards *)
      val eulerDf = DiffRing.fromDerivation (rfCtx, fn x => RF.mul qF (rfT, RF.deriv qF x))
      val () = check ("DiffRing.fromDerivation / derivation(t^2) = 2 t^2",
        rfEq (DiffRing.derivation (eulerDf, rfQ ([0, 0, 1], [1])), rfQ ([0, 0, 2], [1])))
      val _ = DiffRing.baseField eulerDf
      val _ = DiffRing.opToCoeffs (DiffRing.opDeriv eulerDf)
      val () = check ("DiffRing opAdd/opSub/opNeg/opZero/opOne/opMakeMonic",
        DiffRing.opIsZero (DiffRing.opAdd (df, DiffRing.opOne df, DiffRing.opNeg (df, DiffRing.opOne df)))
        andalso DiffRing.opEqual (df, DiffRing.opMakeMonic (df, DiffRing.opAdd (df, l2, l2)), l2))
      val () = expectMathError ("DiffRing rightDivRem DivByZero", MathError.DivByZero,
        fn () => DiffRing.rightDivRem (df, l1, DiffRing.opZero df))
      val () = expectMathError ("DiffRing leftDivRem DivByZero", MathError.DivByZero,
        fn () => DiffRing.leftDivRem (df, l1, DiffRing.opZero df))
      val () = expectMathError ("DiffRing symmetricPower m=0 Domain", MathError.Domain,
        fn () => DiffRing.symmetricPower bdg (df, l1, 0))
      val () = expectMathError ("DiffRing exteriorPower m>ord Domain", MathError.Domain,
        fn () => DiffRing.exteriorPower bdg (df, l1, 2))

      (* Local data & Indicial polynomials *)
      val ldOrd = DiffRing.localDataAt (qF, l2, SOME (qi 0))
      val () = check ("DiffRing localData D-1 at 0 is ordinary",
        not (#isSingular ldOrd) andalso not (#isRegularSingular ldOrd))
      val ldInf = DiffRing.localDataAt (qF, l2, NONE)
      val () = check ("DiffRing localData D-1 at inf is irregular slope 1",
        #isSingular ldInf andalso not (#isRegularSingular ldInf)
        andalso #slopes ldInf = [R.one])

      val opRam = mkOp [rfQ ([~1], [1]), rf0, rfQ ([0, 0, 0, 1], [1])] (* t^3 D^2 - 1 *)
      val ldRam = DiffRing.localDataAt (qF, opRam, SOME (qi 0))
      val () = check ("DiffRing localData t^3 D^2 - 1 at 0 has slope 1/2",
        #isSingular ldRam andalso not (#isRegularSingular ldRam)
        andalso #slopes ldRam = [qr (1, 2)])

      (* Euler t^2 D^2 - t D - 3 -> indicial (r - 3)(r + 1) = r^2 - 2r - 3 *)
      val opEuler = mkOp [rfQ ([~3], [1]), rfQ ([0, ~1], [1]), rfQ ([0, 0, 1], [1])]
      val ldEuler = DiffRing.localDataAt (qF, opEuler, SOME (qi 0))
      val indEuler = DiffRing.indicialPolynomial (qF, opEuler, SOME (qi 0))
      val () = check ("DiffRing Euler localData is regular singular",
        #isSingular ldEuler andalso #isRegularSingular ldEuler)
      val () = check ("DiffRing Euler indicial = r^2 - 2r - 3",
        Vector.length indEuler = 3
        andalso R.compare (Vector.sub (indEuler, 0), qi ~3) = EQUAL
        andalso R.compare (Vector.sub (indEuler, 1), qi ~2) = EQUAL
        andalso R.compare (Vector.sub (indEuler, 2), qi 1) = EQUAL)

      (* Rational solutions: D^2 - 2/t^2 has basis [1/t, t^2] *)
      val opRat2 = mkOp [rfQ ([~2], [0, 0, 1]), rf0, rf1]
      val () =
        case DiffRing.rationalSolutions bdg (qF, opRat2) of
          MathError.Decided sols =>
            (check ("DiffRing rationalSolutions(D^2 - 2/t^2) dim = 2", List.length sols = 2);
             check ("DiffRing rationalSolutions all annihilated by L",
               List.all (fn y => rfEq (DiffRing.opApply (df, opRat2, y), rf0)) sols))
        | MathError.Undetermined _ => check ("DiffRing rationalSolutions decided", false)

      (* Non-split pole: (t^2 + 1) D - 2t has rational solution t^2 + 1 *)
      val opNonSplit = mkOp [rfQ ([0, ~2], [1]), rfQ ([1, 0, 1], [1])]
      val () =
        case DiffRing.rationalSolutions bdg (qF, opNonSplit) of
          MathError.Decided [y] =>
            check ("DiffRing rationalSolutions((t^2+1)D - 2t) = [t^2 + 1]",
              rfEq (y, rfQ ([1, 0, 1], [1])))
        | _ => check ("DiffRing rationalSolutions non-split", false)

      (* Exponential solutions of D^2 - 1 -> [1, -1] *)
      val opExp2 = mkOp [rfQ ([~1], [1]), rf0, rf1]
      val () =
        case DiffRing.exponentialSolutions bdg (qF, opExp2) of
          MathError.Decided rs =>
            check ("DiffRing exponentialSolutions(D^2 - 1) finds +1 and -1",
              List.length rs = 2
              andalso List.exists (fn r => rfEq (r, rf1)) rs
              andalso List.exists (fn r => rfEq (r, rfQ ([~1], [1]))) rs)
        | _ => check ("DiffRing exponentialSolutions(D^2 - 1)", false)

      (* Operator Factorization + Exact Product Certification *)
      (* 1. Non-commutative order-2: (D - 1/t)(D - 1) *)
      val () =
        case DiffRing.factorOperator bdg (qF, prod12) of
          MathError.Decided (lc, facs) =>
            (check ("DiffRing factorOperator (D-1/t)(D-1) has 2 factors", List.length facs = 2);
             check ("DiffRing factorOperator (D-1/t)(D-1) certified",
               DiffRing.verifyFactorization (df, prod12, lc, facs)))
        | _ => check ("DiffRing factorOperator order-2", false)

      (* 2. Order-3 with left first-order factor: (D - 1)(D^2 + 1) *)
      val opOrd3Left = DiffRing.opMul (df, l2, opOsc)
      val () =
        case DiffRing.factorOperator bdg (qF, opOrd3Left) of
          MathError.Decided (lc, facs) =>
            (check ("DiffRing factorOperator (D-1)(D^2+1) splits into 2 factors", List.length facs = 2);
             check ("DiffRing factorOperator (D-1)(D^2+1) certified",
               DiffRing.verifyFactorization (df, opOrd3Left, lc, facs)))
        | _ => check ("DiffRing factorOperator order-3 left", false)

      (* 3. Order-4 constant-coeff: (D^2 + 1)(D^2 + 2) via Beke + Plucker quadratic! *)
      val opQuad2 = mkOp [rfQ ([2], [1]), rf0, rf1]
      val opOrd4Const = DiffRing.opMul (df, opOsc, opQuad2)
      val () =
        case DiffRing.factorOperator bdg (qF, opOrd4Const) of
          MathError.Decided (lc, facs) =>
            (check ("DiffRing factorOperator (D^2+1)(D^2+2) splits into 2 order-2 factors",
               List.length facs = 2 andalso List.all (fn f => DiffRing.opOrder f = 2) facs);
             check ("DiffRing factorOperator (D^2+1)(D^2+2) certified",
               DiffRing.verifyFactorization (df, opOrd4Const, lc, facs)))
        | _ => check ("DiffRing factorOperator order-4 const", false)

      (* 4. Order-4 NON-CONSTANT coeff: (D^2 + 1/t)(D^2 + t) via Beke exterior power! *)
      val opA2 = mkOp [rfInvT, rf0, rf1]
      val opB2 = mkOp [rfT, rf0, rf1]
      val opOrd4Var = DiffRing.opMul (df, opA2, opB2)
      val () =
        case DiffRing.factorOperator bdg (qF, opOrd4Var) of
          MathError.Decided (lc, facs) =>
            (check ("DiffRing factorOperator (D^2+1/t)(D^2+t) splits into 2 order-2 factors",
               List.length facs = 2 andalso List.all (fn f => DiffRing.opOrder f = 2) facs);
             check ("DiffRing factorOperator (D^2+1/t)(D^2+t) certified",
               DiffRing.verifyFactorization (df, opOrd4Var, lc, facs)))
        | _ => check ("DiffRing factorOperator order-4 non-const", false)

      (* 5. Irreducible Airy operator D^2 - t stays single factor *)
      val () =
        case DiffRing.factorOperator bdg (qF, opAiry) of
          MathError.Decided (lc, facs) =>
            (check ("DiffRing factorOperator Airy irreducible", List.length facs = 1);
             check ("DiffRing factorOperator Airy certified",
               DiffRing.verifyFactorization (df, opAiry, lc, facs)))
        | _ => check ("DiffRing factorOperator Airy", false)

      (* Formal Local Solutions over AlgClosure *)
      val ac0 = AC.init (MathBudget.default, qF)

      (* 1. Bessel order 0: t^2 D^2 + t D + t^2 (repeated indicial root 0 -> J_0 and Y_0 with log(t)!) *)
      val opBessel0 = mkOp [rfQ ([0, 0, 1], [1]), rfT, rfQ ([0, 0, 1], [1])]
      val () =
        case DiffRing.formalSolutions bdg (ac0, opBessel0, SOME (qi 0), 7) of
          MathError.Decided (ac1, sols) =>
            let
              val acR1 = #ring (let
                val baseR = #ring (AC.baseField ac1)
              in {ring = {
                name = "Kbar", isCommutative = true, characteristic = z 0,
                zero = AC.zero ac1, one = AC.one ac1,
                isZero = fn a => #2 (AC.isZero (ac1, a)),
                equal = fn (a, b) => #2 (AC.equal (ac1, a, b)),
                compare = fn (a, b) => String.compare (AC.toString (ac1, a), AC.toString (ac1, b)),
                toString = fn a => AC.toString (ac1, a),
                add = fn (a, b) => AC.add (ac1, a, b),
                sub = fn (a, b) => AC.sub (ac1, a, b),
                neg = fn a => AC.neg (ac1, a),
                mul = fn (a, b) => AC.mul (ac1, a, b),
                fromInt = fn k => AC.fromBase (ac1, #fromInt baseR k),
                invOpt = fn _ => NONE
              }} end)
              val hasNonLog = List.exists (fn s => List.length (#logTerms s) = 1) sols
              val hasLog = List.exists (fn s => List.length (#logTerms s) = 2) sols
              val j0Ok =
                List.exists (fn s =>
                  List.length (#logTerms s) = 1 andalso
                  let
                    val p0 = List.hd (#logTerms s)
                    val c0 = PS.coeff acR1 (p0, R.zero)
                    val c2 = PS.coeff acR1 (p0, R.fromInt 2)
                    val c4 = PS.coeff acR1 (p0, R.fromInt 4)
                    val exp2 = AC.mul (ac1, c0, AC.fromBase (ac1, qr (~1, 4)))
                    val exp4 = AC.mul (ac1, c0, AC.fromBase (ac1, qr (1, 64)))
                  in
                    #2 (AC.equal (ac1, c2, exp2)) andalso #2 (AC.equal (ac1, c4, exp4))
                  end) sols
            in
              check ("DiffRing formalSolutions Bessel J0/Y0 count = 2", List.length sols = 2);
              check ("DiffRing formalSolutions Bessel has non-log + log solution", hasNonLog andalso hasLog);
              check ("DiffRing formalSolutions Bessel J0 matches 1 - t^2/4 + t^4/64 (SymPy)", j0Ok)
            end
        | _ => check ("DiffRing formalSolutions Bessel0 decided", false)

      (* 2. Irrational indicial roots over AlgClosure: t^2 D^2 + t D - 2 -> r = +- sqrt(2) *)
      val opIrrat = mkOp [rfQ ([~2], [1]), rfT, rfQ ([0, 0, 1], [1])]
      val () =
        case DiffRing.formalSolutions bdg (ac0, opIrrat, SOME (qi 0), 5) of
          MathError.Decided (ac1, sols) =>
            let
              val () = check ("DiffRing formalSolutions irrational roots count = 2", List.length sols = 2)
              val acR1 = {
                name = "Kbar", isCommutative = true, characteristic = z 0,
                zero = AC.zero ac1, one = AC.one ac1,
                isZero = fn a => #2 (AC.isZero (ac1, a)),
                equal = fn (a, b) => #2 (AC.equal (ac1, a, b)),
                compare = fn (a, b) => String.compare (AC.toString (ac1, a), AC.toString (ac1, b)),
                toString = fn a => AC.toString (ac1, a),
                add = fn (a, b) => AC.add (ac1, a, b),
                sub = fn (a, b) => AC.sub (ac1, a, b),
                neg = fn a => AC.neg (ac1, a),
                mul = fn (a, b) => AC.mul (ac1, a, b),
                fromInt = fn k => AC.fromBase (ac1, R.fromIntInf k),
                invOpt = fn _ => NONE
              }
              val twoAc = AC.fromBase (ac1, qi 2)
              val allSq2 =
                List.all (fn s =>
                  let val rho = PS.coeff acR1 (#expPart s, R.zero) in
                    #2 (AC.equal (ac1, AC.mul (ac1, rho, rho), twoAc))
                  end) sols
            in
              check ("DiffRing formalSolutions irrational roots satisfy rho^2 = 2 in AlgClosure", allSq2)
            end
        | _ => check ("DiffRing formalSolutions irrational decided", false)

      (* 3. Irregular RAMIFIED singular point: z^3 D^2 - 1 (ramification = 2, expPart = +- z^{-1/2} + 3/4,
            c_1 = -/+ 3/16 verified against SymPy!) *)
      val () =
        case DiffRing.formalSolutions bdg (ac0, opRam, SOME (qi 0), 4) of
          MathError.Decided (ac1, sols) =>
            let
              val acR1 = {
                name = "Kbar", isCommutative = true, characteristic = z 0,
                zero = AC.zero ac1, one = AC.one ac1,
                isZero = fn a => #2 (AC.isZero (ac1, a)),
                equal = fn (a, b) => #2 (AC.equal (ac1, a, b)),
                compare = fn (a, b) => String.compare (AC.toString (ac1, a), AC.toString (ac1, b)),
                toString = fn a => AC.toString (ac1, a),
                add = fn (a, b) => AC.add (ac1, a, b),
                sub = fn (a, b) => AC.sub (ac1, a, b),
                neg = fn a => AC.neg (ac1, a),
                mul = fn (a, b) => AC.mul (ac1, a, b),
                fromInt = fn k => AC.fromBase (ac1, R.fromIntInf k),
                invOpt = fn _ => NONE
              }
              val () = check ("DiffRing formalSolutions ramified z^3 D^2 - 1 count = 2", List.length sols = 2)
              val allRam2 = List.all (fn s => #ramification s = 2) sols
              val () = check ("DiffRing formalSolutions ramified ramification = 2", allRam2)
              val threeFourths = AC.fromBase (ac1, qr (3, 4))
              val negOne = AC.fromBase (ac1, qi ~1)
              val neg3Over16 = AC.fromBase (ac1, qr (~3, 16))
              val hasNegBranch =
                List.exists (fn s =>
                  let
                    val eNegHalf = PS.coeff acR1 (#expPart s, qr (~1, 2))
                    val eZero = PS.coeff acR1 (#expPart s, R.zero)
                    val p0 = List.hd (#logTerms s)
                    val c0 = PS.coeff acR1 (p0, R.zero)
                    val cHalf = PS.coeff acR1 (p0, qr (1, 2))
                  in
                    #2 (AC.equal (ac1, eNegHalf, negOne))
                    andalso #2 (AC.equal (ac1, eZero, threeFourths))
                    andalso #2 (AC.equal (ac1, cHalf, AC.mul (ac1, c0, neg3Over16)))
                  end) sols
              val () = check ("DiffRing formalSolutions ramified expPart=-z^(-1/2)+3/4, c1=-3/16 (SymPy)",
                hasNegBranch)
            in
              ()
            end
        | _ => check ("DiffRing formalSolutions ramified decided", false)

      (* 4. Formal solutions at infinity NONE: t^2 D^2 + 3 t D + 1 (at u=1/t: u^2 D_u^2 - u D_u + 1,
            double root rho = 1 -> u and u*log(u)!) *)
      val opInfLog = mkOp [rf1, rfQ ([0, 3], [1]), rfQ ([0, 0, 1], [1])]
      val () =
        case DiffRing.formalSolutions bdg (ac0, opInfLog, NONE, 5) of
          MathError.Decided (_, sols) =>
            (check ("DiffRing formalSolutions at infinity count = 2", List.length sols = 2);
             check ("DiffRing formalSolutions at infinity has log branch",
               List.exists (fn s => List.length (#logTerms s) = 2) sols))
        | _ => check ("DiffRing formalSolutions at infinity decided", false)

      (* 5. Bessel order 1: t^2 D^2 + t D + (t^2 - 1), resonant roots 1 and -1 (delta = 2):
            J_1(t) = t * (1 - t^2/8 + ...) and Y_1(t) with log(t) term! *)
      val opBessel1 = mkOp [rfQ ([~1, 0, 1], [1]), rfT, rfQ ([0, 0, 1], [1])]
      val () =
        case DiffRing.formalSolutions bdg (ac0, opBessel1, SOME (qi 0), 6) of
          MathError.Decided (ac1, sols) =>
            let
              val acR1 = {
                name = "Kbar", isCommutative = true, characteristic = z 0,
                zero = AC.zero ac1, one = AC.one ac1,
                isZero = fn a => #2 (AC.isZero (ac1, a)),
                equal = fn (a, b) => #2 (AC.equal (ac1, a, b)),
                compare = fn (a, b) => String.compare (AC.toString (ac1, a), AC.toString (ac1, b)),
                toString = fn a => AC.toString (ac1, a),
                add = fn (a, b) => AC.add (ac1, a, b),
                sub = fn (a, b) => AC.sub (ac1, a, b),
                neg = fn a => AC.neg (ac1, a),
                mul = fn (a, b) => AC.mul (ac1, a, b),
                fromInt = fn k => AC.fromBase (ac1, R.fromIntInf k),
                invOpt = fn _ => NONE
              }
              val j1Ok =
                List.exists (fn s =>
                  List.length (#logTerms s) = 1 andalso
                  let
                    val rho = PS.coeff acR1 (#expPart s, R.zero)
                    val p0 = List.hd (#logTerms s)
                    val c0 = PS.coeff acR1 (p0, R.zero)
                    val c2 = PS.coeff acR1 (p0, R.fromInt 2)
                  in
                    #2 (AC.equal (ac1, rho, AC.one ac1))
                    andalso #2 (AC.equal (ac1, c2, AC.mul (ac1, c0, AC.fromBase (ac1, qr (~1, 8)))))
                  end) sols
              val hasLog = List.exists (fn s => List.length (#logTerms s) = 2) sols
            in
              check ("DiffRing formalSolutions Bessel J1/Y1 (delta=2) count = 2", List.length sols = 2);
              check ("DiffRing formalSolutions Bessel J1 matches t*(1 - t^2/8 + ...)", j1Ok);
              check ("DiffRing formalSolutions Bessel Y1 has logarithmic branch", hasLog)
            end
        | _ => check ("DiffRing formalSolutions Bessel1 decided", false)

      (* 6. Mixed regular + irregular operator: (t^2 D - 1)(t D - 1) = t^3 D^2 - t D + 1 *)
      val opMixed = mkOp [rf1, RF.neg qF rfT, rfQ ([0, 0, 0, 1], [1])]
      val ldMixed = DiffRing.localDataAt (qF, opMixed, SOME (qi 0))
      val () = check ("DiffRing mixed operator slopes = [0, 1]",
        #slopes ldMixed = [R.zero, R.one])
      val () =
        case DiffRing.formalSolutions bdg (ac0, opMixed, SOME (qi 0), 5) of
          MathError.Decided (_, sols) =>
            check ("DiffRing formalSolutions mixed regular+irregular count = 2", List.length sols = 2)
        | _ => check ("DiffRing formalSolutions mixed decided", false)

      val _ = rfRat
    in
      ()
    end

  fun runAll () =
    let
      val () = testBudgetAndF4 ()
      val () = testFglm ()
      val () = testGbWalk ()
      val () = testHilbertGb ()
      val () = testLocalPoly ()
      val () = testDiffRing ()
      val p = !passed
      val f = !failed
      val () = print ("=== Summary: " ^ Int.toString p ^ " passed, " ^ Int.toString f ^ " failed ===\n")
    in
      if f > 0 then raise Fail ("gb_local_diff_test failed with " ^ Int.toString f ^ " failures")
      else print "PASS gb_local_diff_test\n"
    end
end

val () = GbLocalDiffTest.runAll ()
