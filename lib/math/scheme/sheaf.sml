(* Coherent sheaves on projective schemes represented by finitely generated
   graded `PModule.pmodule`s: structure, twisting, ideal, canonical, tangent,
   and cotangent sheaves, divisor-to-sheaf correspondence, exact Rabinowitsch +
   `Hom_S(m, -)` sheaf saturation, direct sums, tensor products, internal
   `sheafHom`, `globalHomSpace`, restrictions, global sections, exact
   Serre-Grothendieck sheaf cohomology via local duality and minimal free
   resolutions, Euler characteristics, Hilbert polynomials, Fitting-ideal
   local freeness, ACM testing, and graded-homomorphism isomorphism testing.

   Implements: SHEAF where type 'a scheme = 'a Scheme.scheme
   where type 'a ideal = 'a PolyIdeal.ideal
   where type 'a pmodule = 'a PModule.pmodule *)

structure Sheaf :> SHEAF
    where type 'a scheme = 'a Scheme.scheme
    where type 'a ideal = 'a PolyIdeal.ideal
    where type 'a pmodule = 'a PModule.pmodule =
struct
  type budget = {
    math : MathBudget.t,
    maxAmbientDim : int,
    maxDegree : int,
    maxBasisSize : int,
    maxBlowupSteps : int,
    maxTwistRange : int,
    maxPoints : int,
    maxPrecisionBits : int,
    maxQuadratureNodes : int,
    maxFanCones : int
  }

  type 'a scheme = 'a Scheme.scheme
  type 'a ideal = 'a PolyIdeal.ideal
  type 'a pmodule = 'a PModule.pmodule

  type 'a sheaf = {
    scheme : 'a scheme,
    module : 'a pmodule,
    saturated : bool
  }

  type 'a sheaf_hom_space = {
    dim : int,
    basis : 'a pmodule vector,
    source : 'a sheaf,
    target : 'a sheaf
  }

  type cohomology_table = {
    minTwist : int,
    maxTwist : int,
    maxDegree : int,
    entries : int vector vector
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Local budget, ambient, and grading helpers ---- *)

  fun validateBudget (bdg : budget, oper : string) : unit =
    if #maxAmbientDim bdg < 0 orelse #maxDegree bdg < 0 orelse #maxBasisSize bdg < 0
       orelse #maxBlowupSteps bdg < 0 orelse #maxTwistRange bdg < 0 orelse #maxPoints bdg < 0
       orelse #maxPrecisionBits bdg < 0 orelse #maxQuadratureNodes bdg < 0
       orelse #maxFanCones bdg < 0
    then
      MathError.raiseError (MathError.Domain, oper, "scheme budget limits must be non-negative")
    else ()

  fun toCommAlgBudget (bdg : budget) : PModule.budget =
    let val mb = #math bdg in
      {
        math = mb,
        maxSPolys = Int.max (64, Int.min (#maxIters mb, 5000)),
        maxMatrixRows = Int.max (64, Int.min (#maxMatrixDim mb * 4, 4096)),
        maxMatrixCols = Int.max (64, Int.min (#maxMatrixDim mb * 8, 8192)),
        maxNnz = Int.max (4096, Int.min (#maxIters mb * 2, 2000000)),
        maxBasisSize = Int.max (1, #maxBasisSize bdg),
        maxDegree = Int.max (1, #maxDegree bdg),
        maxTerms = Int.max (256, Int.min (#maxIters mb * 4, 20000))
      }
    end

  fun equalIntVec (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalStringVec (a : string vector, b : string vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalSpec (s1 : MPoly.ring_spec, s2 : MPoly.ring_spec) : bool =
    equalStringVec (#vars s1, #vars s2)

  fun equalAmbientKind (Scheme.Affine a, Scheme.Affine b) = a = b
    | equalAmbientKind (Scheme.Projective a, Scheme.Projective b) = a = b
    | equalAmbientKind (Scheme.WeightedProjective a, Scheme.WeightedProjective b) = equalIntVec (a, b)
    | equalAmbientKind (Scheme.ProductProjective a, Scheme.ProductProjective b) = equalIntVec (a, b)
    | equalAmbientKind _ = false

  fun equalAmbient (a1 : 'a Scheme.ambient, a2 : 'a Scheme.ambient) : bool =
    let
      val r1 = #ring (Scheme.ambientField a1)
      val r2 = #ring (Scheme.ambientField a2)
    in
      equalAmbientKind (Scheme.ambientKind a1, Scheme.ambientKind a2)
      andalso equalSpec (Scheme.ambientRingSpec a1, Scheme.ambientRingSpec a2)
      andalso #characteristic r1 = #characteristic r2
      andalso #name r1 = #name r2
    end

  fun requireProjective (oper : string, x : 'a scheme) : 'a Scheme.ambient =
    let val amb = Scheme.ambientOf x in
      if Scheme.isProjectiveAmbient amb then amb
      else MathError.raiseError (MathError.Domain, oper,
             "coherent sheaves require a projective scheme")
    end

  fun requireSameAmbient (oper : string, x : 'a scheme, y : 'a scheme) : unit =
    if equalAmbient (Scheme.ambientOf x, Scheme.ambientOf y) then ()
    else MathError.raiseError (MathError.RingMismatch, oper,
           "sheaves belong to different ambient projective spaces")

  fun liftIdealUndet (u : {reason : string, partial : 'a GroebnerCtx.poly list})
        : {reason : string, partial : 'a MPoly.mpoly vector list} =
    {reason = #reason u, partial = []}

  val stdModOrder : PModule.module_order = PModule.TOP GroebnerCtx.GrevLex

  fun checkModuleSpec (oper : string, sp : MPoly.ring_spec, m : 'a pmodule) : unit =
    let
      fun checkList [] = ()
        | checkList (v :: rest) =
            (Vector.app (fn p =>
               if equalSpec (MPoly.spec p, sp) then ()
               else MathError.raiseError (MathError.RingMismatch, oper,
                      "module polynomial ring does not match scheme ambient")) v;
             checkList rest)
    in
      checkList (PModule.gens m);
      checkList (PModule.relations m)
    end

  fun isNonzeroConst (p : 'a MPoly.mpoly) : bool =
    (not (MPoly.isZero p)) andalso MPoly.totalDegree p = 0

  fun isStdBasis (r : int, gs : 'a PModule.mod_elt list) : bool =
    List.length gs = r
    andalso List.all (fn i =>
      let val gi = List.nth (gs, i) in
        Vector.length gi = r
        andalso isNonzeroConst (Vector.sub (gi, i))
        andalso List.all (fn j => j = i orelse MPoly.isZero (Vector.sub (gi, j)))
                  (List.tabulate (r, fn j => j))
      end) (List.tabulate (r, fn i => i))

  fun isZeroModElt (v : 'a PModule.mod_elt) : bool = Vector.all MPoly.isZero v

  fun rebuildWithShifts (fctx : 'a RingCtx.field_ctx, sp : MPoly.ring_spec,
                         m : 'a pmodule, newShifts : int vector) : 'a pmodule =
    let
      val r = PModule.rank m
      val gs = PModule.gens m
      val rels = PModule.relations m
      val fMod = PModule.free (fctx, sp, stdModOrder, newShifts)
    in
      if isStdBasis (r, gs) then
        if List.null rels then fMod
        else PModule.quotient (fMod, rels)
      else if List.null rels then
        PModule.submodule (fMod, gs)
      else
        PModule.submodule (PModule.quotient (fMod, rels), gs)
    end

  (* Convert any PModule into an isomorphic minimal quotient presentation F_0 / R *)
  fun asMinimalQuotient (cBdg : PModule.budget, fctx : 'a RingCtx.field_ctx,
                         sp : MPoly.ring_spec, m : 'a pmodule)
        : ('a pmodule * 'a PModule.free_resolution, 'a MPoly.mpoly vector list) MathError.decision =
    case PModule.minimalFreeResolution cBdg m of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided res =>
        let
          val nMod = Vector.length (#ranks res)
        in
          if nMod = 0 then
            MathError.Decided (PModule.quotient (PModule.free (fctx, sp, stdModOrder, Vector.fromList []), []), res)
          else
            let
              val sh0 = Vector.sub (#shifts res, 0)
              val f0 = PModule.free (fctx, sp, stdModOrder, sh0)
              val rels =
                if Vector.length (#differentials res) = 0 then []
                else Vector.foldr (op ::) [] (Vector.sub (#differentials res, 0))
            in
              MathError.Decided (PModule.quotient (f0, rels), res)
            end
        end

  (* ---- Graded dimensions, Hilbert polynomial, and exact cohomology via local duality ---- *)

  fun binomIntInf (n : int, k : int) : IntInf.int =
    if k < 0 orelse n < k then zeroI
    else if k = 0 orelse k = n then oneI
    else
      let
        val kk = Int.min (k, n - k)
        fun go (i, acc) =
          if i > kk then acc
          else go (i + 1, IntInf.div (IntInf.* (acc, IntInf.fromInt (n - kk + i)), IntInf.fromInt i))
      in
        go (1, oneI)
      end

  (* Exact dimension dim_K M_d for ANY integer d from minimal free resolution `res` over S = K[x_0..x_N] *)
  fun gradedDimFromRes (nProj : int, res : 'a PModule.free_resolution, d : int) : int =
    let
      val shVec = #shifts res
      val sumInf =
        Vector.foldli (fn (i, shs, acc) =>
          let
            val contrib =
              Vector.foldl (fn (a, aAcc) =>
                IntInf.+ (aAcc, binomIntInf (d - a + nProj, nProj))) zeroI shs
          in
            if i mod 2 = 0 then IntInf.+ (acc, contrib)
            else IntInf.- (acc, contrib)
          end) zeroI shVec
    in
      IntInf.toInt sumInf
    end

  fun binomRatPoly (shift : int, k : int) : RatPoly.t =
    if k <= 0 then RatPoly.one
    else
      let
        fun factInf m =
          let fun go (i, acc) = if i > m then acc else go (i + 1, IntInf.* (acc, IntInf.fromInt i)) in
            go (2, oneI)
          end
        val invFact = Rational.make (oneI, factInf k)
        fun prod (j, acc) =
          if j > k then acc
          else prod (j + 1, RatPoly.mul (acc, RatPoly.add (RatPoly.x, RatPoly.const (Rational.fromInt (j - shift)))))
      in
        RatPoly.scale (invFact, prod (1, RatPoly.one))
      end

  fun hilbertPolyFromRes (nProj : int, res : 'a PModule.free_resolution) : RatPoly.t =
    let
      val shVec = #shifts res
    in
      Vector.foldli (fn (i, shs, acc) =>
        let
          val contrib =
            Vector.foldl (fn (a, aAcc) =>
              RatPoly.add (aAcc, binomRatPoly (a, nProj))) RatPoly.zero shs
        in
          if i mod 2 = 0 then RatPoly.add (acc, contrib)
          else RatPoly.sub (acc, contrib)
        end) RatPoly.zero shVec
    end

  fun emptyResolution () : 'a PModule.free_resolution = {
    ranks = Vector.fromList [],
    shifts = Vector.fromList [],
    differentials = Vector.fromList [],
    betti = {minShift = 0, maxShift = 0, maxHomDeg = ~1, entries = Vector.fromList []},
    isMinimal = true
  }

  (* Canonical module omega_S = S(-N-1) over S = K[x_0, ..., x_N] (generator in internal degree N + 1) *)
  fun canonicalAmbientModule (fctx : 'a RingCtx.field_ctx, sp : MPoly.ring_spec) : 'a pmodule =
    let val nv = Vector.length (#vars sp) in
      PModule.free (fctx, sp, stdModOrder, Vector.fromList [nv])
    end

  (* Compute resolution of Ext^k_S(M, S(-N-1)), short-circuiting when k > pdim(M) *)
  fun extResolution (cBdg : PModule.budget, fctx : 'a RingCtx.field_ctx, sp : MPoly.ring_spec,
                     m : 'a pmodule, pdimM : int, k : int)
        : ('a PModule.free_resolution, 'a MPoly.mpoly vector list) MathError.decision =
    if k < 0 orelse k > pdimM then MathError.Decided (emptyResolution ())
    else
      let val omegaS = canonicalAmbientModule (fctx, sp) in
        case PModule.extModule cBdg (k, m, omegaS) of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided ek => PModule.minimalFreeResolution cBdg ek
      end

  (* ---- Basic constructors and inspection ---- *)

  fun create (x : 'a scheme, m : 'a pmodule) : 'a sheaf =
    let
      val amb = requireProjective ("Sheaf.create", x)
      val sp = Scheme.ambientRingSpec amb
      val () = checkModuleSpec ("Sheaf.create", sp, m)
    in
      {scheme = x, module = m, saturated = false}
    end

  fun structureSheaf (x : 'a scheme) : 'a sheaf =
    let
      val amb = requireProjective ("Sheaf.structureSheaf", x)
      val fctx = Scheme.ambientField amb
      val sp = Scheme.ambientRingSpec amb
      val f0 = PModule.free (fctx, sp, stdModOrder, Vector.fromList [0])
      val rels = List.map (fn g => Vector.fromList [g]) (Scheme.definingPolys x)
      val m = if List.null rels then f0 else PModule.quotient (f0, rels)
    in
      {scheme = x, module = m, saturated = false}
    end

  fun twistingSheaf (x : 'a scheme, n : int) : 'a sheaf =
    let
      val amb = requireProjective ("Sheaf.twistingSheaf", x)
      val fctx = Scheme.ambientField amb
      val sp = Scheme.ambientRingSpec amb
      (* O_X(n) has generator in internal degree ~n *)
      val f0 = PModule.free (fctx, sp, stdModOrder, Vector.fromList [~n])
      val rels = List.map (fn g => Vector.fromList [g]) (Scheme.definingPolys x)
      val m = if List.null rels then f0 else PModule.quotient (f0, rels)
    in
      {scheme = x, module = m, saturated = false}
    end

  fun idealSheaf (x : 'a scheme, idl : 'a ideal) : 'a sheaf =
    let
      val amb = requireProjective ("Sheaf.idealSheaf", x)
      val fctx = Scheme.ambientField amb
      val sp = Scheme.ambientRingSpec amb
      val () =
        if equalSpec (#spec (PolyIdeal.ringOf idl), sp) then ()
        else MathError.raiseError (MathError.RingMismatch, "Sheaf.idealSheaf",
               "ideal ring does not match scheme ambient space")
      val () =
        if PolyIdeal.isHomogeneous idl then ()
        else MathError.raiseError (MathError.Domain, "Sheaf.idealSheaf",
               "ideal sheaf requires a homogeneous ideal")
      val f0 = PModule.free (fctx, sp, stdModOrder, Vector.fromList [0])
      val xRels = List.map (fn g => Vector.fromList [g]) (Scheme.definingPolys x)
      val baseMod = if List.null xRels then f0 else PModule.quotient (f0, xRels)
      val jGens = List.map (fn g => Vector.fromList [g]) (PolyIdeal.gens idl)
      val m = PModule.submodule (baseMod, jGens)
    in
      {scheme = x, module = m, saturated = false}
    end

  fun schemeOf (f : 'a sheaf) : 'a scheme = #scheme f
  fun moduleOf (f : 'a sheaf) : 'a pmodule = #module f
  fun isSaturated (f : 'a sheaf) : bool = #saturated f

  (* ---- Saturation: Rabinowitsch H^0_m torsion removal + Hom_S(m, -) H^1_m completion ---- *)

  fun freshVarName (existing : string vector, prefix : string) : string =
    let
      val n = Vector.length existing
      fun inExisting name =
        let fun go i = i < n andalso (Vector.sub (existing, i) = name orelse go (i + 1)) in
          go 0
        end
      fun loop k =
        let val cand = prefix ^ Int.toString k in
          if inExisting cand then loop (k + 1) else cand
        end
    in
      loop 0
    end

  (* Rabinowitsch saturation of submodule R subseteq F_0 by variable x_j: (R :_{F_0} x_j^oo) *)
  fun saturateSubmodByVar (cBdg : PModule.budget, fctx : 'a RingCtx.field_ctx,
                           sp : MPoly.ring_spec, sh0 : int vector,
                           rels : 'a PModule.mod_elt list, varIdx : int)
        : ('a pmodule, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val rCtx = #ring fctx
      val nv = Vector.length (#vars sp)
      val r = Vector.length sh0
      val freeOrig = PModule.free (fctx, sp, stdModOrder, sh0)
    in
      if r = 0 orelse List.null rels then MathError.Decided (PModule.submodule (freeOrig, []))
      else
        let
          val tName = freshVarName (#vars sp, "_msat")
          val extVars = Vector.tabulate (nv + 1, fn i =>
            if i = 0 then tName else Vector.sub (#vars sp, i - 1))
          val extSp : MPoly.ring_spec = {vars = extVars}
          val extOrd = PModule.TOP (GroebnerCtx.Block (1, GroebnerCtx.Lex, GroebnerCtx.GrevLex))
          val extFree = PModule.free (fctx, extSp, extOrd, sh0)
          fun liftPoly p =
            MPoly.fromTerms rCtx (extSp,
              List.map (fn (c, m) =>
                (c, Vector.tabulate (nv + 1, fn i => if i = 0 then 0 else Vector.sub (m, i - 1))))
                (MPoly.toTerms p))
          val liftRels = List.map (Vector.map liftPoly) rels
          val rabPoly =
            MPoly.sub rCtx
              (MPoly.mul rCtx (MPoly.var rCtx (extSp, 0), MPoly.var rCtx (extSp, varIdx + 1)),
               MPoly.const rCtx (extSp, #one rCtx))
          val rabVecs =
            List.tabulate (r, fn i =>
              Vector.tabulate (r, fn k => if k = i then rabPoly else MPoly.zero extSp))
          val extSub = PModule.submodule (extFree, liftRels @ rabVecs)
        in
          case PModule.groebnerBasis cBdg extSub of
            MathError.Undetermined u => MathError.Undetermined u
          | MathError.Decided (_, gbExt) =>
              let
                fun noTInPoly p = List.all (fn (_, m) => Vector.sub (m, 0) = 0) (MPoly.toTerms p)
                fun downPoly p =
                  MPoly.fromTerms rCtx (sp,
                    List.map (fn (c, m) =>
                      (c, Vector.tabulate (nv, fn i => Vector.sub (m, i + 1)))) (MPoly.toTerms p))
                val kept =
                  List.mapPartial (fn v =>
                    if Vector.all noTInPoly v then SOME (Vector.map downPoly v)
                    else NONE) gbExt
              in
                MathError.Decided (PModule.submodule (freeOrig, kept))
              end
        end
    end

  (* Remove finite-length torsion H^0_m(M) yielding M' = M / H^0_m(M) with depth(M') >= 1 *)
  fun removeFiniteTorsion (cBdg : PModule.budget, fctx : 'a RingCtx.field_ctx,
                           sp : MPoly.ring_spec, m : 'a pmodule)
        : ('a pmodule * 'a PModule.free_resolution, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val nv = Vector.length (#vars sp)
      val nProj = nv - 1
    in
      case asMinimalQuotient (cBdg, fctx, sp, m) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided (mMin, res) =>
          let val pdimM = Vector.length (#ranks res) - 1 in
            if pdimM <= nProj then
              (* Auslander-Buchsbaum: depth(M) = (N+1) - pdim(M) >= 1 => H^0_m(M) = 0 already *)
              MathError.Decided (mMin, res)
            else
              let
                val sh0 = PModule.shifts mMin
                val rels = PModule.relations mMin
                fun satLoop (j, accOpt) =
                  if j >= nv then
                    (case accOpt of
                       NONE => MathError.Decided (mMin, res)
                     | SOME rSatMod =>
                         let
                           val f0 = PModule.free (fctx, sp, stdModOrder, sh0)
                           val mClean = PModule.quotient (f0, PModule.gens rSatMod)
                         in
                           asMinimalQuotient (cBdg, fctx, sp, mClean)
                         end)
                  else
                    case saturateSubmodByVar (cBdg, fctx, sp, sh0, rels, j) of
                      MathError.Undetermined u => MathError.Undetermined u
                    | MathError.Decided rJ =>
                        (case accOpt of
                           NONE => satLoop (j + 1, SOME rJ)
                         | SOME prev =>
                             (case PModule.intersect cBdg (prev, rJ) of
                                MathError.Undetermined u => MathError.Undetermined u
                              | MathError.Decided inter => satLoop (j + 1, SOME inter)))
              in
                satLoop (0, NONE)
              end
          end
    end

  fun fullModule (bdg : budget) (f : 'a sheaf)
        : ('a pmodule, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.fullModule")
      val amb = requireProjective ("Sheaf.fullModule", #scheme f)
      val fctx = Scheme.ambientField amb
      val rCtx = #ring fctx
      val sp = Scheme.ambientRingSpec amb
      val nv = Vector.length (#vars sp)
      val nProj = nv - 1
      val cBdg = toCommAlgBudget bdg
    in
      if #saturated f then MathError.Decided (#module f)
      else
        case removeFiniteTorsion (cBdg, fctx, sp, #module f) of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided (m0, res0) =>
            let
              (* Build maximal irrelevant ideal m = <x_0, ..., x_N> as a graded PModule *)
              val mIdeal =
                PModule.submodule
                  (PModule.free (fctx, sp, stdModOrder, Vector.fromList [0]),
                   List.tabulate (nv, fn i => Vector.fromList [MPoly.var rCtx (sp, i)]))
              val maxSatSteps = Int.max (4, Int.min (#maxDegree bdg, 24))
              fun fillH1 (step : int, mCur : 'a pmodule, resCur : 'a PModule.free_resolution) =
                let val pdimCur = Vector.length (#ranks resCur) - 1 in
                  if pdimCur <= nProj - 1 orelse nProj <= 0 then
                    (* depth >= 2 => H^0_m = H^1_m = 0 => fully saturated! *)
                    MathError.Decided mCur
                  else if step >= maxSatSteps then
                    MathError.Undetermined {
                      reason = "sheaf saturation Hom_S(m, -) iteration exceeded budget",
                      partial = PModule.relations mCur
                    }
                  else
                    case extResolution (cBdg, fctx, sp, mCur, pdimCur, nProj) of
                      MathError.Undetermined u => MathError.Undetermined u
                    | MathError.Decided resEN =>
                        if Vector.length (#ranks resEN) = 0 then
                          MathError.Decided mCur
                        else if not (RatPoly.isZero (hilbertPolyFromRes (nProj, resEN))) then
                          (* 0-dimensional support: Gamma_* is not finitely generated; return torsion-free mCur *)
                          MathError.Decided mCur
                        else
                          case PModule.homModule cBdg (mIdeal, mCur) of
                            MathError.Undetermined u => MathError.Undetermined u
                          | MathError.Decided mNextRaw =>
                              (case asMinimalQuotient (cBdg, fctx, sp, mNextRaw) of
                                 MathError.Undetermined u => MathError.Undetermined u
                               | MathError.Decided (mNext, resNext) =>
                                   fillH1 (step + 1, mNext, resNext))
                end
            in
              fillH1 (0, m0, res0)
            end
    end

  fun saturateSheaf (bdg : budget) (f : 'a sheaf)
        : ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision =
    if #saturated f then MathError.Decided f
    else
      case fullModule bdg f of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided mSat =>
          MathError.Decided {scheme = #scheme f, module = mSat, saturated = true}

  (* ---- Sheaf operations: twist, direct sum, tensor product, sheafHom, dual, restriction ---- *)

  fun serreTwist (f : 'a sheaf, n : int) : 'a sheaf =
    if n = 0 then f
    else
      let
        val amb = Scheme.ambientOf (#scheme f)
        val fctx = Scheme.ambientField amb
        val sp = Scheme.ambientRingSpec amb
        val newShifts = Vector.map (fn a => a - n) (PModule.shifts (#module f))
        val m' = rebuildWithShifts (fctx, sp, #module f, newShifts)
      in
        {scheme = #scheme f, module = m', saturated = #saturated f}
      end

  fun directSum (f : 'a sheaf, g : 'a sheaf) : 'a sheaf =
    let
      val () = requireSameAmbient ("Sheaf.directSum", #scheme f, #scheme g)
      val amb = Scheme.ambientOf (#scheme f)
      val fctx = Scheme.ambientField amb
      val sp = Scheme.ambientRingSpec amb
      val m1 = #module f
      val m2 = #module g
      val r1 = PModule.rank m1
      val r2 = PModule.rank m2
      val sh1 = PModule.shifts m1
      val sh2 = PModule.shifts m2
      val newSh = Vector.tabulate (r1 + r2, fn i =>
        if i < r1 then Vector.sub (sh1, i) else Vector.sub (sh2, i - r1))
      val zP = MPoly.zero sp
      fun padLeft v = Vector.tabulate (r1 + r2, fn i => if i < r1 then Vector.sub (v, i) else zP)
      fun padRight v = Vector.tabulate (r1 + r2, fn i => if i < r1 then zP else Vector.sub (v, i - r1))
      val gs1 = PModule.gens m1
      val gs2 = PModule.gens m2
      val rels1 = PModule.relations m1
      val rels2 = PModule.relations m2
      val allGens = List.map padLeft gs1 @ List.map padRight gs2
      val allRels = List.map padLeft rels1 @ List.map padRight rels2
      val fAmb = PModule.free (fctx, sp, stdModOrder, newSh)
      val mSum =
        if isStdBasis (r1, gs1) andalso isStdBasis (r2, gs2) then
          if List.null allRels then fAmb
          else PModule.quotient (fAmb, allRels)
        else if List.null allRels then
          PModule.submodule (fAmb, allGens)
        else
          PModule.submodule (PModule.quotient (fAmb, allRels), allGens)
    in
      {scheme = #scheme f, module = mSum, saturated = #saturated f andalso #saturated g}
    end

  fun ensureAnnihilatedByScheme (cBdg : PModule.budget, x : 'a scheme, m : 'a pmodule)
        : ('a pmodule, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val xPolys = Scheme.definingPolys x
    in
      if List.null xPolys then MathError.Decided m
      else
        let val ox = #module (structureSheaf x) in
          PModule.torModule cBdg (0, m, ox)
        end
    end

  fun tensorProduct (bdg : budget) (f : 'a sheaf, g : 'a sheaf)
        : ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.tensorProduct")
      val () = requireSameAmbient ("Sheaf.tensorProduct", #scheme f, #scheme g)
      val cBdg = toCommAlgBudget bdg
    in
      case PModule.torModule cBdg (0, #module f, #module g) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided mTen =>
          (case ensureAnnihilatedByScheme (cBdg, #scheme f, mTen) of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided mX =>
               MathError.Decided {scheme = #scheme f, module = mX, saturated = false})
    end

  fun sheafHom (bdg : budget) (f : 'a sheaf, g : 'a sheaf)
        : ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.sheafHom")
      val () = requireSameAmbient ("Sheaf.sheafHom", #scheme f, #scheme g)
      val cBdg = toCommAlgBudget bdg
    in
      case ensureAnnihilatedByScheme (cBdg, #scheme f, #module f) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided mf =>
          (case ensureAnnihilatedByScheme (cBdg, #scheme g, #module g) of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided mg =>
               (case PModule.homModule cBdg (mf, mg) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided mHom =>
                    MathError.Decided {scheme = #scheme f, module = mHom, saturated = false}))
    end

  fun dual (bdg : budget) (f : 'a sheaf)
        : ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision =
    sheafHom bdg (f, structureSheaf (#scheme f))

  fun restriction (bdg : budget) (f : 'a sheaf, y : 'a scheme)
        : ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.restriction")
      val () = requireSameAmbient ("Sheaf.restriction", #scheme f, y)
      val cBdg = toCommAlgBudget bdg
      val oy = structureSheaf y
    in
      case PModule.torModule cBdg (0, #module f, #module oy) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided mRes =>
          MathError.Decided {scheme = y, module = mRes, saturated = false}
    end

  (* ---- Canonical, cotangent, tangent, and divisor sheaves ---- *)

  fun canonicalSheaf (bdg : budget) (x : 'a scheme)
        : ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.canonicalSheaf")
      val amb = requireProjective ("Sheaf.canonicalSheaf", x)
      val fctx = Scheme.ambientField amb
      val sp = Scheme.ambientRingSpec amb
      val nProj = Vector.length (#vars sp) - 1
      val cBdg = toCommAlgBudget bdg
    in
      case Scheme.saturatedIdeal bdg x of
        MathError.Undetermined u => MathError.Undetermined (liftIdealUndet u)
      | MathError.Decided sat =>
          (case Scheme.dimension bdg (Scheme.fromIdeal (amb, sat)) of
             MathError.Undetermined u => MathError.Undetermined (liftIdealUndet u)
           | MathError.Decided d =>
               if d < 0 then
                 MathError.Decided {
                   scheme = x,
                   module = PModule.quotient (PModule.free (fctx, sp, stdModOrder, Vector.fromList []), []),
                   saturated = true
                 }
               else
                 let
                   val codim = nProj - d
                   val oxSat =
                     PModule.quotient
                       (PModule.free (fctx, sp, stdModOrder, Vector.fromList [0]),
                        List.map (fn g => Vector.fromList [g]) (PolyIdeal.gens sat))
                   val omegaS = canonicalAmbientModule (fctx, sp)
                 in
                   case PModule.extModule cBdg (codim, oxSat, omegaS) of
                     MathError.Undetermined u => MathError.Undetermined u
                   | MathError.Decided omegaM =>
                       MathError.Decided {scheme = x, module = omegaM, saturated = false}
                 end)
    end

  fun cotangentSheaf (bdg : budget) (x : 'a scheme)
        : ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.cotangentSheaf")
      val amb = requireProjective ("Sheaf.cotangentSheaf", x)
      val fctx = Scheme.ambientField amb
      val rCtx = #ring fctx
      val sp = Scheme.ambientRingSpec amb
      val nv = Vector.length (#vars sp)
      val cBdg = toCommAlgBudget bdg
    in
      case Scheme.saturatedIdeal bdg x of
        MathError.Undetermined u => MathError.Undetermined (liftIdealUndet u)
      | MathError.Decided sat =>
          let
            val zP = MPoly.zero sp
            (* Ambient free module S(-1)^{N+1} with shift 1 on each dx_j *)
            val freeDiffs = PModule.free (fctx, sp, stdModOrder, Vector.tabulate (nv, fn _ => 1))
            (* Euler kernel K_Euler = Syz(x_0, ..., x_N) generated by x_a * e_b - x_b * e_a (0 <= a < b < nv) *)
            fun collectEuler (a, acc) =
              if a >= nv then List.rev acc
              else
                let
                  val xa = MPoly.var rCtx (sp, a)
                  fun inner (b, a2) =
                    if b >= nv then collectEuler (a + 1, a2)
                    else
                      let
                        val xb = MPoly.var rCtx (sp, b)
                        val v = Vector.tabulate (nv, fn j =>
                          if j = b then xa else if j = a then MPoly.neg rCtx xb else zP)
                      in
                        inner (b + 1, v :: a2)
                      end
                in
                  inner (a + 1, acc)
                end
            val eulerGens = collectEuler (0, [])
            val xPolys = PolyIdeal.gens sat
            (* Relations in (S/I_X)(-1)^{N+1}: I_X * e_j PLUS Jacobian rows df_i = (df_i/dx_0, ..., df_i/dx_N) *)
            val idealRels =
              List.concat (List.tabulate (nv, fn j =>
                List.map (fn g =>
                  Vector.tabulate (nv, fn k => if k = j then g else zP)) xPolys))
            val jacRels =
              List.map (fn g => Vector.tabulate (nv, fn j => MPoly.deriv rCtx (g, j))) xPolys
            val allRels = idealRels @ jacRels
            val rawMod =
              if List.null allRels then PModule.submodule (freeDiffs, eulerGens)
              else PModule.submodule (PModule.quotient (freeDiffs, allRels), eulerGens)
          in
            case asMinimalQuotient (cBdg, fctx, sp, rawMod) of
              MathError.Undetermined u => MathError.Undetermined u
            | MathError.Decided (mMin, _) =>
                MathError.Decided {scheme = x, module = mMin, saturated = false}
          end
    end

  fun tangentSheaf (bdg : budget) (x : 'a scheme)
        : ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision =
    let val () = validateBudget (bdg, "Sheaf.tangentSheaf") in
      case cotangentSheaf bdg x of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided omega1 => dual bdg omega1
    end

  fun divisorToSheaf (bdg : budget) (x : 'a scheme, comps : ('a scheme * int) list)
        : ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.divisorToSheaf")
      val amb = requireProjective ("Sheaf.divisorToSheaf", x)
      val () = List.app (fn (dSch, _) => requireSameAmbient ("Sheaf.divisorToSheaf", x, dSch)) comps
      val fctx = Scheme.ambientField amb
      val ox = structureSheaf x

      fun repeatTensor (sh : 'a sheaf, k : int, acc : 'a sheaf)
            : ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision =
        if k <= 0 then MathError.Decided acc
        else
          case tensorProduct bdg (acc, sh) of
            MathError.Undetermined u => MathError.Undetermined u
          | MathError.Decided next =>
              (case dual bdg next of
                 MathError.Undetermined u => MathError.Undetermined u
               | MathError.Decided d1 =>
                   (case dual bdg d1 of
                      MathError.Undetermined u => MathError.Undetermined u
                    | MathError.Decided refl => repeatTensor (sh, k - 1, refl)))

      fun step ([], cur) = MathError.Decided cur
        | step ((dSch, mult) :: rest, cur) =
            if mult = 0 then step (rest, cur)
            else
              case Scheme.saturatedIdeal bdg dSch of
                MathError.Undetermined u => MathError.Undetermined (liftIdealUndet u)
              | MathError.Decided satD =>
                  let
                    val idealSh = idealSheaf (x, satD)
                  in
                    if mult < 0 then
                      (case repeatTensor (idealSh, ~mult, cur) of
                         MathError.Undetermined u => MathError.Undetermined u
                       | MathError.Decided next => step (rest, next))
                    else
                      (case dual bdg idealSh of
                         MathError.Undetermined u => MathError.Undetermined u
                       | MathError.Decided posSh =>
                           (case repeatTensor (posSh, mult, cur) of
                              MathError.Undetermined u => MathError.Undetermined u
                            | MathError.Decided next => step (rest, next)))
                  end
    in
      step (comps, ox)
    end

  (* ---- Global sections, globalSectionSubmodule, and globalHomSpace ---- *)

  fun enumMonosOfDegree (nv : int, deg : int) : MPoly.mono list =
    if deg < 0 then []
    else if nv = 0 then (if deg = 0 then [Vector.fromList []] else [])
    else
      let
        fun go (k, d) =
          if k = 1 then [[d]]
          else
            let
              fun loop e =
                if e < 0 then []
                else List.map (fn tail => e :: tail) (go (k - 1, d - e)) @ loop (e - 1)
            in
              loop d
            end
      in
        List.map Vector.fromList (go (nv, deg))
      end

  fun monoDivides (a : MPoly.mono, b : MPoly.mono) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) <= Vector.sub (b, i) andalso go (i + 1))
    in
      go 0
    end

  fun leadMonoPosOfModElt (nv : int, v : 'a PModule.mod_elt) : (MPoly.mono * int) option =
    let
      val r = Vector.length v
      fun cmp (m1, p1, m2, p2) =
        case GroebnerCtx.compareMono (nv, GroebnerCtx.GrevLex) (m1, m2) of
          EQUAL => Int.compare (p2, p1)
        | c => c
      fun scanPos (pos, bestOpt) =
        if pos >= r then bestOpt
        else
          let
            val p = Vector.sub (v, pos)
            val nextBest =
              List.foldl (fn ((_, m), bOpt) =>
                case bOpt of
                  NONE => SOME (m, pos)
                | SOME (bm, bp) =>
                    if cmp (m, pos, bm, bp) = GREATER then SOME (m, pos) else bOpt)
                bestOpt (MPoly.toTerms p)
          in
            scanPos (pos + 1, nextBest)
          end
    in
      scanPos (0, NONE)
    end

  fun standardBasisOfQuotAtDeg (cBdg : PModule.budget, fctx : 'a RingCtx.field_ctx,
                                sp : MPoly.ring_spec, mQuot : 'a pmodule, deg : int)
        : ('a MPoly.mpoly vector list, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val rCtx = #ring fctx
      val nv = Vector.length (#vars sp)
      val r = PModule.rank mQuot
      val sh = PModule.shifts mQuot
      val zP = MPoly.zero sp
    in
      if r = 0 then MathError.Decided []
      else
        case PModule.groebnerBasis cBdg mQuot of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided (_, gbRels) =>
            let
              val leadTerms = List.mapPartial (fn g => leadMonoPosOfModElt (nv, g)) gbRels
              fun isDivisible (m, pos) =
                List.exists (fn (lm, lp) => lp = pos andalso monoDivides (lm, m)) leadTerms
              fun collectComp (j, acc) =
                if j >= r then List.rev acc
                else
                  let val d = deg - Vector.sub (sh, j) in
                    if d < 0 then collectComp (j + 1, acc)
                    else
                      let
                        val monos = enumMonosOfDegree (nv, d)
                        val kept =
                          List.foldl (fn (m, a) =>
                            if isDivisible (m, j) then a
                            else
                              let
                                val pM = MPoly.fromTerms rCtx (sp, [(#one rCtx, m)])
                                val vec = Vector.tabulate (r, fn k => if k = j then pM else zP)
                              in
                                vec :: a
                              end) acc monos
                      in
                        collectComp (j + 1, kept)
                      end
                  end
            in
              MathError.Decided (collectComp (0, []))
            end
    end

  (* ---- Serre-Grothendieck Sheaf Cohomology via Local Duality ---- *)

  fun cohomologyDim (bdg : budget) (f : 'a sheaf, i : int, n : int)
        : (int, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.cohomologyDim")
      val () =
        if i < 0 then
          MathError.raiseError (MathError.Domain, "Sheaf.cohomologyDim",
            "cohomological index i must be >= 0")
        else ()
      val amb = requireProjective ("Sheaf.cohomologyDim", #scheme f)
      val fctx = Scheme.ambientField amb
      val sp = Scheme.ambientRingSpec amb
      val nProj = Vector.length (#vars sp) - 1
      val cBdg = toCommAlgBudget bdg
      val m = #module f
    in
      if i > nProj then MathError.Decided 0
      else
        case PModule.minimalFreeResolution cBdg m of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided resM =>
            let val pdimM = Vector.length (#ranks resM) - 1 in
              if i = 0 then
                let val dimMn = gradedDimFromRes (nProj, resM, n) in
                  case extResolution (cBdg, fctx, sp, m, pdimM, nProj + 1) of
                    MathError.Undetermined u => MathError.Undetermined u
                  | MathError.Decided resN1 =>
                      (case extResolution (cBdg, fctx, sp, m, pdimM, nProj) of
                         MathError.Undetermined u => MathError.Undetermined u
                       | MathError.Decided resN =>
                           let
                             val h0m = gradedDimFromRes (nProj, resN1, ~n)
                             val h1m = gradedDimFromRes (nProj, resN, ~n)
                           in
                             MathError.Decided (dimMn - h0m + h1m)
                           end)
                end
              else
                case extResolution (cBdg, fctx, sp, m, pdimM, nProj - i) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided resExt =>
                    MathError.Decided (gradedDimFromRes (nProj, resExt, ~n))
            end
    end

  fun cohomologyTable (bdg : budget) (f : 'a sheaf, {minTwist, maxTwist} : {minTwist : int, maxTwist : int})
        : (cohomology_table, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.cohomologyTable")
      val () =
        if maxTwist < minTwist then
          MathError.raiseError (MathError.Domain, "Sheaf.cohomologyTable",
            "maxTwist must be >= minTwist")
        else if maxTwist - minTwist > #maxTwistRange bdg then
          MathError.raiseError (MathError.Budget, "Sheaf.cohomologyTable",
            "cohomology twist range exceeds maxTwistRange budget")
        else ()
      val amb = requireProjective ("Sheaf.cohomologyTable", #scheme f)
      val fctx = Scheme.ambientField amb
      val sp = Scheme.ambientRingSpec amb
      val nProj = Vector.length (#vars sp) - 1
      val cBdg = toCommAlgBudget bdg
      val m = #module f
      val nCols = maxTwist - minTwist + 1
    in
      case PModule.minimalFreeResolution cBdg m of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided resM =>
          let
            val pdimM = Vector.length (#ranks resM) - 1
            (* Compute resolutions of Ext^k(M, S(-N-1)) for k = 0 .. N+1 once *)
            fun buildExts (k, acc) =
              if k > nProj + 1 then MathError.Decided (Vector.fromList (List.rev acc))
              else
                case extResolution (cBdg, fctx, sp, m, pdimM, k) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided rK => buildExts (k + 1, rK :: acc)
          in
            case buildExts (0, []) of
              MathError.Undetermined u => MathError.Undetermined u
            | MathError.Decided extVec =>
                (case Scheme.dimension bdg (#scheme f) of
                   MathError.Undetermined u => MathError.Undetermined (liftIdealUndet u)
                 | MathError.Decided dimX =>
                     let
                       val resN1 = Vector.sub (extVec, nProj + 1)
                       val resN = Vector.sub (extVec, nProj)
                       val fullRows =
                         Vector.tabulate (nProj + 1, fn i =>
                           Vector.tabulate (nCols, fn c =>
                             let val n = minTwist + c in
                               if i = 0 then
                                 gradedDimFromRes (nProj, resM, n)
                                 - gradedDimFromRes (nProj, resN1, ~n)
                                 + gradedDimFromRes (nProj, resN, ~n)
                               else
                                 gradedDimFromRes (nProj, Vector.sub (extVec, nProj - i), ~n)
                             end))
                       (* Use max(dimX, highest row with nonzero entry) *)
                       fun highestNz i =
                         if i <= 0 then 0
                         else if Vector.exists (fn v => v <> 0) (Vector.sub (fullRows, i)) then i
                         else highestNz (i - 1)
                       val maxDeg = Int.min (nProj, Int.max (Int.max (0, dimX), highestNz nProj))
                       val entries = Vector.tabulate (maxDeg + 1, fn i => Vector.sub (fullRows, i))
                     in
                       MathError.Decided {
                         minTwist = minTwist,
                         maxTwist = maxTwist,
                         maxDegree = maxDeg,
                         entries = entries
                       }
                     end)
          end
    end

  fun hilbertPolynomial (bdg : budget) (f : 'a sheaf)
        : (RatPoly.t, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.hilbertPolynomial")
      val amb = requireProjective ("Sheaf.hilbertPolynomial", #scheme f)
      val nProj = Vector.length (#vars (Scheme.ambientRingSpec amb)) - 1
      val cBdg = toCommAlgBudget bdg
    in
      case PModule.minimalFreeResolution cBdg (#module f) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided res => MathError.Decided (hilbertPolyFromRes (nProj, res))
    end

  fun eulerCharacteristic (bdg : budget) (f : 'a sheaf, n : int)
        : (int, 'a MPoly.mpoly vector list) MathError.decision =
    case hilbertPolynomial bdg f of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided hp =>
        let val v = RatPoly.eval (hp, Rational.fromInt n) in
          MathError.Decided (IntInf.toInt (Rational.num v))
        end

  fun globalSections (bdg : budget) (f : 'a sheaf, n : int)
        : ('a MPoly.mpoly vector list, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.globalSections")
      val amb = requireProjective ("Sheaf.globalSections", #scheme f)
      val fctx = Scheme.ambientField amb
      val sp = Scheme.ambientRingSpec amb
      val cBdg = toCommAlgBudget bdg
    in
      case fullModule bdg f of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided mSat =>
          (case asMinimalQuotient (cBdg, fctx, sp, mSat) of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided (mQuot, _) =>
               (case standardBasisOfQuotAtDeg (cBdg, fctx, sp, mQuot, n) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided secs =>
                    if n >= 0 then MathError.Decided secs
                    else
                      (* Handle 0-dim sheaf at negative twist n < 0 *)
                      (case cohomologyDim bdg (f, 0, n) of
                         MathError.Undetermined u => MathError.Undetermined u
                       | MathError.Decided h0 =>
                           if List.length secs = h0 then MathError.Decided secs
                           else standardBasisOfQuotAtDeg (cBdg, fctx, sp, mQuot, 0))))
    end

  fun globalSectionSubmodule (bdg : budget) (f : 'a sheaf)
        : ('a pmodule, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.globalSectionSubmodule")
      val amb = requireProjective ("Sheaf.globalSectionSubmodule", #scheme f)
      val fctx = Scheme.ambientField amb
      val rCtx = #ring fctx
      val sp = Scheme.ambientRingSpec amb
      val nv = Vector.length (#vars sp)
      val cBdg = toCommAlgBudget bdg
    in
      case fullModule bdg f of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided mSat =>
          (case asMinimalQuotient (cBdg, fctx, sp, mSat) of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided (mQuot, _) =>
               let
                 val sh = PModule.shifts mQuot
                 val r = PModule.rank mQuot
                 val zP = MPoly.zero sp
                 val oneP = MPoly.const rCtx (sp, #one rCtx)
                 val truncGens =
                   List.concat (List.tabulate (r, fn j =>
                     let val a = Vector.sub (sh, j) in
                       if a >= 0 then
                         [Vector.tabulate (r, fn k => if k = j then oneP else zP)]
                       else
                         let val monos = enumMonosOfDegree (nv, ~a) in
                           List.map (fn m =>
                             let val pM = MPoly.fromTerms rCtx (sp, [(#one rCtx, m)]) in
                               Vector.tabulate (r, fn k => if k = j then pM else zP)
                             end) monos
                         end
                     end))
                 val sub = PModule.submodule (mQuot, truncGens)
               in
                 case asMinimalQuotient (cBdg, fctx, sp, sub) of
                   MathError.Undetermined u => MathError.Undetermined u
                 | MathError.Decided (mOut, _) => MathError.Decided mOut
               end)
    end

  fun globalHomSpace (bdg : budget) (f : 'a sheaf, g : 'a sheaf)
        : ('a sheaf_hom_space, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.globalHomSpace")
      val () = requireSameAmbient ("Sheaf.globalHomSpace", #scheme f, #scheme g)
    in
      case sheafHom bdg (f, g) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided hSh =>
          (case saturateSheaf bdg hSh of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided hSat =>
               (case globalSections bdg (hSat, 0) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided secs =>
                    let
                      val hMod = #module hSat
                      val basisMods =
                        Vector.fromList (List.map (fn v => PModule.submodule (hMod, [v])) secs)
                    in
                      MathError.Decided {
                        dim = Vector.length basisMods,
                        basis = basisMods,
                        source = f,
                        target = g
                      }
                    end))
    end

  (* ---- Predicates: isLocallyFree, isArithmeticallyCohenMacaulay, isIsomorphic ---- *)

  fun isLocallyFree (bdg : budget) (f : 'a sheaf)
        : (bool * int option, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.isLocallyFree")
      val amb = requireProjective ("Sheaf.isLocallyFree", #scheme f)
      val fctx = Scheme.ambientField amb
      val sp = Scheme.ambientRingSpec amb
      val pRing : GroebnerCtx.ring = {spec = sp, order = GroebnerCtx.GrevLex}
      val cBdg = toCommAlgBudget bdg
    in
      case Scheme.saturatedIdeal bdg (#scheme f) of
        MathError.Undetermined u => MathError.Undetermined (liftIdealUndet u)
      | MathError.Decided satX =>
          if PolyIdeal.isUnit cBdg fctx satX then
            MathError.Decided (true, SOME 0)
          else
            (case ensureAnnihilatedByScheme (cBdg, #scheme f, #module f) of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided mX =>
                 (case removeFiniteTorsion (cBdg, fctx, sp, mX) of
                    MathError.Undetermined u => MathError.Undetermined u
                  | MathError.Decided (mClean, _) =>
                      let
                        val maxR = PModule.rank mClean
                      in
                        if maxR = 0 then MathError.Decided (true, SOME 0)
                        else
                          (* Eisenbud Prop 20.8: locally free of constant rank r on X iff
                             Fitt_{r-1}(M) subseteq I_X^sat AND V(Fitt_r(M) + I_X^sat) = empty *)
                          let
                            fun checkRank (r : int) =
                              if r > maxR then MathError.Decided (false, NONE)
                              else
                                case PModule.fittingIdeal cBdg (mClean, r - 1) of
                                  MathError.Undetermined u => MathError.Undetermined u
                                | MathError.Decided fPrevGens =>
                                    let val fPrevId = PolyIdeal.fromGens fctx (pRing, fPrevGens) in
                                      if not (PolyIdeal.isSubset cBdg fctx (fPrevId, satX)) then
                                        checkRank (r + 1)
                                      else
                                        case PModule.fittingIdeal cBdg (mClean, r) of
                                          MathError.Undetermined u => MathError.Undetermined u
                                        | MathError.Decided fCurGens =>
                                            let
                                              val sumScheme =
                                                Scheme.fromPolys (amb, PolyIdeal.gens satX @ fCurGens)
                                            in
                                              case Scheme.saturatedIdeal bdg sumScheme of
                                                MathError.Undetermined u =>
                                                  MathError.Undetermined (liftIdealUndet u)
                                              | MathError.Decided satSum =>
                                                  if PolyIdeal.isUnit cBdg fctx satSum then
                                                    MathError.Decided (true, SOME r)
                                                  else checkRank (r + 1)
                                            end
                                    end
                          in
                            checkRank 1
                          end
                      end))
    end

  fun isArithmeticallyCohenMacaulay (bdg : budget) (f : 'a sheaf)
        : (bool, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.isArithmeticallyCohenMacaulay")
      val amb = requireProjective ("Sheaf.isArithmeticallyCohenMacaulay", #scheme f)
      val fctx = Scheme.ambientField amb
      val sp = Scheme.ambientRingSpec amb
      val nProj = Vector.length (#vars sp) - 1
      val cBdg = toCommAlgBudget bdg
    in
      case Scheme.dimension bdg (#scheme f) of
        MathError.Undetermined u => MathError.Undetermined (liftIdealUndet u)
      | MathError.Decided dimX =>
          if dimX < 0 then MathError.Decided true
          else
            (case removeFiniteTorsion (cBdg, fctx, sp, #module f) of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided (_, resClean) =>
                 if Vector.length (#ranks resClean) = 0 then MathError.Decided true
                 else
                   let
                     val pdim = Vector.length (#ranks resClean) - 1
                     val depthVal = (nProj + 1) - pdim
                   in
                     MathError.Decided (depthVal >= dimX + 1)
                   end)
    end

  (* ---- Isomorphism testing via minimal Betti tables + explicit degree-0 Hom matrices ---- *)

  fun equalBetti (b1 : PModule.betti_table, b2 : PModule.betti_table) : bool =
    #minShift b1 = #minShift b2
    andalso #maxShift b1 = #maxShift b2
    andalso #maxHomDeg b1 = #maxHomDeg b2
    andalso Vector.length (#entries b1) = Vector.length (#entries b2)
    andalso List.all (fn r =>
      equalIntVec (Vector.sub (#entries b1, r), Vector.sub (#entries b2, r)))
      (List.tabulate (Vector.length (#entries b1), fn r => r))

  fun matTranspose (rows : int, cols : int, mat : 'a MPoly.mpoly vector vector)
        : 'a MPoly.mpoly vector vector =
    Vector.tabulate (cols, fn j =>
      Vector.tabulate (rows, fn i => Vector.sub (Vector.sub (mat, i), j)))

  fun kronRightId (sp : MPoly.ring_spec)
        (m : int, n : int, a : 'a MPoly.mpoly vector vector, q : int)
        : 'a MPoly.mpoly vector vector =
    let val zP = MPoly.zero sp in
      Vector.tabulate (m * q, fn rIdx =>
        let
          val i = rIdx div q
          val u = rIdx mod q
          val rowA = Vector.sub (a, i)
        in
          Vector.tabulate (n * q, fn cIdx =>
            let val j = cIdx div q val v = cIdx mod q in
              if u = v then Vector.sub (rowA, j) else zP
            end)
        end)
    end

  fun kronLeftId (sp : MPoly.ring_spec)
        (p : int, m : int, n : int, b : 'a MPoly.mpoly vector vector)
        : 'a MPoly.mpoly vector vector =
    let val zP = MPoly.zero sp in
      Vector.tabulate (p * m, fn rIdx =>
        let
          val block = rIdx div m
          val i = rIdx mod m
          val rowB = Vector.sub (b, i)
        in
          Vector.tabulate (p * n, fn cIdx =>
            let val cBlock = cIdx div n val j = cIdx mod n in
              if block = cBlock then Vector.sub (rowB, j) else zP
            end)
        end)
    end

  fun weightedDegOfVec (v : 'a PModule.mod_elt, sh : int vector) : int =
    let
      val r = Vector.length v
      fun scan (i, accOpt) =
        if i >= r then Option.getOpt (accOpt, 0)
        else
          let val p = Vector.sub (v, i) in
            if MPoly.isZero p then scan (i + 1, accOpt)
            else
              let val d = MPoly.totalDegree p + Vector.sub (sh, i) in
                scan (i + 1, case accOpt of NONE => SOME d | SOME c => SOME (Int.max (c, d)))
              end
          end
    in
      scan (0, NONE)
    end

  fun isIsomorphic (bdg : budget) (f : 'a sheaf, g : 'a sheaf)
        : (bool, 'a MPoly.mpoly vector list) MathError.decision =
    let
      val () = validateBudget (bdg, "Sheaf.isIsomorphic")
      val () = requireSameAmbient ("Sheaf.isIsomorphic", #scheme f, #scheme g)
      val amb = requireProjective ("Sheaf.isIsomorphic", #scheme f)
      val fctx = Scheme.ambientField amb
      val rCtx = #ring fctx
      val sp = Scheme.ambientRingSpec amb
      val nv = Vector.length (#vars sp)
      val nProj = nv - 1
      val cBdg = toCommAlgBudget bdg
    in
      if not (Scheme.equal bdg (#scheme f, #scheme g)) then MathError.Decided false
      else
        case fullModule bdg f of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided mf0 =>
            (case fullModule bdg g of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided mg0 =>
                 (case asMinimalQuotient (cBdg, fctx, sp, mf0) of
                    MathError.Undetermined u => MathError.Undetermined u
                  | MathError.Decided (mf, resF) =>
                      (case asMinimalQuotient (cBdg, fctx, sp, mg0) of
                         MathError.Undetermined u => MathError.Undetermined u
                       | MathError.Decided (mg, resG) =>
                           let
                             val hpF = hilbertPolyFromRes (nProj, resF)
                             val hpG = hilbertPolyFromRes (nProj, resG)
                           in
                             if hpF <> hpG orelse not (equalBetti (#betti resF, #betti resG)) then
                               MathError.Decided false
                             else
                               let
                                 val shF = PModule.shifts mf
                                 val shG = PModule.shifts mg
                                 val relsF = PModule.relations mf
                                 val relsG = PModule.relations mg
                                 val p0 = Vector.length shF
                                 val p1 = List.length relsF
                                 val q0 = Vector.length shG
                                 val q1 = List.length relsG
                               in
                                 if p0 = 0 andalso q0 = 0 then MathError.Decided true
                                 else if p0 <> q0 then MathError.Decided false
                                 else
                                   let
                                     val homAmbSh =
                                       Vector.tabulate (p0 * q0, fn idx =>
                                         Vector.sub (shG, idx mod q0) - Vector.sub (shF, idx div q0))
                                     (* Compute explicit module homomorphisms Hom_S(mf, mg) as p0 x q0 matrices *)
                                     val zRowsDec =
                                       if p1 = 0 then
                                         let
                                           val zP = MPoly.zero sp
                                           val oneP = MPoly.const rCtx (sp, #one rCtx)
                                         in
                                           MathError.Decided (List.tabulate (p0 * q0, fn i =>
                                             Vector.tabulate (p0 * q0, fn j => if i = j then oneP else zP)))
                                         end
                                       else
                                         let
                                           val matA = Vector.fromList relsF
                                           val matAT = matTranspose (p1, p0, matA)
                                           val topBlock = kronRightId sp (p0, p1, matAT, q0)
                                           val matB = Vector.fromList relsG
                                           val botBlock =
                                             Vector.map (Vector.map (fn p => MPoly.neg rCtx p))
                                               (kronLeftId sp (p1, q1, q0, matB))
                                           val stacked =
                                             Vector.foldr (op ::) (Vector.foldr (op ::) [] botBlock) topBlock
                                           val freeTgt =
                                             PModule.free (fctx, sp, stdModOrder, Vector.tabulate (p1 * q0, fn _ => 0))
                                         in
                                           case PModule.syzygyModule cBdg (PModule.submodule (freeTgt, stacked)) of
                                             MathError.Undetermined u => MathError.Undetermined u
                                           | MathError.Decided syzMod =>
                                               MathError.Decided
                                                 (List.map (fn v =>
                                                    Vector.tabulate (p0 * q0, fn i => Vector.sub (v, i)))
                                                    (PModule.gens syzMod))
                                         end
                                   in
                                     case zRowsDec of
                                       MathError.Undetermined u => MathError.Undetermined u
                                     | MathError.Decided zRows =>
                                         let
                                           (* Expand to all degree-0 homomorphisms C : F_0(mf) -> F_0(mg) *)
                                           val deg0Maps : 'a PModule.mod_elt list =
                                             List.concat (List.map (fn z =>
                                               if isZeroModElt z then []
                                               else
                                                 let val d = weightedDegOfVec (z, homAmbSh) in
                                                   if d > 0 then []
                                                   else if d = 0 then [z]
                                                   else
                                                     List.map (fn m =>
                                                       let val pM = MPoly.fromTerms rCtx (sp, [(#one rCtx, m)]) in
                                                         Vector.map (fn q => MPoly.mul rCtx (pM, q)) z
                                                       end) (enumMonosOfDegree (nv, ~d))
                                                 end) zRows)

                                           fun isSurjectiveHom (flatMat : 'a PModule.mod_elt) : bool =
                                             let
                                               val imgRows =
                                                 List.tabulate (p0, fn r =>
                                                   Vector.tabulate (q0, fn c =>
                                                     Vector.sub (flatMat, r * q0 + c)))
                                             in
                                               PModule.isZero cBdg (PModule.quotient (mg, imgRows))
                                             end

                                           fun addVecs (a, b) =
                                             Vector.tabulate (p0 * q0, fn i =>
                                               MPoly.add rCtx (Vector.sub (a, i), Vector.sub (b, i)))

                                           fun scaleVec (c, v) =
                                             Vector.map (fn p => MPoly.scale rCtx (c, p)) v

                                           fun linearComb (coeffs : int list, vs : 'a PModule.mod_elt list) =
                                             let
                                               val zeroV = Vector.tabulate (p0 * q0, fn _ => MPoly.zero sp)
                                             in
                                               ListPair.foldl (fn (ci, vi, acc) =>
                                                 addVecs (acc, scaleVec (#fromInt rCtx (IntInf.fromInt ci), vi)))
                                                 zeroV (coeffs, vs)
                                             end

                                           val nD0 = List.length deg0Maps
                                         in
                                           if nD0 = 0 then MathError.Decided false
                                           else if List.exists isSurjectiveHom deg0Maps then
                                             MathError.Decided true
                                           else if nD0 = 1 then MathError.Decided false
                                           else
                                             (* Try deterministic full and Vandermonde combinations for higher-rank sheaves *)
                                             let
                                               val combos = [
                                                 linearComb (List.tabulate (nD0, fn _ => 1), deg0Maps),
                                                 linearComb (List.tabulate (nD0, fn i => i + 1), deg0Maps),
                                                 linearComb (List.tabulate (nD0, fn i => (i + 1) * (i + 1)), deg0Maps),
                                                 linearComb (List.tabulate (nD0, fn i => if i mod 2 = 0 then i + 1 else ~(i + 2)), deg0Maps)
                                               ]
                                             in
                                               MathError.Decided (List.exists isSurjectiveHom combos)
                                             end
                                         end
                                   end
                               end
                           end)))
    end
end
