(* Polynomial morphisms and rational maps between algebraic schemes:
   multi-chart defining equations, canonical point evaluation, diagrammatic
   composition with GCD simplification, base loci, graph closures, images,
   pullbacks, chart extension via graph syzygies, birational inverses, and
   first-class `MathMap.hom` adapters.

   Implements: SCHEME_MAP where type 'a scheme = 'a Scheme.scheme *)

structure SchemeMap :> SCHEME_MAP where type 'a scheme = 'a Scheme.scheme =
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
  type 'a point = 'a vector

  datatype map_kind =
      Morphism
    | RationalMap
    | Isomorphism
    | Automorphism

  type 'a scheme_map = {
    domain : 'a scheme,
    codomain : 'a scheme,
    charts : 'a MPoly.mpoly vector list,
    kind : map_kind,
    inverseChartsOpt : 'a MPoly.mpoly vector list option
  }

  (* ---- Local budget and ambient helpers ---- *)

  fun validateBudget (bdg : budget, oper : string) : unit =
    if #maxAmbientDim bdg < 0 orelse #maxDegree bdg < 0 orelse #maxBasisSize bdg < 0
       orelse #maxBlowupSteps bdg < 0 orelse #maxTwistRange bdg < 0 orelse #maxPoints bdg < 0
       orelse #maxPrecisionBits bdg < 0 orelse #maxQuadratureNodes bdg < 0
       orelse #maxFanCones bdg < 0
    then
      MathError.raiseError (MathError.Domain, oper, "scheme budget limits must be non-negative")
    else ()

  fun toCommAlgBudget (bdg : budget) : PolyIdeal.budget =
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

  fun requireDecided (oper : string, dec : ('a, 'p) MathError.decision) : 'a =
    case dec of
      MathError.Decided v => v
    | MathError.Undetermined {reason, ...} =>
        MathError.raiseError (MathError.Budget, oper, reason)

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

  fun sameBaseField (a1 : 'a Scheme.ambient, a2 : 'a Scheme.ambient) : bool =
    let
      val r1 = #ring (Scheme.ambientField a1)
      val r2 = #ring (Scheme.ambientField a2)
    in
      #characteristic r1 = #characteristic r2 andalso #name r1 = #name r2
    end

  fun numVarsOf (amb : 'a Scheme.ambient) : int =
    Vector.length (#vars (Scheme.ambientRingSpec amb))

  fun projBlocksOf (amb : 'a Scheme.ambient) : (int * int) list =
    case Scheme.ambientKind amb of
      Scheme.Affine _ => []
    | Scheme.Projective n => [(0, n + 1)]
    | Scheme.WeightedProjective ws => [(0, Vector.length ws)]
    | Scheme.ProductProjective dims =>
        let
          val r = Vector.length dims
          fun go (b, off, acc) =
            if b >= r then List.rev acc
            else
              let val sz = Vector.sub (dims, b) + 1 in
                go (b + 1, off + sz, (off, sz) :: acc)
              end
        in
          go (0, 0, [])
        end

  fun weightedDot (w : int vector, m : MPoly.mono) : int =
    let
      val n = Vector.length w
      fun go (i, acc) =
        if i >= n then acc else go (i + 1, acc + Vector.sub (w, i) * Vector.sub (m, i))
    in
      go (0, 0)
    end

  fun isHomogeneousForGradings (gradings : int vector list, p : 'a MPoly.mpoly) : bool =
    case (gradings, MPoly.toTerms p) of
      ([], _) => true
    | (_, []) => true
    | (gs, (_, m0) :: rest) =>
        List.all (fn w =>
          let val d0 = weightedDot (w, m0) in
            List.all (fn (_, m) => weightedDot (w, m) = d0) rest
          end) gs

  fun multiDegOfPoly (gradings : int vector list, p : 'a MPoly.mpoly) : int list option =
    case MPoly.toTerms p of
      [] => NONE
    | (_, m0) :: _ => SOME (List.map (fn w => weightedDot (w, m0)) gradings)

  fun equalIntList ([], []) = true
    | equalIntList (x :: xs, y :: ys) = x = y andalso equalIntList (xs, ys)
    | equalIntList _ = false

  fun validateChart (oper : string, src : 'a scheme, dst : 'a scheme, eqs : 'a MPoly.mpoly vector) : unit =
    let
      val srcAmb = Scheme.ambientOf src
      val dstAmb = Scheme.ambientOf dst
      val () =
        if sameBaseField (srcAmb, dstAmb) then ()
        else MathError.raiseError (MathError.RingMismatch, oper,
               "domain and codomain schemes have different base fields")
      val dstNV = numVarsOf dstAmb
      val () =
        if Vector.length eqs = dstNV then ()
        else MathError.raiseError (MathError.DimensionMismatch, oper,
               "number of defining equations must equal codomain coordinate count")
      val srcSp = Scheme.ambientRingSpec srcAmb
      val () =
        Vector.app (fn f =>
          if equalSpec (MPoly.spec f, srcSp) then ()
          else MathError.raiseError (MathError.RingMismatch, oper,
                 "defining equation polynomial does not belong to domain coordinate ring")) eqs
      val srcGradings = Scheme.ambientGradings srcAmb
      val () =
        if List.null srcGradings then ()
        else
          Vector.app (fn f =>
            if isHomogeneousForGradings (srcGradings, f) then ()
            else MathError.raiseError (MathError.Domain, oper,
                   "defining equation must be homogeneous with respect to domain gradings")) eqs
    in
      case Scheme.ambientKind dstAmb of
        Scheme.Affine _ =>
          if List.null srcGradings then ()
          else
            (* Polynomials from projective space to affine space must have degree 0 *)
            Vector.app (fn f =>
              case multiDegOfPoly (srcGradings, f) of
                NONE => ()
              | SOME ds =>
                  if List.all (fn d => d = 0) ds then ()
                  else MathError.raiseError (MathError.Domain, oper,
                         "polynomial map from projective to affine space must have degree 0")) eqs
      | Scheme.Projective _ =>
          let
            val nzPolys =
              List.filter (fn f => not (MPoly.isZero f)) (Vector.foldr (op ::) [] eqs)
          in
            if List.null nzPolys then
              MathError.raiseError (MathError.Domain, oper,
                "defining equations into projective space cannot all be zero")
            else if List.null srcGradings then ()
            else
              let val d0 = Option.valOf (multiDegOfPoly (srcGradings, List.hd nzPolys)) in
                List.app (fn f =>
                  if equalIntList (Option.valOf (multiDegOfPoly (srcGradings, f)), d0) then ()
                  else MathError.raiseError (MathError.Domain, oper,
                         "defining equations into projective space must share a common degree")) (List.tl nzPolys)
              end
          end
      | Scheme.ProductProjective _ =>
          List.app (fn (off, sz) =>
            let
              val blockPolys =
                List.filter (fn f => not (MPoly.isZero f))
                  (List.tabulate (sz, fn k => Vector.sub (eqs, off + k)))
            in
              if List.null blockPolys then
                MathError.raiseError (MathError.Domain, oper,
                  "defining equations for a projective factor cannot all be zero")
              else if List.null srcGradings then ()
              else
                let val d0 = Option.valOf (multiDegOfPoly (srcGradings, List.hd blockPolys)) in
                  List.app (fn f =>
                    if equalIntList (Option.valOf (multiDegOfPoly (srcGradings, f)), d0) then ()
                    else MathError.raiseError (MathError.Domain, oper,
                           "defining equations in each projective factor must share a common degree"))
                    (List.tl blockPolys)
                end
            end) (projBlocksOf dstAmb)
      | Scheme.WeightedProjective ws =>
          let
            val nzIdx =
              List.filter (fn i => not (MPoly.isZero (Vector.sub (eqs, i))))
                (List.tabulate (dstNV, fn i => i))
          in
            if List.null nzIdx then
              MathError.raiseError (MathError.Domain, oper,
                "defining equations into weighted projective space cannot all be zero")
            else if List.null srcGradings then ()
            else
              (* Every nonzero f_i must have multi-degree proportional to w_i: d(f_i) / w_i constant *)
              let
                val i0 = List.hd nzIdx
                val w0 = Vector.sub (ws, i0)
                val d0 = Option.valOf (multiDegOfPoly (srcGradings, Vector.sub (eqs, i0)))
              in
                List.app (fn i =>
                  let
                    val wi = Vector.sub (ws, i)
                    val di = Option.valOf (multiDegOfPoly (srcGradings, Vector.sub (eqs, i)))
                    val ok = ListPair.all (fn (a, b) => a * wi = b * w0) (d0, di)
                  in
                    if ok then ()
                    else MathError.raiseError (MathError.Domain, oper,
                           "defining equations into weighted projective space must have degrees proportional to weights")
                  end) (List.tl nzIdx)
              end
          end
    end

  (* Cross-ring polynomial substitution: evaluates `p` (in any ring) at `replacements` (in `targetSp`) *)
  fun evalPolyAtMPolys (rCtx : 'a RingCtx.ring_ctx, targetSp : MPoly.ring_spec)
        (p : 'a MPoly.mpoly, replacements : 'a MPoly.mpoly vector) : 'a MPoly.mpoly =
    let
      val terms = MPoly.toTerms p
    in
      if List.null terms then MPoly.zero targetSp
      else
        let
          val nIn = Vector.length replacements
          val maxExps = Array.array (nIn, 0)
          val () =
            List.app (fn (_, m) =>
              let
                fun scan i =
                  if i >= nIn then ()
                  else
                    (if Vector.sub (m, i) > Array.sub (maxExps, i) then
                       Array.update (maxExps, i, Vector.sub (m, i))
                     else ();
                     scan (i + 1))
              in
                scan 0
              end) terms
          val oneP = MPoly.const rCtx (targetSp, #one rCtx)
          val powTables =
            Vector.tabulate (nIn, fn i =>
              let
                val me = Array.sub (maxExps, i)
                val rep = Vector.sub (replacements, i)
                val arr = Array.array (me + 1, oneP)
                fun fill e =
                  if e > me then ()
                  else (Array.update (arr, e, MPoly.mul rCtx (Array.sub (arr, e - 1), rep)); fill (e + 1))
                val () = if me >= 1 then fill 1 else ()
              in
                Array.vector arr
              end)
          fun evalMono (m : MPoly.mono) : 'a MPoly.mpoly =
            let
              fun go (i, acc) =
                if i >= nIn then acc
                else
                  let val e = Vector.sub (m, i) in
                    if e = 0 then go (i + 1, acc)
                    else go (i + 1, MPoly.mul rCtx (acc, Vector.sub (Vector.sub (powTables, i), e)))
                  end
            in
              go (0, oneP)
            end
        in
          List.foldl (fn ((c, m), acc) =>
            MPoly.add rCtx (acc, MPoly.scale rCtx (c, evalMono m))) (MPoly.zero targetSp) terms
        end
    end

  (* Simplify a chart by dividing out common polynomial GCD within each ordinary projective block *)
  fun simplifyChart (fctx : 'a RingCtx.field_ctx, dstAmb : 'a Scheme.ambient,
                     eqs : 'a MPoly.mpoly vector) : 'a MPoly.mpoly vector =
    let
      val rCtx = #ring fctx
      fun simplifyRange (arr : 'a MPoly.mpoly array, off : int, sz : int) : unit =
        let
          val nz =
            List.filter (fn p => not (MPoly.isZero p))
              (List.tabulate (sz, fn k => Array.sub (arr, off + k)))
        in
          case nz of
            [] => ()
          | p0 :: rest =>
              let
                val g = List.foldl (fn (p, acc) => MPoly.gcdField fctx (acc, p)) p0 rest
              in
                if MPoly.isZero g orelse MPoly.totalDegree g <= 0 then ()
                else
                  let
                    fun divK k =
                      if k >= sz then ()
                      else
                        let val pk = Array.sub (arr, off + k) in
                          if MPoly.isZero pk then divK (k + 1)
                          else
                            (case MPoly.exactDivField fctx (pk, g) of
                               SOME q => (Array.update (arr, off + k, q); divK (k + 1))
                             | NONE => divK (k + 1))
                        end
                  in
                    divK 0
                  end
              end
        end
    in
      case Scheme.ambientKind dstAmb of
        Scheme.Projective _ =>
          let
            val arr = Array.tabulate (Vector.length eqs, fn i => Vector.sub (eqs, i))
            val () = simplifyRange (arr, 0, Vector.length eqs)
          in
            Array.vector arr
          end
      | Scheme.ProductProjective _ =>
          let
            val arr = Array.tabulate (Vector.length eqs, fn i => Vector.sub (eqs, i))
            val () = List.app (fn (off, sz) => simplifyRange (arr, off, sz)) (projBlocksOf dstAmb)
          in
            Array.vector arr
          end
      | Scheme.WeightedProjective ws =>
          if Vector.all (fn w => w = 1) ws then
            let
              val arr = Array.tabulate (Vector.length eqs, fn i => Vector.sub (eqs, i))
              val () = simplifyRange (arr, 0, Vector.length eqs)
            in
              Array.vector arr
            end
          else eqs
      | Scheme.Affine _ => eqs
    end

  fun freshVarNames (existing : string vector, prefix : string, count : int) : string list =
    let
      val n = Vector.length existing
      fun inExisting name =
        let fun go i = i < n andalso (Vector.sub (existing, i) = name orelse go (i + 1)) in
          go 0
        end
      fun gen (k, idx, acc) =
        if k <= 0 then List.rev acc
        else
          let val cand = prefix ^ Int.toString idx in
            if inExisting cand orelse List.exists (fn s => s = cand) acc then
              gen (k, idx + 1, acc)
            else gen (k - 1, idx + 1, cand :: acc)
          end
    in
      gen (count, 0, [])
    end

  (* ---- Constructors and inspection ---- *)

  fun create (src : 'a scheme, dst : 'a scheme, eqs : 'a MPoly.mpoly vector) : 'a scheme_map =
    let
      val () = validateChart ("SchemeMap.create", src, dst, eqs)
      val k =
        if Scheme.isAffine src andalso Scheme.isAffine dst then Morphism
        else RationalMap
    in
      {domain = src, codomain = dst, charts = [eqs], kind = k, inverseChartsOpt = NONE}
    end

  fun createWithInverse (src : 'a scheme, dst : 'a scheme,
                         fwd : 'a MPoly.mpoly vector, bwd : 'a MPoly.mpoly vector) : 'a scheme_map =
    let
      val () = validateChart ("SchemeMap.createWithInverse", src, dst, fwd)
      val () = validateChart ("SchemeMap.createWithInverse", dst, src, bwd)
      val k =
        if equalAmbient (Scheme.ambientOf src, Scheme.ambientOf dst) then Automorphism
        else Isomorphism
    in
      {
        domain = src,
        codomain = dst,
        charts = [fwd],
        kind = k,
        inverseChartsOpt = SOME [bwd]
      }
    end

  fun createWithCharts (src : 'a scheme, dst : 'a scheme, charts : 'a MPoly.mpoly vector list)
        : 'a scheme_map =
    if List.null charts then
      MathError.raiseError (MathError.Domain, "SchemeMap.createWithCharts",
        "chart list must be non-empty")
    else
      let
        val () = List.app (fn c => validateChart ("SchemeMap.createWithCharts", src, dst, c)) charts
        val k =
          if Scheme.isAffine src andalso Scheme.isAffine dst then Morphism
          else RationalMap
      in
        {domain = src, codomain = dst, charts = charts, kind = k, inverseChartsOpt = NONE}
      end

  fun identity (x : 'a scheme) : 'a scheme_map =
    let
      val amb = Scheme.ambientOf x
      val rCtx = #ring (Scheme.ambientField amb)
      val sp = Scheme.ambientRingSpec amb
      val nv = numVarsOf amb
      val eqs = Vector.tabulate (nv, fn i => MPoly.var rCtx (sp, i))
    in
      {
        domain = x,
        codomain = x,
        charts = [eqs],
        kind = Automorphism,
        inverseChartsOpt = SOME [eqs]
      }
    end

  fun inclusion (sub : 'a scheme, sup : 'a scheme) : 'a scheme_map =
    let
      val srcAmb = Scheme.ambientOf sub
      val dstAmb = Scheme.ambientOf sup
      val () =
        if equalAmbient (srcAmb, dstAmb) then ()
        else MathError.raiseError (MathError.RingMismatch, "SchemeMap.inclusion",
               "inclusion requires schemes in the same ambient space")
      val rCtx = #ring (Scheme.ambientField srcAmb)
      val sp = Scheme.ambientRingSpec srcAmb
      val nv = numVarsOf srcAmb
      val eqs = Vector.tabulate (nv, fn i => MPoly.var rCtx (sp, i))
    in
      {domain = sub, codomain = sup, charts = [eqs], kind = Morphism, inverseChartsOpt = NONE}
    end

  fun projection (src : 'a scheme, dst : 'a scheme, coords : int vector) : 'a scheme_map =
    let
      val srcAmb = Scheme.ambientOf src
      val dstAmb = Scheme.ambientOf dst
      val srcNV = numVarsOf srcAmb
      val dstNV = numVarsOf dstAmb
      val () =
        if Vector.length coords = dstNV then ()
        else MathError.raiseError (MathError.DimensionMismatch, "SchemeMap.projection",
               "projection coordinate index count must match codomain")
      val () =
        Vector.app (fn idx =>
          if idx >= 0 andalso idx < srcNV then ()
          else MathError.raiseError (MathError.Domain, "SchemeMap.projection",
                 "projection coordinate index out of range")) coords
      val rCtx = #ring (Scheme.ambientField srcAmb)
      val srcSp = Scheme.ambientRingSpec srcAmb
      val eqs = Vector.map (fn idx => MPoly.var rCtx (srcSp, idx)) coords
    in
      create (src, dst, eqs)
    end

  fun domain (phi : 'a scheme_map) : 'a scheme = #domain phi
  fun codomain (phi : 'a scheme_map) : 'a scheme = #codomain phi
  fun definingEquations (phi : 'a scheme_map) : 'a MPoly.mpoly vector = List.hd (#charts phi)
  fun allCharts (phi : 'a scheme_map) : 'a MPoly.mpoly vector list = #charts phi
  fun mapKind (phi : 'a scheme_map) : map_kind = #kind phi

  (* ---- Evaluation, composition, pullbackPoly, restriction ---- *)

  fun normalizeProjPoint (fctx : 'a RingCtx.field_ctx, amb : 'a Scheme.ambient, pt : 'a point) : 'a point =
    let
      val rCtx = #ring fctx
      val nv = Vector.length pt
      val blocks = projBlocksOf amb
    in
      case Scheme.ambientKind amb of
        Scheme.Affine _ => pt
      | Scheme.WeightedProjective ws =>
          if not (Vector.all (fn w => w = 1) ws) then pt
          else
            let
              fun findNz i =
                if i >= nv then ~1
                else if not (#isZero rCtx (Vector.sub (pt, i))) then i
                else findNz (i + 1)
              val piv = findNz 0
            in
              if piv < 0 then pt
              else
                let val invP = #inv fctx (Vector.sub (pt, piv)) in
                  Vector.map (fn c => #mul rCtx (c, invP)) pt
                end
            end
      | _ =>
          let
            val arr = Array.tabulate (nv, fn i => Vector.sub (pt, i))
            val () =
              List.app (fn (off, sz) =>
                let
                  fun findNz k =
                    if k >= sz then ~1
                    else if not (#isZero rCtx (Array.sub (arr, off + k))) then k
                    else findNz (k + 1)
                  val piv = findNz 0
                in
                  if piv >= 0 then
                    let val invP = #inv fctx (Array.sub (arr, off + piv)) in
                      let
                        fun scaleAll k =
                          if k >= sz then ()
                          else (Array.update (arr, off + k, #mul rCtx (Array.sub (arr, off + k), invP));
                                scaleAll (k + 1))
                      in
                        scaleAll 0
                      end
                    end
                  else ()
                end) blocks
          in
            Array.vector arr
          end
    end

  fun isValidTargetPoint (rCtx : 'a RingCtx.ring_ctx, dstAmb : 'a Scheme.ambient, pt : 'a point) : bool =
    List.all (fn (off, sz) =>
      let
        fun hasNz k =
          if k >= sz then false
          else if not (#isZero rCtx (Vector.sub (pt, off + k))) then true
          else hasNz (k + 1)
      in
        hasNz 0
      end) (projBlocksOf dstAmb)

  fun evaluate (phi : 'a scheme_map, pt : 'a point) : 'a point option =
    let
      val srcAmb = Scheme.ambientOf (#domain phi)
      val dstAmb = Scheme.ambientOf (#codomain phi)
      val fctx = Scheme.ambientField srcAmb
      val rCtx = #ring fctx
      val () =
        if Vector.length pt = numVarsOf srcAmb then ()
        else MathError.raiseError (MathError.DimensionMismatch, "SchemeMap.evaluate",
               "point length does not match domain ambient space")
      fun tryCharts [] = NONE
        | tryCharts (c :: rest) =
            let val img = Vector.map (fn f => MPoly.eval rCtx (f, pt)) c in
              if isValidTargetPoint (rCtx, dstAmb, img) then
                SOME (normalizeProjPoint (fctx, dstAmb, img))
              else tryCharts rest
            end
    in
      tryCharts (#charts phi)
    end

  fun evaluateExn (phi : 'a scheme_map, pt : 'a point) : 'a point =
    case evaluate (phi, pt) of
      SOME q => q
    | NONE =>
        MathError.raiseError (MathError.Domain, "SchemeMap.evaluateExn",
          "point lies in the base locus of the rational map")

  fun pullbackPoly (phi : 'a scheme_map, f : 'a MPoly.mpoly) : 'a MPoly.mpoly =
    let
      val srcAmb = Scheme.ambientOf (#domain phi)
      val dstAmb = Scheme.ambientOf (#codomain phi)
      val () =
        if equalSpec (MPoly.spec f, Scheme.ambientRingSpec dstAmb) then ()
        else MathError.raiseError (MathError.RingMismatch, "SchemeMap.pullbackPoly",
               "polynomial does not belong to codomain coordinate ring")
      val rCtx = #ring (Scheme.ambientField srcAmb)
      val srcSp = Scheme.ambientRingSpec srcAmb
    in
      evalPolyAtMPolys (rCtx, srcSp) (f, definingEquations phi)
    end

  fun chartIsNonDegenerate (dstAmb : 'a Scheme.ambient, eqs : 'a MPoly.mpoly vector) : bool =
    case Scheme.ambientKind dstAmb of
      Scheme.Affine _ => true
    | _ =>
        List.all (fn (off, sz) =>
          let
            fun hasNz k =
              if k >= sz then false
              else if not (MPoly.isZero (Vector.sub (eqs, off + k))) then true
              else hasNz (k + 1)
          in
            hasNz 0
          end) (projBlocksOf dstAmb)

  fun composeChartLists (fctx : 'a RingCtx.field_ctx, srcSp : MPoly.ring_spec,
                         dstAmb : 'a Scheme.ambient,
                         cs1 : 'a MPoly.mpoly vector list,
                         cs2 : 'a MPoly.mpoly vector list) : 'a MPoly.mpoly vector list =
    let
      val rCtx = #ring fctx
      val raw =
        List.concat (List.map (fn c2 =>
          List.mapPartial (fn c1 =>
            let
              val comp = Vector.map (fn g => evalPolyAtMPolys (rCtx, srcSp) (g, c1)) c2
            in
              if chartIsNonDegenerate (dstAmb, comp) then
                SOME (simplifyChart (fctx, dstAmb, comp))
              else NONE
            end) cs1) cs2)
    in
      raw
    end

  fun compose (phi : 'a scheme_map, psi : 'a scheme_map) : 'a scheme_map =
    let
      val srcAmb = Scheme.ambientOf (#domain phi)
      val midAmb1 = Scheme.ambientOf (#codomain phi)
      val midAmb2 = Scheme.ambientOf (#domain psi)
      val dstAmb = Scheme.ambientOf (#codomain psi)
      val () =
        if equalAmbient (midAmb1, midAmb2) then ()
        else MathError.raiseError (MathError.RingMismatch, "SchemeMap.compose",
               "codomain of first map does not match domain of second map")
      val fctx = Scheme.ambientField srcAmb
      val srcSp = Scheme.ambientRingSpec srcAmb
      val newCharts = composeChartLists (fctx, srcSp, dstAmb, #charts phi, #charts psi)
      val () =
        if List.null newCharts then
          MathError.raiseError (MathError.Domain, "SchemeMap.compose",
            "composition of rational maps is everywhere undefined")
        else ()
      val invOpt =
        case (#inverseChartsOpt phi, #inverseChartsOpt psi) of
          (SOME inv1, SOME inv2) =>
            let
              val dstSp = Scheme.ambientRingSpec dstAmb
              val compInv = composeChartLists (fctx, dstSp, srcAmb, inv2, inv1)
            in
              if List.null compInv then NONE else SOME compInv
            end
        | _ => NONE
      val k =
        case invOpt of
          SOME _ =>
            if equalAmbient (srcAmb, dstAmb) then Automorphism else Isomorphism
        | NONE =>
            (case (#kind phi, #kind psi) of
               (Morphism, Morphism) => Morphism
             | _ => RationalMap)
    in
      {
        domain = #domain phi,
        codomain = #codomain psi,
        charts = newCharts,
        kind = k,
        inverseChartsOpt = invOpt
      }
    end

  fun restriction (phi : 'a scheme_map, newSrc : 'a scheme, newDst : 'a scheme) : 'a scheme_map =
    let
      val () =
        if equalAmbient (Scheme.ambientOf (#domain phi), Scheme.ambientOf newSrc) then ()
        else MathError.raiseError (MathError.RingMismatch, "SchemeMap.restriction",
               "restricted domain must lie in the same ambient space")
      val () =
        if equalAmbient (Scheme.ambientOf (#codomain phi), Scheme.ambientOf newDst) then ()
        else MathError.raiseError (MathError.RingMismatch, "SchemeMap.restriction",
               "restricted codomain must lie in the same ambient space")
      val k =
        case #kind phi of
          Morphism => Morphism
        | _ => RationalMap
    in
      {
        domain = newSrc,
        codomain = newDst,
        charts = #charts phi,
        kind = k,
        inverseChartsOpt = NONE
      }
    end

  (* ---- Base locus, regularity, and map equality ---- *)

  fun chartBaseIdeal (bdg : budget, srcAmb : 'a Scheme.ambient, dstAmb : 'a Scheme.ambient,
                      satSrc : 'a PolyIdeal.ideal, chart : 'a MPoly.mpoly vector)
        : ('a PolyIdeal.ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val fctx = Scheme.ambientField srcAmb
      val rCtx = #ring fctx
      val cBdg = toCommAlgBudget bdg
      val srcRing = PolyIdeal.ringOf satSrc
      val blocks = projBlocksOf dstAmb
    in
      if List.null blocks then
        MathError.Decided (PolyIdeal.fromGroebnerBasis (srcRing, [GroebnerCtx.one rCtx srcRing]))
      else
        let
          fun blockIdeal (off, sz) =
            let
              val eqList = List.tabulate (sz, fn k => Vector.sub (chart, off + k))
            in
              PolyIdeal.add fctx (satSrc, PolyIdeal.fromGens fctx (srcRing, eqList))
            end
          val bIdeals = List.map blockIdeal blocks
          fun interAll ([], acc) = MathError.Decided acc
            | interAll (idl :: rest, acc) =
                (case PolyIdeal.intersect cBdg fctx (acc, idl) of
                   MathError.Undetermined u => MathError.Undetermined u
                 | MathError.Decided next => interAll (rest, next))
        in
          interAll (List.tl bIdeals, List.hd bIdeals)
        end
    end

  fun baseLocus (bdg : budget) (phi : 'a scheme_map)
        : ('a scheme, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "SchemeMap.baseLocus")
      val src = #domain phi
      val srcAmb = Scheme.ambientOf src
      val dstAmb = Scheme.ambientOf (#codomain phi)
      val fctx = Scheme.ambientField srcAmb
    in
      if Scheme.isAffineAmbient dstAmb then
        MathError.Decided (Scheme.emptyScheme srcAmb)
      else
        case Scheme.saturatedIdeal bdg src of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided satSrc =>
            let
              fun sumCharts ([], accId) =
                    let val baseRaw = Scheme.fromIdeal (srcAmb, accId) in
                      case Scheme.saturatedIdeal bdg baseRaw of
                        MathError.Undetermined u => MathError.Undetermined u
                      | MathError.Decided satBase =>
                          MathError.Decided (Scheme.fromIdeal (srcAmb, satBase))
                    end
                | sumCharts (c :: rest, accId) =
                    (case chartBaseIdeal (bdg, srcAmb, dstAmb, satSrc, c) of
                       MathError.Undetermined u => MathError.Undetermined u
                     | MathError.Decided cId => sumCharts (rest, PolyIdeal.add fctx (accId, cId)))
            in
              sumCharts (#charts phi, satSrc)
            end
    end

  fun isRegular (bdg : budget) (phi : 'a scheme_map) : bool =
    let
      val () = validateBudget (bdg, "SchemeMap.isRegular")
      val bl = requireDecided ("SchemeMap.isRegular", baseLocus bdg phi)
    in
      Scheme.isEmpty bdg bl
    end

  fun equal (bdg : budget) (phi : 'a scheme_map, psi : 'a scheme_map) : bool =
    let
      val () = validateBudget (bdg, "SchemeMap.equal")
      val src1 = #domain phi
      val src2 = #domain psi
      val dst1 = #codomain phi
      val dst2 = #codomain psi
      val srcAmb = Scheme.ambientOf src1
      val dstAmb = Scheme.ambientOf dst1
    in
      if not (equalAmbient (srcAmb, Scheme.ambientOf src2))
         orelse not (equalAmbient (dstAmb, Scheme.ambientOf dst2))
      then false
      else if not (Scheme.equal bdg (src1, src2))
              orelse not (Scheme.equal bdg (dst1, dst2))
      then false
      else
        let
          val fctx = Scheme.ambientField srcAmb
          val rCtx = #ring fctx
          val cBdg = toCommAlgBudget bdg
          val satSrc = requireDecided ("SchemeMap.equal", Scheme.saturatedIdeal bdg src1)
          fun chartsAgree (c1 : 'a MPoly.mpoly vector, c2 : 'a MPoly.mpoly vector) : bool =
            case Scheme.ambientKind dstAmb of
              Scheme.Affine n =>
                List.all (fn i =>
                  PolyIdeal.isMember cBdg fctx (satSrc, MPoly.sub rCtx (Vector.sub (c1, i), Vector.sub (c2, i))))
                  (List.tabulate (n, fn i => i))
            | Scheme.WeightedProjective ws =>
                let
                  val nv = Vector.length ws
                  fun gcdI (a, b) = if b = 0 then a else gcdI (b, a mod b)
                  fun checkPairs i =
                    if i >= nv then true
                    else
                      let
                        fun inner j =
                          if j >= nv then checkPairs (i + 1)
                          else
                            let
                              val wi = Vector.sub (ws, i)
                              val wj = Vector.sub (ws, j)
                              val g = gcdI (wi, wj)
                              val ai = wj div g
                              val aj = wi div g
                              val lhs = MPoly.mul rCtx (MPoly.pow rCtx (Vector.sub (c1, i), ai),
                                                        MPoly.pow rCtx (Vector.sub (c2, j), aj))
                              val rhs = MPoly.mul rCtx (MPoly.pow rCtx (Vector.sub (c1, j), aj),
                                                        MPoly.pow rCtx (Vector.sub (c2, i), ai))
                            in
                              PolyIdeal.isMember cBdg fctx (satSrc, MPoly.sub rCtx (lhs, rhs))
                              andalso inner (j + 1)
                            end
                      in
                        inner (i + 1)
                      end
                in
                  checkPairs 0
                end
            | _ =>
                List.all (fn (off, sz) =>
                  let
                    fun checkI i =
                      if i >= sz then true
                      else
                        let
                          fun checkJ j =
                            if j >= sz then checkI (i + 1)
                            else
                              let
                                val fi = Vector.sub (c1, off + i)
                                val fj = Vector.sub (c1, off + j)
                                val gi = Vector.sub (c2, off + i)
                                val gj = Vector.sub (c2, off + j)
                                val minor = MPoly.sub rCtx (MPoly.mul rCtx (fi, gj), MPoly.mul rCtx (fj, gi))
                              in
                                PolyIdeal.isMember cBdg fctx (satSrc, minor) andalso checkJ (j + 1)
                              end
                        in
                          checkJ (i + 1)
                        end
                  in
                    checkI 0
                  end) (projBlocksOf dstAmb)
        in
          List.all (fn c1 => List.all (fn c2 => chartsAgree (c1, c2)) (#charts psi)) (#charts phi)
        end
    end

  (* ---- Graph closure, image, and pullback ---- *)

  fun buildGraphData (bdg : budget) (phi : 'a scheme_map)
        : ('a Scheme.ambient * 'a PolyIdeal.ideal * int * int, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val src = #domain phi
      val dst = #codomain phi
      val srcAmb = Scheme.ambientOf src
      val dstAmb = Scheme.ambientOf dst
      val fctx = Scheme.ambientField srcAmb
      val rCtx = #ring fctx
      val cBdg = toCommAlgBudget bdg
      val srcVars = #vars (Scheme.ambientRingSpec srcAmb)
      val dstVars0 = #vars (Scheme.ambientRingSpec dstAmb)
      val nSrc = Vector.length srcVars
      val nDst = Vector.length dstVars0
      (* Disambiguate target variable names against source variables *)
      val dstVars =
        let
          fun inSrc name =
            let fun go i = i < nSrc andalso (Vector.sub (srcVars, i) = name orelse go (i + 1)) in
              go 0
            end
          fun build (j, acc) =
            if j >= nDst then Vector.fromList (List.rev acc)
            else
              let val base = Vector.sub (dstVars0, j) in
                if not (inSrc base) andalso not (List.exists (fn s => s = base) acc) then
                  build (j + 1, base :: acc)
                else
                  let
                    val fresh = List.hd (freshVarNames (Vector.fromList (Vector.foldr (op ::) acc srcVars), "y", 1))
                  in
                    build (j + 1, fresh :: acc)
                  end
              end
        in
          build (0, [])
        end
      val eqs = definingEquations phi
    in
      case Scheme.saturatedIdeal bdg src of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided satSrc =>
          (case Scheme.saturatedIdeal bdg dst of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided satDst =>
               (case (Scheme.ambientKind srcAmb, Scheme.ambientKind dstAmb) of
                  (Scheme.Affine _, Scheme.Affine _) =>
                    let
                      val prodVars = Vector.tabulate (nSrc + nDst, fn i =>
                        if i < nSrc then Vector.sub (srcVars, i) else Vector.sub (dstVars, i - nSrc))
                      val prodAmb = Scheme.affineSpace (fctx, prodVars)
                      val prodSp = Scheme.ambientRingSpec prodAmb
                      val prodRing : GroebnerCtx.ring = {spec = prodSp, order = GroebnerCtx.GrevLex}
                      fun liftSrc p =
                        MPoly.fromTerms rCtx (prodSp,
                          List.map (fn (c, m) =>
                            (c, Vector.tabulate (nSrc + nDst, fn i => if i < nSrc then Vector.sub (m, i) else 0)))
                            (MPoly.toTerms p))
                      fun liftDst p =
                        MPoly.fromTerms rCtx (prodSp,
                          List.map (fn (c, m) =>
                            (c, Vector.tabulate (nSrc + nDst, fn i => if i >= nSrc then Vector.sub (m, i - nSrc) else 0)))
                            (MPoly.toTerms p))
                      val graphEqs =
                        List.tabulate (nDst, fn j =>
                          MPoly.sub rCtx (MPoly.var rCtx (prodSp, nSrc + j), liftSrc (Vector.sub (eqs, j))))
                      val allGens = List.map liftSrc (PolyIdeal.gens satSrc)
                                    @ List.map liftDst (PolyIdeal.gens satDst)
                                    @ graphEqs
                      val gId = PolyIdeal.fromGens fctx (prodRing, allGens)
                    in
                      case PolyIdeal.groebnerBasis cBdg fctx gId of
                        MathError.Undetermined u => MathError.Undetermined u
                      | MathError.Decided (gGb, _) => MathError.Decided (prodAmb, gGb, nSrc, nDst)
                    end
                | _ =>
                    let
                      fun projDimsOf (amb : 'a Scheme.ambient) : int list option =
                        case Scheme.ambientKind amb of
                          Scheme.Projective d => SOME [d]
                        | Scheme.ProductProjective ds => SOME (Vector.foldr (op ::) [] ds)
                        | Scheme.WeightedProjective ws =>
                            if Vector.all (fn w => w = 1) ws then SOME [Vector.length ws - 1]
                            else NONE
                        | Scheme.Affine _ => NONE
                    in
                      case (projDimsOf srcAmb, projDimsOf dstAmb) of
                        (SOME sDims, SOME dDims) =>
                          let
                            val prodVars = Vector.tabulate (nSrc + nDst, fn i =>
                              if i < nSrc then Vector.sub (srcVars, i) else Vector.sub (dstVars, i - nSrc))
                            val prodAmb = Scheme.productProjectiveSpace (fctx, prodVars, Vector.fromList (sDims @ dDims))
                            val prodSp = Scheme.ambientRingSpec prodAmb
                            val prodRing : GroebnerCtx.ring = {spec = prodSp, order = GroebnerCtx.GrevLex}
                            fun liftSrc p =
                              MPoly.fromTerms rCtx (prodSp,
                                List.map (fn (c, m) =>
                                  (c, Vector.tabulate (nSrc + nDst, fn i => if i < nSrc then Vector.sub (m, i) else 0)))
                                  (MPoly.toTerms p))
                            fun liftDst p =
                              MPoly.fromTerms rCtx (prodSp,
                                List.map (fn (c, m) =>
                                  (c, Vector.tabulate (nSrc + nDst, fn i => if i >= nSrc then Vector.sub (m, i - nSrc) else 0)))
                                  (MPoly.toTerms p))
                            val dstBlocks = projBlocksOf dstAmb
                            val minors =
                              List.concat (List.map (fn (off, sz) =>
                                let
                                  fun pairsI (i, acc) =
                                    if i >= sz then acc
                                    else
                                      let
                                        val yi = MPoly.var rCtx (prodSp, nSrc + off + i)
                                        val fi = liftSrc (Vector.sub (eqs, off + i))
                                        fun pairsJ (j, a2) =
                                          if j >= sz then pairsI (i + 1, a2)
                                          else
                                            let
                                              val yj = MPoly.var rCtx (prodSp, nSrc + off + j)
                                              val fj = liftSrc (Vector.sub (eqs, off + j))
                                              val mn = MPoly.sub rCtx (MPoly.mul rCtx (yi, fj), MPoly.mul rCtx (yj, fi))
                                            in
                                              if MPoly.isZero mn then pairsJ (j + 1, a2)
                                              else pairsJ (j + 1, mn :: a2)
                                            end
                                      in
                                        pairsJ (i + 1, acc)
                                      end
                                in
                                  pairsI (0, [])
                                end) dstBlocks)
                            val initGens = List.map liftSrc (PolyIdeal.gens satSrc)
                                           @ List.map liftDst (PolyIdeal.gens satDst)
                                           @ minors
                            val initId = PolyIdeal.fromGens fctx (prodRing, initGens)
                            (* Saturate by every target block base ideal <f_{b,0}, ..., f_{b,d_b}> *)
                            fun satByBlocks ([], curSch) =
                                  (case Scheme.saturatedIdeal bdg curSch of
                                     MathError.Undetermined u => MathError.Undetermined u
                                   | MathError.Decided satG =>
                                       MathError.Decided (prodAmb, satG, nSrc, nDst))
                              | satByBlocks ((off, sz) :: rest, curSch) =
                                  let
                                    val bGens = List.tabulate (sz, fn k => liftSrc (Vector.sub (eqs, off + k)))
                                    val bSch = Scheme.fromPolys (prodAmb, bGens)
                                  in
                                    case Scheme.difference bdg (curSch, bSch) of
                                      MathError.Undetermined u => MathError.Undetermined u
                                    | MathError.Decided nextSch => satByBlocks (rest, nextSch)
                                  end
                          in
                            satByBlocks (dstBlocks, Scheme.fromIdeal (prodAmb, initId))
                          end
                      | _ =>
                          MathError.raiseError (MathError.Unsupported, "SchemeMap.graph",
                            "graph requires affine-to-affine or ordinary/product-projective spaces")
                    end))
    end

  fun graph (bdg : budget) (phi : 'a scheme_map)
        : ('a scheme, 'a GroebnerCtx.poly list) MathError.decision =
    let val () = validateBudget (bdg, "SchemeMap.graph") in
      case buildGraphData bdg phi of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided (prodAmb, satG, _, _) =>
          MathError.Decided (Scheme.fromIdeal (prodAmb, satG))
    end

  fun imageOfSubscheme (bdg : budget) (phi : 'a scheme_map, sub : 'a scheme)
        : ('a scheme, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "SchemeMap.imageOfSubscheme")
      val srcAmb = Scheme.ambientOf (#domain phi)
      val dst = #codomain phi
      val dstAmb = Scheme.ambientOf dst
      val () =
        if equalAmbient (srcAmb, Scheme.ambientOf sub) then ()
        else MathError.raiseError (MathError.RingMismatch, "SchemeMap.imageOfSubscheme",
               "subscheme ambient does not match map domain")
      val fctx = Scheme.ambientField srcAmb
      val rCtx = #ring fctx
      val cBdg = toCommAlgBudget bdg
      val srcVars = #vars (Scheme.ambientRingSpec srcAmb)
      val dstVars0 = #vars (Scheme.ambientRingSpec dstAmb)
      val nSrc = Vector.length srcVars
      val nDst = Vector.length dstVars0
      val eqs = definingEquations phi
    in
      case Scheme.intersection bdg (#domain phi, sub) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided subOnDom =>
          (case Scheme.saturatedIdeal bdg subOnDom of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided satSub0 =>
               if PolyIdeal.isUnit cBdg fctx satSub0 then
                 MathError.Decided (Scheme.emptyScheme dstAmb)
               else
                 let
                   (* Saturate subscheme ideal by base locus of primary chart to drop components in base locus *)
                   val satSubDec =
                     if Scheme.isAffineAmbient dstAmb then MathError.Decided satSub0
                     else
                       case chartBaseIdeal (bdg, srcAmb, dstAmb, satSub0, eqs) of
                         MathError.Undetermined u => MathError.Undetermined u
                       | MathError.Decided bId =>
                           (case Scheme.difference bdg (subOnDom, Scheme.fromIdeal (srcAmb, bId)) of
                              MathError.Undetermined u => MathError.Undetermined u
                            | MathError.Decided diffSch => Scheme.saturatedIdeal bdg diffSch)
                 in
                   case satSubDec of
                     MathError.Undetermined u => MathError.Undetermined u
                   | MathError.Decided satSub =>
                       if PolyIdeal.isUnit cBdg fctx satSub then
                         MathError.Decided (Scheme.emptyScheme dstAmb)
                       else
                         let
                           val dstBlocks = projBlocksOf dstAmb
                           val numDstBlocks = List.length dstBlocks
                           (* Need tag variables t_0..t_{r-1} when:
                              - dst has >= 2 projective blocks (ProductProjective), OR
                              - src is Affine and dst is Projective/Weighted/Product *)
                           val needTags =
                             numDstBlocks >= 2
                             orelse (Scheme.isAffineAmbient srcAmb andalso numDstBlocks >= 1)
                           val nTags = if needTags then numDstBlocks else 0
                           val nElim = nSrc + nTags
                           val dstNames =
                             let
                               fun inSrc s =
                                 let fun go i = i < nSrc andalso (Vector.sub (srcVars, i) = s orelse go (i + 1)) in
                                   go 0
                                 end
                               fun build (j, acc) =
                                 if j >= nDst then List.rev acc
                                 else
                                   let val b = Vector.sub (dstVars0, j) in
                                     if not (inSrc b) andalso not (List.exists (fn x => x = b) acc) then
                                       build (j + 1, b :: acc)
                                     else
                                       let val f = List.hd (freshVarNames (Vector.fromList (Vector.foldr (op ::) acc srcVars), "y", 1)) in
                                         build (j + 1, f :: acc)
                                       end
                                   end
                             in
                               build (0, [])
                             end
                           val baseNamesVec = Vector.fromList (Vector.foldr (op ::) dstNames srcVars)
                           val tagNames = freshVarNames (baseNamesVec, "_tag", nTags)
                           val elimVars =
                             Vector.fromList ((Vector.foldr (op ::) [] srcVars) @ tagNames @ dstNames)
                           val elimSp : MPoly.ring_spec = {vars = elimVars}
                           val elimRing : GroebnerCtx.ring = {
                             spec = elimSp,
                             order = GroebnerCtx.Block (nElim, GroebnerCtx.GrevLex, GroebnerCtx.GrevLex)
                           }
                           val totalN = nElim + nDst
                           fun liftSrc p =
                             MPoly.fromTerms rCtx (elimSp,
                               List.map (fn (c, m) =>
                                 (c, Vector.tabulate (totalN, fn i => if i < nSrc then Vector.sub (m, i) else 0)))
                                 (MPoly.toTerms p))
                           val blockWeightOfDstVar : (int * int) vector =
                             case Scheme.ambientKind dstAmb of
                               Scheme.Affine _ => Vector.tabulate (nDst, fn _ => (~1, 1))
                             | Scheme.Projective _ => Vector.tabulate (nDst, fn _ => (0, 1))
                             | Scheme.WeightedProjective ws => Vector.tabulate (nDst, fn j => (0, Vector.sub (ws, j)))
                             | Scheme.ProductProjective _ =>
                                 let
                                   val arr = Array.array (nDst, (0, 1))
                                   val _ =
                                     List.foldl (fn ((off, sz), bIdx) =>
                                       let
                                         fun fill k =
                                           if k >= sz then ()
                                           else (Array.update (arr, off + k, (bIdx, 1)); fill (k + 1))
                                       in
                                         fill 0; bIdx + 1
                                       end) 0 dstBlocks
                                 in
                                   Array.vector arr
                                 end
                           val relGens =
                             List.tabulate (nDst, fn j =>
                               let
                                 val yj = MPoly.var rCtx (elimSp, nElim + j)
                                 val fj = liftSrc (Vector.sub (eqs, j))
                                 val rhs =
                                   if not needTags then fj
                                   else
                                     let
                                       val (bIdx, wj) = Vector.sub (blockWeightOfDstVar, j)
                                       val tb = MPoly.var rCtx (elimSp, nSrc + bIdx)
                                     in
                                       MPoly.mul rCtx (MPoly.pow rCtx (tb, wj), fj)
                                     end
                               in
                                 MPoly.sub rCtx (yj, rhs)
                               end)
                           val allGens = List.map liftSrc (PolyIdeal.gens satSub) @ relGens
                           val elimId0 = PolyIdeal.fromGens fctx (elimRing, allGens)
                           val elimVarIndices = List.tabulate (nElim, fn i => i)
                         in
                           case PolyIdeal.eliminate cBdg fctx (elimId0, elimVarIndices) of
                             MathError.Undetermined u => MathError.Undetermined u
                           | MathError.Decided elimId =>
                               let
                                 val dstSp = Scheme.ambientRingSpec dstAmb
                                 val imgPolys =
                                   List.map (fn p =>
                                     MPoly.fromTerms rCtx (dstSp,
                                       List.map (fn (c, m) =>
                                         (c, Vector.tabulate (nDst, fn j => Vector.sub (m, nElim + j))))
                                         (MPoly.toTerms p))) (PolyIdeal.gens elimId)
                                 val imgSchemeRaw = Scheme.fromPolys (dstAmb, imgPolys)
                               in
                                 Scheme.intersection bdg (imgSchemeRaw, dst)
                               end
                         end
                 end)
    end

  fun image (bdg : budget) (phi : 'a scheme_map)
        : ('a scheme, 'a GroebnerCtx.poly list) MathError.decision =
    imageOfSubscheme bdg (phi, #domain phi)

  fun pullback (bdg : budget) (phi : 'a scheme_map, sub : 'a scheme)
        : ('a scheme, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "SchemeMap.pullback")
      val src = #domain phi
      val srcAmb = Scheme.ambientOf src
      val dstAmb = Scheme.ambientOf (#codomain phi)
      val () =
        if equalAmbient (dstAmb, Scheme.ambientOf sub) then ()
        else MathError.raiseError (MathError.RingMismatch, "SchemeMap.pullback",
               "subscheme ambient does not match map codomain")
      val fctx = Scheme.ambientField srcAmb
      val rCtx = #ring fctx
      val srcSp = Scheme.ambientRingSpec srcAmb
      val cBdg = toCommAlgBudget bdg
    in
      case Scheme.saturatedIdeal bdg src of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided satSrc =>
          (case Scheme.saturatedIdeal bdg sub of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided satSub =>
               let
                 val srcRing = PolyIdeal.ringOf satSrc
                 val subPolys = PolyIdeal.gens satSub
                 fun pullbackOnChart (c : 'a MPoly.mpoly vector)
                       : ('a scheme, 'a GroebnerCtx.poly list) MathError.decision =
                   let
                     val pulled = List.map (fn h => evalPolyAtMPolys (rCtx, srcSp) (h, c)) subPolys
                     val rawSch = Scheme.fromIdeal (srcAmb, PolyIdeal.add fctx (satSrc, PolyIdeal.fromGens fctx (srcRing, pulled)))
                   in
                     if Scheme.isAffineAmbient dstAmb then
                       (case Scheme.saturatedIdeal bdg rawSch of
                          MathError.Undetermined u => MathError.Undetermined u
                        | MathError.Decided satPb => MathError.Decided (Scheme.fromIdeal (srcAmb, satPb)))
                     else
                       case chartBaseIdeal (bdg, srcAmb, dstAmb, satSrc, c) of
                         MathError.Undetermined u => MathError.Undetermined u
                       | MathError.Decided bId =>
                           Scheme.difference bdg (rawSch, Scheme.fromIdeal (srcAmb, bId))
                   end
                 fun combineCharts ([], accOpt) =
                       (case accOpt of
                          NONE => MathError.Decided (Scheme.emptyScheme srcAmb)
                        | SOME schAcc => MathError.Decided schAcc)
                   | combineCharts (c :: rest, accOpt) =
                       (case pullbackOnChart c of
                          MathError.Undetermined u => MathError.Undetermined u
                        | MathError.Decided pbC =>
                            (case accOpt of
                               NONE => combineCharts (rest, SOME pbC)
                             | SOME prev =>
                                 (case Scheme.union bdg (prev, pbC) of
                                    MathError.Undetermined u => MathError.Undetermined u
                                  | MathError.Decided uSch => combineCharts (rest, SOME uSch))))
               in
                 combineCharts (#charts phi, NONE)
               end)
    end

  (* ---- Syzygy extraction of linear-in-block defining charts from graph ideal ---- *)

  (* Given a graph ideal `I_Gamma` in `K[u_0..u_{nU-1}, v_0..v_{nV-1}]`, extract all
     homogeneous polynomial tuples `g_0(v), ..., g_{sz-1}(v)` (mod `satV`) defining
     the rational map on block `(offU, sz)` of `u` from `v`. *)
  fun extractChartsForBlock (bdg : budget, fctx : 'a RingCtx.field_ctx,
                             uVars : string vector, vVarsInGraph : string vector,
                             vAmb : 'a Scheme.ambient,
                             satV : 'a PolyIdeal.ideal,
                             graphGensInUV : 'a MPoly.mpoly list,
                             uOffset : int, uBlockSize : int)
        : ('a MPoly.mpoly vector list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val rCtx = #ring fctx
      val cBdg = toCommAlgBudget bdg
      val nU = Vector.length uVars
      val vSp = Scheme.ambientRingSpec vAmb
      val nV = Vector.length vVarsInGraph
      val uvVars = Vector.tabulate (nU + nV, fn i =>
        if i < nU then Vector.sub (uVars, i) else Vector.sub (vVarsInGraph, i - nU))
      val uvSp : MPoly.ring_spec = {vars = uvVars}
      val uvRing : GroebnerCtx.ring = {
        spec = uvSp,
        order = GroebnerCtx.Block (nU, GroebnerCtx.GrevLex, GroebnerCtx.GrevLex)
      }
      val uvId = PolyIdeal.fromGens fctx (uvRing, graphGensInUV)
    in
      case PolyIdeal.groebnerBasis cBdg fctx uvId of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided (_, gbUV) =>
          let
            (* Extract all GB elements that are homogeneous of degree 1 in block u[uOffset..uOffset+uBlockSize-1]
               and degree 0 in all other u variables *)
            fun asLinearRowInBlock (p : 'a MPoly.mpoly) : 'a MPoly.mpoly vector option =
              let
                val terms = MPoly.toTerms p
              in
                if List.null terms then NONE
                else
                  let
                    val buckets = Array.array (uBlockSize, [])
                    fun processTerms [] = true
                      | processTerms ((c, m) :: rest) =
                          let
                            fun checkU (i, foundIdx) =
                              if i >= nU then foundIdx
                              else
                                let val e = Vector.sub (m, i) in
                                  if e = 0 then checkU (i + 1, foundIdx)
                                  else if e = 1 andalso i >= uOffset andalso i < uOffset + uBlockSize
                                          andalso foundIdx = ~1
                                  then checkU (i + 1, i - uOffset)
                                  else ~2
                                end
                            val idx = checkU (0, ~1)
                          in
                            if idx < 0 then false
                            else
                              let val mV = Vector.tabulate (nV, fn j => Vector.sub (m, nU + j)) in
                                Array.update (buckets, idx, (c, mV) :: Array.sub (buckets, idx));
                                processTerms rest
                              end
                          end
                  in
                    if processTerms terms then
                      SOME (Vector.tabulate (uBlockSize, fn k => MPoly.fromTerms rCtx (vSp, Array.sub (buckets, k))))
                    else NONE
                  end
              end
            val linRows =
              List.mapPartial (fn g => asLinearRowInBlock (GroebnerCtx.toMPoly rCtx g)) gbUV
          in
            if List.null linRows then MathError.Decided []
            else
              let
                (* Solve A(v) * g(v) = 0 mod satV via PModule.syzygyModule:
                   stack columns of A (uBlockSize vectors in P^s) with satV * I_s *)
                val s = List.length linRows
                val rowVec = Vector.fromList linRows
                val aCols =
                  List.tabulate (uBlockSize, fn j =>
                    Vector.tabulate (s, fn i => Vector.sub (Vector.sub (rowVec, i), j)))
                val vRelPolys = PolyIdeal.gens satV
                val relCols =
                  List.concat (List.tabulate (s, fn i =>
                    List.map (fn h =>
                      Vector.tabulate (s, fn k => if k = i then h else MPoly.zero vSp)) vRelPolys))
                val mOrd = PModule.TOP GroebnerCtx.GrevLex
                val freeS = PModule.free (fctx, vSp, mOrd, Vector.tabulate (s, fn _ => 0))
                val subMod = PModule.submodule (freeS, aCols @ relCols)
              in
                case PModule.syzygyModule cBdg subMod of
                  MathError.Undetermined {reason, ...} =>
                    MathError.Undetermined {reason = reason, partial = []}
                | MathError.Decided syzMod =>
                    let
                      val vRing = PolyIdeal.ringOf satV
                      val gbV =
                        case PolyIdeal.groebnerBasis cBdg fctx satV of
                          MathError.Decided (_, gb) => gb
                        | MathError.Undetermined _ => []
                      val vGradings = Scheme.ambientGradings vAmb
                      val candCharts =
                        List.mapPartial (fn syz =>
                          let
                            val raw = Vector.tabulate (uBlockSize, fn j =>
                              let val pj = Vector.sub (syz, j) in
                                if List.null gbV then pj
                                else
                                  GroebnerCtx.toMPoly rCtx
                                    (GroebnerCtx.normalFormField fctx (GroebnerCtx.fromMPoly rCtx (vRing, pj), gbV))
                              end)
                            val nz = List.filter (fn p => not (MPoly.isZero p)) (Vector.foldr (op ::) [] raw)
                          in
                            if List.null nz then NONE
                            else if not (List.all (fn p => isHomogeneousForGradings (vGradings, p)) nz) then NONE
                            else
                              let
                                val d0 = Option.valOf (multiDegOfPoly (vGradings, List.hd nz))
                                val sameDeg =
                                  List.all (fn p => equalIntList (Option.valOf (multiDegOfPoly (vGradings, p)), d0)) (List.tl nz)
                              in
                                if not sameDeg then NONE
                                else
                                  (* Divide out common GCD *)
                                  let
                                    val g = List.foldl (fn (p, acc) => MPoly.gcdField fctx (acc, p)) (List.hd nz) (List.tl nz)
                                    val simp =
                                      if MPoly.isZero g orelse MPoly.totalDegree g <= 0 then raw
                                      else
                                        Vector.map (fn p =>
                                          if MPoly.isZero p then p
                                          else Option.getOpt (MPoly.exactDivField fctx (p, g), p)) raw
                                  in
                                    SOME simp
                                  end
                              end
                          end) (PModule.gens syzMod)
                    in
                      MathError.Decided candCharts
                    end
              end
          end
    end

  fun swapUVInPolys (rCtx : 'a RingCtx.ring_ctx, nU : int, nV : int,
                     vuSp : MPoly.ring_spec, polysUV : 'a MPoly.mpoly list) : 'a MPoly.mpoly list =
    List.map (fn p =>
      MPoly.fromTerms rCtx (vuSp,
        List.map (fn (c, m) =>
          (c, Vector.tabulate (nU + nV, fn i =>
            if i < nV then Vector.sub (m, nU + i) else Vector.sub (m, i - nV))))
          (MPoly.toTerms p))) polysUV

  fun combineBlockCharts (blockChartLists : 'a MPoly.mpoly vector list list, maxCharts : int)
        : 'a MPoly.mpoly vector list =
    let
      fun go [] = [[]]
        | go (bs :: rest) =
            let val tails = go rest in
              List.concat (List.map (fn b => List.map (fn t => b :: t) tails) bs)
            end
      val combos = go blockChartLists
      fun take (0, _) = []
        | take (_, []) = []
        | take (k, x :: xs) = x :: take (k - 1, xs)
      val capped = take (maxCharts, combos)
    in
      List.map (fn vecs =>
        Vector.fromList (List.concat (List.map (fn v => Vector.foldr (op ::) [] v) vecs))) capped
    end

  fun equalChart (rCtx : 'a RingCtx.ring_ctx) (a : 'a MPoly.mpoly vector, b : 'a MPoly.mpoly vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (MPoly.equal rCtx (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun dedupCharts (rCtx : 'a RingCtx.ring_ctx) (cs : 'a MPoly.mpoly vector list) : 'a MPoly.mpoly vector list =
    let
      fun go ([], acc) = List.rev acc
        | go (c :: rest, acc) =
            if List.exists (fn q => equalChart rCtx (c, q)) acc then go (rest, acc)
            else go (rest, c :: acc)
    in
      go (cs, [])
    end

  fun extendCharts (bdg : budget) (phi : 'a scheme_map)
        : ('a scheme_map, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "SchemeMap.extendCharts")
      val src = #domain phi
      val dst = #codomain phi
      val srcAmb = Scheme.ambientOf src
      val dstAmb = Scheme.ambientOf dst
      val fctx = Scheme.ambientField srcAmb
      val rCtx = #ring fctx
    in
      if Scheme.isAffineAmbient dstAmb orelse Scheme.isAffineAmbient srcAmb then
        MathError.Decided phi
      else
        case buildGraphData bdg phi of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided (prodAmb, satG, nSrc, nDst) =>
            (case Scheme.saturatedIdeal bdg src of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided satSrc =>
                 let
                   val prodVars = #vars (Scheme.ambientRingSpec prodAmb)
                   val dstVars = Vector.tabulate (nDst, fn j => Vector.sub (prodVars, nSrc + j))
                   val srcVars = #vars (Scheme.ambientRingSpec srcAmb)
                   val yxVars = Vector.tabulate (nDst + nSrc, fn i =>
                     if i < nDst then Vector.sub (dstVars, i) else Vector.sub (srcVars, i - nDst))
                   val yxSp : MPoly.ring_spec = {vars = yxVars}
                   val gPolysYX = swapUVInPolys (rCtx, nSrc, nDst, yxSp, PolyIdeal.gens satG)
                   val dstBlocks = projBlocksOf dstAmb
                   fun extractAll ([], acc) = MathError.Decided (List.rev acc)
                     | extractAll ((off, sz) :: rest, acc) =
                         (case extractChartsForBlock (bdg, fctx, dstVars, srcVars, srcAmb, satSrc, gPolysYX, off, sz) of
                            MathError.Undetermined u => MathError.Undetermined u
                          | MathError.Decided cs =>
                              if List.null cs then MathError.Decided []
                              else extractAll (rest, cs :: acc))
                 in
                   case extractAll (dstBlocks, []) of
                     MathError.Undetermined u => MathError.Undetermined u
                   | MathError.Decided blockLists =>
                       if List.null blockLists then MathError.Decided phi
                       else
                         let
                           val discovered = combineBlockCharts (blockLists, 16)
                           val merged = dedupCharts rCtx (#charts phi @ discovered)
                         in
                           MathError.Decided {
                             domain = src,
                             codomain = dst,
                             charts = merged,
                             kind = #kind phi,
                             inverseChartsOpt = #inverseChartsOpt phi
                           }
                         end
                 end)
    end

  fun inverseOpt (bdg : budget) (phi : 'a scheme_map)
        : ('a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "SchemeMap.inverseOpt")
      val src = #domain phi
      val dst = #codomain phi
      val srcAmb = Scheme.ambientOf src
      val dstAmb = Scheme.ambientOf dst
      val fctx = Scheme.ambientField srcAmb
      val rCtx = #ring fctx
      val cBdg = toCommAlgBudget bdg
    in
      case #inverseChartsOpt phi of
        SOME invCharts =>
          MathError.Decided (SOME {
            domain = dst,
            codomain = src,
            charts = invCharts,
            kind = #kind phi,
            inverseChartsOpt = SOME (#charts phi)
          })
      | NONE =>
          (* A birational inverse requires the map to be dominant onto its codomain *)
          (case image bdg phi of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided img =>
               if not (Scheme.equal bdg (img, dst)) then MathError.Decided NONE
               else
                 case (Scheme.ambientKind srcAmb, Scheme.ambientKind dstAmb) of
                   (Scheme.Affine nSrc, Scheme.Affine nDst) =>
                     (case buildGraphData bdg phi of
                        MathError.Undetermined u => MathError.Undetermined u
                      | MathError.Decided (prodAmb, satG, _, _) =>
                          let
                            val prodSp = Scheme.ambientRingSpec prodAmb
                            val elimRing : GroebnerCtx.ring = {
                              spec = prodSp,
                              order = GroebnerCtx.Block (nSrc, GroebnerCtx.Lex, GroebnerCtx.GrevLex)
                            }
                            val idLex = PolyIdeal.fromGens fctx (elimRing, PolyIdeal.gens satG)
                          in
                            case PolyIdeal.groebnerBasis cBdg fctx idLex of
                              MathError.Undetermined u => MathError.Undetermined u
                            | MathError.Decided (_, gbLex) =>
                                let
                                  val dstSp = Scheme.ambientRingSpec dstAmb
                                  val invArr = Array.array (nSrc, NONE : 'a MPoly.mpoly option)
                                  val () =
                                    List.app (fn g =>
                                      let
                                        val mp = GroebnerCtx.toMPoly rCtx g
                                        val terms = MPoly.toTerms mp
                                      in
                                        (* Check if `mp = c * x_k - q(y)` with no other x variables *)
                                        let
                                          val xVarFound = Array.array (1, ~1)
                                          val xCoeff = Array.array (1, #zero rCtx)
                                          val okFlag = Array.array (1, true)
                                          val yTerms =
                                            List.mapPartial (fn (c, m) =>
                                              let
                                                fun scanX (i, degX, whichX) =
                                                  if i >= nSrc then (degX, whichX)
                                                  else
                                                    let val e = Vector.sub (m, i) in
                                                      if e = 0 then scanX (i + 1, degX, whichX)
                                                      else scanX (i + 1, degX + e, i)
                                                    end
                                                val (dx, wx) = scanX (0, 0, ~1)
                                              in
                                                if dx = 0 then
                                                  SOME (c, Vector.tabulate (nDst, fn j => Vector.sub (m, nSrc + j)))
                                                else if dx = 1 then
                                                  let
                                                    val allYZero =
                                                      List.all (fn j => Vector.sub (m, nSrc + j) = 0)
                                                        (List.tabulate (nDst, fn j => j))
                                                    val prevX = Array.sub (xVarFound, 0)
                                                  in
                                                    if allYZero andalso (prevX = ~1 orelse prevX = wx) then
                                                      (Array.update (xVarFound, 0, wx);
                                                       Array.update (xCoeff, 0, #add rCtx (Array.sub (xCoeff, 0), c));
                                                       NONE)
                                                    else (Array.update (okFlag, 0, false); NONE)
                                                  end
                                                else (Array.update (okFlag, 0, false); NONE)
                                              end) terms
                                          val vx = Array.sub (xVarFound, 0)
                                          val cx = Array.sub (xCoeff, 0)
                                        in
                                          if Array.sub (okFlag, 0) andalso vx >= 0 andalso not (#isZero rCtx cx) then
                                            let
                                              val qY = MPoly.scale rCtx (#neg rCtx (#inv fctx cx),
                                                         MPoly.fromTerms rCtx (dstSp, yTerms))
                                            in
                                              Array.update (invArr, vx, SOME qY)
                                            end
                                          else ()
                                        end
                                      end) gbLex
                                in
                                  if List.all (fn i => Option.isSome (Array.sub (invArr, i)))
                                       (List.tabulate (nSrc, fn i => i))
                                  then
                                    let
                                      val invEqs = Vector.tabulate (nSrc, fn i => Option.valOf (Array.sub (invArr, i)))
                                      val k = if equalAmbient (srcAmb, dstAmb) then Automorphism else Isomorphism
                                      val candInv : 'a scheme_map = {
                                        domain = dst,
                                        codomain = src,
                                        charts = [invEqs],
                                        kind = k,
                                        inverseChartsOpt = SOME (#charts phi)
                                      }
                                    in
                                      if equal bdg (compose (phi, candInv), identity src)
                                         andalso equal bdg (compose (candInv, phi), identity dst)
                                      then MathError.Decided (SOME candInv)
                                      else MathError.Decided NONE
                                    end
                                  else MathError.Decided NONE
                                end
                          end)
                 | _ =>
                     if Scheme.isAffineAmbient srcAmb orelse Scheme.isAffineAmbient dstAmb then
                       MathError.Decided NONE
                     else
                       (case buildGraphData bdg phi of
                          MathError.Undetermined u => MathError.Undetermined u
                        | MathError.Decided (prodAmb, satG, nSrc, nDst) =>
                            (case Scheme.saturatedIdeal bdg dst of
                               MathError.Undetermined u => MathError.Undetermined u
                             | MathError.Decided satDst =>
                                 let
                                   val prodVars = #vars (Scheme.ambientRingSpec prodAmb)
                                   val srcVars = Vector.tabulate (nSrc, fn i => Vector.sub (prodVars, i))
                                   val dstVarsGraph = Vector.tabulate (nDst, fn j => Vector.sub (prodVars, nSrc + j))
                                   val gPolys = PolyIdeal.gens satG
                                   val srcBlocks = projBlocksOf srcAmb
                                   fun extractAll ([], acc) = MathError.Decided (List.rev acc)
                                     | extractAll ((off, sz) :: rest, acc) =
                                         (case extractChartsForBlock (bdg, fctx, srcVars, dstVarsGraph, dstAmb, satDst, gPolys, off, sz) of
                                            MathError.Undetermined u => MathError.Undetermined u
                                          | MathError.Decided cs =>
                                              if List.null cs then MathError.Decided []
                                              else extractAll (rest, cs :: acc))
                                 in
                                   case extractAll (srcBlocks, []) of
                                     MathError.Undetermined u => MathError.Undetermined u
                                   | MathError.Decided blockLists =>
                                       if List.null blockLists then MathError.Decided NONE
                                       else
                                         let
                                           val invCharts = dedupCharts rCtx (combineBlockCharts (blockLists, 16))
                                         in
                                           if List.null invCharts then MathError.Decided NONE
                                           else
                                             let
                                               val k = if equalAmbient (srcAmb, dstAmb) then Automorphism else Isomorphism
                                               val candInv : 'a scheme_map = {
                                                 domain = dst,
                                                 codomain = src,
                                                 charts = invCharts,
                                                 kind = k,
                                                 inverseChartsOpt = SOME (#charts phi)
                                               }
                                             in
                                               if equal bdg (compose (phi, candInv), identity src)
                                                  andalso equal bdg (compose (candInv, phi), identity dst)
                                               then MathError.Decided (SOME candInv)
                                               else MathError.Decided NONE
                                             end
                                         end
                                 end)))
    end

  fun isInvertible (bdg : budget) (phi : 'a scheme_map)
        : (bool * 'a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision =
    case inverseOpt bdg phi of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided NONE => MathError.Decided (false, NONE)
    | MathError.Decided (SOME inv) => MathError.Decided (true, SOME inv)

  fun toMathMap (phi : 'a scheme_map) : ('a point, 'a point) MathMap.hom =
    let
      val preOpt =
        case #inverseChartsOpt phi of
          NONE => NONE
        | SOME invCharts =>
            let
              val invMap : 'a scheme_map = {
                domain = #codomain phi,
                codomain = #domain phi,
                charts = invCharts,
                kind = #kind phi,
                inverseChartsOpt = SOME (#charts phi)
              }
            in
              SOME (fn q => evaluate (invMap, q))
            end
      val m = MathMap.partialMap {
        domainName = "Scheme",
        codomainName = "Scheme",
        applyOpt = fn p => evaluate (phi, p),
        preimageOpt = preOpt
      }
      val isIso = case #kind phi of Isomorphism => SOME true | Automorphism => SOME true | _ => NONE
    in
      MathMap.makeHom {
        kind = MathMap.SchemeMap,
        map = m,
        isInjectiveOpt = isIso,
        isSurjectiveOpt = isIso,
        kernelGensOpt = NONE,
        imageGensOpt = NONE
      }
    end
end
