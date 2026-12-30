(* Embedded and abstract row-vector spaces over arbitrary exact fields
   `'a RingCtx.field_ctx` (Magma V2.30 Chapter `H29`).

   Implements: VEC_SPACE *)
structure VecSpace :> VEC_SPACE =
struct
  structure E = MathError
  structure RC = RingCtx

  type 'a t = {
    ctx : 'a RC.field_ctx,
    deg : int,
    dim : int,
    rref : 'a vector vector,            (* dim x deg canonical RREF basis *)
    pivots : int vector,                (* length dim, strictly increasing pivot columns *)
    userBasisOpt : ('a vector vector * 'a MatCtx.mat) option,
                                        (* SOME (userBasis, rrefToUserMatrix) where c_user = c_rref * rrefToUser *)
    gramOpt : 'a MatCtx.mat option,     (* optional deg x deg ambient bilinear form F *)
    isAbs : bool
  }

  type 'a hom_space = {
    domain : 'a t,
    codomain : 'a t,
    space : 'a t,
    toMatrix : 'a vector -> 'a MatCtx.mat,
    fromMatrix : 'a MatCtx.mat -> 'a vector,
    toHom : 'a vector -> ('a vector, 'a vector) MathMap.hom,
    fromHom : ('a vector -> 'a vector) -> 'a vector
  }

  (* ---- Internal helpers ---- *)

  fun checkSameField (oper : string, c1 : 'a RC.field_ctx, c2 : 'a RC.field_ctx) : unit =
    let
      val r1 = #ring c1
      val r2 = #ring c2
    in
      if #characteristic r1 <> #characteristic r2 orelse #name r1 <> #name r2 then
        E.raiseError (E.RingMismatch, oper,
          "vector spaces over incompatible fields " ^ #name r1 ^ " and " ^ #name r2)
      else ()
    end

  fun idMat (ctx : 'a RC.field_ctx) (n : int) : 'a MatCtx.mat =
    let val r = #ring ctx in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then #one r else #zero r))
    end

  fun zeroVec (ctx : 'a RC.field_ctx) (n : int) : 'a vector =
    Vector.tabulate (n, fn _ => #zero (#ring ctx))

  fun vecEqual (ctx : 'a RC.field_ctx) (u : 'a vector, v : 'a vector) : bool =
    let
      val eq = #equal (#ring ctx)
      val n = Vector.length u
      fun go i =
        if i >= n then true
        else if eq (Vector.sub (u, i), Vector.sub (v, i)) then go (i + 1)
        else false
    in
      n = Vector.length v andalso go 0
    end

  fun vecAdd (ctx : 'a RC.field_ctx) (u : 'a vector, v : 'a vector) : 'a vector =
    let val addF = #add (#ring ctx) in
      Vector.tabulate (Vector.length u, fn i => addF (Vector.sub (u, i), Vector.sub (v, i)))
    end

  fun vecSub (ctx : 'a RC.field_ctx) (u : 'a vector, v : 'a vector) : 'a vector =
    let val subF = #sub (#ring ctx) in
      Vector.tabulate (Vector.length u, fn i => subF (Vector.sub (u, i), Vector.sub (v, i)))
    end

  fun vecScale (ctx : 'a RC.field_ctx) (c : 'a, v : 'a vector) : 'a vector =
    let val mulF = #mul (#ring ctx) in
      Vector.map (fn x => mulF (c, x)) v
    end

  fun linComb (ctx : 'a RC.field_ctx) (deg : int, coeffs : 'a vector, rows : 'a vector vector) : 'a vector =
    let
      val r = #ring ctx
      val k = Vector.length coeffs
      val acc = Array.array (deg, #zero r)
      fun addRow i =
        if i >= k then ()
        else
          let val ci = Vector.sub (coeffs, i) in
            if #isZero r ci then addRow (i + 1)
            else
              let
                val row = Vector.sub (rows, i)
                fun upd j =
                  if j >= deg then ()
                  else
                    (Array.update (acc, j, #add r (Array.sub (acc, j), #mul r (ci, Vector.sub (row, j))));
                     upd (j + 1))
              in
                upd 0;
                addRow (i + 1)
              end
          end
      val () = addRow 0
    in
      Array.vector acc
    end

  fun vecMatMul (ctx : 'a RC.field_ctx) (v : 'a vector, m : 'a MatCtx.mat, outCols : int) : 'a vector =
    linComb ctx (outCols, v, m)

  fun dotStd (ctx : 'a RC.field_ctx) (u : 'a vector, v : 'a vector) : 'a =
    let
      val r = #ring ctx
      val n = Vector.length u
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, #add r (acc, #mul r (Vector.sub (u, i), Vector.sub (v, i))))
    in
      go (0, #zero r)
    end

  fun evalBilin (ctx : 'a RC.field_ctx) (gramOpt : 'a MatCtx.mat option) (u : 'a vector, v : 'a vector) : 'a =
    case gramOpt of
      NONE => dotStd ctx (u, v)
    | SOME f =>
        let
          val n = Vector.length u
          val uf = vecMatMul ctx (u, f, n)
        in
          dotStd ctx (uf, v)
        end

  fun validateSquareGram (oper : string, n : int, gram : 'a MatCtx.mat) : unit =
    let
      val r = Vector.length gram
    in
      if r <> n then
        E.raiseError (E.DimensionMismatch, oper, "inner-product matrix row count mismatch")
      else
        let
          fun check i =
            if i >= r then ()
            else if Vector.length (Vector.sub (gram, i)) <> n then
              E.raiseError (E.DimensionMismatch, oper, "inner-product matrix must be square")
            else check (i + 1)
        in
          check 0
        end
    end

  fun rrefCoordsOpt (v : 'a t, x : 'a vector) : 'a vector option =
    if Vector.length x <> #deg v then NONE
    else
      let
        val ctx = #ctx v
        val d = #dim v
        val deg = #deg v
        val pivs = #pivots v
        val c = Vector.tabulate (d, fn i => Vector.sub (x, Vector.sub (pivs, i)))
        val recon = linComb ctx (deg, c, #rref v)
      in
        if vecEqual ctx (recon, x) then SOME c else NONE
      end

  fun mkFromRows (ctx : 'a RC.field_ctx, deg : int, rows : 'a vector list,
                  gramOpt : 'a MatCtx.mat option, isAbs : bool) : 'a t =
    let
      val () =
        if deg < 0 then E.raiseError (E.Domain, "VecSpace", "degree must be >= 0")
        else MathBudget.checkMatrixDim (MathBudget.default, "VecSpace", deg, deg)
      val () = List.app (fn row =>
        if Vector.length row <> deg then
          E.raiseError (E.DimensionMismatch, "VecSpace", "generator vector length mismatch")
        else ()) rows
    in
      case rows of
        [] =>
          {ctx = ctx, deg = deg, dim = 0, rref = Vector.fromList [],
           pivots = Vector.fromList [], userBasisOpt = NONE, gramOpt = gramOpt, isAbs = isAbs}
      | _ =>
          if deg = 0 then
            {ctx = ctx, deg = 0, dim = 0, rref = Vector.fromList [],
             pivots = Vector.fromList [], userBasisOpt = NONE, gramOpt = gramOpt, isAbs = isAbs}
          else
            let
              val m = Vector.fromList rows
              val {echelon, pivots, rank, ...} = MatCtx.echelonForm ctx m
              val rrefRows = Vector.tabulate (rank, fn i => Vector.sub (echelon, i))
            in
              {ctx = ctx, deg = deg, dim = rank, rref = rrefRows,
               pivots = pivots, userBasisOpt = NONE, gramOpt = gramOpt, isAbs = isAbs}
            end
    end

  (* ---- Construction ---- *)

  fun fullSpace (ctx : 'a RC.field_ctx, n : int) : 'a t =
    let
      val () =
        if n < 0 then E.raiseError (E.Domain, "VecSpace.fullSpace", "degree must be >= 0")
        else MathBudget.checkMatrixDim (MathBudget.default, "VecSpace.fullSpace", n, n)
      val id = idMat ctx n
    in
      {ctx = ctx, deg = n, dim = n, rref = id,
       pivots = Vector.tabulate (n, fn i => i),
       userBasisOpt = NONE, gramOpt = NONE, isAbs = false}
    end

  fun abstractSpace (ctx : 'a RC.field_ctx, d : int) : 'a t =
    let
      val () =
        if d < 0 then E.raiseError (E.Domain, "VecSpace.abstractSpace", "dimension must be >= 0")
        else MathBudget.checkMatrixDim (MathBudget.default, "VecSpace.abstractSpace", d, d)
      val id = idMat ctx d
    in
      {ctx = ctx, deg = d, dim = d, rref = id,
       pivots = Vector.tabulate (d, fn i => i),
       userBasisOpt = NONE, gramOpt = NONE, isAbs = true}
    end

  fun zeroSpace (ctx : 'a RC.field_ctx, n : int) : 'a t =
    if n < 0 then E.raiseError (E.Domain, "VecSpace.zeroSpace", "degree must be >= 0")
    else
      {ctx = ctx, deg = n, dim = 0, rref = Vector.fromList [],
       pivots = Vector.fromList [], userBasisOpt = NONE, gramOpt = NONE, isAbs = false}

  fun fromGenerators (ctx : 'a RC.field_ctx, n : int, gens : 'a vector list) : 'a t =
    mkFromRows (ctx, n, gens, NONE, false)

  fun withBasis (ctx : 'a RC.field_ctx, n : int, basisRows : 'a vector list) : 'a t =
    let
      val sp = mkFromRows (ctx, n, basisRows, NONE, false)
      val k = List.length basisRows
    in
      if #dim sp <> k then
        E.raiseError (E.Singular, "VecSpace.withBasis", "basis vectors are linearly dependent")
      else if k = 0 then sp
      else
        let
          val bVec = Vector.fromList basisRows
          val pivs = #pivots sp
          (* B = C * RREF where C_{i,j} = B[i, pivs[j]], so c_user = c_rref * C^-1 *)
          val cMat = Vector.tabulate (k, fn i =>
            let val bi = Vector.sub (bVec, i) in
              Vector.tabulate (k, fn j => Vector.sub (bi, Vector.sub (pivs, j)))
            end)
          val cInv =
            case MatCtx.invOpt ctx cMat of
              SOME invM => invM
            | NONE => E.raiseError (E.Singular, "VecSpace.withBasis", "basis change matrix singular")
        in
          {ctx = ctx, deg = n, dim = k, rref = #rref sp, pivots = pivs,
           userBasisOpt = SOME (bVec, cInv), gramOpt = NONE, isAbs = false}
        end
    end

  fun innerProductSpace (ctx : 'a RC.field_ctx, gram : 'a MatCtx.mat) : 'a t =
    let
      val n = Vector.length gram
      val () = validateSquareGram ("VecSpace.innerProductSpace", n, gram)
      val () = MathBudget.checkMatrixDim (MathBudget.default, "VecSpace.innerProductSpace", n, n)
      val id = idMat ctx n
    in
      {ctx = ctx, deg = n, dim = n, rref = id,
       pivots = Vector.tabulate (n, fn i => i),
       userBasisOpt = NONE, gramOpt = SOME gram, isAbs = false}
    end

  fun withInnerProduct (v : 'a t, gram : 'a MatCtx.mat) : 'a t =
    let
      val () = validateSquareGram ("VecSpace.withInnerProduct", #deg v, gram)
    in
      {ctx = #ctx v, deg = #deg v, dim = #dim v, rref = #rref v, pivots = #pivots v,
       userBasisOpt = #userBasisOpt v, gramOpt = SOME gram, isAbs = #isAbs v}
    end

  (* ---- Inspection and element operations ---- *)

  fun field (v : 'a t) : 'a RC.field_ctx = #ctx v
  fun dimension (v : 'a t) : int = #dim v
  fun degree (v : 'a t) : int = #deg v
  fun isAbstract (v : 'a t) : bool = #isAbs v

  fun basis (v : 'a t) : 'a vector vector =
    case #userBasisOpt v of
      NONE => #rref v
    | SOME (ub, _) => ub

  fun basisMatrix (v : 'a t) : 'a MatCtx.mat = basis v
  fun echelonBasis (v : 'a t) : 'a vector vector = #rref v
  fun pivots (v : 'a t) : int vector = #pivots v
  fun zero (v : 'a t) : 'a vector = zeroVec (#ctx v) (#deg v)

  fun equal (u : 'a t, w : 'a t) : bool =
    let
      val () = checkSameField ("VecSpace.equal", #ctx u, #ctx w)
      val ctx = #ctx u
    in
      #deg u = #deg w andalso #dim u = #dim w andalso
      let
        val d = #dim u
        fun check i =
          if i >= d then true
          else if vecEqual ctx (Vector.sub (#rref u, i), Vector.sub (#rref w, i)) then check (i + 1)
          else false
      in
        check 0
      end
    end

  fun member (v : 'a t, x : 'a vector) : bool =
    Option.isSome (rrefCoordsOpt (v, x))

  fun isSubspace (u : 'a t, v : 'a t) : bool =
    let
      val () = checkSameField ("VecSpace.isSubspace", #ctx u, #ctx v)
    in
      if #deg u <> #deg v then false
      else
        let
          val d = #dim u
          fun check i =
            if i >= d then true
            else if member (v, Vector.sub (#rref u, i)) then check (i + 1)
            else false
        in
          check 0
        end
    end

  fun coordinatesOpt (v : 'a t, x : 'a vector) : 'a vector option =
    case rrefCoordsOpt (v, x) of
      NONE => NONE
    | SOME cRref =>
        (case #userBasisOpt v of
           NONE => SOME cRref
         | SOME (_, cInv) => SOME (vecMatMul (#ctx v) (cRref, cInv, #dim v)))

  fun coordinates (v : 'a t, x : 'a vector) : 'a vector =
    case coordinatesOpt (v, x) of
      SOME c => c
    | NONE => E.raiseError (E.Domain, "VecSpace.coordinates", "vector does not belong to vector space")

  fun fromCoordinates (v : 'a t, c : 'a vector) : 'a vector =
    if Vector.length c <> #dim v then
      E.raiseError (E.DimensionMismatch, "VecSpace.fromCoordinates", "coordinate length differs from dimension")
    else
      linComb (#ctx v) (#deg v, c, basis v)

  (* ---- Subspace lattice, quotients, direct sums, duals, Hom ---- *)

  fun subspace (v : 'a t, gens : 'a vector list) : 'a t =
    let
      val () = List.app (fn g =>
        if not (member (v, g)) then
          E.raiseError (E.Domain, "VecSpace.subspace", "generator does not belong to parent space")
        else ()) gens
    in
      mkFromRows (#ctx v, #deg v, gens, #gramOpt v, false)
    end

  fun sum (u : 'a t, w : 'a t) : 'a t =
    let
      val () = checkSameField ("VecSpace.sum", #ctx u, #ctx w)
    in
      if #deg u <> #deg w then
        E.raiseError (E.DimensionMismatch, "VecSpace.sum", "vector space degrees differ")
      else
        let
          val rowsU = List.tabulate (#dim u, fn i => Vector.sub (#rref u, i))
          val rowsW = List.tabulate (#dim w, fn i => Vector.sub (#rref w, i))
          val gOpt = case #gramOpt u of SOME g => SOME g | NONE => #gramOpt w
        in
          mkFromRows (#ctx u, #deg u, rowsU @ rowsW, gOpt, false)
        end
    end

  fun meet (u : 'a t, w : 'a t) : 'a t =
    let
      val () = checkSameField ("VecSpace.meet", #ctx u, #ctx w)
    in
      if #deg u <> #deg w then
        E.raiseError (E.DimensionMismatch, "VecSpace.meet", "vector space degrees differ")
      else
        let
          val gOpt = case #gramOpt u of SOME g => SOME g | NONE => #gramOpt w
        in
          if #dim u = 0 orelse #dim w = 0 then
            mkFromRows (#ctx u, #deg u, [], gOpt, false)
          else
            let
              val interMat = MatCtx.intersect (#ctx u) (#rref u, #rref w)
              val rows = List.tabulate (Vector.length interMat, fn i => Vector.sub (interMat, i))
            in
              mkFromRows (#ctx u, #deg u, rows, gOpt, false)
            end
        end
    end

  (* Returns (complementBasisIndicesInV, inverseOfStackedChangeMatrix) where
     V = U (+) C and C is spanned by rows of V's RREF at complementBasisIndicesInV. *)
  fun splitSubspace (oper : string, v : 'a t, u : 'a t) : int vector * 'a MatCtx.mat =
    let
      val () = checkSameField (oper, #ctx v, #ctx u)
      val () =
        if not (isSubspace (u, v)) then
          E.raiseError (E.Domain, oper, "second argument is not a subspace of first")
        else ()
      val ctx = #ctx v
      val r = #ring ctx
      val dv = #dim v
      val du = #dim u
    in
      if du = 0 then
        (Vector.tabulate (dv, fn i => i), idMat ctx dv)
      else
        let
          (* Express U's RREF basis in V's RREF coordinates: du x dv matrix mU *)
          val mU = Vector.tabulate (du, fn i =>
            case rrefCoordsOpt (v, Vector.sub (#rref u, i)) of
              SOME c => c
            | NONE => E.raiseError (E.Domain, oper, "internal subspace coordinate failure"))
          val {pivots = uPivs, ...} = MatCtx.echelonForm ctx mU
          val inPiv = Array.array (dv, false)
          val () = Vector.app (fn p => Array.update (inPiv, p, true)) uPivs
          fun collectFree (j, acc) =
            if j >= dv then Vector.fromList (List.rev acc)
            else if Array.sub (inPiv, j) then collectFree (j + 1, acc)
            else collectFree (j + 1, j :: acc)
          val freeIdx = collectFree (0, [])
          val qDim = Vector.length freeIdx
          (* Build invertible dv x dv matrix T = [mU; E_freeIdx] *)
          val tMat = Vector.tabulate (dv, fn i =>
            if i < du then Vector.sub (mU, i)
            else
              let val fj = Vector.sub (freeIdx, i - du) in
                Vector.tabulate (dv, fn j => if j = fj then #one r else #zero r)
              end)
          val tInv =
            case MatCtx.invOpt ctx tMat of
              SOME invM => invM
            | NONE => E.raiseError (E.Singular, oper, "internal complement matrix singular")
          val () = if qDim + du <> dv then E.raiseError (E.Domain, oper, "internal dimension error") else ()
        in
          (freeIdx, tInv)
        end
    end

  fun complement (v : 'a t, u : 'a t) : 'a t =
    let
      val (freeIdx, _) = splitSubspace ("VecSpace.complement", v, u)
      val gens = List.tabulate (Vector.length freeIdx, fn i =>
        Vector.sub (#rref v, Vector.sub (freeIdx, i)))
    in
      mkFromRows (#ctx v, #deg v, gens, #gramOpt v, false)
    end

  fun quotient (v : 'a t, u : 'a t)
      : {quot : 'a t, projection : ('a vector, 'a vector) MathMap.hom, lift : 'a vector -> 'a vector} =
    let
      val (freeIdx, tInv) = splitSubspace ("VecSpace.quotient", v, u)
      val ctx = #ctx v
      val dv = #dim v
      val du = #dim u
      val qDim = dv - du
      val quotSp = abstractSpace (ctx, qDim)
      val liftRows = Vector.tabulate (qDim, fn i => Vector.sub (#rref v, Vector.sub (freeIdx, i)))
      fun projVec (x : 'a vector) : 'a vector option =
        case rrefCoordsOpt (v, x) of
          NONE => NONE
        | SOME c =>
            if qDim = 0 then SOME (Vector.fromList [])
            else
              let val ab = vecMatMul ctx (c, tInv, dv) in
                SOME (Vector.tabulate (qDim, fn j => Vector.sub (ab, du + j)))
              end
      fun liftFn (y : 'a vector) : 'a vector =
        if Vector.length y <> qDim then
          E.raiseError (E.DimensionMismatch, "VecSpace.quotient.lift", "quotient vector length mismatch")
        else
          linComb ctx (#deg v, y, liftRows)
      val projMap = MathMap.partialMap {
        domainName = "VecSpace(" ^ Int.toString dv ^ ")",
        codomainName = "VecSpace(" ^ Int.toString qDim ^ ")",
        applyOpt = projVec,
        preimageOpt = SOME (fn y => if Vector.length y = qDim then SOME (liftFn y) else NONE)
      }
      val uBasisList = List.tabulate (du, fn i => Vector.sub (basis u, i))
      val qBasisList = List.tabulate (qDim, fn i => Vector.sub (basis quotSp, i))
      val projHom = MathMap.makeHom {
        kind = MathMap.ModuleHom,
        map = projMap,
        isInjectiveOpt = SOME (du = 0),
        isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME uBasisList,
        imageGensOpt = SOME qBasisList
      }
    in
      {quot = quotSp, projection = projHom, lift = liftFn}
    end

  fun directSumList (ctx : 'a RC.field_ctx) (vs : 'a t list)
      : {space : 'a t,
         embeddings : ('a vector, 'a vector) MathMap.hom list,
         projections : ('a vector, 'a vector) MathMap.hom list} =
    let
      val () = List.app (fn v => checkSameField ("VecSpace.directSumList", ctx, #ctx v)) vs
      val degs = List.map #deg vs
      val totalDeg = List.foldl op+ 0 degs
      val r = #ring ctx
      val hasGram = List.exists (fn v => Option.isSome (#gramOpt v)) vs
      val totalGramOpt =
        if not hasGram then NONE
        else
          SOME (MatCtx.directSum r
            (List.map (fn v => case #gramOpt v of SOME g => g | NONE => idMat ctx (#deg v)) vs))
      fun buildGens ([], _, acc) = acc
        | buildGens ((v : 'a t) :: rest, off, acc) =
            let
              val dv = #dim v
              val nv = #deg v
              val bRows = List.tabulate (dv, fn i =>
                let val row = Vector.sub (#rref v, i) in
                  Vector.tabulate (totalDeg, fn j =>
                    if j >= off andalso j < off + nv then Vector.sub (row, j - off)
                    else #zero r)
                end)
            in
              buildGens (rest, off + nv, acc @ bRows)
            end
      val sumSp = mkFromRows (ctx, totalDeg, buildGens (vs, 0, []), totalGramOpt, false)
      fun buildMaps ([], _, embRev, projRev) = (List.rev embRev, List.rev projRev)
        | buildMaps (v :: rest, off, embRev, projRev) =
            let
              val nv = #deg v
              val dv = #dim v
              fun embedVec x =
                Vector.tabulate (totalDeg, fn j =>
                  if j >= off andalso j < off + nv then Vector.sub (x, j - off)
                  else #zero r)
              fun extractVec y =
                Vector.tabulate (nv, fn j => Vector.sub (y, off + j))
              val embMap = MathMap.partialMap {
                domainName = "VecSpace(" ^ Int.toString dv ^ ")",
                codomainName = "VecSpace(" ^ Int.toString (#dim sumSp) ^ ")",
                applyOpt = fn x => if member (v, x) then SOME (embedVec x) else NONE,
                preimageOpt = SOME (fn y =>
                  if member (sumSp, y) then
                    let
                      val x = extractVec y
                      val isInImg = vecEqual ctx (embedVec x, y)
                    in
                      if isInImg andalso member (v, x) then SOME x else NONE
                    end
                  else NONE)
              }
              val embHom = MathMap.makeHom {
                kind = MathMap.ModuleHom,
                map = embMap,
                isInjectiveOpt = SOME true,
                isSurjectiveOpt = SOME (dv = #dim sumSp),
                kernelGensOpt = SOME [],
                imageGensOpt = SOME (List.tabulate (dv, fn i => embedVec (Vector.sub (basis v, i))))
              }
              val projMap = MathMap.partialMap {
                domainName = "VecSpace(" ^ Int.toString (#dim sumSp) ^ ")",
                codomainName = "VecSpace(" ^ Int.toString dv ^ ")",
                applyOpt = fn y => if member (sumSp, y) then SOME (extractVec y) else NONE,
                preimageOpt = SOME (fn x => if member (v, x) then SOME (embedVec x) else NONE)
              }
              val projHom = MathMap.makeHom {
                kind = MathMap.ModuleHom,
                map = projMap,
                isInjectiveOpt = SOME (dv = #dim sumSp),
                isSurjectiveOpt = SOME true,
                kernelGensOpt = NONE,
                imageGensOpt = SOME (List.tabulate (dv, fn i => Vector.sub (basis v, i)))
              }
            in
              buildMaps (rest, off + nv, embHom :: embRev, projHom :: projRev)
            end
      val (embs, projs) = buildMaps (vs, 0, [], [])
    in
      {space = sumSp, embeddings = embs, projections = projs}
    end

  fun directSum (u : 'a t, w : 'a t)
      : {space : 'a t,
         inj1 : ('a vector, 'a vector) MathMap.hom,
         inj2 : ('a vector, 'a vector) MathMap.hom,
         proj1 : ('a vector, 'a vector) MathMap.hom,
         proj2 : ('a vector, 'a vector) MathMap.hom} =
    let
      val () = checkSameField ("VecSpace.directSum", #ctx u, #ctx w)
      val {space, embeddings, projections} = directSumList (#ctx u) [u, w]
    in
      case (embeddings, projections) of
        ([i1, i2], [p1, p2]) => {space = space, inj1 = i1, inj2 = i2, proj1 = p1, proj2 = p2}
      | _ => E.raiseError (E.Domain, "VecSpace.directSum", "internal directSum arity mismatch")
    end

  fun dual (v : 'a t)
      : {dual : 'a t, eval : 'a vector * 'a vector -> 'a, annihilator : 'a t -> 'a t} =
    let
      val ctx = #ctx v
      val d = #dim v
      val dualSp = abstractSpace (ctx, d)
      fun evalFn (covec : 'a vector, x : 'a vector) : 'a =
        if Vector.length covec <> d then
          E.raiseError (E.DimensionMismatch, "VecSpace.dual.eval", "covector length differs from dimension")
        else
          let val c = coordinates (v, x) in
            dotStd ctx (covec, c)
          end
      fun annihilatorFn (u : 'a t) : 'a t =
        let
          val () = checkSameField ("VecSpace.dual.annihilator", ctx, #ctx u)
          val () =
            if not (isSubspace (u, v)) then
              E.raiseError (E.Domain, "VecSpace.dual.annihilator", "argument is not a subspace")
            else ()
          val du = #dim u
        in
          if d = 0 then zeroSpace (ctx, 0)
          else if du = 0 then dualSp
          else
            (* f in V* annihilates U iff for each basis vector u_i of U with coords c_i in V, f . c_i = 0,
               i.e., f * M_U^T = 0 where rows of M_U are coords_V(u_i). *)
            let
              val mU = Vector.tabulate (du, fn i => coordinates (v, Vector.sub (basis u, i)))
              val kerMat = MatCtx.ker ctx (MatCtx.transpose mU)
              val rows = List.tabulate (Vector.length kerMat, fn i => Vector.sub (kerMat, i))
            in
              mkFromRows (ctx, d, rows, NONE, true)
            end
        end
    in
      {dual = dualSp, eval = evalFn, annihilator = annihilatorFn}
    end

  fun homSpace (u : 'a t, w : 'a t) : 'a hom_space =
    let
      val () = checkSameField ("VecSpace.homSpace", #ctx u, #ctx w)
      val ctx = #ctx u
      val du = #dim u
      val dw = #dim w
      val hDim = du * dw
      val sp = abstractSpace (ctx, hDim)
      fun toMatrix (vec : 'a vector) : 'a MatCtx.mat =
        if Vector.length vec <> hDim then
          E.raiseError (E.DimensionMismatch, "VecSpace.homSpace.toMatrix", "vector length mismatch")
        else if du = 0 then Vector.fromList []
        else
          Vector.tabulate (du, fn i =>
            Vector.tabulate (dw, fn j => Vector.sub (vec, i * dw + j)))
      fun fromMatrix (mat : 'a MatCtx.mat) : 'a vector =
        if du = 0 then
          if Vector.length mat = 0 then Vector.fromList []
          else E.raiseError (E.DimensionMismatch, "VecSpace.homSpace.fromMatrix", "expected 0-row matrix")
        else if Vector.length mat <> du then
          E.raiseError (E.DimensionMismatch, "VecSpace.homSpace.fromMatrix", "row count mismatch")
        else
          let
            val () = Vector.app (fn row =>
              if Vector.length row <> dw then
                E.raiseError (E.DimensionMismatch, "VecSpace.homSpace.fromMatrix", "column count mismatch")
              else ()) mat
          in
            Vector.tabulate (hDim, fn idx =>
              Vector.sub (Vector.sub (mat, idx div dw), idx mod dw))
          end
      fun toHom (vec : 'a vector) : ('a vector, 'a vector) MathMap.hom =
        let
          val m = toMatrix vec
          fun applyVec (x : 'a vector) : 'a vector option =
            case coordinatesOpt (u, x) of
              NONE => NONE
            | SOME cx =>
                if dw = 0 then SOME (zero w)
                else
                  let val cy = vecMatMul ctx (cx, m, dw) in
                    SOME (fromCoordinates (w, cy))
                  end
          fun preimgVec (y : 'a vector) : 'a vector option =
            case coordinatesOpt (w, y) of
              NONE => NONE
            | SOME cy =>
                if du = 0 then
                  if Vector.all (#isZero (#ring ctx)) cy then SOME (zero u) else NONE
                else if dw = 0 then
                  SOME (zero u)
                else
                  (case MatCtx.inverseImage ctx (m, Vector.fromList [cy]) of
                     NONE => NONE
                   | SOME solMat => SOME (fromCoordinates (u, Vector.sub (solMat, 0))))
          val rk = if du = 0 orelse dw = 0 then 0 else MatCtx.rank ctx m
          val map = MathMap.partialMap {
            domainName = "VecSpace(" ^ Int.toString du ^ ")",
            codomainName = "VecSpace(" ^ Int.toString dw ^ ")",
            applyOpt = applyVec,
            preimageOpt = SOME preimgVec
          }
          val kerGens =
            if du = 0 then []
            else if dw = 0 then List.tabulate (du, fn i => Vector.sub (basis u, i))
            else
              let val km = MatCtx.ker ctx m in
                List.tabulate (Vector.length km, fn i => fromCoordinates (u, Vector.sub (km, i)))
              end
          val imgGens =
            if du = 0 orelse dw = 0 then []
            else
              let val im = MatCtx.image ctx m in
                List.tabulate (Vector.length im, fn i => fromCoordinates (w, Vector.sub (im, i)))
              end
        in
          MathMap.makeHom {
            kind = MathMap.ModuleHom,
            map = map,
            isInjectiveOpt = SOME (rk = du),
            isSurjectiveOpt = SOME (rk = dw),
            kernelGensOpt = SOME kerGens,
            imageGensOpt = SOME imgGens
          }
        end
      fun fromHom (f : 'a vector -> 'a vector) : 'a vector =
        if du = 0 then Vector.fromList []
        else
          let
            val bU = basis u
            val rows = Vector.tabulate (du, fn i => coordinates (w, f (Vector.sub (bU, i))))
          in
            fromMatrix rows
          end
    in
      {domain = u, codomain = w, space = sp,
       toMatrix = toMatrix, fromMatrix = fromMatrix,
       toHom = toHom, fromHom = fromHom}
    end

  (* ---- Inner-product space operations ---- *)

  fun innerProduct (v : 'a t, x : 'a vector, y : 'a vector) : 'a =
    if Vector.length x <> #deg v orelse Vector.length y <> #deg v then
      E.raiseError (E.DimensionMismatch, "VecSpace.innerProduct", "vector length differs from degree")
    else
      evalBilin (#ctx v) (#gramOpt v) (x, y)

  fun ambientForm (v : 'a t) : 'a MatCtx.mat =
    case #gramOpt v of
      SOME g => g
    | NONE => idMat (#ctx v) (#deg v)

  fun gramMatrix (v : 'a t) : 'a MatCtx.mat =
    let
      val d = #dim v
      val b = basis v
    in
      Vector.tabulate (d, fn i =>
        let val bi = Vector.sub (b, i) in
          Vector.tabulate (d, fn j => evalBilin (#ctx v) (#gramOpt v) (bi, Vector.sub (b, j)))
        end)
    end

  fun orthogonalComplement (v : 'a t, u : 'a t) : 'a t =
    let
      val () = checkSameField ("VecSpace.orthogonalComplement", #ctx v, #ctx u)
    in
      if #deg v <> #deg u then
        E.raiseError (E.DimensionMismatch, "VecSpace.orthogonalComplement", "degrees differ")
      else if #dim v = 0 then
        mkFromRows (#ctx v, #deg v, [], #gramOpt v, false)
      else if #dim u = 0 then
        v
      else
        let
          val ctx = #ctx v
          val dv = #dim v
          val du = #dim u
          val bv = #rref v
          val bu = #rref u
          (* Pairings P_{i,j} = <bv_i, bu_j>: x = c * bv is orthogonal to U iff c * P = 0 *)
          val pairMat = Vector.tabulate (dv, fn i =>
            let val vi = Vector.sub (bv, i) in
              Vector.tabulate (du, fn j => evalBilin ctx (#gramOpt v) (vi, Vector.sub (bu, j)))
            end)
          val kMat = MatCtx.ker ctx pairMat
          val gens = List.tabulate (Vector.length kMat, fn i =>
            linComb ctx (#deg v, Vector.sub (kMat, i), bv))
        in
          mkFromRows (ctx, #deg v, gens, #gramOpt v, false)
        end
    end

  fun isSymmetricMat (ctx : 'a RC.field_ctx) (m : 'a MatCtx.mat) : bool =
    let
      val n = Vector.length m
      val eq = #equal (#ring ctx)
      fun checkI i =
        if i >= n then true
        else
          let
            fun checkJ j =
              if j >= n then true
              else if eq (Vector.sub (Vector.sub (m, i), j), Vector.sub (Vector.sub (m, j), i)) then
                checkJ (j + 1)
              else false
          in
            checkJ (i + 1) andalso checkI (i + 1)
          end
    in
      checkI 0
    end

  fun orthogonalBasis (v : 'a t) : 'a vector vector option =
    let
      val ctx = #ctx v
      val r = #ring ctx
      val d = #dim v
      val g0 = gramMatrix v
    in
      if d = 0 then SOME (Vector.fromList [])
      else if not (isSymmetricMat ctx g0) then NONE
      else
        let
          val isChar2 = (#characteristic r = IntInf.fromInt 2)
          val vecs = Array.tabulate (d, fn i => Vector.sub (basis v, i))
          fun ip (x, y) = evalBilin ctx (#gramOpt v) (x, y)
          fun swap (i, j) =
            if i = j then ()
            else
              let val tmp = Array.sub (vecs, i)
              in Array.update (vecs, i, Array.sub (vecs, j)); Array.update (vecs, j, tmp) end
          fun findNonZeroDiag start =
            let
              fun go i =
                if i >= d then ~1
                else if not (#isZero r (ip (Array.sub (vecs, i), Array.sub (vecs, i)))) then i
                else go (i + 1)
            in
              go start
            end
          fun findNonZeroOff start =
            let
              fun goI i =
                if i >= d then NONE
                else
                  let
                    fun goJ j =
                      if j >= d then NONE
                      else if not (#isZero r (ip (Array.sub (vecs, i), Array.sub (vecs, j)))) then SOME (i, j)
                      else goJ (j + 1)
                  in
                    case goJ (i + 1) of
                      NONE => goI (i + 1)
                    | somePair => somePair
                  end
            in
              goI start
            end
          (* In char 2, if a symmetric form is non-alternating we can always avoid landing on a
             strictly alternating remaining block by mixing a nonzero-norm vector with an
             off-diagonal pair before pivoting (Albert 1938). *)
          fun elimFrom k =
            let
              val uk = Array.sub (vecs, k)
              val normK = ip (uk, uk)
              val invNorm = #inv ctx normK
              fun loop i =
                if i >= d then ()
                else
                  let
                    val vi = Array.sub (vecs, i)
                    val c = ip (vi, uk)
                  in
                    if #isZero r c then loop (i + 1)
                    else
                      let val f = #mul r (c, invNorm) in
                        Array.update (vecs, i, vecSub ctx (vi, vecScale ctx (f, uk)));
                        loop (i + 1)
                      end
                  end
            in
              loop (k + 1)
            end
          fun step k =
            if k >= d then true
            else
              let val nzD = findNonZeroDiag k in
                if nzD >= 0 then
                  (swap (k, nzD);
                   elimFrom k;
                   step (k + 1))
                else
                  case findNonZeroOff k of
                    NONE => true (* Remaining block is zero -> already mutually orthogonal! *)
                  | SOME (i, j) =>
                      if not isChar2 then
                        (* <v_i + v_j, v_i + v_j> = 2 * <v_i, v_j> <> 0 *)
                        (Array.update (vecs, i, vecAdd ctx (Array.sub (vecs, i), Array.sub (vecs, j)));
                         swap (k, i);
                         elimFrom k;
                         step (k + 1))
                      else
                        (* Characteristic 2: remaining block is strictly alternating and nonzero.
                           If k = 0, the whole form is alternating and nonzero -> no orthogonal basis!
                           If k > 0, pick previous vector u = vecs[k - 1] with <u, u> = a <> 0,
                           and transform (u, x, y) -> orthogonal triple! *)
                        if k = 0 then false
                        else
                          let
                            val u = Array.sub (vecs, k - 1)
                            val x = Array.sub (vecs, i)
                            val y = Array.sub (vecs, j)
                            val a = ip (u, u)
                            val b = ip (x, y) (* <> 0 *)
                            (* Replace u1 = u + x (<u1, u1> = a, <u1, y> = b, <u1, x> = 0),
                               then project y against u1: y1 = y + (b/a) * u1 has <y1, y1> = b^2/a <> 0! *)
                            val u1 = vecAdd ctx (u, x)
                          in
                            Array.update (vecs, k - 1, u1);
                            (* Re-orthogonalize k..d-1 against u1 (which is still orthogonal to 0..k-2!) *)
                            elimFrom (k - 1);
                            step k
                          end
              end
        in
          if step 0 then SOME (Array.vector vecs) else NONE
        end
    end
end
