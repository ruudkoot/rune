(* Bounded graded chain complexes over `Z` (`IntMat` / `SparseExactCore`) and
   over arbitrary exact fields `'a RingCtx.field_ctx` (`MatCtx`), following
   Rune's row-vector action convention (`d_{k+1} * d_k = 0`) and Magma V2.30
   Chapter `H62`.

   Implements: CHAIN_COMPLEX *)
structure ChainComplex :> CHAIN_COMPLEX =
struct
  structure E = MathError
  structure RC = RingCtx

  type z_complex = {
    low : int,
    high : int,                   (* high < low for empty complex *)
    ranks : int vector,           (* length = max(0, high - low + 1) *)
    diffs : IntMat.t vector       (* diffs[i] = d_{low + 1 + i} : C_{low+1+i} -> C_{low+i} *)
  }

  type 'a field_complex = {
    ctx : 'a RC.field_ctx,
    low : int,
    high : int,
    ranks : int vector,
    diffs : 'a MatCtx.mat vector
  }

  type z_chain_map = {
    src : z_complex,
    dst : z_complex,
    low : int,
    high : int,
    maps : IntMat.t vector        (* maps[i] = f_{low + i} : src_{low+i} -> dst_{low+i} *)
  }

  type 'a field_chain_map = {
    src : 'a field_complex,
    dst : 'a field_complex,
    low : int,
    high : int,
    maps : 'a MatCtx.mat vector
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Internal helpers for Z ---- *)

  fun isZeroIntMat (m : IntMat.t) : bool =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
      fun checkI i =
        if i >= r then true
        else
          let
            fun checkJ j =
              if j >= c then true
              else if IntMat.sub (m, i, j) = zeroI then checkJ (j + 1)
              else false
          in
            checkJ 0 andalso checkI (i + 1)
          end
    in
      checkI 0
    end

  fun intMatEqual (a : IntMat.t, b : IntMat.t) : bool =
    IntMat.rows a = IntMat.rows b andalso IntMat.cols a = IntMat.cols b andalso
    isZeroIntMat (IntMat.subMat (a, b))

  fun intHnfNonZero (m : IntMat.t) : IntMat.t * int vector =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
    in
      if r = 0 orelse c = 0 then (IntMat.zero (0, c), Vector.fromList [])
      else
        let
          val h = IntMat.hnf m
          fun firstNz (i, j) =
            if j >= c then ~1
            else if IntMat.sub (h, i, j) <> zeroI then j
            else firstNz (i, j + 1)
          fun collect (i, rowsAcc, pivsAcc) =
            if i >= r then
              let val rs = List.rev rowsAcc in
                (if List.null rs then IntMat.zero (0, c) else IntMat.fromRows (Vector.fromList rs),
                 Vector.fromList (List.rev pivsAcc))
              end
            else
              let val p = firstNz (i, 0) in
                if p < 0 then collect (i + 1, rowsAcc, pivsAcc)
                else
                  let val row = Vector.tabulate (c, fn j => IntMat.sub (h, i, j)) in
                    collect (i + 1, row :: rowsAcc, p :: pivsAcc)
                  end
              end
        in
          collect (0, [], [])
        end
    end

  (* Express vector v in row-HNF integer lattice basis h (with pivot cols pivs) *)
  fun intHnfCoords (h : IntMat.t, pivs : int vector, v : IntInf.int vector) : IntInf.int vector =
    let
      val r = IntMat.rows h
      val c = IntMat.cols h
      val work = Array.tabulate (c, fn j => Vector.sub (v, j))
      val coeffs = Array.array (r, zeroI)
      fun step i =
        if i >= r then ()
        else
          let
            val p = Vector.sub (pivs, i)
            val pivVal = IntMat.sub (h, i, p)
            val wVal = Array.sub (work, p)
            val (q, rem) = IntInf.quotRem (wVal, pivVal)
            val () =
              if rem <> zeroI then
                E.raiseError (E.Domain, "ChainComplex.intHnfCoords", "cycle not in cycle lattice")
              else ()
            val () = Array.update (coeffs, i, q)
            fun subCols j =
              if j >= c then ()
              else
                (Array.update (work, j, IntInf.- (Array.sub (work, j), IntInf.* (q, IntMat.sub (h, i, j))));
                 subCols (j + 1))
          in
            if q <> zeroI then subCols p else ();
            step (i + 1)
          end
      val () = step 0
      fun checkZero j =
        if j >= c then ()
        else if Array.sub (work, j) <> zeroI then
          E.raiseError (E.Domain, "ChainComplex.intHnfCoords", "residual nonzero in cycle lattice reduction")
        else checkZero (j + 1)
      val () = checkZero 0
    in
      Array.vector coeffs
    end

  fun intVecMatMul (v : IntInf.int vector, m : IntMat.t) : IntInf.int vector =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
    in
      Vector.tabulate (c, fn j =>
        let
          fun dot (i, acc) =
            if i >= r then acc
            else dot (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (v, i), IntMat.sub (m, i, j))))
        in
          dot (0, zeroI)
        end)
    end

  (* ---- Construction and boundary verification over Z ---- *)

  fun checkSpecZ ({low : int, ranks : int list, diffs : IntMat.t list}) : string option =
    let
      val rVec = Vector.fromList ranks
      val dVec = Vector.fromList diffs
      val n = Vector.length rVec
      val m = Vector.length dVec
    in
      if List.exists (fn rk => rk < 0) ranks then
        SOME "chain group ranks must be >= 0"
      else if (n = 0 andalso m <> 0) orelse (n > 0 andalso m <> n - 1) then
        SOME "number of differentials must equal max(0, length ranks - 1)"
      else
        let
          fun checkDims i =
            if i >= m then NONE
            else
              let
                val dk = Vector.sub (dVec, i) (* d_{low+1+i} : C_{low+1+i} -> C_{low+i} *)
                val rSrc = Vector.sub (rVec, i + 1)
                val rDst = Vector.sub (rVec, i)
              in
                if IntMat.rows dk <> rSrc orelse IntMat.cols dk <> rDst then
                  SOME ("differential at degree " ^ Int.toString (low + 1 + i) ^ " has wrong dimensions")
                else checkDims (i + 1)
              end
          fun checkComp i =
            if i >= m - 1 then NONE
            else
              let
                val dLow = Vector.sub (dVec, i)      (* d_{low+1+i} *)
                val dHigh = Vector.sub (dVec, i + 1) (* d_{low+2+i} *)
              in
                if IntMat.rows dHigh = 0 orelse IntMat.cols dHigh = 0 orelse IntMat.cols dLow = 0 then
                  checkComp (i + 1)
                else if not (isZeroIntMat (IntMat.mul (dHigh, dLow))) then
                  SOME ("boundary condition d_{k+1} * d_k = 0 failed at degree " ^ Int.toString (low + 1 + i))
                else checkComp (i + 1)
              end
        in
          case checkDims 0 of
            SOME msg => SOME msg
          | NONE => checkComp 0
        end
    end

  fun verifyBoundaryZ (spec : {low : int, ranks : int list, diffs : IntMat.t list}) : bool =
    not (Option.isSome (checkSpecZ spec))

  fun fromIntMats (spec as {low : int, ranks : int list, diffs : IntMat.t list}) : z_complex =
    case checkSpecZ spec of
      SOME msg => E.raiseError (E.Domain, "ChainComplex.fromIntMats", msg)
    | NONE =>
        let
          val rVec = Vector.fromList ranks
          val n = Vector.length rVec
        in
          if n = 0 then {low = 0, high = ~1, ranks = Vector.fromList [], diffs = Vector.fromList []}
          else {low = low, high = low + n - 1, ranks = rVec, diffs = Vector.fromList diffs}
        end

  fun fromSparseZ ({low : int, ranks : int list, diffs : IntInf.int SparseExactCore.csr list}) : z_complex =
    let
      val rVec = Vector.fromList ranks
      val n = Vector.length rVec
      val m = List.length diffs
      val () =
        if List.exists (fn rk => rk < 0) ranks then
          E.raiseError (E.Domain, "ChainComplex.fromSparseZ", "chain group ranks must be >= 0")
        else if (n = 0 andalso m <> 0) orelse (n > 0 andalso m <> n - 1) then
          E.raiseError (E.DimensionMismatch, "ChainComplex.fromSparseZ", "wrong number of differentials")
        else ()
      val dArr = Vector.fromList diffs
      (* Verify sparse dimensions and sparse d_{k+1} * d_k = 0 via SpGEMM first *)
      fun verifySparse i =
        if i >= m then ()
        else
          let
            val dk = Vector.sub (dArr, i)
            val rSrc = Vector.sub (rVec, i + 1)
            val rDst = Vector.sub (rVec, i)
          in
            if SparseExactCore.rows dk <> rSrc orelse SparseExactCore.cols dk <> rDst then
              E.raiseError (E.DimensionMismatch, "ChainComplex.fromSparseZ", "sparse differential shape mismatch")
            else
              (if i + 1 < m then
                 let
                   val dNext = Vector.sub (dArr, i + 1)
                   val prod = SparseExactCore.mul RC.intRingCtx (dNext, dk)
                 in
                   if SparseExactCore.nnz prod <> 0 then
                     E.raiseError (E.Domain, "ChainComplex.fromSparseZ",
                       "sparse boundary condition d_{k+1} * d_k = 0 failed")
                   else ()
                 end
               else ();
               verifySparse (i + 1))
          end
      val () = verifySparse 0
      val denseDiffs = List.map SparseMatBridge.csrToIntMat diffs
    in
      fromIntMats {low = low, ranks = ranks, diffs = denseDiffs}
    end

  fun degreesZ (c : z_complex) : int * int = (#low c, #high c)

  fun rankZ (c : z_complex, k : int) : int =
    if k < #low c orelse k > #high c then 0
    else Vector.sub (#ranks c, k - #low c)

  fun differentialZ (c : z_complex, k : int) : IntMat.t =
    let
      val rSrc = rankZ (c, k)
      val rDst = rankZ (c, k - 1)
    in
      if k > #low c andalso k <= #high c then
        Vector.sub (#diffs c, k - #low c - 1)
      else IntMat.zero (rSrc, rDst)
    end

  (* Homology presentation at degree k over Z *)
  fun homologyPresZ (c : z_complex, k : int) : {
    group : AbelianGroup.t,
    project : IntInf.int vector -> AbelianGroup.elt,
    lift : AbelianGroup.elt -> IntInf.int vector,
    zBasis : IntMat.t,
    zPivs : int vector
  } =
    let
      val rk = rankZ (c, k)
      val rkm1 = rankZ (c, k - 1)
      val rkp1 = rankZ (c, k + 1)
    in
      if rk = 0 then
        let
          val {group, project, lift} = AbelianGroup.fromRelations (0, Vector.fromList [])
        in
          {group = group, project = project, lift = lift,
           zBasis = IntMat.zero (0, 0), zPivs = Vector.fromList []}
        end
      else
        let
          val dk = differentialZ (c, k)
          val dkp1 = differentialZ (c, k + 1)
          val (zBasis, zPivs) =
            if rkm1 = 0 then (IntMat.identity rk, Vector.tabulate (rk, fn i => i))
            else intHnfNonZero (IntMat.kerInt dk)
          val zRank = IntMat.rows zBasis
          val relRows =
            if zRank = 0 orelse rkp1 = 0 then Vector.fromList []
            else
              Vector.tabulate (rkp1, fn i =>
                let val bRow = Vector.tabulate (rk, fn j => IntMat.sub (dkp1, i, j)) in
                  intHnfCoords (zBasis, zPivs, bRow)
                end)
          val {group, project, lift} = AbelianGroup.fromRelations (zRank, relRows)
        in
          {group = group, project = project, lift = lift, zBasis = zBasis, zPivs = zPivs}
        end
    end

  fun homologyZ (c : z_complex, k : int) : AbelianGroup.t =
    #group (homologyPresZ (c, k))

  fun bettiNumberZ (c : z_complex, k : int) : int =
    AbelianGroup.freeRank (homologyZ (c, k))

  fun eulerCharacteristicZ (c : z_complex) : int =
    let
      val lo = #low c
      val hi = #high c
      fun go (k, acc) =
        if k > hi then acc
        else
          let
            val rk = rankZ (c, k)
            val signed = if Int.mod (k, 2) = 0 then rk else ~rk
          in
            go (k + 1, acc + signed)
          end
    in
      go (lo, 0)
    end

  fun isExactZ (c : z_complex) : bool =
    let
      val lo = #low c
      val hi = #high c
      fun go k =
        if k > hi then true
        else
          let val hk = homologyZ (c, k) in
            AbelianGroup.freeRank hk = 0 andalso List.null (AbelianGroup.invariants hk)
            andalso go (k + 1)
          end
    in
      go lo
    end

  (* ---- Chain maps, shift, directSum, mappingCone over Z ---- *)

  fun lookupMapZ (maps : (int * IntMat.t) list, k : int) : IntMat.t option =
    case maps of
      [] => NONE
    | (deg, m) :: rest => if deg = k then SOME m else lookupMapZ (rest, k)

  fun buildChainMapZ (src : z_complex, dst : z_complex, maps : (int * IntMat.t) list) : z_chain_map option =
    let
      val (loS, hiS) = degreesZ src
      val (loD, hiD) = degreesZ dst
      val lo =
        if hiS < loS then loD
        else if hiD < loD then loS
        else Int.min (loS, loD)
      val hi =
        if hiS < loS then hiD
        else if hiD < loD then hiS
        else Int.max (hiS, hiD)
      (* Check any user-provided degrees outside [lo, hi] are 0x0 *)
      fun checkExtra [] = true
        | checkExtra ((k, m) :: rest) =
            IntMat.rows m = rankZ (src, k) andalso IntMat.cols m = rankZ (dst, k)
            andalso checkExtra rest
    in
      if not (checkExtra maps) then NONE
      else if hi < lo then
        SOME {src = src, dst = dst, low = 0, high = ~1, maps = Vector.fromList []}
      else
        let
          val len = hi - lo + 1
          val mapVec = Vector.tabulate (len, fn i =>
            let val k = lo + i in
              case lookupMapZ (maps, k) of
                SOME m => m
              | NONE => IntMat.zero (rankZ (src, k), rankZ (dst, k))
            end)
          fun getF k =
            if k < lo orelse k > hi then IntMat.zero (rankZ (src, k), rankZ (dst, k))
            else Vector.sub (mapVec, k - lo)
          (* Check d^src_k * f_{k-1} = f_k * d^dst_k for all k in [lo, hi + 1] *)
          fun checkComm k =
            if k > hi + 1 then true
            else
              let
                val dS = differentialZ (src, k) (* rS(k) x rS(k-1) *)
                val dD = differentialZ (dst, k) (* rD(k) x rD(k-1) *)
                val fk = getF k                 (* rS(k) x rD(k) *)
                val fkm1 = getF (k - 1)         (* rS(k-1) x rD(k-1) *)
                val lhs =
                  if IntMat.rows dS = 0 orelse IntMat.cols fkm1 = 0 then
                    IntMat.zero (IntMat.rows dS, IntMat.cols fkm1)
                  else if IntMat.cols dS = 0 then
                    IntMat.zero (IntMat.rows dS, IntMat.cols fkm1)
                  else IntMat.mul (dS, fkm1)
                val rhs =
                  if IntMat.rows fk = 0 orelse IntMat.cols dD = 0 then
                    IntMat.zero (IntMat.rows fk, IntMat.cols dD)
                  else if IntMat.cols fk = 0 then
                    IntMat.zero (IntMat.rows fk, IntMat.cols dD)
                  else IntMat.mul (fk, dD)
              in
                intMatEqual (lhs, rhs) andalso checkComm (k + 1)
              end
        in
          if checkComm lo then SOME {src = src, dst = dst, low = lo, high = hi, maps = mapVec}
          else NONE
        end
    end

  fun verifyChainMapZ (src : z_complex, dst : z_complex, maps : (int * IntMat.t) list) : bool =
    Option.isSome (buildChainMapZ (src, dst, maps))

  fun chainMapZ (src : z_complex, dst : z_complex, maps : (int * IntMat.t) list) : z_chain_map =
    case buildChainMapZ (src, dst, maps) of
      SOME cm => cm
    | NONE => E.raiseError (E.Domain, "ChainComplex.chainMapZ",
        "chain map dimensions or commutativity d^src_k * f_{k-1} = f_k * d^dst_k failed")

  fun mapAtZ (f : z_chain_map, k : int) : IntMat.t =
    if k < #low f orelse k > #high f then IntMat.zero (rankZ (#src f, k), rankZ (#dst f, k))
    else Vector.sub (#maps f, k - #low f)

  fun inducedHomologyZ (f : z_chain_map, k : int) : (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom =
    let
      val presA = homologyPresZ (#src f, k)
      val presB = homologyPresZ (#dst f, k)
      val hA = #group presA
      val hB = #group presB
      val nGens = AbelianGroup.freeRank hA + List.length (AbelianGroup.invariants hA)
      val fk = mapAtZ (f, k)
      val genImages = List.tabulate (nGens, fn j =>
        let
          val unitCoords = Vector.tabulate (nGens, fn i => if i = j then oneI else zeroI)
          val gElem = AbelianGroup.fromCoords (hA, unitCoords)
          val zCoordA = #lift presA gElem
          val cycleA = intVecMatMul (zCoordA, #zBasis presA)
          val cycleB = intVecMatMul (cycleA, fk)
          val zCoordB =
            if IntMat.rows (#zBasis presB) = 0 then Vector.fromList []
            else intHnfCoords (#zBasis presB, #zPivs presB, cycleB)
        in
          #project presB zCoordB
        end)
    in
      AbelianGroup.homFromImages (hA, hB, genImages)
    end

  fun shiftZ (c : z_complex, s : int) : z_complex =
    if #high c < #low c then c
    else
      let
        val negSign = Int.mod (s, 2) <> 0
        val diffs' =
          if negSign then Vector.map IntMat.neg (#diffs c)
          else #diffs c
      in
        {low = #low c + s, high = #high c + s, ranks = #ranks c, diffs = diffs'}
      end

  fun directSumZ (c1 : z_complex, c2 : z_complex) : z_complex =
    if #high c1 < #low c1 then c2
    else if #high c2 < #low c2 then c1
    else
      let
        val lo = Int.min (#low c1, #low c2)
        val hi = Int.max (#high c1, #high c2)
        val len = hi - lo + 1
        val ranks = List.tabulate (len, fn i => rankZ (c1, lo + i) + rankZ (c2, lo + i))
        val diffs = List.tabulate (len - 1, fn i =>
          let
            val k = lo + 1 + i
            val d1 = differentialZ (c1, k)
            val d2 = differentialZ (c2, k)
            val r1 = IntMat.rows d1
            val c1c = IntMat.cols d1
            val r2 = IntMat.rows d2
            val c2c = IntMat.cols d2
          in
            IntMat.tabulate (r1 + r2, c1c + c2c, fn (r, col) =>
              if r < r1 andalso col < c1c then IntMat.sub (d1, r, col)
              else if r >= r1 andalso col >= c1c then IntMat.sub (d2, r - r1, col - c1c)
              else zeroI)
          end)
      in
        fromIntMats {low = lo, ranks = ranks, diffs = diffs}
      end

  fun mappingConeZ (f : z_chain_map) : z_complex =
    let
      val a = #src f
      val b = #dst f
      val aEmpty = #high a < #low a
      val bEmpty = #high b < #low b
    in
      if aEmpty andalso bEmpty then a
      else
        let
          val lo =
            if aEmpty then #low b
            else if bEmpty then #low a + 1
            else Int.min (#low a + 1, #low b)
          val hi =
            if aEmpty then #high b
            else if bEmpty then #high a + 1
            else Int.max (#high a + 1, #high b)
          val len = hi - lo + 1
          val ranks = List.tabulate (len, fn i =>
            let val k = lo + i in rankZ (a, k - 1) + rankZ (b, k) end)
          val diffs = List.tabulate (len - 1, fn i =>
            let
              val k = lo + 1 + i
              val dA = differentialZ (a, k - 1) (* A_{k-1} -> A_{k-2} *)
              val fPrev = mapAtZ (f, k - 1)     (* A_{k-1} -> B_{k-1} *)
              val dB = differentialZ (b, k)     (* B_k -> B_{k-1} *)
              val rA1 = rankZ (a, k - 1)
              val rB = rankZ (b, k)
              val rA2 = rankZ (a, k - 2)
              val rB1 = rankZ (b, k - 1)
            in
              IntMat.tabulate (rA1 + rB, rA2 + rB1, fn (r, col) =>
                if r < rA1 andalso col < rA2 then IntInf.~ (IntMat.sub (dA, r, col))
                else if r < rA1 andalso col >= rA2 then IntMat.sub (fPrev, r, col - rA2)
                else if r >= rA1 andalso col >= rA2 then IntMat.sub (dB, r - rA1, col - rA2)
                else zeroI)
            end)
        in
          fromIntMats {low = lo, ranks = ranks, diffs = diffs}
        end
    end

  (* ---- Field complexes ---- *)

  fun checkSameField (oper : string, c1 : 'a RC.field_ctx, c2 : 'a RC.field_ctx) : unit =
    let val r1 = #ring c1 val r2 = #ring c2 in
      if #characteristic r1 <> #characteristic r2 orelse #name r1 <> #name r2 then
        E.raiseError (E.RingMismatch, oper, "chain complexes over incompatible fields")
      else ()
    end

  fun zeroFieldMat (ctx : 'a RC.field_ctx) (r : int, c : int) : 'a MatCtx.mat =
    if r = 0 then Vector.fromList []
    else
      let val zRow = Vector.tabulate (c, fn _ => #zero (#ring ctx)) in
        Vector.tabulate (r, fn _ => zRow)
      end

  fun isZeroFieldMat (ctx : 'a RC.field_ctx) (m : 'a MatCtx.mat) : bool =
    Vector.all (Vector.all (#isZero (#ring ctx))) m

  fun fieldMatEqual (ctx : 'a RC.field_ctx) (r : int, c : int, a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    if r = 0 orelse c = 0 then true
    else
      let
        val eq = #equal (#ring ctx)
        fun checkI i =
          if i >= r then true
          else
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
              fun checkJ j =
                if j >= c then true
                else if eq (Vector.sub (ra, j), Vector.sub (rb, j)) then checkJ (j + 1)
                else false
            in
              checkJ 0 andalso checkI (i + 1)
            end
      in
        checkI 0
      end

  fun hasShapeField (r : int, c : int, m : 'a MatCtx.mat) : bool =
    if r = 0 then Vector.length m = 0
    else Vector.length m = r andalso Vector.all (fn row => Vector.length row = c) m

  fun mulFieldChecked (ctx : 'a RC.field_ctx) (r1 : int, c1 : int, c2 : int, a : 'a MatCtx.mat, b : 'a MatCtx.mat) : 'a MatCtx.mat =
    if r1 = 0 then Vector.fromList []
    else if c1 = 0 orelse c2 = 0 then zeroFieldMat ctx (r1, c2)
    else MatCtx.mul (#ring ctx) (a, b)

  fun checkSpecField (ctx : 'a RC.field_ctx)
      ({low : int, ranks : int list, diffs : 'a MatCtx.mat list}) : string option =
    let
      val rVec = Vector.fromList ranks
      val dVec = Vector.fromList diffs
      val n = Vector.length rVec
      val m = Vector.length dVec
    in
      if List.exists (fn rk => rk < 0) ranks then
        SOME "chain space dimensions must be >= 0"
      else if (n = 0 andalso m <> 0) orelse (n > 0 andalso m <> n - 1) then
        SOME "number of differentials must equal max(0, length ranks - 1)"
      else
        let
          fun checkDims i =
            if i >= m then NONE
            else
              let
                val dk = Vector.sub (dVec, i)
                val rSrc = Vector.sub (rVec, i + 1)
                val rDst = Vector.sub (rVec, i)
              in
                if not (hasShapeField (rSrc, rDst, dk)) then
                  SOME ("differential at degree " ^ Int.toString (low + 1 + i) ^ " has wrong shape")
                else checkDims (i + 1)
              end
          fun checkComp i =
            if i >= m - 1 then NONE
            else
              let
                val dLow = Vector.sub (dVec, i)
                val dHigh = Vector.sub (dVec, i + 1)
                val r2 = Vector.sub (rVec, i + 2)
                val r1 = Vector.sub (rVec, i + 1)
                val r0 = Vector.sub (rVec, i)
                val prod = mulFieldChecked ctx (r2, r1, r0, dHigh, dLow)
              in
                if not (isZeroFieldMat ctx prod) then
                  SOME ("boundary condition d_{k+1} * d_k = 0 failed at degree " ^ Int.toString (low + 1 + i))
                else checkComp (i + 1)
              end
        in
          case checkDims 0 of
            SOME msg => SOME msg
          | NONE => checkComp 0
        end
    end

  fun verifyBoundaryField (ctx : 'a RC.field_ctx)
      (spec : {low : int, ranks : int list, diffs : 'a MatCtx.mat list}) : bool =
    not (Option.isSome (checkSpecField ctx spec))

  fun fromFieldMats (ctx : 'a RC.field_ctx)
      (spec as {low : int, ranks : int list, diffs : 'a MatCtx.mat list}) : 'a field_complex =
    case checkSpecField ctx spec of
      SOME msg => E.raiseError (E.Domain, "ChainComplex.fromFieldMats", msg)
    | NONE =>
        let
          val rVec = Vector.fromList ranks
          val n = Vector.length rVec
        in
          if n = 0 then {ctx = ctx, low = 0, high = ~1, ranks = Vector.fromList [], diffs = Vector.fromList []}
          else {ctx = ctx, low = low, high = low + n - 1, ranks = rVec, diffs = Vector.fromList diffs}
        end

  fun fieldOf (c : 'a field_complex) : 'a RC.field_ctx = #ctx c
  fun degreesField (c : 'a field_complex) : int * int = (#low c, #high c)

  fun rankField (c : 'a field_complex, k : int) : int =
    if k < #low c orelse k > #high c then 0
    else Vector.sub (#ranks c, k - #low c)

  fun differentialField (c : 'a field_complex, k : int) : 'a MatCtx.mat =
    if k > #low c andalso k <= #high c then
      Vector.sub (#diffs c, k - #low c - 1)
    else
      zeroFieldMat (#ctx c) (rankField (c, k), rankField (c, k - 1))

  fun homologyField (c : 'a field_complex, k : int) : {
    homology : 'a VecSpace.t,
    cycles : 'a VecSpace.t,
    boundaries : 'a VecSpace.t,
    projection : ('a vector, 'a vector) MathMap.hom,
    lift : 'a vector -> 'a vector
  } =
    let
      val ctx = #ctx c
      val rk = rankField (c, k)
      val rkm1 = rankField (c, k - 1)
      val rkp1 = rankField (c, k + 1)
      val cycles =
        if rk = 0 then VecSpace.zeroSpace (ctx, 0)
        else if rkm1 = 0 then VecSpace.fullSpace (ctx, rk)
        else
          let
            val km = MatCtx.ker ctx (differentialField (c, k))
            val rows = List.tabulate (Vector.length km, fn i => Vector.sub (km, i))
          in
            VecSpace.fromGenerators (ctx, rk, rows)
          end
      val boundaries =
        if rk = 0 orelse rkp1 = 0 then VecSpace.zeroSpace (ctx, rk)
        else
          let
            val dkp1 = differentialField (c, k + 1)
            val rows = List.tabulate (rkp1, fn i => Vector.sub (dkp1, i))
          in
            VecSpace.subspace (cycles, rows)
          end
      val {quot, projection, lift} = VecSpace.quotient (cycles, boundaries)
    in
      {homology = quot, cycles = cycles, boundaries = boundaries,
       projection = projection, lift = lift}
    end

  fun bettiNumberField (c : 'a field_complex, k : int) : int =
    VecSpace.dimension (#homology (homologyField (c, k)))

  fun eulerCharacteristicField (c : 'a field_complex) : int =
    let
      val lo = #low c
      val hi = #high c
      fun go (k, acc) =
        if k > hi then acc
        else
          let
            val rk = rankField (c, k)
            val signed = if Int.mod (k, 2) = 0 then rk else ~rk
          in
            go (k + 1, acc + signed)
          end
    in
      go (lo, 0)
    end

  fun isExactField (c : 'a field_complex) : bool =
    let
      val lo = #low c
      val hi = #high c
      fun go k =
        if k > hi then true
        else bettiNumberField (c, k) = 0 andalso go (k + 1)
    in
      go lo
    end

  fun lookupMapField (maps : (int * 'a MatCtx.mat) list, k : int) : 'a MatCtx.mat option =
    case maps of
      [] => NONE
    | (deg, m) :: rest => if deg = k then SOME m else lookupMapField (rest, k)

  fun buildChainMapField (src : 'a field_complex, dst : 'a field_complex, maps : (int * 'a MatCtx.mat) list)
      : 'a field_chain_map option =
    let
      val ctx = #ctx src
      val () = checkSameField ("ChainComplex.chainMapField", ctx, #ctx dst)
      val (loS, hiS) = degreesField src
      val (loD, hiD) = degreesField dst
      val lo =
        if hiS < loS then loD
        else if hiD < loD then loS
        else Int.min (loS, loD)
      val hi =
        if hiS < loS then hiD
        else if hiD < loD then hiS
        else Int.max (hiS, hiD)
      fun checkExtra [] = true
        | checkExtra ((k, m) :: rest) =
            hasShapeField (rankField (src, k), rankField (dst, k), m) andalso checkExtra rest
    in
      if not (checkExtra maps) then NONE
      else if hi < lo then
        SOME {src = src, dst = dst, low = 0, high = ~1, maps = Vector.fromList []}
      else
        let
          val len = hi - lo + 1
          val mapVec = Vector.tabulate (len, fn i =>
            let val k = lo + i in
              case lookupMapField (maps, k) of
                SOME m => m
              | NONE => zeroFieldMat ctx (rankField (src, k), rankField (dst, k))
            end)
          fun getF k =
            if k < lo orelse k > hi then zeroFieldMat ctx (rankField (src, k), rankField (dst, k))
            else Vector.sub (mapVec, k - lo)
          fun checkComm k =
            if k > hi + 1 then true
            else
              let
                val rSk = rankField (src, k)
                val rSkm1 = rankField (src, k - 1)
                val rDk = rankField (dst, k)
                val rDkm1 = rankField (dst, k - 1)
                val lhs = mulFieldChecked ctx (rSk, rSkm1, rDkm1, differentialField (src, k), getF (k - 1))
                val rhs = mulFieldChecked ctx (rSk, rDk, rDkm1, getF k, differentialField (dst, k))
              in
                fieldMatEqual ctx (rSk, rDkm1, lhs, rhs) andalso checkComm (k + 1)
              end
        in
          if checkComm lo then SOME {src = src, dst = dst, low = lo, high = hi, maps = mapVec}
          else NONE
        end
    end

  fun verifyChainMapField (src : 'a field_complex, dst : 'a field_complex, maps : (int * 'a MatCtx.mat) list) : bool =
    Option.isSome (buildChainMapField (src, dst, maps))

  fun chainMapField (src : 'a field_complex, dst : 'a field_complex, maps : (int * 'a MatCtx.mat) list) : 'a field_chain_map =
    case buildChainMapField (src, dst, maps) of
      SOME cm => cm
    | NONE => E.raiseError (E.Domain, "ChainComplex.chainMapField",
        "chain map dimensions or commutativity d^src_k * f_{k-1} = f_k * d^dst_k failed")

  fun mapAtField (f : 'a field_chain_map, k : int) : 'a MatCtx.mat =
    if k < #low f orelse k > #high f then
      zeroFieldMat (#ctx (#src f)) (rankField (#src f, k), rankField (#dst f, k))
    else Vector.sub (#maps f, k - #low f)

  fun inducedHomologyField (f : 'a field_chain_map, k : int)
      : {matrix : 'a MatCtx.mat, hom : ('a vector, 'a vector) MathMap.hom} =
    let
      val ctx = #ctx (#src f)
      val r = #ring ctx
      val hA = homologyField (#src f, k)
      val hB = homologyField (#dst f, k)
      val dA = VecSpace.dimension (#homology hA)
      val dB = VecSpace.dimension (#homology hB)
      val rkA = rankField (#src f, k)
      val rkB = rankField (#dst f, k)
      val fk = mapAtField (f, k)
      fun mulRow (v, m, nCols) =
        Vector.tabulate (nCols, fn j =>
          let
            fun dot (i, acc) =
              if i >= Vector.length v then acc
              else dot (i + 1, #add r (acc, #mul r (Vector.sub (v, i), Vector.sub (Vector.sub (m, i), j))))
          in
            dot (0, #zero r)
          end)
      val mat =
        if dA = 0 then Vector.fromList []
        else
          Vector.tabulate (dA, fn i =>
            let
              val unit = Vector.tabulate (dA, fn j => if j = i then #one r else #zero r)
              val cycA = #lift hA unit
              val cycB =
                if rkA = 0 orelse rkB = 0 then Vector.tabulate (rkB, fn _ => #zero r)
                else mulRow (cycA, fk, rkB)
            in
              MathMap.applyHom (#projection hB, cycB)
            end)
      val hs = VecSpace.homSpace (#homology hA, #homology hB)
      val hVec = #fromMatrix hs mat
      val hMap = #toHom hs hVec
    in
      {matrix = mat, hom = hMap}
    end

  fun shiftField (c : 'a field_complex, s : int) : 'a field_complex =
    if #high c < #low c then c
    else
      let
        val negF = #neg (#ring (#ctx c))
        val negSign = Int.mod (s, 2) <> 0
        val diffs' =
          if negSign then Vector.map (Vector.map (Vector.map negF)) (#diffs c)
          else #diffs c
      in
        {ctx = #ctx c, low = #low c + s, high = #high c + s, ranks = #ranks c, diffs = diffs'}
      end

  fun directSumField (c1 : 'a field_complex, c2 : 'a field_complex) : 'a field_complex =
    let
      val ctx = #ctx c1
      val r = #ring ctx
      val () = checkSameField ("ChainComplex.directSumField", ctx, #ctx c2)
    in
      if #high c1 < #low c1 then c2
      else if #high c2 < #low c2 then c1
      else
        let
          val lo = Int.min (#low c1, #low c2)
          val hi = Int.max (#high c1, #high c2)
          val len = hi - lo + 1
          val ranks = List.tabulate (len, fn i => rankField (c1, lo + i) + rankField (c2, lo + i))
          val diffs = List.tabulate (len - 1, fn i =>
            let
              val k = lo + 1 + i
              val r1 = rankField (c1, k)
              val c1c = rankField (c1, k - 1)
              val r2 = rankField (c2, k)
              val c2c = rankField (c2, k - 1)
              val d1 = differentialField (c1, k)
              val d2 = differentialField (c2, k)
            in
              if r1 + r2 = 0 then Vector.fromList []
              else
                Vector.tabulate (r1 + r2, fn row =>
                  Vector.tabulate (c1c + c2c, fn col =>
                    if row < r1 andalso col < c1c then Vector.sub (Vector.sub (d1, row), col)
                    else if row >= r1 andalso col >= c1c then Vector.sub (Vector.sub (d2, row - r1), col - c1c)
                    else #zero r))
            end)
        in
          fromFieldMats ctx {low = lo, ranks = ranks, diffs = diffs}
        end
    end

  fun mappingConeField (f : 'a field_chain_map) : 'a field_complex =
    let
      val a = #src f
      val b = #dst f
      val ctx = #ctx a
      val r = #ring ctx
      val aEmpty = #high a < #low a
      val bEmpty = #high b < #low b
    in
      if aEmpty andalso bEmpty then a
      else
        let
          val lo =
            if aEmpty then #low b
            else if bEmpty then #low a + 1
            else Int.min (#low a + 1, #low b)
          val hi =
            if aEmpty then #high b
            else if bEmpty then #high a + 1
            else Int.max (#high a + 1, #high b)
          val len = hi - lo + 1
          val ranks = List.tabulate (len, fn i =>
            let val k = lo + i in rankField (a, k - 1) + rankField (b, k) end)
          val diffs = List.tabulate (len - 1, fn i =>
            let
              val k = lo + 1 + i
              val dA = differentialField (a, k - 1)
              val fPrev = mapAtField (f, k - 1)
              val dB = differentialField (b, k)
              val rA1 = rankField (a, k - 1)
              val rB = rankField (b, k)
              val rA2 = rankField (a, k - 2)
              val rB1 = rankField (b, k - 1)
            in
              if rA1 + rB = 0 then Vector.fromList []
              else
                Vector.tabulate (rA1 + rB, fn row =>
                  Vector.tabulate (rA2 + rB1, fn col =>
                    if row < rA1 andalso col < rA2 then #neg r (Vector.sub (Vector.sub (dA, row), col))
                    else if row < rA1 andalso col >= rA2 then Vector.sub (Vector.sub (fPrev, row), col - rA2)
                    else if row >= rA1 andalso col >= rA2 then Vector.sub (Vector.sub (dB, row - rA1), col - rA2)
                    else #zero r))
            end)
        in
          fromFieldMats ctx {low = lo, ranks = ranks, diffs = diffs}
        end
    end
end
