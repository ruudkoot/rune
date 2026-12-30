(* Algebraic schemes over arbitrary exact fields: affine, projective,
   weighted projective, and product-projective ambients and subschemes,
   saturated ideals, dimension, degree, Hilbert series/polynomials,
   arithmetic genus, radical and primary/irreducible decomposition,
   Jacobian smoothness, tangent spaces, affine patches, projective closure,
   set operations, Rees-algebra blowups, finite-field rational points,
   height-bounded Q-point search, and geometric points over AlgClosure.

   Implements: SCHEME where type 'a ideal = 'a PolyIdeal.ideal *)

structure Scheme :> SCHEME where type 'a ideal = 'a PolyIdeal.ideal =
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

  type 'a ideal = 'a PolyIdeal.ideal

  datatype ambient_kind =
      Affine of int
    | Projective of int
    | WeightedProjective of int vector
    | ProductProjective of int vector

  type 'a ambient = {
    fctx : 'a RingCtx.field_ctx,
    kind : ambient_kind,
    spec : MPoly.ring_spec,
    gradings : int vector list,
    ring : GroebnerCtx.ring
  }

  type 'a scheme = {
    ambient : 'a ambient,
    ideal : 'a PolyIdeal.ideal,
    saturated : bool
  }

  type 'a point = 'a vector
  type 'a alg_point = 'a AlgClosure.elt vector

  type 'a affine_patch_info = {
    patchIndex : int,
    affineAmbient : 'a ambient,
    patchScheme : 'a scheme
  }

  type 'a blowup_result = {
    blownUp : 'a scheme,
    exceptionalDivisor : 'a scheme,
    center : 'a scheme,
    ambient : 'a ambient
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val negOneI : IntInf.int = IntInf.fromInt ~1
  val oneMinusT : IntPoly.t = IntPoly.fromCoeffs (Vector.fromList [oneI, negOneI])

  (* ---- Budget and validation helpers ---- *)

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

  val internalDefaultBudget : budget = {
    math = MathBudget.default,
    maxAmbientDim = 16,
    maxDegree = 64,
    maxBasisSize = 256,
    maxBlowupSteps = 32,
    maxTwistRange = 64,
    maxPoints = 65536,
    maxPrecisionBits = 512,
    maxQuadratureNodes = 256,
    maxFanCones = 1024
  }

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

  fun equalAmbientKind (Affine a, Affine b) = a = b
    | equalAmbientKind (Projective a, Projective b) = a = b
    | equalAmbientKind (WeightedProjective a, WeightedProjective b) = equalIntVec (a, b)
    | equalAmbientKind (ProductProjective a, ProductProjective b) = equalIntVec (a, b)
    | equalAmbientKind _ = false

  fun equalAmbient (a1 : 'a ambient, a2 : 'a ambient) : bool =
    let
      val r1 = #ring (#fctx a1)
      val r2 = #ring (#fctx a2)
    in
      equalAmbientKind (#kind a1, #kind a2)
      andalso equalSpec (#spec a1, #spec a2)
      andalso #characteristic r1 = #characteristic r2
      andalso #name r1 = #name r2
    end

  fun requireSameAmbient (oper : string, a1 : 'a ambient, a2 : 'a ambient) : unit =
    if equalAmbient (a1, a2) then ()
    else MathError.raiseError (MathError.RingMismatch, oper, "schemes belong to different ambient spaces")

  fun validateVarNames (oper : string, vars : string vector) : unit =
    let
      val n = Vector.length vars
      fun check i =
        if i >= n then ()
        else
          let val v = Vector.sub (vars, i) in
            if String.size v = 0 then
              MathError.raiseError (MathError.Domain, oper, "variable name must be non-empty")
            else
              let
                fun dup j =
                  if j >= n then false
                  else if Vector.sub (vars, j) = v then true
                  else dup (j + 1)
              in
                if dup (i + 1) then
                  MathError.raiseError (MathError.Domain, oper, "duplicate variable name: " ^ v)
                else check (i + 1)
              end
          end
    in
      check 0
    end

  fun freshVarNames (existing : string vector, prefix : string, count : int) : string list =
    let
      val n = Vector.length existing
      fun inExisting name =
        let
          fun go i = i < n andalso (Vector.sub (existing, i) = name orelse go (i + 1))
        in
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

  (* ---- Ambient space constructors and queries ---- *)

  fun affineSpace (fctx : 'a RingCtx.field_ctx, vars : string vector) : 'a ambient =
    let
      val () = validateVarNames ("Scheme.affineSpace", vars)
      val n = Vector.length vars
      val sp : MPoly.ring_spec = {vars = vars}
      val ring : GroebnerCtx.ring = {spec = sp, order = GroebnerCtx.GrevLex}
    in
      {fctx = fctx, kind = Affine n, spec = sp, gradings = [], ring = ring}
    end

  fun projectiveSpace (fctx : 'a RingCtx.field_ctx, vars : string vector) : 'a ambient =
    let
      val () = validateVarNames ("Scheme.projectiveSpace", vars)
      val nv = Vector.length vars
      val () =
        if nv < 1 then
          MathError.raiseError (MathError.Domain, "Scheme.projectiveSpace",
            "projective space requires at least 1 homogeneous coordinate")
        else ()
      val sp : MPoly.ring_spec = {vars = vars}
      val w = Vector.tabulate (nv, fn _ => 1)
      val ring : GroebnerCtx.ring = {spec = sp, order = GroebnerCtx.GrevLex}
    in
      {fctx = fctx, kind = Projective (nv - 1), spec = sp, gradings = [w], ring = ring}
    end

  fun weightedProjectiveSpace (fctx : 'a RingCtx.field_ctx, vars : string vector, weights : int vector)
        : 'a ambient =
    let
      val () = validateVarNames ("Scheme.weightedProjectiveSpace", vars)
      val nv = Vector.length vars
      val () =
        if nv < 1 then
          MathError.raiseError (MathError.Domain, "Scheme.weightedProjectiveSpace",
            "weighted projective space requires at least 1 coordinate")
        else if Vector.length weights <> nv then
          MathError.raiseError (MathError.DimensionMismatch, "Scheme.weightedProjectiveSpace",
            "weights length must match coordinate count")
        else if Vector.exists (fn w => w <= 0) weights then
          MathError.raiseError (MathError.Domain, "Scheme.weightedProjectiveSpace",
            "all projective weights must be strictly positive")
        else ()
      val sp : MPoly.ring_spec = {vars = vars}
      val allOnes = Vector.all (fn w => w = 1) weights
      val ord =
        if allOnes then GroebnerCtx.GrevLex
        else GroebnerCtx.Weighted (weights, GroebnerCtx.GrevLex)
      val ring : GroebnerCtx.ring = {spec = sp, order = ord}
    in
      {fctx = fctx, kind = WeightedProjective weights, spec = sp, gradings = [weights], ring = ring}
    end

  fun productProjectiveSpace (fctx : 'a RingCtx.field_ctx, vars : string vector, dims : int vector)
        : 'a ambient =
    let
      val () = validateVarNames ("Scheme.productProjectiveSpace", vars)
      val r = Vector.length dims
      val () =
        if r < 1 then
          MathError.raiseError (MathError.Domain, "Scheme.productProjectiveSpace",
            "product-projective space requires at least 1 factor")
        else if Vector.exists (fn d => d < 0) dims then
          MathError.raiseError (MathError.Domain, "Scheme.productProjectiveSpace",
            "projective factor dimensions must be non-negative")
        else ()
      val totalNeeded = Vector.foldl (fn (d, acc) => acc + d + 1) 0 dims
      val nv = Vector.length vars
      val () =
        if nv <> totalNeeded then
          MathError.raiseError (MathError.DimensionMismatch, "Scheme.productProjectiveSpace",
            "coordinate count does not match sum of (dim_i + 1)")
        else ()
      fun buildGradings (b, offset, acc) =
        if b >= r then List.rev acc
        else
          let
            val sz = Vector.sub (dims, b) + 1
            val gVec = Vector.tabulate (nv, fn i =>
              if i >= offset andalso i < offset + sz then 1 else 0)
          in
            buildGradings (b + 1, offset + sz, gVec :: acc)
          end
      val sp : MPoly.ring_spec = {vars = vars}
      val ring : GroebnerCtx.ring = {spec = sp, order = GroebnerCtx.GrevLex}
    in
      {
        fctx = fctx,
        kind = ProductProjective dims,
        spec = sp,
        gradings = buildGradings (0, 0, []),
        ring = ring
      }
    end

  fun ambientKind (amb : 'a ambient) : ambient_kind = #kind amb

  fun ambientDim (amb : 'a ambient) : int =
    case #kind amb of
      Affine n => n
    | Projective n => n
    | WeightedProjective ws => Vector.length ws - 1
    | ProductProjective dims => Vector.foldl (op +) 0 dims

  fun ambientField (amb : 'a ambient) : 'a RingCtx.field_ctx = #fctx amb
  fun ambientRingSpec (amb : 'a ambient) : MPoly.ring_spec = #spec amb
  fun ambientGradings (amb : 'a ambient) : int vector list = #gradings amb

  fun isAffineAmbient (amb : 'a ambient) : bool =
    case #kind amb of Affine _ => true | _ => false

  fun isProjectiveAmbient (amb : 'a ambient) : bool = not (isAffineAmbient amb)

  fun isWeightedProjective (amb : 'a ambient) : bool =
    case #kind amb of WeightedProjective _ => true | _ => false

  fun isProductProjective (amb : 'a ambient) : bool =
    case #kind amb of ProductProjective _ => true | _ => false

  fun numVarsOf (amb : 'a ambient) : int = Vector.length (#vars (#spec amb))

  (* Variable blocks for projective / weighted / product ambients: (offset, size) list *)
  fun projBlocksOf (amb : 'a ambient) : (int * int) list =
    case #kind amb of
      Affine _ => []
    | Projective n => [(0, n + 1)]
    | WeightedProjective ws => [(0, Vector.length ws)]
    | ProductProjective dims =>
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

  fun requirePolyInAmbient (oper : string, amb : 'a ambient, p : 'a MPoly.mpoly) : unit =
    if not (equalSpec (MPoly.spec p, #spec amb)) then
      MathError.raiseError (MathError.RingMismatch, oper, "polynomial ring does not match ambient space")
    else if not (isHomogeneousForGradings (#gradings amb, p)) then
      MathError.raiseError (MathError.Domain, oper,
        "polynomial is not homogeneous with respect to ambient gradings")
    else ()

  fun ambientAsScheme (amb : 'a ambient) : 'a scheme =
    {
      ambient = amb,
      ideal = PolyIdeal.fromGroebnerBasis (#ring amb, []),
      saturated = true
    }

  (* ---- Subscheme construction and inspection ---- *)

  fun fromPolys (amb : 'a ambient, polys : 'a MPoly.mpoly list) : 'a scheme =
    let
      val () = List.app (fn p => requirePolyInAmbient ("Scheme.fromPolys", amb, p)) polys
      val nz = List.filter (fn p => not (MPoly.isZero p)) polys
      val idl = PolyIdeal.fromGens (#fctx amb) (#ring amb, nz)
    in
      {ambient = amb, ideal = idl, saturated = isAffineAmbient amb orelse List.null nz}
    end

  fun fromIdeal (amb : 'a ambient, idl : 'a ideal) : 'a scheme =
    let
      val sp = #spec (PolyIdeal.ringOf idl)
      val () =
        if equalSpec (sp, #spec amb) then ()
        else MathError.raiseError (MathError.RingMismatch, "Scheme.fromIdeal",
               "ideal ring does not match ambient space")
      val gs = PolyIdeal.gens idl
      val () = List.app (fn p => requirePolyInAmbient ("Scheme.fromIdeal", amb, p)) gs
      val idl' = PolyIdeal.fromGens (#fctx amb) (#ring amb, gs)
    in
      {ambient = amb, ideal = idl', saturated = isAffineAmbient amb orelse List.null gs}
    end

  fun emptyScheme (amb : 'a ambient) : 'a scheme =
    let
      val rCtx = #ring (#fctx amb)
      val oneG = GroebnerCtx.one rCtx (#ring amb)
    in
      {ambient = amb, ideal = PolyIdeal.fromGroebnerBasis (#ring amb, [oneG]), saturated = true}
    end

  fun hypersurface (amb : 'a ambient, f : 'a MPoly.mpoly) : 'a scheme =
    let
      val () = requirePolyInAmbient ("Scheme.hypersurface", amb, f)
      val () =
        if MPoly.isZero f then
          MathError.raiseError (MathError.Domain, "Scheme.hypersurface",
            "hypersurface defining polynomial must be nonzero")
        else ()
    in
      fromPolys (amb, [f])
    end

  fun isValidAmbientPoint (amb : 'a ambient, pt : 'a point) : bool =
    let
      val rCtx = #ring (#fctx amb)
      val nv = numVarsOf amb
    in
      if Vector.length pt <> nv then false
      else
        List.all (fn (off, sz) =>
          let
            fun hasNz i =
              if i >= sz then false
              else if not (#isZero rCtx (Vector.sub (pt, off + i))) then true
              else hasNz (i + 1)
          in
            hasNz 0
          end) (projBlocksOf amb)
    end

  fun requireValidPoint (oper : string, amb : 'a ambient, pt : 'a point) : unit =
    if Vector.length pt <> numVarsOf amb then
      MathError.raiseError (MathError.DimensionMismatch, oper,
        "point coordinate length does not match ambient space")
    else if not (isValidAmbientPoint (amb, pt)) then
      MathError.raiseError (MathError.Domain, oper,
        "invalid projective coordinates (all zero in a projective factor)")
    else ()

  fun idealOfSinglePoint (amb : 'a ambient, pt : 'a point) : 'a ideal =
    let
      val fctx = #fctx amb
      val rCtx = #ring fctx
      val sp = #spec amb
      val r = #ring amb
      val nv = numVarsOf amb
    in
      case #kind amb of
        Affine _ =>
          let
            val gens =
              List.tabulate (nv, fn i =>
                MPoly.sub rCtx (MPoly.var rCtx (sp, i), MPoly.const rCtx (sp, Vector.sub (pt, i))))
          in
            PolyIdeal.fromGens fctx (r, gens)
          end
      | Projective _ =>
          let
            fun findNz i =
              if i >= nv then 0
              else if not (#isZero rCtx (Vector.sub (pt, i))) then i
              else findNz (i + 1)
            val piv = findNz 0
            val pPiv = Vector.sub (pt, piv)
            val xPiv = MPoly.var rCtx (sp, piv)
            val gens =
              List.mapPartial (fn i =>
                if i = piv then NONE
                else
                  let
                    val pi = Vector.sub (pt, i)
                    val xi = MPoly.var rCtx (sp, i)
                  in
                    SOME (MPoly.sub rCtx (MPoly.scale rCtx (pPiv, xi), MPoly.scale rCtx (pi, xPiv)))
                  end) (List.tabulate (nv, fn i => i))
          in
            PolyIdeal.fromGens fctx (r, gens)
          end
      | ProductProjective _ =>
          let
            val gens =
              List.concat (List.map (fn (off, sz) =>
                let
                  fun findNz i =
                    if i >= sz then 0
                    else if not (#isZero rCtx (Vector.sub (pt, off + i))) then i
                    else findNz (i + 1)
                  val piv = off + findNz 0
                  val pPiv = Vector.sub (pt, piv)
                  val xPiv = MPoly.var rCtx (sp, piv)
                in
                  List.mapPartial (fn k =>
                    let val i = off + k in
                      if i = piv then NONE
                      else
                        let
                          val pi = Vector.sub (pt, i)
                          val xi = MPoly.var rCtx (sp, i)
                        in
                          SOME (MPoly.sub rCtx (MPoly.scale rCtx (pPiv, xi), MPoly.scale rCtx (pi, xPiv)))
                        end
                    end) (List.tabulate (sz, fn k => k))
                end) (projBlocksOf amb))
          in
            PolyIdeal.fromGens fctx (r, gens)
          end
      | WeightedProjective ws =>
          (* Exact prime ideal of [p_0 : ... : p_n] in P(w_0, ..., w_n):
             ker(K[x_0, ..., x_n] -> K[t], x_i |-> p_i * t^{w_i}) *)
          let
            val tName = List.hd (freshVarNames (#vars sp, "_wt", 1))
            val extVars = Vector.tabulate (nv + 1, fn i =>
              if i = 0 then tName else Vector.sub (#vars sp, i - 1))
            val extSp : MPoly.ring_spec = {vars = extVars}
            val extRing : GroebnerCtx.ring = {
              spec = extSp,
              order = GroebnerCtx.Block (1, GroebnerCtx.Lex, GroebnerCtx.GrevLex)
            }
            val tVar = MPoly.var rCtx (extSp, 0)
            val rels =
              List.tabulate (nv, fn i =>
                let
                  val xi = MPoly.var rCtx (extSp, i + 1)
                  val pi = Vector.sub (pt, i)
                  val wi = Vector.sub (ws, i)
                in
                  MPoly.sub rCtx (xi, MPoly.scale rCtx (pi, MPoly.pow rCtx (tVar, wi)))
                end)
            val cBdg = toCommAlgBudget internalDefaultBudget
            val extId = PolyIdeal.fromGens fctx (extRing, rels)
            val elimId = requireDecided ("Scheme.cluster", PolyIdeal.eliminate cBdg fctx (extId, [0]))
            val downGens =
              List.map (fn p =>
                MPoly.fromTerms rCtx (sp,
                  List.map (fn (c, m) =>
                    (c, Vector.tabulate (nv, fn i => Vector.sub (m, i + 1))))
                    (MPoly.toTerms p))) (PolyIdeal.gens elimId)
          in
            PolyIdeal.fromGens fctx (r, downGens)
          end
    end

  fun cluster (amb : 'a ambient, pts : 'a point list) : 'a scheme =
    let
      val () = List.app (fn pt => requireValidPoint ("Scheme.cluster", amb, pt)) pts
    in
      case pts of
        [] => emptyScheme amb
      | p0 :: rest =>
          let
            val cBdg = toCommAlgBudget internalDefaultBudget
            val fctx = #fctx amb
            val initId = idealOfSinglePoint (amb, p0)
            fun interAll ([], acc) = acc
              | interAll (pt :: ps, acc) =
                  let
                    val ptId = idealOfSinglePoint (amb, pt)
                    val next = requireDecided ("Scheme.cluster", PolyIdeal.intersect cBdg fctx (acc, ptId))
                  in
                    interAll (ps, next)
                  end
            val resId = interAll (rest, initId)
          in
            {ambient = amb, ideal = resId, saturated = true}
          end
    end

  fun ambientOf (x : 'a scheme) : 'a ambient = #ambient x
  fun definingPolys (x : 'a scheme) : 'a MPoly.mpoly list = PolyIdeal.gens (#ideal x)
  fun definingIdeal (x : 'a scheme) : 'a ideal = #ideal x
  fun isAffine (x : 'a scheme) : bool = isAffineAmbient (#ambient x)
  fun isProjective (x : 'a scheme) : bool = isProjectiveAmbient (#ambient x)

  (* ---- Saturation with respect to ambient irrelevant ideals ---- *)

  fun toGroebnerBudget (bdg : budget) : GroebnerCtx.budget =
    let val cb = toCommAlgBudget bdg in
      {
        math = #math cb,
        maxSPolys = #maxSPolys cb,
        maxBasisSize = #maxBasisSize cb,
        maxDegree = #maxDegree cb,
        maxTerms = #maxTerms cb
      }
    end

  fun isUnitGbList (gb : 'a GroebnerCtx.poly list) : bool =
    case gb of
      [g] => (case GroebnerCtx.leadMono g of SOME m => Vector.all (fn e => e = 0) m | NONE => false)
    | _ => false

  fun buchbergerGb (bdg : budget, fctx : 'a RingCtx.field_ctx,
                    r : GroebnerCtx.ring, polys : 'a MPoly.mpoly list)
        : ('a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val rCtx = #ring fctx
      val nz = List.mapPartial (fn p =>
        if MPoly.isZero p then NONE else SOME (GroebnerCtx.fromMPoly rCtx (r, p))) polys
    in
      if List.null nz then MathError.Decided []
      else
        case GroebnerCtx.groebnerField (toGroebnerBudget bdg) fctx (r, nz) of
          MathError.Decided info => MathError.Decided (#basis info)
        | MathError.Undetermined {reason, partial} =>
            MathError.Undetermined {reason = reason, partial = #partialBasis partial}
    end

  (* Exact ideal intersection via Buchberger tag-variable elimination (immune to non-homogeneous F4 block issues) *)
  fun exactIntersectIdeals (bdg : budget, fctx : 'a RingCtx.field_ctx,
                            r : GroebnerCtx.ring, gs1 : 'a MPoly.mpoly list, gs2 : 'a MPoly.mpoly list)
        : ('a PolyIdeal.ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let val rCtx = #ring fctx in
      case buchbergerGb (bdg, fctx, r, gs1) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided gb1 =>
          if List.null gb1 then MathError.Decided (PolyIdeal.fromGroebnerBasis (r, []))
          else if isUnitGbList gb1 then
            (case buchbergerGb (bdg, fctx, r, gs2) of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided gb2 => MathError.Decided (PolyIdeal.fromGroebnerBasis (r, gb2)))
          else
            (case buchbergerGb (bdg, fctx, r, gs2) of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided gb2 =>
                 if List.null gb2 then MathError.Decided (PolyIdeal.fromGroebnerBasis (r, []))
                 else if isUnitGbList gb2 then MathError.Decided (PolyIdeal.fromGroebnerBasis (r, gb1))
                 else
                   let
                     val sp = #spec r
                     val vars = #vars sp
                     val nv = Vector.length vars
                     val tName = List.hd (freshVarNames (vars, "_int", 1))
                     val extVars = Vector.tabulate (nv + 1, fn i =>
                       if i = 0 then tName else Vector.sub (vars, i - 1))
                     val extSp : MPoly.ring_spec = {vars = extVars}
                     val extRing : GroebnerCtx.ring = {
                       spec = extSp,
                       order = GroebnerCtx.Block (1, GroebnerCtx.Lex, GroebnerCtx.GrevLex)
                     }
                     val tP = MPoly.var rCtx (extSp, 0)
                     val oneMinusT = MPoly.sub rCtx (MPoly.const rCtx (extSp, #one rCtx), tP)
                     fun liftP p =
                       MPoly.fromTerms rCtx (extSp,
                         List.map (fn (c, m) =>
                           (c, Vector.tabulate (nv + 1, fn i => if i = 0 then 0 else Vector.sub (m, i - 1))))
                           (MPoly.toTerms p))
                     val p1 = List.map (fn g => MPoly.mul rCtx (tP, liftP (GroebnerCtx.toMPoly rCtx g))) gb1
                     val p2 = List.map (fn g => MPoly.mul rCtx (oneMinusT, liftP (GroebnerCtx.toMPoly rCtx g))) gb2
                   in
                     case buchbergerGb (bdg, fctx, extRing, p1 @ p2) of
                       MathError.Undetermined u => MathError.Undetermined u
                     | MathError.Decided gbExt =>
                         let
                           val kept =
                             List.mapPartial (fn g =>
                               let val mp = GroebnerCtx.toMPoly rCtx g in
                                 if List.all (fn (_, m) => Vector.sub (m, 0) = 0) (MPoly.toTerms mp) then
                                   SOME (MPoly.fromTerms rCtx (sp,
                                     List.map (fn (c, m) =>
                                       (c, Vector.tabulate (nv, fn i => Vector.sub (m, i + 1))))
                                       (MPoly.toTerms mp)))
                                 else NONE
                               end) gbExt
                         in
                           case buchbergerGb (bdg, fctx, r, kept) of
                             MathError.Undetermined u => MathError.Undetermined u
                           | MathError.Decided gbOut =>
                               MathError.Decided (PolyIdeal.fromGroebnerBasis (r, gbOut))
                         end
                   end)
    end

  (* Bayer-Stillman theorem for homogeneous ideals: move variable `varIdx` to last position in GrevLex,
     compute GB, and divide every GB element by its highest power of `varIdx`! *)
  fun bayerStillmanSatByVar (bdg : budget, fctx : 'a RingCtx.field_ctx,
                             r : GroebnerCtx.ring, polys : 'a MPoly.mpoly list, varIdx : int)
        : ('a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val rCtx = #ring fctx
      val sp = #spec r
      val vars = #vars sp
      val nv = Vector.length vars
      (* Permute varIdx to position nv - 1 *)
      val perm = Vector.tabulate (nv, fn newI =>
        if newI < varIdx then newI
        else if newI < nv - 1 then newI + 1
        else varIdx)
      val invPerm = Vector.tabulate (nv, fn oldI =>
        if oldI < varIdx then oldI
        else if oldI = varIdx then nv - 1
        else oldI - 1)
      val permSp : MPoly.ring_spec = {vars = Vector.tabulate (nv, fn i => Vector.sub (vars, Vector.sub (perm, i)))}
      val permRing : GroebnerCtx.ring = {spec = permSp, order = GroebnerCtx.GrevLex}
      fun toPerm p =
        MPoly.fromTerms rCtx (permSp,
          List.map (fn (c, m) =>
            (c, Vector.tabulate (nv, fn i => Vector.sub (m, Vector.sub (perm, i)))))
            (MPoly.toTerms p))
      fun fromPerm p =
        MPoly.fromTerms rCtx (sp,
          List.map (fn (c, m) =>
            (c, Vector.tabulate (nv, fn i => Vector.sub (m, Vector.sub (invPerm, i)))))
            (MPoly.toTerms p))
      fun stripLastVar p =
        let val terms = MPoly.toTerms p in
          case terms of
            [] => p
          | (_, m0) :: rest =>
              let
                val minE =
                  List.foldl (fn ((_, m), mn) => Int.min (mn, Vector.sub (m, nv - 1)))
                    (Vector.sub (m0, nv - 1)) rest
              in
                if minE <= 0 then p
                else
                  MPoly.fromTerms rCtx (permSp,
                    List.map (fn (c, m) =>
                      (c, Vector.tabulate (nv, fn i =>
                        if i = nv - 1 then Vector.sub (m, i) - minE else Vector.sub (m, i)))) terms)
              end
        end
    in
      case buchbergerGb (bdg, fctx, permRing, List.map toPerm polys) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided gbPerm =>
          let
            val stripped = List.map (fn g => fromPerm (stripLastVar (GroebnerCtx.toMPoly rCtx g))) gbPerm
          in
            buchbergerGb (bdg, fctx, r, stripped)
          end
    end

  (* Exact Rabinowitsch saturation `(I : f^oo)` using Buchberger *)
  fun exactSatByPoly (bdg : budget, fctx : 'a RingCtx.field_ctx,
                      r : GroebnerCtx.ring, polys : 'a MPoly.mpoly list, f : 'a MPoly.mpoly)
        : ('a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val rCtx = #ring fctx
      val sp = #spec r
      val vars = #vars sp
      val nv = Vector.length vars
    in
      if MPoly.isZero f then MathError.Decided [GroebnerCtx.one rCtx r]
      else if List.null polys then MathError.Decided []
      else if MPoly.totalDegree f = 0 then buchbergerGb (bdg, fctx, r, polys)
      else
        let
          val tName = List.hd (freshVarNames (vars, "_sat", 1))
          val extVars = Vector.tabulate (nv + 1, fn i =>
            if i = 0 then tName else Vector.sub (vars, i - 1))
          val extSp : MPoly.ring_spec = {vars = extVars}
          val extRing : GroebnerCtx.ring = {
            spec = extSp,
            order = GroebnerCtx.Block (1, GroebnerCtx.Lex, GroebnerCtx.GrevLex)
          }
          fun liftP p =
            MPoly.fromTerms rCtx (extSp,
              List.map (fn (c, m) =>
                (c, Vector.tabulate (nv + 1, fn i => if i = 0 then 0 else Vector.sub (m, i - 1))))
                (MPoly.toTerms p))
          val rab = MPoly.sub rCtx (MPoly.mul rCtx (MPoly.var rCtx (extSp, 0), liftP f),
                                    MPoly.const rCtx (extSp, #one rCtx))
        in
          case buchbergerGb (bdg, fctx, extRing, rab :: List.map liftP polys) of
            MathError.Undetermined u => MathError.Undetermined u
          | MathError.Decided gbExt =>
              let
                val kept =
                  List.mapPartial (fn g =>
                    let val mp = GroebnerCtx.toMPoly rCtx g in
                      if List.all (fn (_, m) => Vector.sub (m, 0) = 0) (MPoly.toTerms mp) then
                        SOME (MPoly.fromTerms rCtx (sp,
                          List.map (fn (c, m) =>
                            (c, Vector.tabulate (nv, fn i => Vector.sub (m, i + 1))))
                            (MPoly.toTerms mp)))
                      else NONE
                    end) gbExt
              in
                buchbergerGb (bdg, fctx, r, kept)
              end
        end
    end

  fun exactSatByIdeal (bdg : budget, fctx : 'a RingCtx.field_ctx,
                       r : GroebnerCtx.ring, iPolys : 'a MPoly.mpoly list, jPolys : 'a MPoly.mpoly list)
        : ('a PolyIdeal.ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val rCtx = #ring fctx
      val nzJ = List.filter (fn p => not (MPoly.isZero p)) jPolys
    in
      case buchbergerGb (bdg, fctx, r, iPolys) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided gbI =>
          if isUnitGbList gbI then MathError.Decided (PolyIdeal.fromGroebnerBasis (r, gbI))
          else if List.null nzJ then MathError.Decided (PolyIdeal.fromGroebnerBasis (r, [GroebnerCtx.one rCtx r]))
          else if List.null gbI then MathError.Decided (PolyIdeal.fromGroebnerBasis (r, []))
          else
            let
              val curPolys = List.map (GroebnerCtx.toMPoly rCtx) gbI
              fun collect ([], acc) =
                    (case acc of
                       [] => MathError.Decided (PolyIdeal.fromGroebnerBasis (r, [GroebnerCtx.one rCtx r]))
                     | [g0] => MathError.Decided (PolyIdeal.fromGroebnerBasis (r, g0))
                     | g0 :: rest =>
                         let
                           fun interLoop (curId, []) = MathError.Decided curId
                             | interLoop (curId, g :: gs) =
                                 case exactIntersectIdeals (bdg, fctx, r, PolyIdeal.gens curId,
                                        List.map (GroebnerCtx.toMPoly rCtx) g) of
                                   MathError.Undetermined u => MathError.Undetermined u
                                 | MathError.Decided nxt => interLoop (nxt, gs)
                         in
                           interLoop (PolyIdeal.fromGroebnerBasis (r, g0), rest)
                         end)
                | collect (fj :: fjs, acc) =
                    case exactSatByPoly (bdg, fctx, r, curPolys, fj) of
                      MathError.Undetermined u => MathError.Undetermined u
                    | MathError.Decided sGb =>
                        if List.null sGb then MathError.Decided (PolyIdeal.fromGroebnerBasis (r, []))
                        else if isUnitGbList sGb then collect (fjs, acc)
                        else collect (fjs, sGb :: acc)
            in
              collect (nzJ, [])
            end
    end

  fun saturateIdealInAmbient (bdg : budget) (amb : 'a ambient, id0 : 'a ideal)
        : ('a ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val fctx = #fctx amb
      val rCtx = #ring fctx
      val sp = #spec amb
      val r = #ring amb
      val blocks = projBlocksOf amb
      val useBayerStillman =
        case #kind amb of
          Projective _ => true
        | ProductProjective _ => true
        | WeightedProjective ws => Vector.all (fn w => w = 1) ws
        | Affine _ => false

      fun satByBlock (curPolys : 'a MPoly.mpoly list, (off, sz) : int * int)
            : ('a PolyIdeal.ideal, 'a GroebnerCtx.poly list) MathError.decision =
        if not useBayerStillman then
          let val bPolys = List.tabulate (sz, fn k => MPoly.var rCtx (sp, off + k)) in
            exactSatByIdeal (bdg, fctx, r, curPolys, bPolys)
          end
        else
          let
            fun collect (k, acc) =
              if k >= sz then
                (case acc of
                   [] => MathError.Decided (PolyIdeal.fromGroebnerBasis (r, [GroebnerCtx.one rCtx r]))
                 | [g0] => MathError.Decided (PolyIdeal.fromGroebnerBasis (r, g0))
                 | g0 :: rest =>
                     let
                       fun interLoop (curId, []) = MathError.Decided curId
                         | interLoop (curId, g :: gs) =
                             case exactIntersectIdeals (bdg, fctx, r, PolyIdeal.gens curId,
                                    List.map (GroebnerCtx.toMPoly rCtx) g) of
                               MathError.Undetermined u => MathError.Undetermined u
                             | MathError.Decided nxt => interLoop (nxt, gs)
                     in
                       interLoop (PolyIdeal.fromGroebnerBasis (r, g0), rest)
                     end)
              else
                case bayerStillmanSatByVar (bdg, fctx, r, curPolys, off + k) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided sGb =>
                    if List.null sGb then MathError.Decided (PolyIdeal.fromGroebnerBasis (r, []))
                    else if isUnitGbList sGb then collect (k + 1, acc)
                    else collect (k + 1, sGb :: acc)
          in
            collect (0, [])
          end

      fun step ([], curId) = MathError.Decided curId
        | step (blk :: rest, curId) =
            case buchbergerGb (bdg, fctx, r, PolyIdeal.gens curId) of
              MathError.Undetermined u => MathError.Undetermined u
            | MathError.Decided curGb =>
                if List.null curGb orelse isUnitGbList curGb then
                  MathError.Decided (PolyIdeal.fromGroebnerBasis (r, curGb))
                else
                  let val curPolys = List.map (GroebnerCtx.toMPoly rCtx) curGb in
                    case satByBlock (curPolys, blk) of
                      MathError.Undetermined u => MathError.Undetermined u
                    | MathError.Decided nextId => step (rest, nextId)
                  end
    in
      if List.null blocks then
        (case buchbergerGb (bdg, fctx, r, PolyIdeal.gens id0) of
           MathError.Undetermined u => MathError.Undetermined u
         | MathError.Decided gb => MathError.Decided (PolyIdeal.fromGroebnerBasis (r, gb)))
      else step (blocks, id0)
    end

  fun saturatedIdeal (bdg : budget) (x : 'a scheme)
        : ('a ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.saturatedIdeal")
      val cBdg = toCommAlgBudget bdg
      val fctx = #fctx (#ambient x)
    in
      if #saturated x then
        (case PolyIdeal.groebnerBasis cBdg fctx (#ideal x) of
           MathError.Undetermined u => MathError.Undetermined u
         | MathError.Decided (idGb, _) => MathError.Decided idGb)
      else
        saturateIdealInAmbient bdg (#ambient x, #ideal x)
    end

  fun isEmpty (bdg : budget) (x : 'a scheme) : bool =
    let
      val () = validateBudget (bdg, "Scheme.isEmpty")
      val sat = requireDecided ("Scheme.isEmpty", saturatedIdeal bdg x)
    in
      PolyIdeal.isUnit (toCommAlgBudget bdg) (#fctx (#ambient x)) sat
    end

  fun isSubscheme (bdg : budget) (x : 'a scheme, y : 'a scheme) : bool =
    let
      val () = validateBudget (bdg, "Scheme.isSubscheme")
      val () = requireSameAmbient ("Scheme.isSubscheme", #ambient x, #ambient y)
      val satX = requireDecided ("Scheme.isSubscheme", saturatedIdeal bdg x)
    in
      PolyIdeal.isSubset (toCommAlgBudget bdg) (#fctx (#ambient x)) (#ideal y, satX)
    end

  fun equal (bdg : budget) (x : 'a scheme, y : 'a scheme) : bool =
    let
      val () = validateBudget (bdg, "Scheme.equal")
      val () = requireSameAmbient ("Scheme.equal", #ambient x, #ambient y)
      val satX = requireDecided ("Scheme.equal", saturatedIdeal bdg x)
      val satY = requireDecided ("Scheme.equal", saturatedIdeal bdg y)
    in
      PolyIdeal.equal (toCommAlgBudget bdg) (#fctx (#ambient x)) (satX, satY)
    end

  (* ---- Dimension, Hilbert series/polynomials, degree, arithmetic genus ---- *)

  fun numProjFactors (amb : 'a ambient) : int =
    case #kind amb of
      Affine _ => 0
    | Projective _ => 1
    | WeightedProjective _ => 1
    | ProductProjective dims => Vector.length dims

  fun dimension (bdg : budget) (x : 'a scheme)
        : (int, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.dimension")
      val amb = #ambient x
      val cBdg = toCommAlgBudget bdg
      val fctx = #fctx amb
    in
      case saturatedIdeal bdg x of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided sat =>
          if PolyIdeal.isUnit cBdg fctx sat then MathError.Decided ~1
          else
            (case PolyIdeal.dimension cBdg fctx sat of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided dCone =>
                 let val d = dCone - numProjFactors amb in
                   MathError.Decided (if d < 0 then ~1 else d)
                 end)
    end

  fun codimension (bdg : budget) (x : 'a scheme)
        : (int, 'a GroebnerCtx.poly list) MathError.decision =
    case dimension bdg x of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided d =>
        if d < 0 then MathError.Decided (ambientDim (#ambient x) + 1)
        else MathError.Decided (ambientDim (#ambient x) - d)

  fun isHypersurface (bdg : budget) (x : 'a scheme) : bool =
    let
      val () = validateBudget (bdg, "Scheme.isHypersurface")
      val c = requireDecided ("Scheme.isHypersurface", codimension bdg x)
    in
      if c <> 1 then false
      else
        let
          val sat = requireDecided ("Scheme.isHypersurface", saturatedIdeal bdg x)
          val (_, gb) =
            requireDecided ("Scheme.isHypersurface",
              PolyIdeal.groebnerBasis (toCommAlgBudget bdg) (#fctx (#ambient x)) sat)
        in
          List.length gb = 1
        end
    end

  fun isCurve (bdg : budget) (x : 'a scheme) : bool =
    requireDecided ("Scheme.isCurve", dimension bdg x) = 1

  fun isSurface (bdg : budget) (x : 'a scheme) : bool =
    requireDecided ("Scheme.isSurface", dimension bdg x) = 2

  (* Monomial helpers for weighted and multi-graded Bayer-Stillman Hilbert series *)
  fun monoDivides (a : MPoly.mono, b : MPoly.mono) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) <= Vector.sub (b, i) andalso go (i + 1))
    in
      go 0
    end

  fun isZeroMono (m : MPoly.mono) : bool = Vector.all (fn e => e = 0) m

  fun minimalizeMonos (ms : MPoly.mono list) : MPoly.mono list =
    let
      fun addOne (m, acc) =
        if List.exists (fn a => monoDivides (a, m)) acc then acc
        else m :: List.filter (fn a => not (monoDivides (m, a))) acc
    in
      List.foldl addOne [] ms
    end

  fun monoSupportCount (m : MPoly.mono) : int =
    Vector.foldl (fn (e, acc) => if e > 0 then acc + 1 else acc) 0 m

  fun singleVarOfMono (m : MPoly.mono) : (int * int) option =
    let
      val n = Vector.length m
      fun scan (i, found) =
        if i >= n then found
        else
          let val e = Vector.sub (m, i) in
            if e = 0 then scan (i + 1, found)
            else
              case found of
                NONE => scan (i + 1, SOME (i, e))
              | SOME _ => NONE
          end
    in
      scan (0, NONE)
    end

  fun polyOneMinusTPow (k : int) : IntPoly.t =
    if k <= 0 then IntPoly.zero
    else
      IntPoly.fromCoeffs (Vector.tabulate (k + 1, fn i =>
        if i = 0 then oneI else if i = k then negOneI else zeroI))

  fun polyShiftT (p : IntPoly.t, k : int) : IntPoly.t =
    if IntPoly.isZero p orelse k <= 0 then p
    else
      let
        val cs = IntPoly.toCoeffs p
        val len = Vector.length cs
      in
        IntPoly.fromCoeffs (Vector.tabulate (len + k, fn i =>
          if i < k then zeroI else Vector.sub (cs, i - k)))
      end

  fun choosePivotVar (n : int, ms : MPoly.mono list) : int =
    let
      val counts = Array.array (n, 0)
      val () =
        List.app (fn m =>
          let
            fun inc i =
              if i >= n then ()
              else (if Vector.sub (m, i) > 0 then Array.update (counts, i, Array.sub (counts, i) + 1) else ();
                    inc (i + 1))
          in
            inc 0
          end) ms
      fun best (i, bi, bc) =
        if i >= n then bi
        else
          let val c = Array.sub (counts, i) in
            if c > bc then best (i + 1, i, c) else best (i + 1, bi, bc)
          end
    in
      best (0, 0, ~1)
    end

  (* Weighted monomial Hilbert numerator N(t) such that H(S/<ms>; t) = N(t) / prod_i (1 - t^{w_i}) *)
  fun weightedMonomialHilbertNum (ws : int vector, ms0 : MPoly.mono list) : IntPoly.t =
    let
      val n = Vector.length ws
      fun go (msRaw : MPoly.mono list) : IntPoly.t =
        let val ms = minimalizeMonos msRaw in
          if List.null ms then IntPoly.one
          else if List.exists isZeroMono ms then IntPoly.zero
          else if List.all (fn m => monoSupportCount m = 1) ms then
            List.foldl (fn (m, acc) =>
              case singleVarOfMono m of
                SOME (v, e) => IntPoly.mul (acc, polyOneMinusTPow (e * Vector.sub (ws, v)))
              | NONE => acc) IntPoly.one ms
          else
            let
              val p = choosePivotVar (n, ms)
              val wp = Vector.sub (ws, p)
              val xp = Vector.tabulate (n, fn i => if i = p then 1 else 0)
              val plusXp = xp :: ms
              val colonXp =
                List.map (fn m =>
                  if Vector.sub (m, p) > 0 then
                    Vector.tabulate (n, fn i => if i = p then Vector.sub (m, i) - 1 else Vector.sub (m, i))
                  else m) ms
              val hPlus = go plusXp
              val hColon = go colonXp
            in
              IntPoly.add (hPlus, polyShiftT (hColon, wp))
            end
        end
    in
      go ms0
    end

  fun reduceOneMinusT (num0 : IntPoly.t, denExp0 : int) : {numerator : IntPoly.t, denominatorExp : int} =
    if IntPoly.isZero num0 then {numerator = IntPoly.zero, denominatorExp = 0}
    else
      let
        fun loop (p, d) =
          if d <= 0 then {numerator = p, denominatorExp = 0}
          else if IntPoly.eval (p, oneI) = zeroI then
            (case IntPoly.exactDiv (p, oneMinusT) of
               SOME q => loop (q, d - 1)
             | NONE => {numerator = p, denominatorExp = d})
          else {numerator = p, denominatorExp = d}
      in
        loop (num0, denExp0)
      end

  fun hilbertPolyFromSeries (num : IntPoly.t, d : int) : RatPoly.t =
    if IntPoly.isZero num orelse d <= 0 then RatPoly.zero
    else
      let
        val degQ = IntPoly.degree num
        fun factInf k =
          let fun go (i, acc) = if i > k then acc else go (i + 1, IntInf.* (acc, IntInf.fromInt i)) in
            go (2, oneI)
          end
        val invFact = Rational.make (oneI, factInf (d - 1))
        fun binomShiftPoly (k : int) : RatPoly.t =
          let
            fun go (j, acc) =
              if j >= d then acc
              else
                let val lin = RatPoly.add (RatPoly.x, RatPoly.const (Rational.fromInt (j - k))) in
                  go (j + 1, RatPoly.mul (acc, lin))
                end
          in
            RatPoly.scale (invFact, go (1, RatPoly.one))
          end
        fun sumTerms (k, acc) =
          if k > degQ then acc
          else
            let val ck = IntPoly.coeff (num, k) in
              if ck = zeroI then sumTerms (k + 1, acc)
              else sumTerms (k + 1, RatPoly.add (acc, RatPoly.scale (Rational.fromIntInf ck, binomShiftPoly k)))
            end
      in
        sumTerms (0, RatPoly.zero)
      end

  (* Multi-graded monomial Hilbert numerator Q(z_1, ..., z_r) as sparse IntInf MPoly over r variables *)
  fun multiGradedMonomialHilbertNum (dims : int vector, ms0 : MPoly.mono list)
        : IntInf.int MPoly.mpoly =
    let
      val r = Vector.length dims
      val nv = Vector.foldl (fn (d, acc) => acc + d + 1) 0 dims
      val zSp : MPoly.ring_spec = {vars = Vector.tabulate (r, fn k => "z" ^ Int.toString k)}
      val zCtx = RingCtx.intRingCtx
      val blockOfVar =
        let
          val arr = Array.array (nv, 0)
          fun fill (b, off) =
            if b >= r then ()
            else
              let
                val sz = Vector.sub (dims, b) + 1
                fun setK k =
                  if k >= sz then ()
                  else (Array.update (arr, off + k, b); setK (k + 1))
              in
                setK 0; fill (b + 1, off + sz)
              end
          val () = fill (0, 0)
        in
          Array.vector arr
        end
      val zOne = MPoly.const zCtx (zSp, oneI)
      val zZero = MPoly.zero zSp
      fun zVarPow (b : int, e : int) : IntInf.int MPoly.mpoly =
        MPoly.fromTerms zCtx (zSp, [(oneI, Vector.tabulate (r, fn i => if i = b then e else 0))])
      fun go (msRaw : MPoly.mono list) : IntInf.int MPoly.mpoly =
        let val ms = minimalizeMonos msRaw in
          if List.null ms then zOne
          else if List.exists isZeroMono ms then zZero
          else if List.all (fn m => monoSupportCount m = 1) ms then
            List.foldl (fn (m, acc) =>
              case singleVarOfMono m of
                SOME (v, e) =>
                  let val b = Vector.sub (blockOfVar, v) in
                    MPoly.mul zCtx (acc, MPoly.sub zCtx (zOne, zVarPow (b, e)))
                  end
              | NONE => acc) zOne ms
          else
            let
              val p = choosePivotVar (nv, ms)
              val bp = Vector.sub (blockOfVar, p)
              val xp = Vector.tabulate (nv, fn i => if i = p then 1 else 0)
              val plusXp = xp :: ms
              val colonXp =
                List.map (fn m =>
                  if Vector.sub (m, p) > 0 then
                    Vector.tabulate (nv, fn i => if i = p then Vector.sub (m, i) - 1 else Vector.sub (m, i))
                  else m) ms
            in
              MPoly.add zCtx (go plusXp, MPoly.mul zCtx (zVarPow (bp, 1), go colonXp))
            end
        end
    in
      go ms0
    end

  fun binomRatPoly (shift : int, k : int) : RatPoly.t =
    (* binom(t - shift + k, k) = prod_{j=1}^k (t - shift + j) / k! *)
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

  fun productHilbertData (dims : int vector, lms : MPoly.mono list)
        : {numerator : IntPoly.t, denominatorExp : int, hilbertPoly : RatPoly.t,
           dim : int, degree : IntInf.int} =
    let
      val qPoly = multiGradedMonomialHilbertNum (dims, lms)
      val terms = MPoly.toTerms qPoly
      val r = Vector.length dims
    in
      if List.null terms then
        {numerator = IntPoly.zero, denominatorExp = 0, hilbertPoly = RatPoly.zero, dim = ~1, degree = zeroI}
      else
        let
          val hPoly =
            List.foldl (fn ((c, aVec), acc) =>
              let
                fun prodFactors (b, pAcc) =
                  if b >= r then pAcc
                  else
                    let
                      val dk = Vector.sub (dims, b)
                      val ak = Vector.sub (aVec, b)
                    in
                      prodFactors (b + 1, RatPoly.mul (pAcc, binomRatPoly (ak, dk)))
                    end
                val termP = RatPoly.scale (Rational.fromIntInf c, prodFactors (0, RatPoly.one))
              in
                RatPoly.add (acc, termP)
              end) RatPoly.zero terms
          val dimX = RatPoly.degree hPoly
          fun factInf m =
            let fun go (i, acc) = if i > m then acc else go (i + 1, IntInf.* (acc, IntInf.fromInt i)) in
              go (2, oneI)
            end
          val degX =
            if dimX < 0 then zeroI
            else
              let
                val lc = RatPoly.lead hPoly
                val scaled = Rational.* (lc, Rational.fromIntInf (factInf dimX))
              in
                Rational.num scaled
              end
          (* Diagonal Segre Hilbert series H(t) = sum_{m>=0} h(m,...,m) t^m = N(t) / (1 - t)^{dimX + 1} *)
          val maxA =
            List.foldl (fn ((_, aVec), mx) =>
              Vector.foldl (fn (e, m2) => Int.max (e, m2)) mx aVec) 0 terms
          val dDen = Int.max (0, dimX + 1)
          val truncDeg = maxA + dDen
          fun diagVal m =
            List.foldl (fn ((c, aVec), acc) =>
              let
                fun prodB (b, pAcc) =
                  if b >= r then pAcc
                  else
                    let
                      val dk = Vector.sub (dims, b)
                      val ak = Vector.sub (aVec, b)
                    in
                      prodB (b + 1, IntInf.* (pAcc, binomIntInf (m - ak + dk, dk)))
                    end
              in
                IntInf.+ (acc, IntInf.* (c, prodB (0, oneI)))
              end) zeroI terms
          val hCoeffs = Vector.tabulate (truncDeg + 1, diagVal)
          val hTrunc = IntPoly.fromCoeffs hCoeffs
          val oneMinusTD = IntPoly.pow (oneMinusT, dDen)
          val prodFull = IntPoly.mul (hTrunc, oneMinusTD)
          val numTrunc =
            IntPoly.fromCoeffs (Vector.tabulate (truncDeg + 1, fn i => IntPoly.coeff (prodFull, i)))
          val {numerator, denominatorExp} = reduceOneMinusT (numTrunc, dDen)
        in
          {
            numerator = numerator,
            denominatorExp = denominatorExp,
            hilbertPoly = hPoly,
            dim = dimX,
            degree = degX
          }
        end
    end

  fun schemeHilbertInfo (oper : string) (bdg : budget) (x : 'a scheme)
        : ({numerator : IntPoly.t, denominatorExp : int, hilbertPoly : RatPoly.t,
            dim : int, degree : IntInf.int}, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, oper)
      val amb = #ambient x
      val cBdg = toCommAlgBudget bdg
      val fctx = #fctx amb
    in
      case saturatedIdeal bdg x of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided sat =>
          if PolyIdeal.isUnit cBdg fctx sat then
            MathError.Decided {
              numerator = IntPoly.zero,
              denominatorExp = 0,
              hilbertPoly = RatPoly.zero,
              dim = ~1,
              degree = zeroI
            }
          else
            (case #kind amb of
               Affine _ =>
                 (case PolyIdeal.hilbertData cBdg fctx sat of
                    MathError.Undetermined u => MathError.Undetermined u
                  | MathError.Decided hd =>
                      MathError.Decided {
                        numerator = #numerator hd,
                        denominatorExp = #denominatorExp hd,
                        hilbertPoly = #hilbertPoly hd,
                        dim = #dimension hd,
                        degree = #degree hd
                      })
             | Projective _ =>
                 (case PolyIdeal.hilbertData cBdg fctx sat of
                    MathError.Undetermined u => MathError.Undetermined u
                  | MathError.Decided hd =>
                      MathError.Decided {
                        numerator = #numerator hd,
                        denominatorExp = #denominatorExp hd,
                        hilbertPoly = #hilbertPoly hd,
                        dim = #dimension hd - 1,
                        degree = #degree hd
                      })
             | WeightedProjective ws =>
                 (case PolyIdeal.groebnerBasis cBdg fctx sat of
                    MathError.Undetermined u => MathError.Undetermined u
                  | MathError.Decided (_, gb) =>
                      let
                        val lms = List.mapPartial GroebnerCtx.leadMono gb
                        val wNum = weightedMonomialHilbertNum (ws, lms)
                        (* Denominator is prod (1 - t^{w_i}) = (1 - t)^nv * C(t) where C(t) = prod (1 + t + ... + t^{w_i - 1}) *)
                        val nv = Vector.length ws
                        val cPoly =
                          Vector.foldl (fn (w, acc) =>
                            if w <= 1 then acc
                            else
                              let val cyc = IntPoly.fromCoeffs (Vector.tabulate (w, fn _ => oneI)) in
                                IntPoly.mul (acc, cyc)
                              end) IntPoly.one ws
                      in
                        case IntPoly.exactDiv (wNum, cPoly) of
                          SOME cleanNum =>
                            let
                              val {numerator, denominatorExp} = reduceOneMinusT (cleanNum, nv)
                              val hPoly = hilbertPolyFromSeries (numerator, denominatorExp)
                              val degVal = IntPoly.eval (numerator, oneI)
                            in
                              MathError.Decided {
                                numerator = numerator,
                                denominatorExp = denominatorExp,
                                hilbertPoly = hPoly,
                                dim = denominatorExp - 1,
                                degree = degVal
                              }
                            end
                        | NONE =>
                            (* General orbifold case: cancel shared (1-t) factors; exact pole order = dim + 1 *)
                            let
                              val {numerator = redW, denominatorExp = dCone} = reduceOneMinusT (wNum, nv)
                              val cAt1 = IntPoly.eval (cPoly, oneI)
                              val nAt1 = IntPoly.eval (redW, oneI)
                              val degVal =
                                if cAt1 > zeroI andalso IntInf.rem (nAt1, cAt1) = zeroI then
                                  IntInf.div (nAt1, cAt1)
                                else nAt1
                              val hPoly = hilbertPolyFromSeries (redW, dCone)
                            in
                              MathError.Decided {
                                numerator = redW,
                                denominatorExp = dCone,
                                hilbertPoly = hPoly,
                                dim = dCone - 1,
                                degree = degVal
                              }
                            end
                      end)
             | ProductProjective dims =>
                 (case PolyIdeal.groebnerBasis cBdg fctx sat of
                    MathError.Undetermined u => MathError.Undetermined u
                  | MathError.Decided (_, gb) =>
                      let val lms = List.mapPartial GroebnerCtx.leadMono gb in
                        MathError.Decided (productHilbertData (dims, lms))
                      end))
    end

  fun degree (bdg : budget) (x : 'a scheme)
        : (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision =
    case schemeHilbertInfo "Scheme.degree" bdg x of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided info => MathError.Decided (#degree info)

  fun hilbertPolynomial (bdg : budget) (x : 'a scheme)
        : (RatPoly.t, 'a GroebnerCtx.poly list) MathError.decision =
    if isAffine x then
      MathError.raiseError (MathError.Domain, "Scheme.hilbertPolynomial",
        "Hilbert polynomial requires a projective scheme")
    else
      case schemeHilbertInfo "Scheme.hilbertPolynomial" bdg x of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided info => MathError.Decided (#hilbertPoly info)

  fun hilbertSeries (bdg : budget) (x : 'a scheme)
        : ({numerator : IntPoly.t, denominatorExp : int}, 'a GroebnerCtx.poly list) MathError.decision =
    if isAffine x then
      MathError.raiseError (MathError.Domain, "Scheme.hilbertSeries",
        "Hilbert series requires a projective scheme")
    else
      case schemeHilbertInfo "Scheme.hilbertSeries" bdg x of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided info =>
          MathError.Decided {numerator = #numerator info, denominatorExp = #denominatorExp info}

  fun arithmeticGenus (bdg : budget) (x : 'a scheme)
        : (int, 'a GroebnerCtx.poly list) MathError.decision =
    if isAffine x then
      MathError.raiseError (MathError.Domain, "Scheme.arithmeticGenus",
        "arithmetic genus requires a projective scheme")
    else
      case schemeHilbertInfo "Scheme.arithmeticGenus" bdg x of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided info =>
          let val d = #dim info in
            if d < 0 then MathError.Decided ~1
            else
              let
                val p0 = RatPoly.eval (#hilbertPoly info, Rational.zero)
                val p0Minus1 = Rational.- (p0, Rational.one)
                val vInf = Rational.num p0Minus1
                val signed = if d mod 2 = 0 then vInf else IntInf.~ vInf
              in
                MathError.Decided (IntInf.toInt signed)
              end
          end

  (* ---- Radical, primary, and irreducible decomposition ---- *)

  fun reducedSubscheme (bdg : budget)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (x : 'a scheme) : ('a scheme, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.reducedSubscheme")
      val amb = #ambient x
      val cBdg = toCommAlgBudget bdg
      val fctx = #fctx amb
    in
      case saturatedIdeal bdg x of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided sat =>
          if PolyIdeal.isUnit cBdg fctx sat then MathError.Decided (emptyScheme amb)
          else if PolyIdeal.isZero cBdg fctx sat then MathError.Decided (ambientAsScheme amb)
          else
            (case PolyIdeal.radical cBdg fctx factorUni sat of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided rad =>
                 (case saturateIdealInAmbient bdg (amb, PolyIdeal.fromGens fctx (#ring amb, PolyIdeal.gens rad)) of
                    MathError.Undetermined u => MathError.Undetermined u
                  | MathError.Decided radSat =>
                      MathError.Decided {ambient = amb, ideal = radSat, saturated = true}))
    end

  fun isReduced (bdg : budget)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (x : 'a scheme) : bool =
    let
      val () = validateBudget (bdg, "Scheme.isReduced")
      val amb = #ambient x
      val cBdg = toCommAlgBudget bdg
      val fctx = #fctx amb
      val sat = requireDecided ("Scheme.isReduced", saturatedIdeal bdg x)
    in
      if PolyIdeal.isUnit cBdg fctx sat orelse PolyIdeal.isZero cBdg fctx sat then true
      else PolyIdeal.isRadical cBdg fctx factorUni sat
    end

  fun primaryComponents (bdg : budget)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (x : 'a scheme) : ('a scheme list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.primaryComponents")
      val amb = #ambient x
      val cBdg = toCommAlgBudget bdg
      val fctx = #fctx amb
    in
      case saturatedIdeal bdg x of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided sat =>
          if PolyIdeal.isUnit cBdg fctx sat then MathError.Decided []
          else if PolyIdeal.isZero cBdg fctx sat then MathError.Decided [ambientAsScheme amb]
          else
            (case PolyIdeal.primaryDecomposition cBdg fctx factorUni sat of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided comps =>
                 let
                   fun convert ([], acc) = MathError.Decided (List.rev acc)
                     | convert ((c : 'a PolyIdeal.primary_component) :: rest, acc) =
                         let val qInR = PolyIdeal.fromGens fctx (#ring amb, PolyIdeal.gens (#primary c)) in
                           case saturateIdealInAmbient bdg (amb, qInR) of
                             MathError.Undetermined u => MathError.Undetermined u
                           | MathError.Decided qSat =>
                               if PolyIdeal.isUnit cBdg fctx qSat then convert (rest, acc)
                               else convert (rest, {ambient = amb, ideal = qSat, saturated = true} :: acc)
                         end
                 in
                   convert (comps, [])
                 end)
    end

  fun irreducibleComponents (bdg : budget)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (x : 'a scheme) : ('a scheme list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.irreducibleComponents")
      val amb = #ambient x
      val cBdg = toCommAlgBudget bdg
      val fctx = #fctx amb
    in
      case saturatedIdeal bdg x of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided sat =>
          if PolyIdeal.isUnit cBdg fctx sat then MathError.Decided []
          else if PolyIdeal.isZero cBdg fctx sat then MathError.Decided [ambientAsScheme amb]
          else
            (case PolyIdeal.primaryDecomposition cBdg fctx factorUni sat of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided comps =>
                 let
                   fun filterPrimes ([], acc) = MathError.Decided (List.rev acc)
                     | filterPrimes ((c : 'a PolyIdeal.primary_component) :: rest, acc) =
                         let val pInR = PolyIdeal.fromGens fctx (#ring amb, PolyIdeal.gens (#associatedPrime c)) in
                           case saturateIdealInAmbient bdg (amb, pInR) of
                             MathError.Undetermined u => MathError.Undetermined u
                           | MathError.Decided pSat =>
                               if PolyIdeal.isUnit cBdg fctx pSat then filterPrimes (rest, acc)
                               else filterPrimes (rest, pSat :: acc)
                         end
                 in
                   case filterPrimes (comps, []) of
                     MathError.Undetermined u => MathError.Undetermined u
                   | MathError.Decided satPrimes =>
                       let
                         (* Deduplicate primes and keep only minimal primes (drop embedded primes) *)
                         fun dedup ([], acc) = List.rev acc
                           | dedup (p :: ps, acc) =
                               if List.exists (fn q => PolyIdeal.equal cBdg fctx (p, q)) acc then
                                 dedup (ps, acc)
                               else dedup (ps, p :: acc)
                         val uniq = dedup (satPrimes, [])
                         val minimal =
                           List.filter (fn p =>
                             not (List.exists (fn q =>
                               not (PolyIdeal.equal cBdg fctx (p, q))
                               andalso PolyIdeal.isSubset cBdg fctx (q, p)) uniq)) uniq
                       in
                         MathError.Decided (List.map (fn p => {ambient = amb, ideal = p, saturated = true}) minimal)
                       end
                 end)
    end

  fun isIrreducible (bdg : budget)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (x : 'a scheme) : bool =
    let
      val comps = requireDecided ("Scheme.isIrreducible", irreducibleComponents bdg factorUni x)
    in
      List.length comps = 1
    end

  fun isIntegral (bdg : budget)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (x : 'a scheme) : bool =
    isIrreducible bdg factorUni x andalso isReduced bdg factorUni x

  (* ---- Singularities, Jacobian criterion, and tangent spaces ---- *)

  fun jacobianOfPolys (rCtx : 'a RingCtx.ring_ctx, nv : int, polys : 'a MPoly.mpoly list)
        : 'a MPoly.mpoly MatCtx.mat =
    Vector.fromList (List.map (fn f =>
      Vector.tabulate (nv, fn j => MPoly.deriv rCtx (f, j))) polys)

  fun jacobianMatrix (x : 'a scheme) : 'a MPoly.mpoly MatCtx.mat =
    let
      val amb = #ambient x
      val rCtx = #ring (#fctx amb)
      val nv = numVarsOf amb
    in
      jacobianOfPolys (rCtx, nv, definingPolys x)
    end

  fun detMPoly (rCtx : 'a RingCtx.ring_ctx, sp : MPoly.ring_spec,
                mat : 'a MPoly.mpoly vector vector) : 'a MPoly.mpoly =
    let
      val k = Vector.length mat
    in
      if k = 0 then MPoly.const rCtx (sp, #one rCtx)
      else if k = 1 then Vector.sub (Vector.sub (mat, 0), 0)
      else if k = 2 then
        let
          val a = Vector.sub (Vector.sub (mat, 0), 0)
          val b = Vector.sub (Vector.sub (mat, 0), 1)
          val c = Vector.sub (Vector.sub (mat, 1), 0)
          val d = Vector.sub (Vector.sub (mat, 1), 1)
        in
          MPoly.sub rCtx (MPoly.mul rCtx (a, d), MPoly.mul rCtx (b, c))
        end
      else
        let
          fun loop (col, acc) =
            if col >= k then acc
            else
              let val entry = Vector.sub (Vector.sub (mat, 0), col) in
                if MPoly.isZero entry then loop (col + 1, acc)
                else
                  let
                    val subMat =
                      Vector.tabulate (k - 1, fn r =>
                        Vector.tabulate (k - 1, fn c =>
                          Vector.sub (Vector.sub (mat, r + 1), if c < col then c else c + 1)))
                    val minor = detMPoly (rCtx, sp, subMat)
                    val prod = MPoly.mul rCtx (entry, minor)
                    val acc' = if col mod 2 = 0 then MPoly.add rCtx (acc, prod)
                               else MPoly.sub rCtx (acc, prod)
                  in
                    loop (col + 1, acc')
                  end
              end
        in
          loop (0, MPoly.zero sp)
        end
    end

  fun chooseK (n : int, k : int) : int list list =
    if k = 0 then [[]]
    else if k > n then []
    else
      let
        fun go (start, left) =
          if left = 0 then [[]]
          else if start > n - left then []
          else List.map (fn rs => start :: rs) (go (start + 1, left - 1)) @ go (start + 1, left)
      in
        go (0, k)
      end

  fun singularSubscheme (bdg : budget) (x : 'a scheme)
        : ('a scheme, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.singularSubscheme")
      val amb = #ambient x
      val fctx = #fctx amb
      val rCtx = #ring fctx
      val sp = #spec amb
      val nv = numVarsOf amb
      val cBdg = toCommAlgBudget bdg
    in
      case saturatedIdeal bdg x of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided sat =>
          if PolyIdeal.isUnit cBdg fctx sat then MathError.Decided (emptyScheme amb)
          else
            (case dimension bdg {ambient = amb, ideal = sat, saturated = true} of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided d =>
                 let val c = ambientDim amb - d in
                   if c <= 0 then MathError.Decided (emptyScheme amb)
                   else
                     (case PolyIdeal.groebnerBasis cBdg fctx sat of
                        MathError.Undetermined u => MathError.Undetermined u
                      | MathError.Decided (_, gb) =>
                          let
                            val gs = List.map (GroebnerCtx.toMPoly rCtx) gb
                            val m = List.length gs
                            val jac = jacobianOfPolys (rCtx, nv, gs)
                            val rowCombs = chooseK (m, c)
                            val colCombs = chooseK (nv, c)
                            val minors =
                              List.foldl (fn (rs, accR) =>
                                let val rV = Vector.fromList rs in
                                  List.foldl (fn (cs, accC) =>
                                    let
                                      val cV = Vector.fromList cs
                                      val subM =
                                        Vector.tabulate (c, fn i =>
                                          let val row = Vector.sub (jac, Vector.sub (rV, i)) in
                                            Vector.tabulate (c, fn j => Vector.sub (row, Vector.sub (cV, j)))
                                          end)
                                      val dPoly = detMPoly (rCtx, sp, subM)
                                    in
                                      if MPoly.isZero dPoly then accC else dPoly :: accC
                                    end) accR colCombs
                                end) [] rowCombs
                            val singId0 = PolyIdeal.fromGens fctx (#ring amb, gs @ minors)
                          in
                            case saturateIdealInAmbient bdg (amb, singId0) of
                              MathError.Undetermined u => MathError.Undetermined u
                            | MathError.Decided singSat =>
                                MathError.Decided {ambient = amb, ideal = singSat, saturated = true}
                          end)
                 end)
    end

  fun isNonsingular (bdg : budget) (x : 'a scheme) : bool =
    let
      val sing = requireDecided ("Scheme.isNonsingular", singularSubscheme bdg x)
    in
      isEmpty bdg sing
    end

  fun isPointOn (x : 'a scheme, pt : 'a point) : bool =
    let
      val amb = #ambient x
      val rCtx = #ring (#fctx amb)
      val nv = numVarsOf amb
    in
      if Vector.length pt <> nv then
        MathError.raiseError (MathError.DimensionMismatch, "Scheme.isPointOn",
          "point length does not match ambient space")
      else if not (isValidAmbientPoint (amb, pt)) then false
      else
        List.all (fn f => #isZero rCtx (MPoly.eval rCtx (f, pt))) (definingPolys x)
    end

  fun isSingularAt (bdg : budget) (x : 'a scheme, pt : 'a point) : bool =
    let
      val () = validateBudget (bdg, "Scheme.isSingularAt")
      val amb = #ambient x
      val fctx = #fctx amb
      val rCtx = #ring fctx
      val nv = numVarsOf amb
      val () =
        if isPointOn (x, pt) then ()
        else MathError.raiseError (MathError.Domain, "Scheme.isSingularAt",
               "point does not lie on the scheme")
      val sat = requireDecided ("Scheme.isSingularAt", saturatedIdeal bdg x)
      val c = requireDecided ("Scheme.isSingularAt", codimension bdg {ambient = amb, ideal = sat, saturated = true})
    in
      if c <= 0 then false
      else
        let
          val gs = PolyIdeal.gens sat
          val jac = jacobianOfPolys (rCtx, nv, gs)
          val jacAtPt = Vector.map (Vector.map (fn p => MPoly.eval rCtx (p, pt))) jac
          val rk = if Vector.length jacAtPt = 0 then 0 else MatCtx.rank fctx jacAtPt
        in
          rk < c
        end
    end

  fun tangentSpace (bdg : budget) (x : 'a scheme, pt : 'a point)
        : ('a scheme, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.tangentSpace")
      val amb = #ambient x
      val fctx = #fctx amb
      val rCtx = #ring fctx
      val sp = #spec amb
      val nv = numVarsOf amb
      val () =
        if isPointOn (x, pt) then ()
        else MathError.raiseError (MathError.Domain, "Scheme.tangentSpace",
               "point does not lie on the scheme")
    in
      case saturatedIdeal bdg x of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided sat =>
          let
            val gs = PolyIdeal.gens sat
            val jac = jacobianOfPolys (rCtx, nv, gs)
            val m = Vector.length jac
            val linForms =
              case #kind amb of
                Affine _ =>
                  List.mapPartial (fn i =>
                    let
                      val row = Vector.sub (jac, i)
                      val form =
                        Vector.foldli (fn (j, dfj, acc) =>
                          let val c = MPoly.eval rCtx (dfj, pt) in
                            if #isZero rCtx c then acc
                            else
                              let
                                val diff = MPoly.sub rCtx (MPoly.var rCtx (sp, j),
                                             MPoly.const rCtx (sp, Vector.sub (pt, j)))
                              in
                                MPoly.add rCtx (acc, MPoly.scale rCtx (c, diff))
                              end
                          end) (MPoly.zero sp) row
                    in
                      if MPoly.isZero form then NONE else SOME form
                    end) (List.tabulate (m, fn i => i))
              | Projective _ =>
                  List.mapPartial (fn i =>
                    let
                      val row = Vector.sub (jac, i)
                      val form =
                        Vector.foldli (fn (j, dfj, acc) =>
                          let val c = MPoly.eval rCtx (dfj, pt) in
                            if #isZero rCtx c then acc
                            else MPoly.add rCtx (acc, MPoly.scale rCtx (c, MPoly.var rCtx (sp, j)))
                          end) (MPoly.zero sp) row
                    in
                      if MPoly.isZero form then NONE else SOME form
                    end) (List.tabulate (m, fn i => i))
              | WeightedProjective ws =>
                  (* Linearization preserving weighted homogeneity via pivot coordinate *)
                  let
                    val allOnes = Vector.all (fn w => w = 1) ws
                  in
                    if allOnes then
                      List.mapPartial (fn i =>
                        let
                          val row = Vector.sub (jac, i)
                          val form =
                            Vector.foldli (fn (j, dfj, acc) =>
                              let val c = MPoly.eval rCtx (dfj, pt) in
                                if #isZero rCtx c then acc
                                else MPoly.add rCtx (acc, MPoly.scale rCtx (c, MPoly.var rCtx (sp, j)))
                              end) (MPoly.zero sp) row
                        in
                          if MPoly.isZero form then NONE else SOME form
                        end) (List.tabulate (m, fn i => i))
                    else
                      let
                        val maxW = Vector.foldl Int.max 1 ws
                        fun findW1 i =
                          if i >= nv then ~1
                          else if Vector.sub (ws, i) = 1 andalso not (#isZero rCtx (Vector.sub (pt, i))) then i
                          else findW1 (i + 1)
                        val piv = findW1 0
                      in
                        if piv < 0 then []
                        else
                          let
                            val xPiv = MPoly.var rCtx (sp, piv)
                            val pPiv = Vector.sub (pt, piv)
                          in
                            List.mapPartial (fn i =>
                              let
                                val row = Vector.sub (jac, i)
                                val form =
                                  Vector.foldli (fn (j, dfj, acc) =>
                                    if j = piv then acc
                                    else
                                      let val c = MPoly.eval rCtx (dfj, pt) in
                                        if #isZero rCtx c then acc
                                        else
                                          let
                                            val wj = Vector.sub (ws, j)
                                            val pPivPow = RingCtx.pow rCtx (pPiv, IntInf.fromInt wj)
                                            val xPivPow = MPoly.pow rCtx (xPiv, wj)
                                            val term =
                                              MPoly.sub rCtx
                                                (MPoly.scale rCtx (pPivPow, MPoly.var rCtx (sp, j)),
                                                 MPoly.scale rCtx (Vector.sub (pt, j), xPivPow))
                                            val pad = MPoly.pow rCtx (xPiv, maxW - wj)
                                          in
                                            MPoly.add rCtx (acc, MPoly.scale rCtx (c, MPoly.mul rCtx (pad, term)))
                                          end
                                      end) (MPoly.zero sp) row
                              in
                                if MPoly.isZero form then NONE else SOME form
                              end) (List.tabulate (m, fn i => i))
                          end
                      end
                  end
              | ProductProjective _ =>
                  (* Multi-homogeneous tangent forms of multidegree (1,...,1) using one nonzero pivot per block *)
                  let
                    val blocks = projBlocksOf amb
                    val pivs =
                      Vector.fromList (List.map (fn (off, sz) =>
                        let
                          fun findNz k =
                            if k >= sz then off
                            else if not (#isZero rCtx (Vector.sub (pt, off + k))) then off + k
                            else findNz (k + 1)
                        in
                          findNz 0
                        end) blocks)
                    val numB = Vector.length pivs
                    fun otherPivProd skipB =
                      let
                        fun go (b, acc) =
                          if b >= numB then acc
                          else if b = skipB then go (b + 1, acc)
                          else go (b + 1, MPoly.mul rCtx (acc, MPoly.var rCtx (sp, Vector.sub (pivs, b))))
                      in
                        go (0, MPoly.const rCtx (sp, #one rCtx))
                      end
                    val blockOfVar =
                      let
                        val arr = Array.array (nv, 0)
                        val _ =
                          List.foldl (fn ((off, sz), b) =>
                            let
                              fun fill k =
                                if k >= sz then () else (Array.update (arr, off + k, b); fill (k + 1))
                            in
                              fill 0; b + 1
                            end) 0 blocks
                      in
                        Array.vector arr
                      end
                  in
                    List.mapPartial (fn i =>
                      let
                        val row = Vector.sub (jac, i)
                        val form =
                          Vector.foldli (fn (j, dfj, acc) =>
                            let
                              val b = Vector.sub (blockOfVar, j)
                              val piv = Vector.sub (pivs, b)
                            in
                              if j = piv then acc
                              else
                                let val c = MPoly.eval rCtx (dfj, pt) in
                                  if #isZero rCtx c then acc
                                  else
                                    let
                                      val pPiv = Vector.sub (pt, piv)
                                      val linB =
                                        MPoly.sub rCtx
                                          (MPoly.scale rCtx (pPiv, MPoly.var rCtx (sp, j)),
                                           MPoly.scale rCtx (Vector.sub (pt, j), MPoly.var rCtx (sp, piv)))
                                      val scaled = MPoly.mul rCtx (linB, otherPivProd b)
                                    in
                                      MPoly.add rCtx (acc, MPoly.scale rCtx (c, scaled))
                                    end
                                end
                            end) (MPoly.zero sp) row
                      in
                        if MPoly.isZero form then NONE else SOME form
                      end) (List.tabulate (m, fn i => i))
                  end
          in
            MathError.Decided (fromPolys (amb, linForms))
          end
    end

  (* ---- Affine patches and projective closure ---- *)

  fun affinePatch (x : 'a scheme, idx : int) : 'a affine_patch_info =
    let
      val amb = #ambient x
      val () =
        if isAffineAmbient amb then
          MathError.raiseError (MathError.Domain, "Scheme.affinePatch",
            "cannot take affine patch of an affine scheme")
        else ()
      val fctx = #fctx amb
      val rCtx = #ring fctx
      val vars = #vars (#spec amb)
      val nv = Vector.length vars
      val blocks = projBlocksOf amb
      val totalPatches = List.foldl (fn ((_, sz), acc) => acc * sz) 1 blocks
      val () =
        if idx < 0 orelse idx >= totalPatches then
          MathError.raiseError (MathError.Domain, "Scheme.affinePatch",
            "affine patch index out of range")
        else ()
      (* Decode mixed-radix patch index into one chosen variable index per block *)
      fun decode ([], _, acc) = List.rev acc
        | decode ((off, sz) :: rest, rem, acc) =
            let
              val stride = List.foldl (fn ((_, s), a) => a * s) 1 rest
              val chosen = rem div stride
            in
              decode (rest, rem mod stride, (off + chosen) :: acc)
            end
      val setOneIndices = decode (blocks, idx, [])
      val isSetOne =
        let
          val arr = Array.array (nv, false)
          val () = List.app (fn i => Array.update (arr, i, true)) setOneIndices
        in
          Array.vector arr
        end
      val keepIdxList =
        List.filter (fn i => not (Vector.sub (isSetOne, i))) (List.tabulate (nv, fn i => i))
      val affVars = Vector.fromList (List.map (fn i => Vector.sub (vars, i)) keepIdxList)
      val affAmb = affineSpace (fctx, affVars)
      val affSp = #spec affAmb
      val nAff = Vector.length affVars
      val keepIdxVec = Vector.fromList keepIdxList
      fun dehomPoly (p : 'a MPoly.mpoly) : 'a MPoly.mpoly =
        MPoly.fromTerms rCtx (affSp,
          List.map (fn (c, m) =>
            (c, Vector.tabulate (nAff, fn k => Vector.sub (m, Vector.sub (keepIdxVec, k)))))
            (MPoly.toTerms p))
      val affPolys = List.map dehomPoly (definingPolys x)
    in
      {
        patchIndex = idx,
        affineAmbient = affAmb,
        patchScheme = fromPolys (affAmb, affPolys)
      }
    end

  fun homogenizePoly (rCtx : 'a RingCtx.ring_ctx, projSp : MPoly.ring_spec, nAff : int,
                      p : 'a MPoly.mpoly) : 'a MPoly.mpoly =
    let
      val d = MPoly.totalDegree p
    in
      if d < 0 then MPoly.zero projSp
      else
        MPoly.fromTerms rCtx (projSp,
          List.map (fn (c, m) =>
            let
              val td = Vector.foldl (op +) 0 m
              val hExp = d - td
            in
              (c, Vector.tabulate (nAff + 1, fn i => if i < nAff then Vector.sub (m, i) else hExp))
            end) (MPoly.toTerms p))
    end

  fun projectiveClosure (bdg : budget) (x : 'a scheme)
        : ('a scheme, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.projectiveClosure")
      val amb = #ambient x
      val () =
        if isAffineAmbient amb then ()
        else MathError.raiseError (MathError.Domain, "Scheme.projectiveClosure",
               "projectiveClosure requires an affine scheme")
      val fctx = #fctx amb
      val rCtx = #ring fctx
      val cBdg = toCommAlgBudget bdg
      val vars = #vars (#spec amb)
      val nAff = Vector.length vars
      val hName = List.hd (freshVarNames (vars, "h", 1))
      val projVars = Vector.tabulate (nAff + 1, fn i =>
        if i < nAff then Vector.sub (vars, i) else hName)
      val projAmb = projectiveSpace (fctx, projVars)
      val projSp = #spec projAmb
      val grevRing : GroebnerCtx.ring = {spec = #spec amb, order = GroebnerCtx.GrevLex}
      val idGrev = PolyIdeal.fromGens fctx (grevRing, definingPolys x)
    in
      case PolyIdeal.groebnerBasis cBdg fctx idGrev of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided (_, gb) =>
          let
            val homPolys =
              List.map (fn g => homogenizePoly (rCtx, projSp, nAff, GroebnerCtx.toMPoly rCtx g)) gb
            val resId = PolyIdeal.fromGens fctx (#ring projAmb, homPolys)
          in
            MathError.Decided {ambient = projAmb, ideal = resId, saturated = true}
          end
    end

  (* ---- Scheme-theoretic set operations and blowups ---- *)

  fun intersection (bdg : budget) (x : 'a scheme, y : 'a scheme)
        : ('a scheme, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.intersection")
      val () = requireSameAmbient ("Scheme.intersection", #ambient x, #ambient y)
      val amb = #ambient x
      val sumId = PolyIdeal.add (#fctx amb) (#ideal x, #ideal y)
    in
      case saturateIdealInAmbient bdg (amb, sumId) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided sat =>
          MathError.Decided {ambient = amb, ideal = sat, saturated = true}
    end

  fun union (bdg : budget) (x : 'a scheme, y : 'a scheme)
        : ('a scheme, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.union")
      val () = requireSameAmbient ("Scheme.union", #ambient x, #ambient y)
      val amb = #ambient x
      val fctx = #fctx amb
    in
      case saturatedIdeal bdg x of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided satX =>
          (case saturatedIdeal bdg y of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided satY =>
               (case exactIntersectIdeals (bdg, fctx, #ring amb, PolyIdeal.gens satX, PolyIdeal.gens satY) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided interId =>
                    MathError.Decided {ambient = amb, ideal = interId, saturated = true}))
    end

  fun difference (bdg : budget) (x : 'a scheme, y : 'a scheme)
        : ('a scheme, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.difference")
      val () = requireSameAmbient ("Scheme.difference", #ambient x, #ambient y)
      val amb = #ambient x
      val fctx = #fctx amb
    in
      case saturatedIdeal bdg x of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided satX =>
          (case saturatedIdeal bdg y of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided satY =>
               (case exactSatByIdeal (bdg, fctx, #ring amb, PolyIdeal.gens satX, PolyIdeal.gens satY) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided diffId =>
                    (case saturateIdealInAmbient bdg (amb, diffId) of
                       MathError.Undetermined u => MathError.Undetermined u
                     | MathError.Decided diffSat =>
                         MathError.Decided {ambient = amb, ideal = diffSat, saturated = true})))
    end

  (* Generate all monomials of exact multi-degree `targetDegs` over `amb` *)
  fun monomialsOfMultiDeg (amb : 'a ambient, targetDegs : int list) : MPoly.mono list =
    let
      val blocks = projBlocksOf amb
      fun blockMonos (sz : int, deg : int) : int list list =
        if deg < 0 then []
        else if sz = 1 then [[deg]]
        else
          let
            fun loop e =
              if e > deg then []
              else List.map (fn rest => e :: rest) (blockMonos (sz - 1, deg - e)) @ loop (e + 1)
          in
            loop 0
          end
      fun combine ([], []) = [[]]
        | combine ((_, sz) :: bs, d :: ds) =
            let
              val cur = blockMonos (sz, d)
              val tail = combine (bs, ds)
            in
              List.concat (List.map (fn c => List.map (fn t => c @ t) tail) cur)
            end
        | combine _ = []
    in
      List.map Vector.fromList (combine (blocks, targetDegs))
    end

  fun multiDegOfPoly (amb : 'a ambient, p : 'a MPoly.mpoly) : int list =
    case MPoly.toTerms p of
      [] => List.map (fn _ => 0) (#gradings amb)
    | (_, m0) :: _ => List.map (fn w => weightedDot (w, m0)) (#gradings amb)

  fun equalizeGeneratorDegrees (amb : 'a ambient, polys : 'a MPoly.mpoly list)
        : 'a MPoly.mpoly list =
    let
      val rCtx = #ring (#fctx amb)
      val sp = #spec amb
      val degsList = List.map (fn p => multiDegOfPoly (amb, p)) polys
      fun maxVec (a, b) = ListPair.map Int.max (a, b)
      val maxDegs =
        case degsList of
          [] => []
        | d0 :: rest => List.foldl maxVec d0 rest
      val expanded =
        List.concat (ListPair.map (fn (p, degs) =>
          let val diff = ListPair.map (op -) (maxDegs, degs) in
            if List.all (fn e => e = 0) diff then [p]
            else
              List.map (fn m =>
                MPoly.mul rCtx (MPoly.fromTerms rCtx (sp, [(#one rCtx, m)]), p))
                (monomialsOfMultiDeg (amb, diff))
          end) (polys, degsList))
    in
      expanded
    end

  fun blowup (bdg : budget) (x : 'a scheme, center : 'a scheme)
        : ('a blowup_result, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.blowup")
      val () = requireSameAmbient ("Scheme.blowup", #ambient x, #ambient center)
      val () =
        if #maxBlowupSteps bdg < 1 then
          MathError.raiseError (MathError.Budget, "Scheme.blowup", "maxBlowupSteps budget is 0")
        else ()
      val amb0 = #ambient x
      val fctx = #fctx amb0
      val rCtx = #ring fctx
      val cBdg = toCommAlgBudget bdg

      (* Handle affine ambient by lifting both X and center to their projective closure in P^n *)
      fun prepareProjective ()
            : ('a ambient * 'a scheme * 'a scheme, 'a GroebnerCtx.poly list) MathError.decision =
        case #kind amb0 of
          Projective _ => MathError.Decided (amb0, x, center)
        | ProductProjective _ => MathError.Decided (amb0, x, center)
        | WeightedProjective ws =>
            if Vector.all (fn w => w = 1) ws then
              let
                val pAmb = projectiveSpace (fctx, #vars (#spec amb0))
              in
                MathError.Decided (pAmb, fromPolys (pAmb, definingPolys x), fromPolys (pAmb, definingPolys center))
              end
            else
              MathError.raiseError (MathError.Unsupported, "Scheme.blowup",
                "blowup in non-trivially weighted projective ambient is unsupported")
        | Affine nAff =>
            let
              val vars = #vars (#spec amb0)
              val hName = List.hd (freshVarNames (vars, "h", 1))
              val projVars = Vector.tabulate (nAff + 1, fn i =>
                if i < nAff then Vector.sub (vars, i) else hName)
              val projAmb = projectiveSpace (fctx, projVars)
              val projSp = #spec projAmb
              val grevRing : GroebnerCtx.ring = {spec = #spec amb0, order = GroebnerCtx.GrevLex}
              val idX = PolyIdeal.fromGens fctx (grevRing, definingPolys x)
              val idC = PolyIdeal.fromGens fctx (grevRing, definingPolys center)
            in
              case PolyIdeal.groebnerBasis cBdg fctx idX of
                MathError.Undetermined u => MathError.Undetermined u
              | MathError.Decided (_, gbX) =>
                  (case PolyIdeal.groebnerBasis cBdg fctx idC of
                     MathError.Undetermined u => MathError.Undetermined u
                   | MathError.Decided (_, gbC) =>
                       let
                         val xHom =
                           List.map (fn g => homogenizePoly (rCtx, projSp, nAff, GroebnerCtx.toMPoly rCtx g)) gbX
                         val cHom =
                           List.map (fn g => homogenizePoly (rCtx, projSp, nAff, GroebnerCtx.toMPoly rCtx g)) gbC
                       in
                         MathError.Decided (projAmb, fromPolys (projAmb, xHom), fromPolys (projAmb, cHom))
                       end)
            end
    in
      case prepareProjective () of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided (pAmb, xP, cP) =>
          (case saturatedIdeal bdg xP of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided satX =>
               (case intersection bdg (xP, cP) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided zScheme =>
                    (case PolyIdeal.groebnerBasis cBdg fctx satX of
                       MathError.Undetermined u => MathError.Undetermined u
                     | MathError.Decided (_, gbX) =>
                         let
                           val pRing = #ring pAmb
                           val zPolys = definingPolys zScheme
                           (* Keep center generators not already in I_X *)
                           val centerGensRaw =
                             List.filter (fn f =>
                               let val nf = GroebnerCtx.normalFormField fctx (GroebnerCtx.fromMPoly rCtx (pRing, f), gbX) in
                                 not (GroebnerCtx.isZero nf)
                               end) zPolys
                         in
                           if List.null centerGensRaw then
                             (* Center contains all of X => blowup is empty *)
                             let
                               val uName = List.hd (freshVarNames (#vars (#spec pAmb), "u", 1))
                               val origDims =
                                 case #kind pAmb of
                                   Projective d => [d]
                                 | ProductProjective ds => Vector.foldr (op ::) [] ds
                                 | _ => [ambientDim pAmb]
                               val blVars = Vector.fromList (Vector.foldr (op ::) [uName] (#vars (#spec pAmb)))
                               val blAmb = productProjectiveSpace (fctx, blVars, Vector.fromList (origDims @ [0]))
                               val emp = emptyScheme blAmb
                             in
                               MathError.Decided {
                                 blownUp = emp,
                                 exceptionalDivisor = emp,
                                 center = zScheme,
                                 ambient = blAmb
                               }
                             end
                           else
                             let
                               val centerGens = equalizeGeneratorDegrees (pAmb, centerGensRaw)
                               val s = List.length centerGens
                               val origVars = #vars (#spec pAmb)
                               val nOrig = Vector.length origVars
                               val origDims =
                                 case #kind pAmb of
                                   Projective d => [d]
                                 | ProductProjective ds => Vector.foldr (op ::) [] ds
                                 | _ => [ambientDim pAmb]
                               val blDimTotal = ambientDim pAmb + (s - 1)
                               val () =
                                 if blDimTotal > #maxAmbientDim bdg then
                                   MathError.raiseError (MathError.Budget, "Scheme.blowup",
                                     "blowup ambient dimension exceeds maxAmbientDim budget")
                                 else ()
                               val uNames = freshVarNames (origVars, "u", s)
                               val blVars = Vector.fromList (Vector.foldr (op ::) uNames origVars)
                               val blAmb = productProjectiveSpace (fctx, blVars, Vector.fromList (origDims @ [s - 1]))
                               val blSp = #spec blAmb
                               val nBl = nOrig + s
                               val tName = List.hd (freshVarNames (blVars, "_rees", 1))
                               val reesVars = Vector.tabulate (nBl + 1, fn i =>
                                 if i = 0 then tName else Vector.sub (blVars, i - 1))
                               val reesSp : MPoly.ring_spec = {vars = reesVars}
                               val reesRing : GroebnerCtx.ring = {
                                 spec = reesSp,
                                 order = GroebnerCtx.Block (1, GroebnerCtx.Lex, GroebnerCtx.GrevLex)
                               }
                               fun liftOrigToRees (p : 'a MPoly.mpoly) : 'a MPoly.mpoly =
                                 MPoly.fromTerms rCtx (reesSp,
                                   List.map (fn (c, m) =>
                                     (c, Vector.tabulate (nBl + 1, fn i =>
                                       if i >= 1 andalso i <= nOrig then Vector.sub (m, i - 1) else 0)))
                                     (MPoly.toTerms p))
                               val tPoly = MPoly.var rCtx (reesSp, 0)
                               val xRees = List.map liftOrigToRees (PolyIdeal.gens satX)
                               val reesRels =
                                 List.tabulate (s, fn j =>
                                   let
                                     val uj = MPoly.var rCtx (reesSp, 1 + nOrig + j)
                                     val fj = liftOrigToRees (List.nth (centerGens, j))
                                   in
                                     MPoly.sub rCtx (uj, MPoly.mul rCtx (tPoly, fj))
                                   end)
                               val reesId = PolyIdeal.fromGens fctx (reesRing, xRees @ reesRels)
                             in
                               case PolyIdeal.eliminate cBdg fctx (reesId, [0]) of
                                 MathError.Undetermined u => MathError.Undetermined u
                               | MathError.Decided elimId =>
                                   let
                                     val blPolys =
                                       List.map (fn p =>
                                         MPoly.fromTerms rCtx (blSp,
                                           List.map (fn (c, m) =>
                                             (c, Vector.tabulate (nBl, fn i => Vector.sub (m, i + 1))))
                                             (MPoly.toTerms p))) (PolyIdeal.gens elimId)
                                     val blId0 = PolyIdeal.fromGens fctx (#ring blAmb, blPolys)
                                   in
                                     case saturateIdealInAmbient bdg (blAmb, blId0) of
                                       MathError.Undetermined u => MathError.Undetermined u
                                     | MathError.Decided blSat =>
                                         let
                                           val blownUpScheme : 'a scheme =
                                             {ambient = blAmb, ideal = blSat, saturated = true}
                                           fun liftOrigToBl (p : 'a MPoly.mpoly) : 'a MPoly.mpoly =
                                             MPoly.fromTerms rCtx (blSp,
                                               List.map (fn (c, m) =>
                                                 (c, Vector.tabulate (nBl, fn i =>
                                                   if i < nOrig then Vector.sub (m, i) else 0)))
                                                 (MPoly.toTerms p))
                                           val liftedZ = fromPolys (blAmb, List.map liftOrigToBl (definingPolys zScheme))
                                         in
                                           case intersection bdg (blownUpScheme, liftedZ) of
                                             MathError.Undetermined u => MathError.Undetermined u
                                           | MathError.Decided excDiv =>
                                               MathError.Decided {
                                                 blownUp = blownUpScheme,
                                                 exceptionalDivisor = excDiv,
                                                 center = zScheme,
                                                 ambient = blAmb
                                               }
                                         end
                                   end
                             end
                         end)))
    end

  (* ---- Finite-field rational points, height-bounded Q-point search, and zero-dim points ---- *)

  fun allFiniteFieldElts (ffCtx : 'a RingCtx.finite_field_ctx) : 'a vector =
    let
      val q = IntInf.toInt (#order ffCtx)
      val rCtx = #ring (#field ffCtx)
      val g = #primRoot ffCtx
      val arr = Array.array (q, #zero rCtx)
      fun fill (idx, cur) =
        if idx >= q then ()
        else (Array.update (arr, idx, cur); fill (idx + 1, #mul rCtx (cur, g)))
      val () = if q > 1 then fill (1, #one rCtx) else ()
    in
      Array.vector arr
    end

  (* Partial evaluation of polynomial `p` against `assigned : 'a option vector` *)
  fun partialEvalPoly (rCtx : 'a RingCtx.ring_ctx, sp : MPoly.ring_spec,
                       p : 'a MPoly.mpoly, assigned : 'a option vector) : 'a MPoly.mpoly =
    let
      val nv = Vector.length (#vars sp)
      val terms =
        List.mapPartial (fn (c, m) =>
          let
            fun go (i, coeffAcc, remExps) =
              if i >= nv then
                if #isZero rCtx coeffAcc then NONE
                else SOME (coeffAcc, Vector.fromList (List.rev remExps))
              else
                let val e = Vector.sub (m, i) in
                  if e = 0 then go (i + 1, coeffAcc, 0 :: remExps)
                  else
                    case Vector.sub (assigned, i) of
                      NONE => go (i + 1, coeffAcc, e :: remExps)
                    | SOME v =>
                        let val pVal = RingCtx.pow rCtx (v, IntInf.fromInt e) in
                          go (i + 1, #mul rCtx (coeffAcc, pVal), 0 :: remExps)
                        end
                end
          in
            go (0, c, [])
          end) (MPoly.toTerms p)
    in
      MPoly.fromTerms rCtx (sp, terms)
    end

  fun polyVarIndices (p : 'a MPoly.mpoly) : int list =
    let
      val nv = Vector.length (#vars (MPoly.spec p))
      val used = Array.array (nv, false)
      val () =
        List.app (fn (_, m) =>
          let
            fun scan i =
              if i >= nv then ()
              else (if Vector.sub (m, i) > 0 then Array.update (used, i, true) else (); scan (i + 1))
          in
            scan 0
          end) (MPoly.toTerms p)
      fun collect (i, acc) =
        if i < 0 then acc
        else collect (i - 1, if Array.sub (used, i) then i :: acc else acc)
    in
      collect (nv - 1, [])
    end

  fun solveLinearUnivariate (fctx : 'a RingCtx.field_ctx, p : 'a MPoly.mpoly, v : int) : 'a option =
    let
      val rCtx = #ring fctx
      val (c0, c1) =
        List.foldl (fn ((c, m), (a0, a1)) =>
          if Vector.sub (m, v) = 0 then (#add rCtx (a0, c), a1)
          else (a0, #add rCtx (a1, c))) (#zero rCtx, #zero rCtx) (MPoly.toTerms p)
    in
      if #isZero rCtx c1 then NONE
      else SOME (#divF fctx (#neg rCtx c0, c1))
    end

  fun evalUnivariateAt (rCtx : 'a RingCtx.ring_ctx, p : 'a MPoly.mpoly, v : int, xVal : 'a) : 'a =
    List.foldl (fn ((c, m), acc) =>
      let val e = Vector.sub (m, v) in
        #add rCtx (acc, #mul rCtx (c, RingCtx.pow rCtx (xVal, IntInf.fromInt e)))
      end) (#zero rCtx) (MPoly.toTerms p)

  (* Canonical projective strata for Projective and ProductProjective:
     each stratum is an `'a option vector` fixing 0s and 1s for canonical projective reps *)
  fun projectiveStrata (rCtx : 'a RingCtx.ring_ctx, amb : 'a ambient) : 'a option vector list =
    let
      val nv = numVarsOf amb
      val z = #zero rCtx
      val o1 = #one rCtx
      fun blockStrata (sz : int) : 'a option list list =
        List.tabulate (sz, fn k =>
          List.tabulate (sz, fn j =>
            if j < k then SOME z else if j = k then SOME o1 else NONE))
      fun combine [] = [[]]
        | combine ((_, sz) :: rest) =
            let
              val cur = blockStrata sz
              val tail = combine rest
            in
              List.concat (List.map (fn c => List.map (fn t => c @ t) tail) cur)
            end
    in
      case #kind amb of
        Affine _ => [Vector.tabulate (nv, fn _ => NONE)]
      | Projective _ => List.map Vector.fromList (combine (projBlocksOf amb))
      | ProductProjective _ => List.map Vector.fromList (combine (projBlocksOf amb))
      | WeightedProjective _ =>
          (* Search strata with first nonzero at k (free nonzero in F_q^* if w_k > 1, else 1) *)
          List.map Vector.fromList (combine (projBlocksOf amb))
    end

  fun weightedCanonicalPoint (ffCtx : 'a RingCtx.finite_field_ctx, ws : int vector,
                              pt : 'a point) : 'a point =
    let
      val rCtx = #ring (#field ffCtx)
      val nv = Vector.length pt
      val elts = allFiniteFieldElts ffCtx
      val q = Vector.length elts
      fun cmpPt (a : 'a point, b : 'a point) : order =
        let
          fun go i =
            if i >= nv then EQUAL
            else
              case #compare rCtx (Vector.sub (a, i), Vector.sub (b, i)) of
                EQUAL => go (i + 1)
              | c => c
        in
          go 0
        end
      fun scaleBy (lam : 'a) : 'a point =
        Vector.tabulate (nv, fn i =>
          #mul rCtx (RingCtx.pow rCtx (lam, IntInf.fromInt (Vector.sub (ws, i))), Vector.sub (pt, i)))
      fun loop (idx, best) =
        if idx >= q then best
        else
          let val lam = Vector.sub (elts, idx) in
            if #isZero rCtx lam then loop (idx + 1, best)
            else
              let val cand = scaleBy lam in
                case cmpPt (cand, best) of
                  LESS => loop (idx + 1, cand)
                | _ => loop (idx + 1, best)
              end
          end
    in
      loop (1, pt)
    end

  fun equalPoint (rCtx : 'a RingCtx.ring_ctx) (a : 'a point, b : 'a point) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (#equal rCtx (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun rationalPoints (bdg : budget) (ffCtx : 'a RingCtx.finite_field_ctx) (x : 'a scheme)
        : ('a point list, 'a point list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.rationalPoints")
      val amb = #ambient x
      val fctx = #field ffCtx
      val rCtx = #ring fctx
      val sp = #spec amb
      val nv = numVarsOf amb
      val maxPts = #maxPoints bdg
      val maxSteps = Int.max (1000, #maxIters (#math bdg) * 4)
      val qInf = #order ffCtx
      val () =
        if qInf > IntInf.fromInt 1000000 then
          MathError.raiseError (MathError.Budget, "Scheme.rationalPoints",
            "finite field order exceeds enumeration ceiling")
        else ()
      val elts = allFiniteFieldElts ffCtx
      val q = Vector.length elts
      val satPolys =
        case saturatedIdeal bdg x of
          MathError.Decided sat => PolyIdeal.gens sat
        | MathError.Undetermined _ => definingPolys x

      fun isNonzeroConst p = (not (MPoly.isZero p)) andalso MPoly.totalDegree p = 0

      (* Backtracking solver over F_q with constraint propagation *)
      datatype bt_res =
          BtOk of 'a point list * int
        | BtStop of string * 'a point list

      fun solveStratum (assigned0 : 'a option vector, polys0 : 'a MPoly.mpoly list,
                        acc0 : 'a point list, steps0 : int) : bt_res =
        let
          fun assignAt (vec : 'a option vector, idx : int, v : 'a) : 'a option vector =
            Vector.tabulate (nv, fn i => if i = idx then SOME v else Vector.sub (vec, i))

          fun propagate (assigned : 'a option vector, polys : 'a MPoly.mpoly list,
                         acc : 'a point list, steps : int) : bt_res =
            if steps > maxSteps then BtStop ("rationalPoints exceeded step budget", acc)
            else
              let
                val reduced =
                  List.filter (fn p => not (MPoly.isZero p))
                    (List.map (fn p => partialEvalPoly (rCtx, sp, p, assigned)) polys)
              in
                if List.exists isNonzeroConst reduced then BtOk (acc, steps + 1)
                else
                  (* Check if any polynomial is univariate *)
                  let
                    fun findLinear [] = NONE
                      | findLinear (p :: ps) =
                          (case polyVarIndices p of
                             [v] => if MPoly.totalDegree p = 1 then SOME (p, v) else findLinear ps
                           | _ => findLinear ps)
                    fun findUni [] = NONE
                      | findUni (p :: ps) =
                          (case polyVarIndices p of
                             [v] => SOME (p, v)
                           | _ => findUni ps)
                  in
                    case findLinear reduced of
                      SOME (p, v) =>
                        (case solveLinearUnivariate (fctx, p, v) of
                           NONE => BtOk (acc, steps + 1)
                         | SOME root => propagate (assignAt (assigned, v, root), reduced, acc, steps + 1))
                    | NONE =>
                        (case findUni reduced of
                           SOME (p, v) =>
                             let
                               fun tryRoots (i, curAcc, curSteps) =
                                 if i >= q then BtOk (curAcc, curSteps)
                                 else
                                   let val valI = Vector.sub (elts, i) in
                                     if #isZero rCtx (evalUnivariateAt (rCtx, p, v, valI)) then
                                       case propagate (assignAt (assigned, v, valI), reduced, curAcc, curSteps + 1) of
                                         BtStop st => BtStop st
                                       | BtOk (a', s') => tryRoots (i + 1, a', s')
                                     else tryRoots (i + 1, curAcc, curSteps)
                                   end
                             in
                               tryRoots (0, acc, steps + 1)
                             end
                         | NONE =>
                             (* Pick first unassigned variable *)
                             let
                               fun firstUnassigned i =
                                 if i >= nv then NONE
                                 else if Option.isSome (Vector.sub (assigned, i)) then firstUnassigned (i + 1)
                                 else SOME i
                             in
                               case firstUnassigned 0 of
                                 NONE =>
                                   let val pt = Vector.map Option.valOf assigned in
                                     if List.length acc >= maxPts then
                                       BtStop ("rationalPoints exceeded maxPoints budget", acc)
                                     else BtOk (pt :: acc, steps + 1)
                                   end
                               | SOME v =>
                                   let
                                     fun branch (i, curAcc, curSteps) =
                                       if i >= q then BtOk (curAcc, curSteps)
                                       else
                                         let val valI = Vector.sub (elts, i) in
                                           case propagate (assignAt (assigned, v, valI), reduced, curAcc, curSteps + 1) of
                                             BtStop st => BtStop st
                                           | BtOk (a', s') => branch (i + 1, a', s')
                                         end
                                   in
                                     branch (0, acc, steps + 1)
                                   end
                             end)
                  end
              end
        in
          propagate (assigned0, polys0, acc0, steps0)
        end

      val strata =
        case #kind amb of
          WeightedProjective ws =>
            (* For weighted projective space, if w_k > 1 we must let x_k range over all nonzero elements
               and then canonicalize orbits under lambda^{w_i} *)
            if Vector.all (fn w => w = 1) ws then projectiveStrata (rCtx, amb)
            else
              List.concat (List.tabulate (nv, fn k =>
                let val wk = Vector.sub (ws, k) in
                  if wk = 1 then
                    [Vector.tabulate (nv, fn j =>
                      if j < k then SOME (#zero rCtx) else if j = k then SOME (#one rCtx) else NONE)]
                  else
                    List.mapPartial (fn i =>
                      let val v = Vector.sub (elts, i) in
                        if #isZero rCtx v then NONE
                        else SOME (Vector.tabulate (nv, fn j =>
                          if j < k then SOME (#zero rCtx) else if j = k then SOME v else NONE))
                      end) (List.tabulate (q, fn i => i))
                end))
        | _ => projectiveStrata (rCtx, amb)

      fun runStrata ([], acc, _) = MathError.Decided (List.rev acc)
        | runStrata (st :: rest, acc, steps) =
            case solveStratum (st, satPolys, acc, steps) of
              BtStop (reason, partial) =>
                MathError.Undetermined {reason = reason, partial = List.rev partial}
            | BtOk (acc', steps') => runStrata (rest, acc', steps')
    in
      case runStrata (strata, [], 0) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided pts =>
          (case #kind amb of
             WeightedProjective ws =>
               if Vector.all (fn w => w = 1) ws then MathError.Decided pts
               else
                 let
                   fun dedup ([], acc) = List.rev acc
                     | dedup (pt :: rest, acc) =
                         let val cPt = weightedCanonicalPoint (ffCtx, ws, pt) in
                           if List.exists (fn p => equalPoint rCtx (cPt, p)) acc then dedup (rest, acc)
                           else dedup (rest, cPt :: acc)
                         end
                 in
                   MathError.Decided (dedup (pts, []))
                 end
           | _ => MathError.Decided pts)
    end

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun pointSearch (bdg : budget) ({heightBound} : {heightBound : IntInf.int}) (x : Rational.t scheme)
        : (Rational.t point list, Rational.t point list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.pointSearch")
      val () =
        if heightBound < oneI then
          MathError.raiseError (MathError.Domain, "Scheme.pointSearch",
            "heightBound must be >= 1")
        else ()
      val amb = #ambient x
      val fctx = #fctx amb
      val rCtx = #ring fctx
      val sp = #spec amb
      val nv = numVarsOf amb
      val maxPts = #maxPoints bdg
      val maxSteps = Int.max (2000, #maxIters (#math bdg) * 4)
      val hInt = IntInf.toInt (IntInf.min (heightBound, IntInf.fromInt 10000))
      val polys = definingPolys x

      fun isNonzeroConst p = (not (MPoly.isZero p)) andalso MPoly.totalDegree p = 0

      (* Bounded-height candidates for affine vs projective search *)
      val affCandidates : Rational.t vector =
        let
          fun loopDen (d, acc) =
            if d > hInt then acc
            else
              let
                val dInf = IntInf.fromInt d
                fun loopNum (num, a2) =
                  if num > hInt then loopDen (d + 1, a2)
                  else if gcdInf (IntInf.fromInt num, dInf) = oneI then
                    loopNum (num + 1, Rational.make (IntInf.fromInt num, dInf) :: a2)
                  else loopNum (num + 1, a2)
              in
                loopNum (~hInt, acc)
              end
        in
          Vector.fromList (List.rev (loopDen (1, [])))
        end

      val intCandidates : Rational.t vector =
        Vector.tabulate (2 * hInt + 1, fn i => Rational.fromInt (i - hInt))

      val posIntCandidates : Rational.t vector =
        Vector.tabulate (hInt, fn i => Rational.fromInt (i + 1))

      fun fitsHeightAffine (r : Rational.t) : bool =
        IntInf.abs (Rational.num r) <= heightBound andalso Rational.den r <= heightBound

      fun fitsHeightProj (pt : Rational.t point) : bool =
        let
          (* Clear denominators to primitive integer vector and check max |a_i| <= heightBound *)
          val lcmDen =
            Vector.foldl (fn (r, acc) =>
              let val d = Rational.den r val g = gcdInf (acc, d) in
                IntInf.* (IntInf.div (acc, g), d)
              end) oneI pt
          val ints = Vector.map (fn r => IntInf.* (Rational.num r, IntInf.div (lcmDen, Rational.den r))) pt
          val content = Vector.foldl gcdInf zeroI ints
          val prim =
            if content = zeroI then ints
            else Vector.map (fn a => IntInf.div (a, content)) ints
        in
          Vector.all (fn a => IntInf.abs a <= heightBound) prim
        end

      fun normalizeProjPoint (amb : 'a ambient, pt : Rational.t point) : Rational.t point =
        let
          val blocks = projBlocksOf amb
        in
          if List.null blocks orelse isWeightedProjective amb then pt
          else
            let
              val arr = Array.tabulate (nv, fn i => Vector.sub (pt, i))
              val () =
                List.app (fn (off, sz) =>
                  let
                    fun findNz k =
                      if k >= sz then ~1
                      else if not (Rational.isZero (Array.sub (arr, off + k))) then k
                      else findNz (k + 1)
                    val piv = findNz 0
                  in
                    if piv >= 0 then
                      let val pv = Array.sub (arr, off + piv) in
                        let
                          fun divAll k =
                            if k >= sz then ()
                            else (Array.update (arr, off + k, Rational./ (Array.sub (arr, off + k), pv));
                                  divAll (k + 1))
                        in
                          divAll 0
                        end
                      end
                    else ()
                  end) blocks
            in
              Array.vector arr
            end
        end

      datatype ps_res =
          PsOk of Rational.t point list * int
        | PsStop of string * Rational.t point list

      datatype add_res = AddOk of Rational.t point list | AddFull of string

      fun addPointUnique (pt : Rational.t point, acc : Rational.t point list) : add_res =
        let val normPt = normalizeProjPoint (amb, pt) in
          if List.exists (fn q => equalPoint rCtx (normPt, q)) acc then AddOk acc
          else if List.length acc >= maxPts then AddFull "pointSearch exceeded maxPoints budget"
          else AddOk (normPt :: acc)
        end

      fun searchGeneric (candsForVar : int -> Rational.t vector, checkHeight : Rational.t point -> bool,
                         assigned0 : Rational.t option vector, acc0 : Rational.t point list, steps0 : int)
            : ps_res =
        let
          fun assignAt (vec, idx, v) =
            Vector.tabulate (nv, fn i => if i = idx then SOME v else Vector.sub (vec, i))
          fun propagate (assigned, ps, acc, steps) =
            if steps > maxSteps then PsStop ("pointSearch exceeded step budget", acc)
            else
              let
                val red =
                  List.filter (fn p => not (MPoly.isZero p))
                    (List.map (fn p => partialEvalPoly (rCtx, sp, p, assigned)) ps)
              in
                if List.exists isNonzeroConst red then PsOk (acc, steps + 1)
                else
                  let
                    fun findLinear [] = NONE
                      | findLinear (p :: rest) =
                          (case polyVarIndices p of
                             [v] => if MPoly.totalDegree p = 1 then SOME (p, v) else findLinear rest
                           | _ => findLinear rest)
                  in
                    case findLinear red of
                      SOME (p, v) =>
                        (case solveLinearUnivariate (fctx, p, v) of
                           NONE => PsOk (acc, steps + 1)
                         | SOME rt => propagate (assignAt (assigned, v, rt), red, acc, steps + 1))
                    | NONE =>
                        let
                          fun firstUnassigned i =
                            if i >= nv then NONE
                            else if Option.isSome (Vector.sub (assigned, i)) then firstUnassigned (i + 1)
                            else SOME i
                        in
                          case firstUnassigned 0 of
                            NONE =>
                              let val pt = Vector.map Option.valOf assigned in
                                if isValidAmbientPoint (amb, pt) andalso checkHeight pt then
                                  case addPointUnique (pt, acc) of
                                    AddOk acc' => PsOk (acc', steps + 1)
                                  | AddFull msg => PsStop (msg, acc)
                                else PsOk (acc, steps + 1)
                              end
                          | SOME v =>
                              let
                                val cands = candsForVar v
                                val m = Vector.length cands
                                fun branch (i, curAcc, curSteps) =
                                  if i >= m then PsOk (curAcc, curSteps)
                                  else
                                    case propagate (assignAt (assigned, v, Vector.sub (cands, i)),
                                                    red, curAcc, curSteps + 1) of
                                      PsStop st => PsStop st
                                    | PsOk (a', s') => branch (i + 1, a', s')
                              in
                                branch (0, acc, steps + 1)
                              end
                        end
                  end
              end
        in
          propagate (assigned0, polys, acc0, steps0)
        end
    in
      case #kind amb of
        Affine _ =>
          (case searchGeneric (fn _ => affCandidates,
                               fn pt => Vector.all fitsHeightAffine pt,
                               Vector.tabulate (nv, fn _ => NONE), [], 0) of
             PsStop (reason, partial) => MathError.Undetermined {reason = reason, partial = List.rev partial}
           | PsOk (pts, _) => MathError.Decided (List.rev pts))
      | Projective _ =>
          (* Search primitive integer tuples with first nonzero coordinate in 1..H *)
          let
            fun runK (k, acc, steps) =
              if k >= nv then MathError.Decided (List.rev acc)
              else
                let
                  val init = Vector.tabulate (nv, fn i => if i < k then SOME Rational.zero else NONE)
                  val candsFn = fn i => if i = k then posIntCandidates else intCandidates
                in
                  case searchGeneric (candsFn, fitsHeightProj, init, acc, steps) of
                    PsStop (reason, partial) => MathError.Undetermined {reason = reason, partial = List.rev partial}
                  | PsOk (acc', steps') => runK (k + 1, acc', steps')
                end
          in
            runK (0, [], 0)
          end
      | _ =>
          (* ProductProjective or WeightedProjective: integer tuples in -H..H *)
          (case searchGeneric (fn _ => intCandidates, fitsHeightProj,
                               Vector.tabulate (nv, fn _ => NONE), [], 0) of
             PsStop (reason, partial) => MathError.Undetermined {reason = reason, partial = List.rev partial}
           | PsOk (pts, _) => MathError.Decided (List.rev pts))
    end

  (* Specialize defining polynomials on a projective stratum (fixing 0s and 1s) into a smaller affine ideal *)
  fun specializeStratumIdeal (amb : 'a ambient, polys : 'a MPoly.mpoly list,
                              stratum : 'a option vector)
        : (int vector * 'a ideal) =
    let
      val fctx = #fctx amb
      val rCtx = #ring fctx
      val sp = #spec amb
      val vars = #vars sp
      val nv = Vector.length vars
      val freeIdxList =
        List.filter (fn i => not (Option.isSome (Vector.sub (stratum, i)))) (List.tabulate (nv, fn i => i))
      val freeIdxVec = Vector.fromList freeIdxList
      val nFree = Vector.length freeIdxVec
      val subVars = Vector.tabulate (nFree, fn k => Vector.sub (vars, Vector.sub (freeIdxVec, k)))
      val subSp : MPoly.ring_spec = {vars = subVars}
      val subRing : GroebnerCtx.ring = {spec = subSp, order = GroebnerCtx.GrevLex}
      fun specPoly p =
        let val pe = partialEvalPoly (rCtx, sp, p, stratum) in
          MPoly.fromTerms rCtx (subSp,
            List.map (fn (c, m) =>
              (c, Vector.tabulate (nFree, fn k => Vector.sub (m, Vector.sub (freeIdxVec, k)))))
              (MPoly.toTerms pe))
        end
      val specPolys = List.filter (fn p => not (MPoly.isZero p)) (List.map specPoly polys)
    in
      (freeIdxVec, PolyIdeal.fromGens fctx (subRing, specPolys))
    end

  fun pointsOverAlgebraicClosure (bdg : budget) (ac0 : 'a AlgClosure.closure, x : 'a scheme)
        : ('a AlgClosure.closure * 'a alg_point list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.pointsOverAlgebraicClosure")
      val amb = #ambient x
      val rCtx = #ring (#fctx amb)
      val nv = numVarsOf amb
      val cBdg = toCommAlgBudget bdg
    in
      case dimension bdg x of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided d =>
          if d < 0 then MathError.Decided (ac0, [])
          else if d > 0 then
            MathError.raiseError (MathError.Domain, "Scheme.pointsOverAlgebraicClosure",
              "scheme must be zero-dimensional")
          else
            (case saturatedIdeal bdg x of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided sat =>
                 if isAffineAmbient amb then
                   PolyIdeal.varietyAlgClosure cBdg (ac0, sat)
                 else
                   let
                     val polys = PolyIdeal.gens sat
                     val strata = projectiveStrata (rCtx, amb)
                     fun liftPt (ac : 'a AlgClosure.closure, stratum : 'a option vector,
                                 freeIdx : int vector, sol : 'a alg_point) : 'a alg_point =
                       let
                         val arr = Array.tabulate (nv, fn i =>
                           case Vector.sub (stratum, i) of
                             SOME c => AlgClosure.fromBase (ac, c)
                           | NONE => AlgClosure.zero ac)
                         val () =
                           Vector.appi (fn (k, v) =>
                             Array.update (arr, Vector.sub (freeIdx, k), v)) sol
                       in
                         Array.vector arr
                       end
                     fun runStrata ([], acCur, acc) = MathError.Decided (acCur, List.rev acc)
                       | runStrata (st :: rest, acCur, acc) =
                           let val (freeIdx, subId) = specializeStratumIdeal (amb, polys, st) in
                             if Vector.length freeIdx = 0 then
                               let val pt = Vector.map Option.valOf st in
                                 if isPointOn ({ambient = amb, ideal = sat, saturated = true}, pt) then
                                   let val lifted = Vector.map (fn c => AlgClosure.fromBase (acCur, c)) pt in
                                     runStrata (rest, acCur, lifted :: acc)
                                   end
                                 else runStrata (rest, acCur, acc)
                               end
                             else
                               case PolyIdeal.varietyAlgClosure cBdg (acCur, subId) of
                                 MathError.Undetermined u => MathError.Undetermined u
                               | MathError.Decided (acNext, sols) =>
                                   let
                                     val lifted = List.map (fn s => liftPt (acNext, st, freeIdx, s)) sols
                                   in
                                     runStrata (rest, acNext, List.revAppend (lifted, acc))
                                   end
                           end
                   in
                     runStrata (strata, ac0, [])
                   end)
    end

  fun rationalPointsZeroDim (bdg : budget)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (x : 'a scheme) : ('a point list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "Scheme.rationalPointsZeroDim")
      val amb = #ambient x
      val fctx = #fctx amb
      val rCtx = #ring fctx
      val nv = numVarsOf amb
      val cBdg = toCommAlgBudget bdg
    in
      case dimension bdg x of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided d =>
          if d < 0 then MathError.Decided []
          else if d > 0 then
            MathError.raiseError (MathError.Domain, "Scheme.rationalPointsZeroDim",
              "scheme must be zero-dimensional")
          else
            (case saturatedIdeal bdg x of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided sat =>
                 if isAffineAmbient amb then
                   PolyIdeal.variety cBdg fctx factorUni sat
                 else
                   let
                     val polys = PolyIdeal.gens sat
                     val strata = projectiveStrata (rCtx, amb)
                     fun liftPt (stratum : 'a option vector, freeIdx : int vector, sol : 'a point)
                           : 'a point =
                       let
                         val arr = Array.tabulate (nv, fn i =>
                           case Vector.sub (stratum, i) of
                             SOME c => c
                           | NONE => #zero rCtx)
                         val () =
                           Vector.appi (fn (k, v) =>
                             Array.update (arr, Vector.sub (freeIdx, k), v)) sol
                       in
                         Array.vector arr
                       end
                     fun runStrata ([], acc) = MathError.Decided (List.rev acc)
                       | runStrata (st :: rest, acc) =
                           let val (freeIdx, subId) = specializeStratumIdeal (amb, polys, st) in
                             if Vector.length freeIdx = 0 then
                               let val pt = Vector.map Option.valOf st in
                                 if isPointOn ({ambient = amb, ideal = sat, saturated = true}, pt) then
                                   runStrata (rest, pt :: acc)
                                 else runStrata (rest, acc)
                               end
                             else
                               case PolyIdeal.variety cBdg fctx factorUni subId of
                                 MathError.Undetermined u => MathError.Undetermined u
                               | MathError.Decided sols =>
                                   let val lifted = List.map (fn s => liftPt (st, freeIdx, s)) sols in
                                     runStrata (rest, List.revAppend (lifted, acc))
                                   end
                           end
                   in
                     runStrata (strata, [])
                   end)
    end
end
