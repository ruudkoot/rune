(* Holt-Rees MeatAxe over finite fields (`H99`) building on `SpinBasis` and
   `ModAlg`: Norton irreducibility splitting, absolute irreducibility, module
   isomorphism, Jordan-Holder composition series and factors, `Hom`-based
   minimal submodules and socle, transpose-duality maximal submodules and
   Jacobson radical, Loewy series, Lux-Muller-Ringe peakword submodule
   lattices, and Fitting/idempotent-lifting Krull-Schmidt decomposition.

   Threads `Random.gen` and `MathError.rand_mode` explicitly with zero hidden
   mutable state, zero primitives, zero FFI, and zero top-level open.

   Implements: MEATAXE where type 'k mod_t = 'k ModAlg.t *)

structure MeatAxe :> MEATAXE where type 'k mod_t = 'k ModAlg.t =
struct
  (* ---- Types ---- *)

  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  type 'k mod_t = 'k ModAlg.t

  type 'k subspace = {
    basis : 'k MatCtx.mat,
    pivots : int vector,
    dim : int,
    ambientDim : int
  }

  datatype 'k split_result =
      Irreducible
    | ProperSubmodule of 'k subspace

  type 'k comp_factor = {
    module : 'k mod_t,
    mult : int
  }

  type 'k lattice_node = {
    id : int,
    subspace : 'k subspace,
    dim : int,
    parents : int list,
    children : int list,
    isMinimal : bool,
    isMaximal : bool
  }

  type 'k summand_decomp = {
    summands : 'k mod_t list,
    basis : 'k MatCtx.mat,
    idempotents : 'k MatCtx.mat list
  }

  type 'k loewy_series = {
    subspaces : 'k subspace list,
    layers : 'k mod_t list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Internal helpers ---- *)

  fun toGroupBudget (bdg : budget) : GroupBudget.t =
    {
      math = #math bdg,
      maxCosets = Int.max (64, #maxGroupOrder bdg),
      maxBacktrackNodes = Int.max (256, #maxAlgDim bdg * 64),
      maxRewriteRules = 64,
      maxFsaStates = 64,
      maxSubgroups = Int.max (64, #maxAlgDim bdg * 16),
      maxCompTreeDepth = 32
    }

  fun zeroVec (r : 'k RingCtx.ring_ctx) (n : int) : 'k vector =
    Vector.tabulate (n, fn _ => #zero r)

  fun unitVec (r : 'k RingCtx.ring_ctx) (n : int, idx : int) : 'k vector =
    Vector.tabulate (n, fn i => if i = idx then #one r else #zero r)

  fun zeroMat (r : 'k RingCtx.ring_ctx) (rows : int, cols : int) : 'k MatCtx.mat =
    if rows = 0 then Vector.fromList []
    else
      let val z = zeroVec r cols in
        Vector.tabulate (rows, fn _ => z)
      end

  fun idMat (r : 'k RingCtx.ring_ctx) (n : int) : 'k MatCtx.mat =
    Vector.tabulate (n, fn i => unitVec r (n, i))

  fun scaleMat (r : 'k RingCtx.ring_ctx) (c : 'k, m : 'k MatCtx.mat) : 'k MatCtx.mat =
    Vector.map (fn row => Vector.map (fn x => #mul r (c, x)) row) m

  fun isZeroMat (r : 'k RingCtx.ring_ctx) (m : 'k MatCtx.mat) : bool =
    Vector.all (fn row => Vector.all (#isZero r) row) m

  fun matEqual (r : 'k RingCtx.ring_ctx) (a : 'k MatCtx.mat, b : 'k MatCtx.mat) : bool =
    let val ra = Vector.length a in
      ra = Vector.length b andalso
      let
        fun loopR i =
          if i >= ra then true
          else
            let
              val rA = Vector.sub (a, i)
              val rB = Vector.sub (b, i)
              val ca = Vector.length rA
            in
              ca = Vector.length rB andalso
              let
                fun loopC j =
                  if j >= ca then true
                  else #equal r (Vector.sub (rA, j), Vector.sub (rB, j)) andalso loopC (j + 1)
              in
                loopC 0 andalso loopR (i + 1)
              end
            end
      in
        loopR 0
      end
    end

  fun evalPolyMat (fctx : 'k RingCtx.field_ctx)
      (poly : 'k PolyCtx.poly, m : 'k MatCtx.mat) : 'k MatCtx.mat =
    let
      val r = #ring fctx
      val d = Vector.length m
      val deg = PolyCtx.degree poly
    in
      if d = 0 then Vector.fromList []
      else if deg < 0 then zeroMat r (d, d)
      else
        let
          val idM = idMat r d
          fun horner (i, acc) =
            if i < 0 then acc
            else
              let
                val ci = Vector.sub (poly, i)
                val acc' = MatCtx.add r (MatCtx.mul r (acc, m), scaleMat r (ci, idM))
              in
                horner (i - 1, acc')
              end
        in
          horner (deg - 1, scaleMat r (Vector.sub (poly, deg), idM))
        end
    end

  fun polyPow (r : 'k RingCtx.ring_ctx) (p : 'k PolyCtx.poly, e : int) : 'k PolyCtx.poly =
    let
      val oneP = Vector.fromList [#one r]
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then PolyCtx.mul r (acc, base) else acc
            val k' = k div 2
          in
            if k' = 0 then acc'
            else go (PolyCtx.mul r (base, base), k', acc')
          end
    in
      go (p, e, oneP)
    end

  fun rrefSubspace (fctx : 'k RingCtx.field_ctx) (d : int, rows : 'k MatCtx.mat) : 'k subspace =
    if d = 0 orelse Vector.length rows = 0 then
      {basis = Vector.fromList [], pivots = Vector.fromList [], dim = 0, ambientDim = d}
    else
      let
        val {echelon, pivots, rank, ...} = MatCtx.echelonForm fctx rows
        val basis = Vector.tabulate (rank, fn i => Vector.sub (echelon, i))
      in
        {basis = basis, pivots = pivots, dim = rank, ambientDim = d}
      end

  fun zeroSubspace (d : int) : 'k subspace =
    {basis = Vector.fromList [], pivots = Vector.fromList [], dim = 0, ambientDim = d}

  fun fullSubspace (r : 'k RingCtx.ring_ctx) (d : int) : 'k subspace =
    {basis = idMat r d, pivots = Vector.tabulate (d, fn i => i), dim = d, ambientDim = d}

  fun nonPivotColumns (d : int, pivs : int vector) : int vector =
    let
      val isPiv = Array.array (d, false)
      val () = Vector.app (fn p => Array.update (isPiv, p, true)) pivs
      fun collect (j, acc) =
        if j < 0 then Vector.fromList acc
        else if Array.sub (isPiv, j) then collect (j - 1, acc)
        else collect (j - 1, j :: acc)
    in
      collect (d - 1, [])
    end

  fun subspaceEqual (r : 'k RingCtx.ring_ctx) (s1 : 'k subspace, s2 : 'k subspace) : bool =
    #dim s1 = #dim s2 andalso
    #ambientDim s1 = #ambientDim s2 andalso
    #pivots s1 = #pivots s2 andalso
    matEqual r (#basis s1, #basis s2)

  fun subspaceCompare (r : 'k RingCtx.ring_ctx) (s1 : 'k subspace, s2 : 'k subspace) : order =
    case Int.compare (#dim s1, #dim s2) of
      EQUAL =>
        let
          val k = #dim s1
          fun cmpPivs i =
            if i >= k then EQUAL
            else
              case Int.compare (Vector.sub (#pivots s1, i), Vector.sub (#pivots s2, i)) of
                EQUAL => cmpPivs (i + 1)
              | c => c
        in
          case cmpPivs 0 of
            EQUAL =>
              let
                val d = #ambientDim s1
                fun cmpRows i =
                  if i >= k then EQUAL
                  else
                    let
                      val r1 = Vector.sub (#basis s1, i)
                      val r2 = Vector.sub (#basis s2, i)
                      fun cmpCols j =
                        if j >= d then EQUAL
                        else
                          case #compare r (Vector.sub (r1, j), Vector.sub (r2, j)) of
                            EQUAL => cmpCols (j + 1)
                          | c => c
                    in
                      case cmpCols 0 of
                        EQUAL => cmpRows (i + 1)
                      | c => c
                    end
              in
                cmpRows 0
              end
          | c => c
        end
    | c => c

  fun rowInSubspace (fctx : 'k RingCtx.field_ctx) (sub : 'k subspace, w : 'k vector) : bool =
    let
      val r = #ring fctx
      val d = #ambientDim sub
      val k = #dim sub
      val pivs = #pivots sub
      val basis = #basis sub
      val recon = Array.array (d, #zero r)
      fun accum j =
        if j >= k then ()
        else
          let val cj = Vector.sub (w, Vector.sub (pivs, j)) in
            if #isZero r cj then accum (j + 1)
            else
              let
                val brow = Vector.sub (basis, j)
                fun addC c =
                  if c >= d then ()
                  else
                    (Array.update (recon, c,
                       #add r (Array.sub (recon, c), #mul r (cj, Vector.sub (brow, c))));
                     addC (c + 1))
              in
                addC 0;
                accum (j + 1)
              end
          end
      val () = accum 0
      fun check c =
        if c >= d then true
        else #equal r (Array.sub (recon, c), Vector.sub (w, c)) andalso check (c + 1)
    in
      check 0
    end

  fun subspaceContained (fctx : 'k RingCtx.field_ctx) (s1 : 'k subspace, s2 : 'k subspace) : bool =
    #dim s1 <= #dim s2 andalso
    let
      val k1 = #dim s1
      val b1 = #basis s1
      fun check i =
        if i >= k1 then true
        else rowInSubspace fctx (s2, Vector.sub (b1, i)) andalso check (i + 1)
    in
      check 0
    end

  fun orthogonalComplement (fctx : 'k RingCtx.field_ctx) (sub : 'k subspace) : 'k subspace =
    let
      val d = #ambientDim sub
      val k = #dim sub
      val r = #ring fctx
    in
      if k = 0 then fullSubspace r d
      else if k = d then zeroSubspace d
      else rrefSubspace fctx (d, MatCtx.ker fctx (MatCtx.transpose (#basis sub)))
    end

  fun randomFieldElem (ffCtx : 'k RingCtx.finite_field_ctx) (rng : Random.gen) : 'k * Random.gen =
    case #randomOpt (RingCtx.finiteFieldCaps ffCtx) of
      SOME draw => draw rng
    | NONE => (#one (#ring (#field ffCtx)), rng)

  fun randomNonZeroFieldElem (ffCtx : 'k RingCtx.finite_field_ctx) (rng : Random.gen) : 'k * Random.gen =
    let
      val r = #ring (#field ffCtx)
      fun loop g =
        let val (x, g') = randomFieldElem ffCtx g in
          if #isZero r x then loop g' else (x, g')
        end
    in
      loop rng
    end

  (* Enumerate up to `limit` elements of `ffCtx` (all elements if `order <= limit`). *)
  fun enumFieldElems (ffCtx : 'k RingCtx.finite_field_ctx, limit : int) : 'k vector * bool =
    let
      val r = #ring (#field ffCtx)
      val q = #order ffCtx
      val limInf = IntInf.fromInt limit
    in
      if q = twoI then
        (Vector.fromList [#zero r, #one r], true)
      else if IntInf.> (q, limInf) then
        let
          val g = #primRoot ffCtx
          fun go (0, _, acc) = Vector.fromList (List.rev acc)
            | go (rem, cur, acc) = go (rem - 1, #mul r (cur, g), cur :: acc)
        in
          (go (limit - 1, #one r, [#zero r]), false)
        end
      else
        let
          val qInt = IntInf.toInt q
          val g = #primRoot ffCtx
          fun go (0, _, acc) = Vector.fromList (List.rev acc)
            | go (rem, cur, acc) = go (rem - 1, #mul r (cur, g), cur :: acc)
        in
          (go (qInt - 1, #one r, [#zero r]), true)
        end
    end

  (* Enumerate normalized projective points in P^{k-1}(F_q) (first nonzero coord = 1),
     stopping if count exceeds `maxPts`. Returns `(points, completeFlag)`. *)
  fun enumProjectivePoints (ffCtx : 'k RingCtx.finite_field_ctx, k : int, maxPts : int)
      : 'k vector list * bool =
    if k <= 0 then ([], true)
    else
      let
        val r = #ring (#field ffCtx)
        val (elems, allField) = enumFieldElems (ffCtx, Int.max (maxPts + 1, 2))
        val qCnt = Vector.length elems
        (* First nonzero position `lead` from 0 .. k-1, tail coords in 0 .. qCnt-1 *)
        fun fillTail (lead : int, pos : int, cur : 'k list, acc : 'k vector list, cnt : int)
            : 'k vector list * int * bool =
          if cnt > maxPts then (acc, cnt, false)
          else if pos >= k then
            let
              val vec =
                Vector.tabulate (k, fn i =>
                  if i < lead then #zero r
                  else if i = lead then #one r
                  else List.nth (List.rev cur, i - lead - 1))
            in
              (vec :: acc, cnt + 1, true)
            end
          else
            let
              fun loopE (eIdx, a, c) =
                if eIdx >= qCnt then (a, c, true)
                else if c > maxPts then (a, c, false)
                else
                  let val (a', c', ok) = fillTail (lead, pos + 1, Vector.sub (elems, eIdx) :: cur, a, c) in
                    if not ok then (a', c', false)
                    else loopE (eIdx + 1, a', c')
                  end
            in
              loopE (0, acc, cnt)
            end
        fun loopLead (lead, acc, cnt) =
          if lead >= k then (List.rev acc, allField)
          else
            let val (acc', cnt', ok) = fillTail (lead, lead + 1, [], acc, cnt) in
              if not ok then (List.rev acc', false)
              else loopLead (lead + 1, acc', cnt')
            end
      in
        loopLead (0, [], 0)
      end

  fun vecMatMul (r : 'k RingCtx.ring_ctx) (v : 'k vector, m : 'k MatCtx.mat) : 'k vector =
    let
      val n = Vector.length v
      val rm = Vector.length m
    in
      if n = 0 orelse rm = 0 then Vector.fromList []
      else
        let
          val cm = Vector.length (Vector.sub (m, 0))
          val acc = Array.array (cm, #zero r)
          fun addRow i =
            if i >= n then ()
            else
              let val vi = Vector.sub (v, i) in
                if #isZero r vi then addRow (i + 1)
                else
                  let
                    val row = Vector.sub (m, i)
                    fun addCol j =
                      if j >= cm then ()
                      else
                        (Array.update (acc, j,
                           #add r (Array.sub (acc, j), #mul r (vi, Vector.sub (row, j))));
                         addCol (j + 1))
                  in
                    addCol 0;
                    addRow (i + 1)
                  end
              end
          val () = addRow 0
        in
          Array.vector acc
        end
    end

  fun wrapModLike (orig : 'k mod_t, act : 'k ModAlg.module_action) : 'k mod_t =
    if ModAlg.isGroupModule orig then
      ModAlg.fromGroupActionMatrices (ModAlg.field orig, #dim act, #gens act)
    else
      ModAlg.fromSpinAction (ModAlg.field orig, act)

  (* ---- Irreducibility and absolute irreducibility ---- *)

  fun split (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx) (mode : MathError.rand_mode)
      (rng : Random.gen, m : 'k mod_t)
      : 'k split_result MathError.verified * Random.gen =
    let
      val d = ModAlg.dim m
      val fctx = #field ffCtx
      val r = #ring fctx
    in
      if d <= 1 then
        ({value = Irreducible, provenance = MathError.Proven}, rng)
      else
        let
          val gBdg = toGroupBudget bdg
          val ({value, provenance}, rng1) =
            SpinBasis.nortonTest gBdg ffCtx mode (rng, ModAlg.toSpinAction m)
          fun translate SpinBasis.Irreducible = Irreducible
            | translate (SpinBasis.ProperSubmodule s) = ProperSubmodule s
        in
          case (mode, value, provenance) of
            (MathError.LasVegas, SpinBasis.Irreducible, MathError.Probable) =>
              (* Deterministic Las Vegas completion: check End_A(m) for any non-invertible
                 endomorphism, and run complete projective Norton spin on smallest kernel. *)
              let
                val hs = ModAlg.homSpace bdg (m, m)
                fun scanEndo [] = NONE
                  | scanEndo (e :: es) =
                      if isZeroMat r e then scanEndo es
                      else
                        case MatCtx.invOpt fctx e of
                          SOME _ => scanEndo es
                        | NONE =>
                            let val kerSub = rrefSubspace fctx (d, MatCtx.ker fctx e) in
                              if #dim kerSub > 0 andalso #dim kerSub < d then SOME kerSub
                              else scanEndo es
                            end
              in
                case scanEndo (#basis hs) of
                  SOME sub => ({value = ProperSubmodule sub, provenance = MathError.Proven}, rng1)
                | NONE =>
                    (* Try complete projective Norton test on first generator with non-scalar action *)
                    let
                      val actT = ModAlg.transposeModule m
                      fun tryComplete [] = NONE
                        | tryComplete (g :: gs) =
                            let
                              val cp = MatCtx.charPoly fctx g
                              val (_, facs) = PolyCtx.factorFiniteField ffCtx cp
                              fun tryFac [] = NONE
                                | tryFac ((p, _) :: rest) =
                                    let
                                      val pM = evalPolyMat fctx (p, g)
                                      val kerRows = MatCtx.ker fctx pM
                                      val k = Vector.length kerRows
                                    in
                                      if k = 0 then tryFac rest
                                      else
                                        let val (pts, complete) = enumProjectivePoints (ffCtx, k, 512) in
                                          if not complete then tryFac rest
                                          else
                                            let
                                              fun spinAll [] =
                                                    (* Every nonzero vector in ker(p(g)) is cyclic!
                                                       Check one dual vector in ker(p(g)^T) -> complete Norton theorem. *)
                                                    let val kerT = MatCtx.ker fctx (MatCtx.transpose pM) in
                                                      if Vector.length kerT = 0 then NONE
                                                      else
                                                        let val sT = ModAlg.spinVector (actT, Vector.sub (kerT, 0)) in
                                                          if #dim sT > 0 andalso #dim sT < d then
                                                            SOME (ProperSubmodule (orthogonalComplement fctx sT))
                                                          else
                                                            SOME Irreducible
                                                        end
                                                    end
                                                | spinAll (c :: cs) =
                                                    let
                                                      val v = vecMatMul r (c, kerRows)
                                                      val s = ModAlg.spinVector (m, v)
                                                    in
                                                      if #dim s > 0 andalso #dim s < d then
                                                        SOME (ProperSubmodule s)
                                                      else spinAll cs
                                                    end
                                            in
                                              case spinAll pts of
                                                SOME res => SOME res
                                              | NONE => tryFac rest
                                            end
                                        end
                                    end
                            in
                              case tryFac facs of
                                SOME res => SOME res
                              | NONE => tryComplete gs
                            end
                    in
                      case tryComplete (ModAlg.actionMatrices m) of
                        SOME res => ({value = res, provenance = MathError.Proven}, rng1)
                      | NONE => ({value = Irreducible, provenance = MathError.Probable}, rng1)
                    end
              end
          | _ => ({value = translate value, provenance = provenance}, rng1)
        end
    end

  fun isIrreducible (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx) (mode : MathError.rand_mode)
      (rng : Random.gen, m : 'k mod_t)
      : bool MathError.verified * Random.gen =
    if ModAlg.dim m = 0 then
      ({value = false, provenance = MathError.Proven}, rng)
    else
      let
        val ({value, provenance}, rng') = split bdg ffCtx mode (rng, m)
        val b = case value of Irreducible => true | ProperSubmodule _ => false
      in
        ({value = b, provenance = provenance}, rng')
      end

  fun isAbsolutelyIrreducible (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t)
      : {isAbsIrred : bool, splittingDeg : int, endoGenOpt : 'k MatCtx.mat option} * Random.gen =
    if ModAlg.dim m = 0 then
      ({isAbsIrred = false, splittingDeg = 1, endoGenOpt = NONE}, rng)
    else
      let
        val ({isAbsIrred, fieldDeg, endoGenOpt}, rng') =
          SpinBasis.isAbsolutelyIrreducible (toGroupBudget bdg) ffCtx (rng, ModAlg.toSpinAction m)
      in
        ({isAbsIrred = isAbsIrred, splittingDeg = fieldDeg, endoGenOpt = endoGenOpt}, rng')
      end

  (* ---- Composition series, composition factors, and constituents ---- *)

  fun compositionSeries (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t)
      : {basis : 'k MatCtx.mat, subspaces : 'k subspace list, factors : 'k mod_t list} * Random.gen =
    let
      val d = ModAlg.dim m
      val fctx = #field ffCtx
    in
      if d = 0 then
        ({basis = Vector.fromList [], subspaces = [zeroSubspace 0], factors = []}, rng)
      else
        let
          val ({basis, factors = actFactors}, rng1) =
            SpinBasis.compositionSeries (toGroupBudget bdg) ffCtx (rng, ModAlg.toSpinAction m)
          val factors = List.map (fn a => wrapModLike (m, a)) actFactors
          fun buildSubs ([], _, acc) = List.rev acc
            | buildSubs (f :: fs, cumDim, acc) =
                let
                  val nextDim = cumDim + ModAlg.dim f
                  val prefix = Vector.tabulate (nextDim, fn i => Vector.sub (basis, i))
                  val sub = rrefSubspace fctx (d, prefix)
                in
                  buildSubs (fs, nextDim, sub :: acc)
                end
          val subspaces = zeroSubspace d :: buildSubs (factors, 0, [])
        in
          ({basis = basis, subspaces = subspaces, factors = factors}, rng1)
        end
    end

  (* Fast isomorphism check specifically for two irreducible modules (by Schur's lemma,
     every nonzero Hom(S1, S2) is an isomorphism!). *)
  fun isoSimpleOpt (bdg : budget) (m1 : 'k mod_t, m2 : 'k mod_t) : 'k MatCtx.mat option =
    if ModAlg.dim m1 <> ModAlg.dim m2 orelse ModAlg.numGens m1 <> ModAlg.numGens m2 then NONE
    else if ModAlg.dim m1 = 0 then SOME (Vector.fromList [])
    else
      let val hs = ModAlg.homSpace bdg (m1, m2) in
        case #basis hs of
          [] => NONE
        | mat :: _ => SOME mat
      end

  fun compositionFactors (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t)
      : 'k comp_factor list * Random.gen =
    let
      val ({factors, ...}, rng1) = compositionSeries bdg ffCtx (rng, m)
      fun insert (f : 'k mod_t, groups : 'k comp_factor list) : 'k comp_factor list =
        case groups of
          [] => [{module = f, mult = 1}]
        | ({module = rep, mult} :: rest) =>
            (case isoSimpleOpt bdg (rep, f) of
               SOME _ => {module = rep, mult = mult + 1} :: rest
             | NONE => {module = rep, mult = mult} :: insert (f, rest))
    in
      (List.foldl insert [] factors, rng1)
    end

  fun constituents (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t)
      : 'k mod_t list * Random.gen =
    let val (cfs, rng') = compositionFactors bdg ffCtx (rng, m) in
      (List.map #module cfs, rng')
    end

  (* ---- Minimal/maximal submodules, socle, radical, Loewy series ---- *)

  fun dedupSubspaces (r : 'k RingCtx.ring_ctx) (subs : 'k subspace list) : 'k subspace list =
    let
      val sorted = ListSort.sort (subspaceCompare r) subs
      fun uniq ([], acc) = List.rev acc
        | uniq ([x], acc) = List.rev (x :: acc)
        | uniq (x :: y :: rest, acc) =
            if subspaceEqual r (x, y) then uniq (y :: rest, acc)
            else uniq (y :: rest, x :: acc)
    in
      uniq (sorted, [])
    end

  fun minimalSubmodules (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t)
      : 'k subspace list * Random.gen =
    let
      val d = ModAlg.dim m
      val fctx = #field ffCtx
      val r = #ring fctx
    in
      if d = 0 then ([], rng)
      else
        let
          val (consts, rng1) = constituents bdg ffCtx (rng, m)
          val maxPts = Int.max (256, #maxAlgDim bdg * 16)
          fun collectForConst ([], acc, g) = (dedupSubspaces r acc, g)
            | collectForConst (s :: ss, acc, g) =
                let
                  val ({splittingDeg = e, ...}, g1) = isAbsolutelyIrreducible bdg ffCtx (g, s)
                  val hs = ModAlg.homSpace bdg (s, m)
                  val hDim = #dim hs
                in
                  if hDim = 0 then collectForConst (ss, acc, g1)
                  else if hDim <= e then
                    (* Unique minimal submodule of isomorphism type `s` *)
                    let
                      val mat = List.hd (#basis hs)
                      val sub = rrefSubspace fctx (d, mat)
                    in
                      collectForConst (ss, sub :: acc, g1)
                    end
                  else
                    let
                      val (pts, _) = enumProjectivePoints (ffCtx, hDim, maxPts)
                      val bVec = Vector.fromList (#basis hs)
                      val ds = ModAlg.dim s
                      fun addPoint (cVec, subsAcc) =
                        let
                          fun sumB (i, cur) =
                            if i >= hDim then cur
                            else
                              let val ci = Vector.sub (cVec, i) in
                                if #isZero r ci then sumB (i + 1, cur)
                                else sumB (i + 1, MatCtx.add r (cur, scaleMat r (ci, Vector.sub (bVec, i))))
                              end
                          val mat = sumB (0, zeroMat r (ds, d))
                          val sub = rrefSubspace fctx (d, mat)
                        in
                          if #dim sub = ds then sub :: subsAcc else subsAcc
                        end
                      val found = List.foldl addPoint [] pts
                    in
                      collectForConst (ss, found @ acc, g1)
                    end
                end
        in
          collectForConst (consts, [], rng1)
        end
    end

  fun maximalSubmodules (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t)
      : 'k subspace list * Random.gen =
    let
      val fctx = #field ffCtx
      val r = #ring fctx
      val mT = ModAlg.transposeModule m
      val (minDual, rng1) = minimalSubmodules bdg ffCtx (rng, mT)
      val maxSubs = List.map (orthogonalComplement fctx) minDual
    in
      (dedupSubspaces r maxSubs, rng1)
    end

  fun socle (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t)
      : 'k subspace * Random.gen =
    let
      val d = ModAlg.dim m
      val fctx = #field ffCtx
    in
      if d = 0 then (zeroSubspace 0, rng)
      else
        let
          val (consts, rng1) = constituents bdg ffCtx (rng, m)
          fun collectRows ([], rowsAcc) = rowsAcc
            | collectRows (s :: ss, rowsAcc) =
                let
                  val hs = ModAlg.homSpace bdg (s, m)
                  fun addMats ([], acc) = acc
                    | addMats (mat :: ms, acc) =
                        let
                          val nRows = Vector.length mat
                          fun addR (i, a) =
                            if i >= nRows then a
                            else addR (i + 1, Vector.sub (mat, i) :: a)
                        in
                          addMats (ms, addR (0, acc))
                        end
                in
                  collectRows (ss, addMats (#basis hs, rowsAcc))
                end
          val allRows = collectRows (consts, [])
        in
          (rrefSubspace fctx (d, Vector.fromList allRows), rng1)
        end
    end

  fun jacobsonRadical (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t)
      : 'k subspace * Random.gen =
    let
      val fctx = #field ffCtx
      val mT = ModAlg.transposeModule m
      val (socT, rng1) = socle bdg ffCtx (rng, mT)
    in
      (orthogonalComplement fctx socT, rng1)
    end

  fun socleSeries (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t)
      : 'k loewy_series * Random.gen =
    let
      val d = ModAlg.dim m
      val fctx = #field ffCtx
      val r = #ring fctx
      fun loop (curSub : 'k subspace, subsRev : 'k subspace list, layersRev : 'k mod_t list, g : Random.gen) =
        if #dim curSub >= d then
          ({subspaces = List.rev subsRev, layers = List.rev layersRev}, g)
        else
          let
            val {quot, ...} = ModAlg.quotient (m, curSub)
            val (socQ, g1) = socle bdg ffCtx (g, quot)
            val {subMod = layerMod, ...} = ModAlg.submodule (quot, socQ)
            (* Lift rows of socQ back to ambient m via non-pivot columns of curSub *)
            val nonPivs = nonPivotColumns (d, #pivots curSub)
            val qk = #dim socQ
            val ck = #dim curSub
            val liftedRows =
              Vector.tabulate (ck + qk, fn i =>
                if i < ck then Vector.sub (#basis curSub, i)
                else
                  let
                    val qRow = Vector.sub (#basis socQ, i - ck)
                    val arr = Array.array (d, #zero r)
                    val qLen = Vector.length nonPivs
                    fun fill j =
                      if j >= qLen then ()
                      else (Array.update (arr, Vector.sub (nonPivs, j), Vector.sub (qRow, j)); fill (j + 1))
                    val () = fill 0
                  in
                    Array.vector arr
                  end)
            val nextSub = rrefSubspace fctx (d, liftedRows)
          in
            loop (nextSub, nextSub :: subsRev, layerMod :: layersRev, g1)
          end
      val s0 = zeroSubspace d
    in
      loop (s0, [s0], [], rng)
    end

  fun radicalSeries (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t)
      : 'k loewy_series * Random.gen =
    let
      val d = ModAlg.dim m
      val fctx = #field ffCtx
      val r = #ring fctx
      fun loop (curSub : 'k subspace, subsRev : 'k subspace list, layersRev : 'k mod_t list, g : Random.gen) =
        if #dim curSub = 0 then
          ({subspaces = List.rev subsRev, layers = List.rev layersRev}, g)
        else
          let
            val {subMod = curMod, ...} = ModAlg.submodule (m, curSub)
            val (radCur, g1) = jacobsonRadical bdg ffCtx (g, curMod)
            val {quot = layerMod, ...} = ModAlg.quotient (curMod, radCur)
            val nextSub =
              if #dim radCur = 0 then zeroSubspace d
              else rrefSubspace fctx (d, MatCtx.mul r (#basis radCur, #basis curSub))
          in
            loop (nextSub, nextSub :: subsRev, layerMod :: layersRev, g1)
          end
      val r0 = fullSubspace r d
    in
      loop (r0, [r0], [], rng)
    end

  fun isSemisimple (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t)
      : bool * Random.gen =
    let val (rad, rng') = jacobsonRadical bdg ffCtx (rng, m) in
      (#dim rad = 0, rng')
    end

  (* ---- Lux-Muller-Ringe peakword submodule lattice ---- *)

  fun buildHasseDiagram (fctx : 'k RingCtx.field_ctx) (subsRaw : 'k subspace list)
      : 'k lattice_node vector =
    let
      val r = #ring fctx
      val sorted = dedupSubspaces r subsRaw
      val n = List.length sorted
      val subVec = Vector.fromList sorted
      (* Precompute containment matrix leq[a, b] for a < b *)
      val leq =
        Array.tabulate (n, fn a =>
          Array.tabulate (n, fn b =>
            if a = b then true
            else if a > b then false
            else subspaceContained fctx (Vector.sub (subVec, a), Vector.sub (subVec, b))))
      fun isLeq (a, b) = Array.sub (Array.sub (leq, a), b)
      (* Cover relation: a < b and no c with a < c < b and a <= c <= b *)
      val parentsArr : int list array = Array.array (n, [])
      val childrenArr : int list array = Array.array (n, [])
      fun checkEdges a =
        if a >= n then ()
        else
          let
            fun loopB b =
              if b >= n then ()
              else
                (if isLeq (a, b) then
                   let
                     fun hasBetween c =
                       if c >= b then false
                       else if isLeq (a, c) andalso isLeq (c, b) then true
                       else hasBetween (c + 1)
                   in
                     if not (hasBetween (a + 1)) then
                       (Array.update (parentsArr, a, b :: Array.sub (parentsArr, a));
                        Array.update (childrenArr, b, a :: Array.sub (childrenArr, b)))
                     else ()
                   end
                 else ();
                 loopB (b + 1))
          in
            loopB (a + 1);
            checkEdges (a + 1)
          end
      val () = checkEdges 0
    in
      Vector.tabulate (n, fn i =>
        let
          val sub = Vector.sub (subVec, i)
          val pars = List.rev (Array.sub (parentsArr, i))
          val chs = List.rev (Array.sub (childrenArr, i))
          val isMin = n > 1 andalso i > 0 andalso chs = [0]
          val isMax = n > 1 andalso i < n - 1 andalso pars = [n - 1]
        in
          {
            id = i,
            subspace = sub,
            dim = #dim sub,
            parents = pars,
            children = chs,
            isMinimal = isMin,
            isMaximal = isMax
          }
        end)
    end

  fun stablePower (fctx : 'k RingCtx.field_ctx) (w : 'k MatCtx.mat) : 'k MatCtx.mat =
    let
      val r = #ring fctx
      val d = Vector.length w
      fun sq (cur, rk, iter) =
        if iter > d then cur
        else
          let
            val next = MatCtx.mul r (cur, cur)
            val nextRk = MatCtx.rank fctx next
          in
            if nextRk = rk then cur
            else sq (next, nextRk, iter + 1)
          end
    in
      if d = 0 then w
      else sq (w, MatCtx.rank fctx w, 0)
    end

  fun findPeakwords (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t,
       constInfo : {module : 'k mod_t, mult : int, splitDeg : int} vector)
      : 'k MatCtx.mat option vector * Random.gen =
    let
      val fctx = #field ffCtx
      val r = #ring fctx
      val d = ModAlg.dim m
      val t = Vector.length constInfo
      val ng = ModAlg.numGens m
      val mGens = Vector.fromList (ModAlg.actionMatrices m)
      val cGens = Vector.tabulate (t, fn i =>
        Vector.fromList (ModAlg.actionMatrices (#module (Vector.sub (constInfo, i)))))
      val found : 'k MatCtx.mat option array = Array.array (t, NONE)
      fun allFound () =
        let
          fun chk i = if i >= t then true else Option.isSome (Array.sub (found, i)) andalso chk (i + 1)
        in
          chk 0
        end
      fun testCandidate (aM : 'k MatCtx.mat, aCs : 'k MatCtx.mat vector) : unit =
        let
          fun tryConst i =
            if i >= t then ()
            else if Option.isSome (Array.sub (found, i)) then tryConst (i + 1)
            else
              let
                val info = Vector.sub (constInfo, i)
                val di = ModAlg.dim (#module info)
                val ei = #splitDeg info
                val ai = Vector.sub (aCs, i)
                val cp = MatCtx.charPoly fctx ai
                val (_, facs) = PolyCtx.factorFiniteField ffCtx cp
                fun tryFac [] = ()
                  | tryFac ((p, _) :: rest) =
                      let
                        val wi = evalPolyMat fctx (p, ai)
                        val r1 = MatCtx.rank fctx wi
                      in
                        if di - r1 <> ei then tryFac rest
                        else
                          let val r2 = MatCtx.rank fctx (MatCtx.mul r (wi, wi)) in
                            if r2 <> r1 then tryFac rest
                            else
                              let
                                fun othersInvertible j =
                                  if j >= t then true
                                  else if j = i then othersInvertible (j + 1)
                                  else
                                    let
                                      val dj = ModAlg.dim (#module (Vector.sub (constInfo, j)))
                                      val wj = evalPolyMat fctx (p, Vector.sub (aCs, j))
                                    in
                                      MatCtx.rank fctx wj = dj andalso othersInvertible (j + 1)
                                    end
                              in
                                if othersInvertible 0 then
                                  Array.update (found, i, SOME (evalPolyMat fctx (p, aM)))
                                else tryFac rest
                              end
                          end
                      end
                val () = tryFac facs
              in
                tryConst (i + 1)
              end
        in
          tryConst 0
        end
      val idPair =
        (idMat r d,
         Vector.tabulate (t, fn i => idMat r (ModAlg.dim (#module (Vector.sub (constInfo, i))))))
      fun mulPair ((m1, cs1), (m2, cs2)) =
        (MatCtx.mul r (m1, m2),
         Vector.tabulate (t, fn i => MatCtx.mul r (Vector.sub (cs1, i), Vector.sub (cs2, i))))
      fun addPair ((m1, cs1), (m2, cs2)) =
        (MatCtx.add r (m1, m2),
         Vector.tabulate (t, fn i => MatCtx.add r (Vector.sub (cs1, i), Vector.sub (cs2, i))))
      fun scalePair (c, (m1, cs1)) =
        (scaleMat r (c, m1),
         Vector.tabulate (t, fn i => scaleMat r (c, Vector.sub (cs1, i))))
      val genPairs =
        Vector.tabulate (ng, fn g =>
          (Vector.sub (mGens, g),
           Vector.tabulate (t, fn i => Vector.sub (Vector.sub (cGens, i), g))))
      (* Phase 1: test generators and identity *)
      val () = Vector.app testCandidate genPairs
      val () = if not (allFound ()) then testCandidate idPair else ()
      (* Phase 2: Holt-Rees random algebra element pool *)
      val poolSize = Int.max (8, ng + 3)
      val pool =
        Array.tabulate (poolSize, fn i =>
          if i < ng then Vector.sub (genPairs, i)
          else if i = ng then idPair
          else if ng > 0 then mulPair (Vector.sub (genPairs, i mod ng), Vector.sub (genPairs, (i + 1) mod ng))
          else idPair)
      val maxTrials = Int.min (240, Int.max (80, #maxIters (#math bdg)))
      fun search (0, g) = g
        | search (rem, g) =
            if allFound () then g
            else
              let
                val (i1, g1) = Random.int (0, poolSize - 1) g
                val (i2, g2) = Random.int (0, poolSize - 1) g1
                val (i3, g3) = Random.int (0, poolSize - 1) g2
                val (c1, g4) = randomNonZeroFieldElem ffCtx g3
                val (c2, g5) = randomFieldElem ffCtx g4
                val (c3, g6) = randomFieldElem ffCtx g5
                val p12 = mulPair (Array.sub (pool, i1), Array.sub (pool, i2))
                val cand0 = addPair (scalePair (c1, p12), scalePair (c2, Array.sub (pool, i3)))
                val cand = addPair (cand0, scalePair (c3, idPair))
                val (slot, g7) = Random.int (0, poolSize - 1) g6
                val () = Array.update (pool, slot, cand)
                val () = testCandidate cand
              in
                search (rem - 1, g7)
              end
      val rng1 = search (maxTrials, rng)
    in
      (Array.vector found, rng1)
    end

  fun submoduleLattice (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t)
      : ('k lattice_node vector, 'k lattice_node vector) MathError.decision * Random.gen =
    let
      val d = ModAlg.dim m
      val fctx = #field ffCtx
      val r = #ring fctx
      val maxNodes = Int.max (64, #maxAlgDim bdg * 8)
    in
      if d = 0 then
        (MathError.Decided (buildHasseDiagram fctx [zeroSubspace 0]), rng)
      else
        let
          val (cfs, rng1) = compositionFactors bdg ffCtx (rng, m)
          fun enrich ([], acc, g) = (Vector.fromList (List.rev acc), g)
            | enrich ({module = s, mult} :: rest, acc, g) =
                let val ({splittingDeg, ...}, g1) = isAbsolutelyIrreducible bdg ffCtx (g, s) in
                  enrich (rest, {module = s, mult = mult, splitDeg = splittingDeg} :: acc, g1)
                end
          val (constInfo, rng2) = enrich (cfs, [], rng1)
          val (peakWords, rng3) = findPeakwords bdg ffCtx (rng2, m, constInfo)
          val t = Vector.length constInfo
          (* Collect all local submodules via Fitting kernels of peakwords *)
          fun collectLocals (i : int, acc : 'k subspace list) : 'k subspace list * bool =
            if i >= t then (dedupSubspaces r acc, true)
            else
              let
                val info = Vector.sub (constInfo, i)
                val mi = #mult info
              in
                case Vector.sub (peakWords, i) of
                  NONE => (dedupSubspaces r acc, false)
                | SOME wM =>
                    let
                      val wStab = stablePower fctx wM
                      val kerRows = MatCtx.ker fctx wStab
                      val kDim = Vector.length kerRows
                    in
                      if kDim = 0 then collectLocals (i + 1, acc)
                      else if mi = 1 then
                        (* Multiplicity 1 => unique local submodule with head S_i *)
                        let val sub = ModAlg.spinVector (m, Vector.sub (kerRows, 0)) in
                          collectLocals (i + 1, sub :: acc)
                        end
                      else
                        let
                          val (pts, complete) = enumProjectivePoints (ffCtx, kDim, maxNodes)
                          fun spinPts ([], locAcc) = locAcc
                            | spinPts (cVec :: cs, locAcc) =
                                let
                                  val v = vecMatMul r (cVec, kerRows)
                                  val sub = ModAlg.spinVector (m, v)
                                in
                                  spinPts (cs, sub :: locAcc)
                                end
                          val locs = dedupSubspaces r (spinPts (pts, acc))
                        in
                          if not complete orelse List.length locs > maxNodes then
                            (locs, false)
                          else
                            collectLocals (i + 1, locs)
                        end
                    end
              end
          val (locals, localsComplete) = collectLocals (0, [])
          val zeroSub = zeroSubspace d
          val fullSub = fullSubspace r d
          (* Close under subspaceSum with BFS queue, bounded by maxNodes *)
          fun containsSub (sub, lst) = List.exists (fn x => subspaceEqual r (x, sub)) lst
          fun closeQueue (front, back, known, count) =
            if count > maxNodes then (known, false)
            else
              case (front, back) of
                ([], []) => (known, true)
              | ([], _) => closeQueue (List.rev back, [], known, count)
              | (u :: rest, _) =>
                  let
                    fun addLocals ([], bk, kn, cnt) = closeQueue (rest, bk, kn, cnt)
                      | addLocals (loc :: ls, bk, kn, cnt) =
                          if cnt > maxNodes then (kn, false)
                          else
                            let val sumS = ModAlg.subspaceSum (m, u, loc) in
                              if containsSub (sumS, kn) then addLocals (ls, bk, kn, cnt)
                              else addLocals (ls, sumS :: bk, sumS :: kn, cnt + 1)
                            end
                  in
                    addLocals (locals, back, known, count)
                  end
          val (allSubs0, closureComplete) = closeQueue ([zeroSub], [], [zeroSub], 1)
          val allSubs =
            if containsSub (fullSub, allSubs0) then allSubs0 else fullSub :: allSubs0
          val nodes = buildHasseDiagram fctx allSubs
        in
          if localsComplete andalso closureComplete then
            (MathError.Decided nodes, rng3)
          else
            (MathError.Undetermined
               {reason = "submodule lattice exceeded budget or peakword limit",
                partial = nodes},
             rng3)
        end
    end

  (* ---- Krull-Schmidt indecomposable summands (Fitting + idempotent lifting) ---- *)

  (* Given matrix `x in End_A(N)` of dim `d`, if `charPoly(x)` has >= 2 distinct
     irreducible factors, return a nontrivial idempotent `f = (v*h)(x) in End_A(N)`. *)
  fun splitIdempotentFromEndo (ffCtx : 'k RingCtx.finite_field_ctx)
      (d : int, x : 'k MatCtx.mat) : 'k MatCtx.mat option =
    let
      val fctx = #field ffCtx
      val r = #ring fctx
      val cp = MatCtx.charPoly fctx x
      val (_, facs) = PolyCtx.factorFiniteField ffCtx cp
    in
      case facs of
        [] => NONE
      | [_] => NONE
      | (p1, a1) :: rest =>
          let
            val g = polyPow r (p1, a1)
            val h =
              List.foldl
                (fn ((pi, ai), acc) => PolyCtx.mul r (acc, polyPow r (pi, ai)))
                (Vector.fromList [#one r])
                rest
            val {v, ...} = PolyCtx.gcdExt fctx (g, h)
            val vh = PolyCtx.mul r (v, h)
            val f = evalPolyMat fctx (vh, x)
            val rk = MatCtx.rank fctx f
          in
            if rk > 0 andalso rk < d then SOME f
            else NONE
          end
    end

  fun findNontrivialIdempotent (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t)
      : 'k MatCtx.mat option * Random.gen =
    let
      val d = ModAlg.dim m
      val fctx = #field ffCtx
      val r = #ring fctx
    in
      if d <= 1 then (NONE, rng)
      else
        let
          val endo = ModAlg.endomorphismRing bdg m
          val e = #dim endo
        in
          if e <= 1 then (NONE, rng)
          else
            let
              val bVec = Vector.fromList (#basis endo)
              (* Phase 1: scan basis elements *)
              fun scanBasis i =
                if i >= e then NONE
                else
                  case splitIdempotentFromEndo ffCtx (d, Vector.sub (bVec, i)) of
                    SOME f => SOME f
                  | NONE => scanBasis (i + 1)
            in
              case scanBasis 0 of
                SOME f => (SOME f, rng)
              | NONE =>
                  (* Phase 2: try random linear combinations of endomorphism basis *)
                  let
                    fun randCombos (0, g) = (NONE, g)
                      | randCombos (k, g) =
                          let
                            fun build (i, acc, gr) =
                              if i >= e then (acc, gr)
                              else
                                let val (c, gr') = randomFieldElem ffCtx gr in
                                  if #isZero r c then build (i + 1, acc, gr')
                                  else build (i + 1, MatCtx.add r (acc, scaleMat r (c, Vector.sub (bVec, i))), gr')
                                end
                            val (cand, g') = build (0, zeroMat r (d, d), g)
                          in
                            case splitIdempotentFromEndo ffCtx (d, cand) of
                              SOME f => (SOME f, g')
                            | NONE => randCombos (k - 1, g')
                          end
                    val (randOpt, rng1) = randCombos (20, rng)
                  in
                    case randOpt of
                      SOME f => (SOME f, rng1)
                    | NONE =>
                        (* Phase 3: Exact locality decision via regular End_A(m) / rad(End_A(m)) *)
                        let
                          val regE = ModAlg.regularModule (fctx, #mulTables endo)
                          val (radE, rng2) = jacobsonRadical bdg ffCtx (rng1, regE)
                          val {quot = semiE, ...} = ModAlg.quotient (regE, radE)
                          val ({value = spRes, ...}, rng3) =
                            split bdg ffCtx MathError.LasVegas (rng2, semiE)
                        in
                          case spRes of
                            Irreducible =>
                              (* End_A(m) / J(End_A(m)) is a finite field => End_A(m) is local => indecomposable! *)
                              (NONE, rng3)
                          | ProperSubmodule subI =>
                              (* Lift proper nonzero right ideal subI of E/J(E) back into E *)
                              let
                                val nonPivs = nonPivotColumns (e, #pivots radE)
                                val qLen = Vector.length nonPivs
                                val iDim = #dim subI
                                fun liftIdealRow (row : 'k vector) : 'k MatCtx.mat =
                                  let
                                    fun sumR (j, acc) =
                                      if j >= qLen then acc
                                      else
                                        let val cj = Vector.sub (row, j) in
                                          if #isZero r cj then sumR (j + 1, acc)
                                          else
                                            let val bIdx = Vector.sub (nonPivs, j) in
                                              sumR (j + 1, MatCtx.add r (acc, scaleMat r (cj, Vector.sub (bVec, bIdx))))
                                            end
                                        end
                                  in
                                    sumR (0, zeroMat r (d, d))
                                  end
                                val iMats = Vector.tabulate (iDim, fn idx =>
                                  liftIdealRow (Vector.sub (#basis subI, idx)))
                                (* Test iMats, products iMats[a] * B_b, and random combos in I *)
                                fun scanIMats a =
                                  if a >= iDim then NONE
                                  else
                                    let val x = Vector.sub (iMats, a) in
                                      case splitIdempotentFromEndo ffCtx (d, x) of
                                        SOME f => SOME f
                                      | NONE =>
                                          let
                                            fun scanProd b =
                                              if b >= e then NONE
                                              else
                                                case splitIdempotentFromEndo ffCtx (d, MatCtx.mul r (x, Vector.sub (bVec, b))) of
                                                  SOME f => SOME f
                                                | NONE => scanProd (b + 1)
                                          in
                                            case scanProd 0 of
                                              SOME f => SOME f
                                            | NONE => scanIMats (a + 1)
                                          end
                                    end
                              in
                                case scanIMats 0 of
                                  SOME f => (SOME f, rng3)
                                | NONE =>
                                    let
                                      fun randI (0, g) = (NONE, g)
                                        | randI (k, g) =
                                            let
                                              fun build (j, acc, gr) =
                                                if j >= iDim then (acc, gr)
                                                else
                                                  let val (c, gr') = randomFieldElem ffCtx gr in
                                                    if #isZero r c then build (j + 1, acc, gr')
                                                    else build (j + 1, MatCtx.add r (acc, scaleMat r (c, Vector.sub (iMats, j))), gr')
                                                  end
                                              val (cand, g') = build (0, zeroMat r (d, d), g)
                                            in
                                              case splitIdempotentFromEndo ffCtx (d, cand) of
                                                SOME f => (SOME f, g')
                                              | NONE => randI (k - 1, g')
                                            end
                                    in
                                      randI (48, rng3)
                                    end
                              end
                        end
                  end
            end
        end
    end

  fun indecomposableSummands (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t)
      : 'k summand_decomp * Random.gen =
    let
      val d = ModAlg.dim m
      val fctx = #field ffCtx
      val r = #ring fctx
      fun go (curM : 'k mod_t, g : Random.gen) : ('k mod_t list * 'k MatCtx.mat) * Random.gen =
        let val dm = ModAlg.dim curM in
          if dm = 0 then (([], Vector.fromList []), g)
          else if dm = 1 then (([curM], idMat r 1), g)
          else
            let val (idemOpt, g1) = findNontrivialIdempotent bdg ffCtx (g, curM) in
              case idemOpt of
                NONE => (([curM], idMat r dm), g1)
              | SOME f =>
                  let
                    val fComp = MatCtx.subMat r (idMat r dm, f)
                    val s1 = rrefSubspace fctx (dm, MatCtx.image fctx f)
                    val s2 = rrefSubspace fctx (dm, MatCtx.image fctx fComp)
                    val {subMod = m1, ...} = ModAlg.submodule (curM, s1)
                    val {subMod = m2, ...} = ModAlg.submodule (curM, s2)
                    val ((sum1, b1), g2) = go (m1, g1)
                    val ((sum2, b2), g3) = go (m2, g2)
                    val rows1 = MatCtx.mul r (b1, #basis s1)
                    val rows2 = MatCtx.mul r (b2, #basis s2)
                    val n1 = Vector.length rows1
                    val n2 = Vector.length rows2
                    val combBasis =
                      Vector.tabulate (n1 + n2, fn i =>
                        if i < n1 then Vector.sub (rows1, i)
                        else Vector.sub (rows2, i - n1))
                  in
                    ((sum1 @ sum2, combBasis), g3)
                  end
            end
        end
    in
      if d = 0 then
        ({summands = [], basis = Vector.fromList [], idempotents = []}, rng)
      else
        let
          val ((summands, basis), rng1) = go (m, rng)
          val basisInv =
            case MatCtx.invOpt fctx basis of
              SOME invM => invM
            | NONE =>
                MathError.raiseError
                  (MathError.Singular, "MeatAxe.indecomposableSummands",
                   "internal decomposition basis singular")
          fun buildIdems ([], _, acc) = List.rev acc
            | buildIdems (sm :: sms, off, acc) =
                let
                  val ds = ModAlg.dim sm
                  val diagProj =
                    Vector.tabulate (d, fn i =>
                      if i >= off andalso i < off + ds then unitVec r (d, i)
                      else zeroVec r d)
                  val idem = MatCtx.mul r (MatCtx.mul r (basisInv, diagProj), basis)
                in
                  buildIdems (sms, off + ds, idem :: acc)
                end
          val idems = buildIdems (summands, 0, [])
        in
          ({summands = summands, basis = basis, idempotents = idems}, rng1)
        end
    end

  fun isIndecomposable (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m : 'k mod_t)
      : bool * Random.gen =
    let val d = ModAlg.dim m in
      if d = 0 then (false, rng)
      else if d = 1 then (true, rng)
      else
        let val (idemOpt, rng1) = findNontrivialIdempotent bdg ffCtx (rng, m) in
          (not (Option.isSome idemOpt), rng1)
        end
    end

  (* ---- Module isomorphism (returns invertible P with M_i * P = P * N_i) ---- *)

  fun findInvertibleInSpace (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, d : int, basis : 'k MatCtx.mat list)
      : 'k MatCtx.mat option * Random.gen =
    let
      val fctx = #field ffCtx
      val r = #ring fctx
      val k = List.length basis
    in
      if k = 0 then (NONE, rng)
      else
        let
          fun scan [] = NONE
            | scan (m :: ms) =
                case MatCtx.invOpt fctx m of
                  SOME _ => SOME m
                | NONE => scan ms
        in
          case scan basis of
            SOME p => (SOME p, rng)
          | NONE =>
              let
                val bVec = Vector.fromList basis
                val sumAll = List.foldl (fn (m, acc) => MatCtx.add r (acc, m)) (zeroMat r (d, d)) basis
              in
                case MatCtx.invOpt fctx sumAll of
                  SOME _ => (SOME sumAll, rng)
                | NONE =>
                    (* Greedy rank-increasing search over basis + random combinations *)
                    let
                      val (smallScalars, _) = enumFieldElems (ffCtx, 17)
                      val nScal = Vector.length smallScalars
                      fun greedy (cur : 'k MatCtx.mat, curRk : int) : 'k MatCtx.mat option =
                        if curRk = d then SOME cur
                        else
                          let
                            fun tryB i =
                              if i >= k then NONE
                              else
                                let
                                  val bi = Vector.sub (bVec, i)
                                  fun tryS sIdx =
                                    if sIdx >= nScal then NONE
                                    else
                                      let val c = Vector.sub (smallScalars, sIdx) in
                                        if #isZero r c then tryS (sIdx + 1)
                                        else
                                          let
                                            val cand = MatCtx.add r (cur, scaleMat r (c, bi))
                                            val rk = MatCtx.rank fctx cand
                                          in
                                            if rk > curRk then SOME (cand, rk)
                                            else tryS (sIdx + 1)
                                          end
                                      end
                                in
                                  case tryS 0 of
                                    SOME res => SOME res
                                  | NONE => tryB (i + 1)
                                end
                          in
                            case tryB 0 of
                              NONE => NONE
                            | SOME (nextM, nextRk) => greedy (nextM, nextRk)
                          end
                      val initM = Vector.sub (bVec, 0)
                    in
                      case greedy (initM, MatCtx.rank fctx initM) of
                        SOME p => (SOME p, rng)
                      | NONE =>
                          let
                            fun randTrials (0, g) = (NONE, g)
                              | randTrials (rem, g) =
                                  let
                                    fun build (i, acc, gr) =
                                      if i >= k then (acc, gr)
                                      else
                                        let val (c, gr') = randomFieldElem ffCtx gr in
                                          if #isZero r c then build (i + 1, acc, gr')
                                          else build (i + 1, MatCtx.add r (acc, scaleMat r (c, Vector.sub (bVec, i))), gr')
                                        end
                                    val (cand, g') = build (0, zeroMat r (d, d), g)
                                  in
                                    case MatCtx.invOpt fctx cand of
                                      SOME _ => (SOME cand, g')
                                    | NONE => randTrials (rem - 1, g')
                                  end
                          in
                            randTrials (48, rng)
                          end
                    end
              end
        end
    end

  fun isIsomorphic (bdg : budget) (ffCtx : 'k RingCtx.finite_field_ctx)
      (rng : Random.gen, m1 : 'k mod_t, m2 : 'k mod_t)
      : 'k MatCtx.mat option * Random.gen =
    let
      val d = ModAlg.dim m1
      val fctx = #field ffCtx
      val r = #ring fctx
    in
      if d <> ModAlg.dim m2 orelse ModAlg.numGens m1 <> ModAlg.numGens m2 then
        (NONE, rng)
      else if d = 0 then
        (SOME (Vector.fromList []), rng)
      else
        let
          val hs = ModAlg.homSpace bdg (m1, m2)
        in
          if #dim hs = 0 then (NONE, rng)
          else
            let val (directOpt, rng1) = findInvertibleInSpace ffCtx (rng, d, #basis hs) in
              case directOpt of
                SOME p => (SOME p, rng1)
              | NONE =>
                  (* Krull-Schmidt fallback: decompose both into indecomposable summands
                     and match pairwise (for indecomposables, invertible Hom density >= 1/2). *)
                  let
                    val (dec1, rng2) = indecomposableSummands bdg ffCtx (rng1, m1)
                    val (dec2, rng3) = indecomposableSummands bdg ffCtx (rng2, m2)
                    val s1Vec = Vector.fromList (#summands dec1)
                    val s2Vec = Vector.fromList (#summands dec2)
                    val n1 = Vector.length s1Vec
                    val n2 = Vector.length s2Vec
                  in
                    if n1 <> n2 orelse n1 <= 1 then (NONE, rng3)
                    else
                      let
                        val used = Array.array (n2, false)
                        val matchIdx = Array.array (n1, ~1)
                        val matchMat : 'k MatCtx.mat array = Array.array (n1, Vector.fromList [])
                        fun matchAll (i, g) =
                          if i >= n1 then (true, g)
                          else
                            let
                              val u = Vector.sub (s1Vec, i)
                              val du = ModAlg.dim u
                              fun tryJ (j, gr) =
                                if j >= n2 then (false, gr)
                                else if Array.sub (used, j) orelse ModAlg.dim (Vector.sub (s2Vec, j)) <> du then
                                  tryJ (j + 1, gr)
                                else
                                  let
                                    val hsUV = ModAlg.homSpace bdg (u, Vector.sub (s2Vec, j))
                                    val (qOpt, gr1) = findInvertibleInSpace ffCtx (gr, du, #basis hsUV)
                                  in
                                    case qOpt of
                                      SOME q =>
                                        (Array.update (used, j, true);
                                         Array.update (matchIdx, i, j);
                                         Array.update (matchMat, i, q);
                                         (true, gr1))
                                    | NONE => tryJ (j + 1, gr1)
                                  end
                              val (ok, g1) = tryJ (0, g)
                            in
                              if ok then matchAll (i + 1, g1) else (false, g1)
                            end
                        val (matched, rng4) = matchAll (0, rng3)
                      in
                        if not matched then (NONE, rng4)
                        else
                          let
                            val off1 = Array.array (n1, 0)
                            val off2 = Array.array (n2, 0)
                            fun fillOff (arr, vec, i, acc) =
                              if i >= Vector.length vec then ()
                              else (Array.update (arr, i, acc); fillOff (arr, vec, i + 1, acc + ModAlg.dim (Vector.sub (vec, i))))
                            val () = fillOff (off1, s1Vec, 0, 0)
                            val () = fillOff (off2, s2Vec, 0, 0)
                            val grid = Array.tabulate (d, fn _ => Array.array (d, #zero r))
                            fun place i =
                              if i >= n1 then ()
                              else
                                let
                                  val j = Array.sub (matchIdx, i)
                                  val q = Array.sub (matchMat, i)
                                  val dq = ModAlg.dim (Vector.sub (s1Vec, i))
                                  val rOff = Array.sub (off1, i)
                                  val cOff = Array.sub (off2, j)
                                  fun copyR a =
                                    if a >= dq then ()
                                    else
                                      let
                                        val sRow = Vector.sub (q, a)
                                        val dRow = Array.sub (grid, rOff + a)
                                        fun copyC b =
                                          if b >= dq then ()
                                          else (Array.update (dRow, cOff + b, Vector.sub (sRow, b)); copyC (b + 1))
                                      in
                                        copyC 0;
                                        copyR (a + 1)
                                      end
                                  val () = copyR 0
                                in
                                  place (i + 1)
                                end
                            val () = place 0
                            val qBlock = Vector.tabulate (d, fn i => Array.vector (Array.sub (grid, i)))
                          in
                            case MatCtx.invOpt fctx (#basis dec1) of
                              NONE => (NONE, rng4)
                            | SOME b1Inv =>
                                let val p = MatCtx.mul r (MatCtx.mul r (b1Inv, qBlock), #basis dec2) in
                                  if ModAlg.isModuleHom (m1, m2, p) andalso Option.isSome (MatCtx.invOpt fctx p) then
                                    (SOME p, rng4)
                                  else (NONE, rng4)
                                end
                          end
                      end
                  end
            end
        end
    end
end
