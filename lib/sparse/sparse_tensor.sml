(* Witness-typed arbitrary-rank N-D sparse tensors (`COO` and `CSF` formats)
   with canonical sorting, duplicate summation, explicit zero preservation,
   mode-n unfolding/folding, `ttv`, `ttm`, `mttkrp` with CSF fiber-level
   product caching, and sparse/dense contractions.

   Implements: SPARSE_TENSOR *)
structure SparseTensor :> SPARSE_TENSOR =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure S = SparseStorage

  datatype format =
      Coo
    | Csf of int list

  type csf_level = {
    fptr : int vector,
    fids : int vector
  }

  datatype 'a repr =
      RCoo of {
        coords : int vector list,
        values : 'a S.storage,
        canonical : bool
      }
    | RCsf of {
        modeOrder : int list,
        levels : csf_level list,
        values : 'a S.storage
      }

  type 'a t = {
    dtype : 'a D.dtype,
    shape : int list,
    repr : 'a repr
  }

  type f64 = real t
  type f32 = Real32.real t
  type c128 = D.complex128 t
  type c64 = D.complex64 t
  type i64 = Int64.int t
  type bool_t = bool t
  type z_t = IntInf.int t
  type q_t = Rational.t t

  (* ---- Shape, Limit & Permutation Validation ---- *)

  fun validateTensorShape (lim : L.t) (shape : int list) : unit =
    let
      val () = L.validate lim
      val r = List.length shape
      val () =
        if r > #maxTensorRank lim then
          E.fail (E.LimitExceeded,
            ("tensor rank " ^ Int.toString r ^ " exceeds maxTensorRank "
             ^ Int.toString (#maxTensorRank lim)))
        else ()
      fun checkDim (axis, []) = ()
        | checkDim (axis, d :: rest) =
            (if d < 0 then
               E.fail (E.DimensionMismatch,
                 ("negative extent at axis " ^ Int.toString axis ^ ": " ^ Int.toString d))
             else if d > #maxDim lim then
               E.fail (E.LimitExceeded,
                 ("extent " ^ Int.toString d ^ " at axis " ^ Int.toString axis
                  ^ " exceeds maxDim " ^ Int.toString (#maxDim lim)))
             else ();
             checkDim (axis + 1, rest))
    in
      checkDim (0, shape)
    end

  fun validatePermutation (label : string, r : int, perm : int list) : int vector =
    let
      val () =
        if List.length perm <> r then
          E.fail (E.InvalidOption,
            (label ^ ": expected permutation of length " ^ Int.toString r
             ^ ", got length " ^ Int.toString (List.length perm)))
        else ()
      val seen = Array.array (r, false)
      val out = Array.array (r, 0)
      fun loop (i, []) = Array.vector out
        | loop (i, p :: rest) =
            if p < 0 orelse p >= r then
              E.fail (E.InvalidOption,
                (label ^ ": axis " ^ Int.toString p ^ " out of bounds [0, " ^ Int.toString r ^ ")"))
            else if Array.sub (seen, p) then
              E.fail (E.InvalidOption,
                (label ^ ": duplicate axis " ^ Int.toString p))
            else
              (Array.update (seen, p, true);
               Array.update (out, i, p);
               loop (i + 1, rest))
    in
      loop (0, perm)
    end

  fun isIdentityList (xs : int list) : bool =
    let
      fun loop (_, []) = true
        | loop (i, x :: rest) = x = i andalso loop (i + 1, rest)
    in
      loop (0, xs)
    end

  fun validateDenseTensorLimits (lim : L.t) (dt : 'a D.dtype) (shape : int list) : int =
    let
      val () = validateTensorShape lim shape
      val count = List.foldl (fn (d, acc) => IntInf.* (acc, IntInf.fromInt d)) (IntInf.fromInt 1) shape
      val elemBytes =
        case D.itemSize (D.id dt) of
          SOME b => b
        | NONE => 8
      val bytes = IntInf.* (count, IntInf.fromInt elemBytes)
    in
      if IntInf.> (bytes, #maxDenseBytes lim) then
        E.fail (E.LimitExceeded,
          ("dense materialization of " ^ IntInf.toString bytes
           ^ " bytes exceeds maxDenseBytes " ^ IntInf.toString (#maxDenseBytes lim)))
      else if IntInf.> (count, S.maxIntInf) then
        E.fail (E.LimitExceeded, "dense tensor element count exceeds int range")
      else
        IntInf.toInt count
    end

  (* ---- Coordinate Comparison & Sorting Helpers ---- *)

  fun compareIndicesAt (coordArr : int vector vector, orderVec : int vector, i : int, j : int) : order =
    let
      val r = Vector.length orderVec
      fun loop k =
        if k >= r then EQUAL
        else
          let
            val ax = Vector.sub (orderVec, k)
            val cv = Vector.sub (coordArr, ax)
            val a = Vector.sub (cv, i)
            val b = Vector.sub (cv, j)
          in
            if a < b then LESS
            else if a > b then GREATER
            else loop (k + 1)
          end
    in
      loop 0
    end

  fun sortPermByOrder (coordArr : int vector vector, orderVec : int vector, n : int) : int array =
    let
      val perm = Array.tabulate (n, fn i => i)
      val r = Vector.length orderVec
    in
      if r = 0 orelse n <= 1 then perm
      else
        (ArraySort.sort (fn (i, j) => compareIndicesAt (coordArr, orderVec, i, j)) perm;
         perm)
    end

  fun isStrictlySortedCoo (coords : int vector list, n : int) : bool =
    if n <= 1 then true
    else
      let
        val coordArr = Vector.fromList coords
        val r = Vector.length coordArr
        val idOrder = Vector.tabulate (r, fn i => i)
        fun loop i =
          if i >= n - 1 then true
          else if compareIndicesAt (coordArr, idOrder, i, i + 1) = LESS then loop (i + 1)
          else false
      in
        if r = 0 then false else loop 0
      end

  (* Sort entries according to `orderVec` and sum duplicate coordinates, preserving zeros. *)
  fun sortAndMerge (dt : 'a D.dtype)
                   (r : int)
                   (coords : int vector list)
                   (values : 'a S.storage)
                   (orderVec : int vector)
      : int vector list * 'a S.storage =
    let
      val n = S.length dt values
    in
      if n = 0 then
        (List.tabulate (r, fn _ => Vector.fromList []), S.empty dt)
      else if r = 0 then
        if n = 1 then ([], values)
        else
          (case (D.id dt, values) of
             (D.F64, S.SReal64 rv) =>
               let
                 fun sumF (i, acc) =
                   if i >= n then acc else sumF (i + 1, acc + RealVector.sub (rv, i))
               in
                 ([], S.SReal64 (RealVector.fromList [sumF (0, 0.0)]))
               end
           | _ =>
               let
                 val ops = S.algOps dt
                 val addOp = #add ops
                 fun sumG (i, acc) =
                   if i >= n then acc
                   else sumG (i + 1, addOp (acc, S.sub dt (values, i)))
                 val total = sumG (0, #zero ops)
               in
                 ([], S.fromVector dt (Vector.fromList [total]))
               end)
      else
        let
          val coordArr = Vector.fromList coords
          val perm = sortPermByOrder (coordArr, orderVec, n)
          fun sameCoord (i, j) =
            compareIndicesAt (coordArr, orderVec, i, j) = EQUAL
          (* First pass: count unique coordinates *)
          fun countUnique (k, prevIdx, cnt) =
            if k >= n then cnt
            else
              let
                val idx = Array.sub (perm, k)
              in
                if sameCoord (prevIdx, idx) then countUnique (k + 1, prevIdx, cnt)
                else countUnique (k + 1, idx, cnt + 1)
              end
          val uniq = countUnique (1, Array.sub (perm, 0), 1)
          val outCoords = Array.tabulate (r, fn _ => Array.array (uniq, 0))
          fun writeCoord (dst, srcIdx) =
            let
              fun w ax =
                if ax >= r then ()
                else (Array.update (Array.sub (outCoords, ax), dst, Vector.sub (Vector.sub (coordArr, ax), srcIdx));
                      w (ax + 1))
            in
              w 0
            end
        in
          case (D.id dt, values) of
            (D.F64, S.SReal64 rv) =>
              let
                val outVals = RealArray.array (uniq, 0.0)
                fun emit (k, dst, curIdx, acc) =
                  if k >= n then
                    (writeCoord (dst, curIdx);
                     RealArray.update (outVals, dst, acc))
                  else
                    let
                      val idx = Array.sub (perm, k)
                    in
                      if sameCoord (curIdx, idx) then
                        emit (k + 1, dst, curIdx, acc + RealVector.sub (rv, idx))
                      else
                        (writeCoord (dst, curIdx);
                         RealArray.update (outVals, dst, acc);
                         emit (k + 1, dst + 1, idx, RealVector.sub (rv, idx)))
                    end
                val first = Array.sub (perm, 0)
                val () = emit (1, 0, first, RealVector.sub (rv, first))
                val cList = List.tabulate (r, fn ax => Array.vector (Array.sub (outCoords, ax)))
              in
                (cList, S.SReal64 (RealArray.vector outVals))
              end
          | (D.C128, S.SC128 rv) =>
              let
                val outVals = RealArray.array (2 * uniq, 0.0)
                fun emit (k, dst, curIdx, accRe, accIm) =
                  if k >= n then
                    (writeCoord (dst, curIdx);
                     RealArray.update (outVals, 2 * dst, accRe);
                     RealArray.update (outVals, 2 * dst + 1, accIm))
                  else
                    let
                      val idx = Array.sub (perm, k)
                    in
                      if sameCoord (curIdx, idx) then
                        emit (k + 1, dst, curIdx,
                              accRe + RealVector.sub (rv, 2 * idx),
                              accIm + RealVector.sub (rv, 2 * idx + 1))
                      else
                        (writeCoord (dst, curIdx);
                         RealArray.update (outVals, 2 * dst, accRe);
                         RealArray.update (outVals, 2 * dst + 1, accIm);
                         emit (k + 1, dst + 1, idx,
                               RealVector.sub (rv, 2 * idx),
                               RealVector.sub (rv, 2 * idx + 1)))
                    end
                val first = Array.sub (perm, 0)
                val () = emit (1, 0, first, RealVector.sub (rv, 2 * first), RealVector.sub (rv, 2 * first + 1))
                val cList = List.tabulate (r, fn ax => Array.vector (Array.sub (outCoords, ax)))
              in
                (cList, S.SC128 (RealArray.vector outVals))
              end
          | _ =>
              let
                val ops = S.algOps dt
                val addOp = #add ops
                val outArr = Array.array (uniq, #zero ops)
                fun emit (k, dst, curIdx, acc, hasDup) =
                  if k >= n then
                    (writeCoord (dst, curIdx);
                     Array.update (outArr, dst, acc))
                  else
                    let
                      val idx = Array.sub (perm, k)
                    in
                      if sameCoord (curIdx, idx) then
                        emit (k + 1, dst, curIdx, addOp (acc, S.sub dt (values, idx)), true)
                      else
                        (writeCoord (dst, curIdx);
                         Array.update (outArr, dst, acc);
                         emit (k + 1, dst + 1, idx, S.sub dt (values, idx), false))
                    end
                val first = Array.sub (perm, 0)
                val () = emit (1, 0, first, S.sub dt (values, first), false)
                val cList = List.tabulate (r, fn ax => Array.vector (Array.sub (outCoords, ax)))
              in
                (cList, S.fromVector dt (Array.vector outArr))
              end
        end
    end

  (* Build CSF levels from entries ALREADY sorted and deduplicated in `modeOrder`. *)
  fun buildCsfFromSorted (r : int, nnz : int, coords : int vector list, modeOrder : int list) : csf_level list =
    if r = 0 then []
    else if nnz = 0 then
      List.tabulate (r, fn l =>
        if l = 0 then {fptr = Vector.fromList [0, 0], fids = Vector.fromList []}
        else {fptr = Vector.fromList [0], fids = Vector.fromList []})
    else
      let
        val coordArr = Vector.fromList coords
        fun buildLevel (l : int, parentLo : int vector, parentHi : int vector, modeRest : int list) : csf_level list =
          case modeRest of
            [] => []
          | m :: rest =>
              let
                val numParents = Vector.length parentLo
                val cv = Vector.sub (coordArr, m)
                val ptrArr = Array.array (numParents + 1, 0)
              in
                if List.null rest then
                  let
                    val fidArr = Array.array (nnz, 0)
                    fun fillP (p, pos) =
                      if p >= numParents then Array.update (ptrArr, numParents, pos)
                      else
                        let
                          val () = Array.update (ptrArr, p, pos)
                          val lo = Vector.sub (parentLo, p)
                          val hi = Vector.sub (parentHi, p)
                          fun cp (k, d) =
                            if k >= hi then d
                            else (Array.update (fidArr, d, Vector.sub (cv, k)); cp (k + 1, d + 1))
                        in
                          fillP (p + 1, cp (lo, pos))
                        end
                    val () = fillP (0, 0)
                  in
                    [{fptr = Array.vector ptrArr, fids = Array.vector fidArr}]
                  end
                else
                  let
                    val fidsAcc = ref ([] : int list)
                    val loAcc = ref ([] : int list)
                    val hiAcc = ref ([] : int list)
                    fun scanP (p, totalNodes) =
                      if p >= numParents then Array.update (ptrArr, numParents, totalNodes)
                      else
                        let
                          val () = Array.update (ptrArr, p, totalNodes)
                          val lo = Vector.sub (parentLo, p)
                          val hi = Vector.sub (parentHi, p)
                          fun group (k, nodes) =
                            if k >= hi then nodes
                            else
                              let
                                val id0 = Vector.sub (cv, k)
                                fun findEnd j =
                                  if j < hi andalso Vector.sub (cv, j) = id0 then findEnd (j + 1)
                                  else j
                                val kEnd = findEnd (k + 1)
                              in
                                fidsAcc := id0 :: !fidsAcc;
                                loAcc := k :: !loAcc;
                                hiAcc := kEnd :: !hiAcc;
                                group (kEnd, nodes + 1)
                              end
                        in
                          scanP (p + 1, group (lo, totalNodes))
                        end
                    val () = scanP (0, 0)
                    val lvl = {fptr = Array.vector ptrArr, fids = Vector.fromList (List.rev (!fidsAcc))}
                    val nextLo = Vector.fromList (List.rev (!loAcc))
                    val nextHi = Vector.fromList (List.rev (!hiAcc))
                  in
                    lvl :: buildLevel (l + 1, nextLo, nextHi, rest)
                  end
              end
      in
        buildLevel (0, Vector.fromList [0], Vector.fromList [nnz], modeOrder)
      end

  fun extractCsfCoords (r : int, nnz : int, modeOrder : int list, levels : csf_level list) : int vector list =
    if r = 0 then []
    else if nnz = 0 then List.tabulate (r, fn _ => Vector.fromList [])
    else
      let
        val lvlArr = Vector.fromList levels
        val modeArr = Vector.fromList modeOrder
        val outCoords = Array.tabulate (r, fn _ => Array.array (nnz, 0))
        val curCoord = Array.array (r, 0)
        val leafPos = ref 0
        fun walk (l : int, lo : int, hi : int) : unit =
          let
            val {fids, ...} = Vector.sub (lvlArr, l)
            val m = Vector.sub (modeArr, l)
          in
            if l = r - 1 then
              let
                fun loop j =
                  if j >= hi then ()
                  else
                    let
                      val pos = !leafPos
                      val () = Array.update (curCoord, m, Vector.sub (fids, j))
                      fun cp ax =
                        if ax >= r then ()
                        else (Array.update (Array.sub (outCoords, ax), pos, Array.sub (curCoord, ax));
                              cp (ax + 1))
                    in
                      cp 0;
                      leafPos := pos + 1;
                      loop (j + 1)
                    end
              in
                loop lo
              end
            else
              let
                val {fptr = childPtr, ...} = Vector.sub (lvlArr, l + 1)
                fun loop j =
                  if j >= hi then ()
                  else
                    (Array.update (curCoord, m, Vector.sub (fids, j));
                     walk (l + 1, Vector.sub (childPtr, j), Vector.sub (childPtr, j + 1));
                     loop (j + 1))
              in
                loop lo
              end
          end
        val {fptr = rootPtr, ...} = Vector.sub (lvlArr, 0)
        val () = walk (0, Vector.sub (rootPtr, 0), Vector.sub (rootPtr, 1))
      in
        List.tabulate (r, fn ax => Array.vector (Array.sub (outCoords, ax)))
      end

  (* ---- Queries ---- *)

  fun rank (t : 'a t) : int = List.length (#shape t)
  fun shape (t : 'a t) : int list = #shape t
  fun dtype (t : 'a t) : 'a D.dtype = #dtype t

  fun nnz (t : 'a t) : int =
    case #repr t of
      RCoo {values, ...} => S.length (#dtype t) values
    | RCsf {values, ...} => S.length (#dtype t) values

  fun format (t : 'a t) : format =
    case #repr t of
      RCoo _ => Coo
    | RCsf {modeOrder, ...} => Csf modeOrder

  fun coords (t : 'a t) : int vector list =
    case #repr t of
      RCoo {coords, ...} => coords
    | RCsf {modeOrder, levels, values} =>
        extractCsfCoords (List.length (#shape t), S.length (#dtype t) values, modeOrder, levels)

  fun values (t : 'a t) : 'a vector =
    case #repr t of
      RCoo {values, ...} => S.toVector (#dtype t) values
    | RCsf {values, ...} => S.toVector (#dtype t) values

  fun valuesReal (t : f64) : RealVector.vector =
    case #repr t of
      RCoo {values, ...} => S.toRealVector (#dtype t) values
    | RCsf {values, ...} => S.toRealVector (#dtype t) values

  (* ---- Construction & Conversion ---- *)

  fun empty (dt : 'a D.dtype) (sh : int list) : 'a t =
    let
      val () = validateTensorShape L.default sh
      val r = List.length sh
    in
      {
        dtype = dt,
        shape = sh,
        repr = RCoo {
          coords = List.tabulate (r, fn _ => Vector.fromList []),
          values = S.empty dt,
          canonical = true
        }
      }
    end

  fun fromCoordsWithLimits (lim : L.t)
                           (dt : 'a D.dtype)
                           {shape = sh : int list, coords = cs : int vector list, values = vs : 'a vector}
      : 'a t =
    let
      val () = validateTensorShape lim sh
      val r = List.length sh
      val () =
        if List.length cs <> r then
          E.fail (E.DimensionMismatch,
            ("fromCoords: expected " ^ Int.toString r ^ " coordinate vectors, got "
             ^ Int.toString (List.length cs)))
        else ()
      val n = Vector.length vs
      val () = S.validateNnz lim n
      fun checkVecs (_, [], []) = ()
        | checkVecs (ax, cv :: cRest, d :: dRest) =
            let
              val () =
                if Vector.length cv <> n then
                  E.fail (E.DimensionMismatch,
                    ("fromCoords: coordinate vector " ^ Int.toString ax ^ " has length "
                     ^ Int.toString (Vector.length cv) ^ ", expected " ^ Int.toString n))
                else ()
              fun checkIdx i =
                if i >= n then ()
                else
                  let
                    val c = Vector.sub (cv, i)
                  in
                    if c < 0 orelse c >= d then
                      E.fail (E.IndexOutOfBounds,
                        ("fromCoords: coordinate " ^ Int.toString c ^ " at axis "
                         ^ Int.toString ax ^ " out of bounds [0, " ^ Int.toString d ^ ")"))
                    else checkIdx (i + 1)
                  end
            in
              checkIdx 0;
              checkVecs (ax + 1, cRest, dRest)
            end
        | checkVecs _ = ()
      val () = checkVecs (0, cs, sh)
      val st = S.fromVector dt vs
      val canon = isStrictlySortedCoo (cs, n)
    in
      {
        dtype = dt,
        shape = sh,
        repr = RCoo {
          coords = cs,
          values = st,
          canonical = canon
        }
      }
    end

  fun fromCoords (dt : 'a D.dtype) spec : 'a t =
    fromCoordsWithLimits L.default dt spec

  fun fromEntriesWithLimits (lim : L.t)
                            (dt : 'a D.dtype)
                            {shape = sh : int list, entries : (int list * 'a) list}
      : 'a t =
    let
      val () = validateTensorShape lim sh
      val r = List.length sh
      val n = List.length entries
      val () = S.validateNnz lim n
    in
      if n = 0 then
        {
          dtype = dt,
          shape = sh,
          repr = RCoo {
            coords = List.tabulate (r, fn _ => Vector.fromList []),
            values = S.empty dt,
            canonical = true
          }
        }
      else
        let
          val coordArrs = Array.tabulate (r, fn _ => Array.array (n, 0))
          val valArr = Array.array (n, D.zeroOf dt)
          val shapeArr = Vector.fromList sh
          fun fill (_, []) = ()
            | fill (i, (coord, v) :: rest) =
                let
                  val () =
                    if List.length coord <> r then
                      E.fail (E.DimensionMismatch,
                        ("fromEntries: coordinate length " ^ Int.toString (List.length coord)
                         ^ " does not match rank " ^ Int.toString r))
                    else ()
                  fun fillAx (_, []) = ()
                    | fillAx (ax, c :: cRest) =
                        let
                          val d = Vector.sub (shapeArr, ax)
                        in
                          if c < 0 orelse c >= d then
                            E.fail (E.IndexOutOfBounds,
                              ("fromEntries: coordinate " ^ Int.toString c ^ " at axis "
                               ^ Int.toString ax ^ " out of bounds [0, " ^ Int.toString d ^ ")"))
                          else
                            (Array.update (Array.sub (coordArrs, ax), i, c);
                             fillAx (ax + 1, cRest))
                        end
                in
                  fillAx (0, coord);
                  Array.update (valArr, i, v);
                  fill (i + 1, rest)
                end
          val () = fill (0, entries)
          val rawCoords = List.tabulate (r, fn ax => Array.vector (Array.sub (coordArrs, ax)))
          val rawSt = S.fromVector dt (Array.vector valArr)
          val idOrder = Vector.tabulate (r, fn i => i)
          val (mergedCoords, mergedVals) = sortAndMerge dt r rawCoords rawSt idOrder
        in
          {
            dtype = dt,
            shape = sh,
            repr = RCoo {
              coords = mergedCoords,
              values = mergedVals,
              canonical = true
            }
          }
        end
    end

  fun fromEntries (dt : 'a D.dtype) spec : 'a t =
    fromEntriesWithLimits L.default dt spec

  fun toCoo (t : 'a t) : 'a t =
    case #repr t of
      RCoo _ => t
    | RCsf {modeOrder, levels, values} =>
        let
          val sh = #shape t
          val r = List.length sh
          val n = S.length (#dtype t) values
          val cs = extractCsfCoords (r, n, modeOrder, levels)
          val canon = isIdentityList modeOrder orelse n <= 1
        in
          {
            dtype = #dtype t,
            shape = sh,
            repr = RCoo {
              coords = cs,
              values = values,
              canonical = canon
            }
          }
        end

  fun canonicalize (t : 'a t) : 'a t =
    let
      val dt = #dtype t
      val sh = #shape t
      val r = List.length sh
    in
      case #repr t of
        RCoo {canonical = true, ...} => t
      | RCoo {coords, values, canonical = false} =>
          let
            val idOrder = Vector.tabulate (r, fn i => i)
            val (mc, mv) = sortAndMerge dt r coords values idOrder
          in
            {
              dtype = dt,
              shape = sh,
              repr = RCoo {coords = mc, values = mv, canonical = true}
            }
          end
      | RCsf {modeOrder, levels, values} =>
          let
            val n = S.length dt values
            val cs = extractCsfCoords (r, n, modeOrder, levels)
          in
            if isIdentityList modeOrder orelse n <= 1 then
              {dtype = dt, shape = sh, repr = RCoo {coords = cs, values = values, canonical = true}}
            else
              let
                val idOrder = Vector.tabulate (r, fn i => i)
                val (mc, mv) = sortAndMerge dt r cs values idOrder
              in
                {dtype = dt, shape = sh, repr = RCoo {coords = mc, values = mv, canonical = true}}
              end
          end
    end

  fun toCsf (modeOrder : int list) (t : 'a t) : 'a t =
    let
      val dt = #dtype t
      val sh = #shape t
      val r = List.length sh
      val orderVec = validatePermutation ("toCsf", r, modeOrder)
    in
      case #repr t of
        RCsf {modeOrder = curOrder, ...} =>
          if curOrder = modeOrder then t
          else
            let
              val cs = coords t
              val st = case #repr t of RCsf {values, ...} => values | _ => S.empty dt
              val (sc, sv) = sortAndMerge dt r cs st orderVec
              val lvls = buildCsfFromSorted (r, S.length dt sv, sc, modeOrder)
            in
              {dtype = dt, shape = sh, repr = RCsf {modeOrder = modeOrder, levels = lvls, values = sv}}
            end
      | RCoo {coords = cs, values = st, canonical} =>
          if canonical andalso isIdentityList modeOrder then
            let
              val lvls = buildCsfFromSorted (r, S.length dt st, cs, modeOrder)
            in
              {dtype = dt, shape = sh, repr = RCsf {modeOrder = modeOrder, levels = lvls, values = st}}
            end
          else
            let
              val (sc, sv) = sortAndMerge dt r cs st orderVec
              val lvls = buildCsfFromSorted (r, S.length dt sv, sc, modeOrder)
            in
              {dtype = dt, shape = sh, repr = RCsf {modeOrder = modeOrder, levels = lvls, values = sv}}
            end
    end

  fun fromTensor {tol : real} (ten : 'a T.t) : 'a t =
    let
      val () = S.validateFiniteTol tol
      val sh = T.shape ten
      val () = validateTensorShape L.default sh
      val r = List.length sh
      val dt = T.dtype ten
      val id = D.id dt
      val tc = T.contiguous ten
      val flatSt = S.fromTensorFlat tc
      val () = S.checkFiniteStorage dt flatSt
      val total = T.size tc
      val isFloatOrComplex = D.isFloat id orelse D.isComplex id
      val absAt = S.makeAbsRealAt dt
      val isZAt = S.makeIsZeroAt dt
      fun keepAt idx =
        if isFloatOrComplex then absAt (flatSt, idx) > tol
        else not (isZAt (flatSt, idx))
    in
      if r = 0 then
        if keepAt 0 then
          {dtype = dt, shape = [], repr = RCoo {coords = [], values = flatSt, canonical = true}}
        else
          empty dt []
      else if total = 0 then
        empty dt sh
      else
        let
          fun countKept (i, cnt) =
            if i >= total then cnt
            else countKept (i + 1, if keepAt i then cnt + 1 else cnt)
          val nnzCount = countKept (0, 0)
          val () = S.validateNnz L.default nnzCount
        in
          if nnzCount = 0 then empty dt sh
          else
            let
              val coordArrs = Array.tabulate (r, fn _ => Array.array (nnzCount, 0))
              val outVals = S.mutZero dt nnzCount
              val curCoord = Array.array (r, 0)
              val shapeArr = Vector.fromList sh
              fun incCoord ax =
                if ax < 0 then ()
                else
                  let
                    val next = Array.sub (curCoord, ax) + 1
                  in
                    if next < Vector.sub (shapeArr, ax) then
                      Array.update (curCoord, ax, next)
                    else
                      (Array.update (curCoord, ax, 0); incCoord (ax - 1))
                  end
              fun fill (i, dst) =
                if i >= total then ()
                else
                  let
                    val dst' =
                      if keepAt i then
                        let
                          fun w ax =
                            if ax >= r then ()
                            else (Array.update (Array.sub (coordArrs, ax), dst, Array.sub (curCoord, ax));
                                  w (ax + 1))
                        in
                          w 0;
                          S.mutCopyAt dt (flatSt, i, outVals, dst);
                          dst + 1
                        end
                      else dst
                  in
                    if i + 1 < total then incCoord (r - 1) else ();
                    fill (i + 1, dst')
                  end
              val () = fill (0, 0)
              val cs = List.tabulate (r, fn ax => Array.vector (Array.sub (coordArrs, ax)))
            in
              {
                dtype = dt,
                shape = sh,
                repr = RCoo {
                  coords = cs,
                  values = S.mutFreeze outVals,
                  canonical = true
                }
              }
            end
        end
    end

  fun toTensorWithLimits (lim : L.t) (t : 'a t) : 'a T.t =
    let
      val dt = #dtype t
      val sh = #shape t
      val r = List.length sh
      val total = validateDenseTensorLimits lim dt sh
    in
      if total = 0 then T.zeros dt sh
      else
        let
          val canon = canonicalize t
          val (cs, st) =
            case #repr canon of
              RCoo {coords, values, ...} => (coords, values)
            | _ => ([], S.empty dt)
          val n = S.length dt st
        in
          if r = 0 then
            if n = 0 then T.zeros dt []
            else T.scalar dt (S.sub dt (st, 0))
          else if n = 0 then
            T.zeros dt sh
          else
            let
              val stridesArr = Array.array (r, 1)
              fun buildStrides (ax, acc) =
                if ax < 0 then ()
                else
                  (Array.update (stridesArr, ax, acc);
                   buildStrides (ax - 1, acc * List.nth (sh, ax)))
              val () = buildStrides (r - 1, 1)
              val coordArr = Vector.fromList cs
              fun flatIdx i =
                let
                  fun sumAx (ax, acc) =
                    if ax >= r then acc
                    else
                      sumAx (ax + 1,
                             acc + Vector.sub (Vector.sub (coordArr, ax), i) * Array.sub (stridesArr, ax))
                in
                  sumAx (0, 0)
                end
            in
              case (D.id dt, st) of
                (D.F64, S.SReal64 rv) =>
                  let
                    val arr = RealArray.array (total, 0.0)
                    fun loop i =
                      if i >= n then ()
                      else (RealArray.update (arr, flatIdx i, RealVector.sub (rv, i)); loop (i + 1))
                    val () = loop 0
                  in
                    DT.unpackExn dt (DT.F64 (T.fromRealVector (sh, RealArray.vector arr)))
                  end
              | _ =>
                  let
                    val outArr = S.mutZero dt total
                    fun loop i =
                      if i >= n then ()
                      else (S.mutCopyAt dt (st, i, outArr, flatIdx i); loop (i + 1))
                    val () = loop 0
                  in
                    T.reshape (S.toTensor1D dt (S.mutFreeze outArr), sh)
                  end
            end
        end
    end

  fun toTensor (t : 'a t) : 'a T.t = toTensorWithLimits L.default t

  (* ---- Element Lookup ---- *)

  fun bsearchCoord (coordArr : int vector vector, r : int, n : int, target : int vector) : int option =
    let
      fun cmpAt i =
        let
          fun loop ax =
            if ax >= r then EQUAL
            else
              let
                val a = Vector.sub (Vector.sub (coordArr, ax), i)
                val b = Vector.sub (target, ax)
              in
                if a < b then LESS
                else if a > b then GREATER
                else loop (ax + 1)
              end
        in
          loop 0
        end
      fun bs (lo, hi) =
        if lo >= hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
          in
            case cmpAt mid of
              EQUAL => SOME mid
            | LESS => bs (mid + 1, hi)
            | GREATER => bs (lo, mid)
          end
    in
      bs (0, n)
    end

  fun bsearchInt (v : int vector, lo : int, hi : int, key : int) : int option =
    let
      fun bs (l, h) =
        if l >= h then NONE
        else
          let
            val mid = l + (h - l) div 2
            val x = Vector.sub (v, mid)
          in
            if x = key then SOME mid
            else if x < key then bs (mid + 1, h)
            else bs (l, mid)
          end
    in
      bs (lo, hi)
    end

  fun sub (t : 'a t, idx : int list) : 'a =
    let
      val sh = #shape t
      val r = List.length sh
      val dt = #dtype t
      val ops = S.algOps dt
      val () =
        if List.length idx <> r then
          E.fail (E.DimensionMismatch,
            ("sub: expected " ^ Int.toString r ^ " indices, got " ^ Int.toString (List.length idx)))
        else ()
      fun checkBounds (_, [], []) = ()
        | checkBounds (ax, c :: cRest, d :: dRest) =
            if c < 0 orelse c >= d then
              E.fail (E.IndexOutOfBounds,
                ("sub: index " ^ Int.toString c ^ " at axis " ^ Int.toString ax
                 ^ " out of bounds [0, " ^ Int.toString d ^ ")"))
            else checkBounds (ax + 1, cRest, dRest)
        | checkBounds _ = ()
      val () = checkBounds (0, idx, sh)
    in
      case #repr t of
        RCoo {coords = cs, values = st, canonical} =>
          let
            val n = S.length dt st
          in
            if n = 0 then #zero ops
            else if r = 0 then
              if n = 1 then S.sub dt (st, 0)
              else
                let
                  val addOp = #add ops
                  fun sumAll (i, acc) =
                    if i >= n then acc else sumAll (i + 1, addOp (acc, S.sub dt (st, i)))
                in
                  sumAll (0, #zero ops)
                end
            else if canonical then
              let
                val coordArr = Vector.fromList cs
                val target = Vector.fromList idx
              in
                case bsearchCoord (coordArr, r, n, target) of
                  SOME i => S.sub dt (st, i)
                | NONE => #zero ops
              end
            else
              let
                val coordArr = Vector.fromList cs
                val target = Vector.fromList idx
                val addOp = #add ops
                fun matches i =
                  let
                    fun lp ax =
                      if ax >= r then true
                      else Vector.sub (Vector.sub (coordArr, ax), i) = Vector.sub (target, ax)
                           andalso lp (ax + 1)
                  in
                    lp 0
                  end
                fun scan (i, acc) =
                  if i >= n then acc
                  else if matches i then scan (i + 1, addOp (acc, S.sub dt (st, i)))
                  else scan (i + 1, acc)
              in
                scan (0, #zero ops)
              end
          end
      | RCsf {modeOrder, levels, values = st} =>
          let
            val n = S.length dt st
          in
            if n = 0 then #zero ops
            else if r = 0 then S.sub dt (st, 0)
            else
              let
                val idxVec = Vector.fromList idx
                fun descend (_, [], _, _) = #zero ops
                  | descend (nodeIdx, {fptr, fids} :: restLvls, m :: restModes, _) =
                      let
                        val lo = Vector.sub (fptr, nodeIdx)
                        val hi = Vector.sub (fptr, nodeIdx + 1)
                        val key = Vector.sub (idxVec, m)
                      in
                        case bsearchInt (fids, lo, hi, key) of
                          NONE => #zero ops
                        | SOME childIdx =>
                            if List.null restLvls then S.sub dt (st, childIdx)
                            else descend (childIdx, restLvls, restModes, false)
                      end
                  | descend _ = #zero ops
              in
                descend (0, levels, modeOrder, true)
              end
          end
    end

  (* ---- Filtering & Casting ---- *)

  fun filterEntries (keepFn : 'a S.storage * int -> bool) (t : 'a t) : 'a t =
    let
      val dt = #dtype t
      val sh = #shape t
      val r = List.length sh
    in
      case #repr t of
        RCoo {coords, values, canonical} =>
          let
            val n = S.length dt values
            fun gather (i, acc) =
              if i >= n then List.rev acc
              else if keepFn (values, i) then gather (i + 1, i :: acc)
              else gather (i + 1, acc)
            val idxs = gather (0, [])
            val k = List.length idxs
          in
            if k = n then t
            else if k = 0 then
              {
                dtype = dt,
                shape = sh,
                repr = RCoo {
                  coords = List.tabulate (r, fn _ => Vector.fromList []),
                  values = S.empty dt,
                  canonical = true
                }
              }
            else
              let
                val newCoords = List.map (fn cv =>
                  Vector.fromList (List.map (fn i => Vector.sub (cv, i)) idxs)) coords
                val newVals = S.sliceIndices dt (values, idxs)
              in
                {
                  dtype = dt,
                  shape = sh,
                  repr = RCoo {coords = newCoords, values = newVals, canonical = canonical}
                }
              end
          end
      | RCsf {modeOrder, levels, values} =>
          let
            val n = S.length dt values
            fun gather (i, acc) =
              if i >= n then List.rev acc
              else if keepFn (values, i) then gather (i + 1, i :: acc)
              else gather (i + 1, acc)
            val idxs = gather (0, [])
            val k = List.length idxs
          in
            if k = n then t
            else
              let
                val oldCoords = extractCsfCoords (r, n, modeOrder, levels)
                val newCoords = List.map (fn cv =>
                  Vector.fromList (List.map (fn i => Vector.sub (cv, i)) idxs)) oldCoords
                val newVals = S.sliceIndices dt (values, idxs)
                val newLvls = buildCsfFromSorted (r, k, newCoords, modeOrder)
              in
                {
                  dtype = dt,
                  shape = sh,
                  repr = RCsf {modeOrder = modeOrder, levels = newLvls, values = newVals}
                }
              end
          end
    end

  fun eliminateZeros (t : 'a t) : 'a t =
    let
      val dt = #dtype t
      val isZAt = S.makeIsZeroAt dt
    in
      filterEntries (fn (st, i) => not (isZAt (st, i))) t
    end

  fun prune {tol : real} (t : 'a t) : 'a t =
    let
      val () = S.validateFiniteTol tol
      val dt = #dtype t
      val absAt = S.makeAbsRealAt dt
    in
      filterEntries (fn (st, i) => not (absAt (st, i) <= tol)) t
    end

  fun cast (dstDt : 'b D.dtype) (t : 'a t) : 'b t =
    let
      val srcDt = #dtype t
      val newRepr =
        case #repr t of
          RCoo {coords, values, canonical} =>
            RCoo {coords = coords, values = S.castStorage srcDt dstDt values, canonical = canonical}
        | RCsf {modeOrder, levels, values} =>
            RCsf {modeOrder = modeOrder, levels = levels, values = S.castStorage srcDt dstDt values}
    in
      {dtype = dstDt, shape = #shape t, repr = newRepr}
    end

  (* ---- Slicing & Permutation ---- *)

  datatype axis_map =
      MapKeep of int * int          (* srcAxis, extent *)
    | MapIdx of int * int           (* srcAxis, targetIdx *)
    | MapRange of int * int * int * int * int (* srcAxis, start, stop, step, outExtent *)
    | MapNewAxis

  fun resolveRange (d : int, startOpt : int option, stopOpt : int option, stepOpt : int option)
      : int * int * int * int =
    let
      val step = case stepOpt of NONE => 1 | SOME s => s
      val () =
        if step = 0 then E.fail (E.InvalidOption, "slice: range step cannot be 0")
        else ()
      val zeroInf = IntInf.fromInt 0
      val oneInf = IntInf.fromInt 1
      val dInf = IntInf.fromInt d
    in
      if step > 0 then
        let
          fun clampPos (NONE, def) = def
            | clampPos (SOME v, _) =
                let
                  val vi = IntInf.fromInt v
                  val vi' = if IntInf.< (vi, zeroInf) then IntInf.+ (dInf, vi) else vi
                in
                  IntInf.toInt (IntInf.max (zeroInf, IntInf.min (dInf, vi')))
                end
          val s = clampPos (startOpt, 0)
          val e = clampPos (stopOpt, d)
          val len =
            if e <= s then 0
            else IntInf.toInt (IntInf.+ (IntInf.div (IntInf.fromInt (e - s - 1), IntInf.fromInt step), oneInf))
        in
          (s, e, step, len)
        end
      else
        let
          val negOne = IntInf.fromInt ~1
          val dMinus1 = IntInf.fromInt (d - 1)
          fun clampNeg (NONE, def) = def
            | clampNeg (SOME v, _) =
                let
                  val vi = IntInf.fromInt v
                  val vi' = if IntInf.< (vi, zeroInf) then IntInf.+ (dInf, vi) else vi
                in
                  IntInf.toInt (IntInf.max (negOne, IntInf.min (dMinus1, vi')))
                end
          val s = clampNeg (startOpt, d - 1)
          val e = clampNeg (stopOpt, ~1)
          val absStepInf = IntInf.~ (IntInf.fromInt step)
          val len =
            if s <= e then 0
            else IntInf.toInt (IntInf.+ (IntInf.div (IntInf.fromInt (s - e - 1), absStepInf), oneInf))
        in
          (s, e, step, len)
        end
    end

  fun slice (t : 'a t, items : T.slice_item list) : 'a t =
    let
      val dt = #dtype t
      val sh = #shape t
      val r = List.length sh
      fun countAndEll ([], cnt, ellCnt) = (cnt, ellCnt)
        | countAndEll (T.NewAxis :: rest, cnt, ellCnt) = countAndEll (rest, cnt, ellCnt)
        | countAndEll (T.Ellipsis :: rest, cnt, ellCnt) = countAndEll (rest, cnt, ellCnt + 1)
        | countAndEll (_ :: rest, cnt, ellCnt) = countAndEll (rest, cnt + 1, ellCnt)
      val (consumed, ellCnt) = countAndEll (items, 0, 0)
      val () =
        if ellCnt > 1 then E.fail (E.InvalidOption, "slice: at most one Ellipsis allowed")
        else if consumed > r then
          E.fail (E.DimensionMismatch,
            ("slice: too many slice items (" ^ Int.toString consumed ^ ") for rank " ^ Int.toString r))
        else ()
      val missing = r - consumed
      fun expandItems ([], acc) =
            let
              val trailing = if ellCnt = 0 then List.tabulate (missing, fn _ => T.All) else []
            in
              List.rev acc @ trailing
            end
        | expandItems (T.Ellipsis :: rest, acc) =
            let
              val ell = List.tabulate (missing, fn _ => T.All)
            in
              expandItems (rest, List.rev ell @ acc)
            end
        | expandItems (it :: rest, acc) = expandItems (rest, it :: acc)
      val expanded = expandItems (items, [])
      val shapeArr = Vector.fromList sh
      fun buildMaps (_, [], acc) = List.rev acc
        | buildMaps (ax, T.NewAxis :: rest, acc) = buildMaps (ax, rest, MapNewAxis :: acc)
        | buildMaps (ax, T.All :: rest, acc) =
            buildMaps (ax + 1, rest, MapKeep (ax, Vector.sub (shapeArr, ax)) :: acc)
        | buildMaps (ax, T.Idx k :: rest, acc) =
            let
              val d = Vector.sub (shapeArr, ax)
              val k' = if k < 0 then d + k else k
              val () =
                if k' < 0 orelse k' >= d then
                  E.fail (E.IndexOutOfBounds,
                    ("slice: Idx " ^ Int.toString k ^ " out of bounds for axis "
                     ^ Int.toString ax ^ " of extent " ^ Int.toString d))
                else ()
            in
              buildMaps (ax + 1, rest, MapIdx (ax, k') :: acc)
            end
        | buildMaps (ax, T.Range {start, stop, step} :: rest, acc) =
            let
              val d = Vector.sub (shapeArr, ax)
              val (s, e, st, len) = resolveRange (d, start, stop, step)
            in
              buildMaps (ax + 1, rest, MapRange (ax, s, e, st, len) :: acc)
            end
        | buildMaps (ax, T.Ellipsis :: rest, acc) = buildMaps (ax, rest, acc)
      val maps = buildMaps (0, expanded, [])
      val outShape =
        List.mapPartial (fn MapKeep (_, d) => SOME d
                          | MapIdx _ => NONE
                          | MapRange (_, _, _, _, len) => SOME len
                          | MapNewAxis => SOME 1) maps
      val () = validateTensorShape L.default outShape
      val canonT = canonicalize t
      val (cs, st) =
        case #repr canonT of
          RCoo {coords, values, ...} => (coords, values)
        | _ => ([], S.empty dt)
      val n = S.length dt st
    in
      if n = 0 then empty dt outShape
      else
        let
          val coordArr = Vector.fromList cs
          val idxFilters =
            List.mapPartial (fn MapIdx (ax, k) => SOME (ax, k) | _ => NONE) maps
          val rangeFilters =
            List.mapPartial (fn MapRange (ax, s, e, stp, _) => SOME (ax, s, e, stp) | _ => NONE) maps
          fun matchEntry i =
            let
              fun chkIdx [] = true
                | chkIdx ((ax, k) :: rest) =
                    Vector.sub (Vector.sub (coordArr, ax), i) = k andalso chkIdx rest
              fun chkRng [] = true
                | chkRng ((ax, s, e, stp) :: rest) =
                    let
                      val c = Vector.sub (Vector.sub (coordArr, ax), i)
                      val ok =
                        if stp > 0 then
                          c >= s andalso c < e andalso (c - s) mod stp = 0
                        else
                          c <= s andalso c > e
                          andalso IntInf.mod (IntInf.fromInt (s - c), IntInf.~ (IntInf.fromInt stp)) = IntInf.fromInt 0
                    in
                      ok andalso chkRng rest
                    end
            in
              chkIdx idxFilters andalso chkRng rangeFilters
            end
          fun gather (i, acc) =
            if i >= n then List.rev acc
            else if matchEntry i then gather (i + 1, i :: acc)
            else gather (i + 1, acc)
          val kept = gather (0, [])
          val kNnz = List.length kept
        in
          if kNnz = 0 then empty dt outShape
          else
            let
              val keptVec = Vector.fromList kept
              fun makeCoordVec m =
                case m of
                  MapKeep (ax, _) =>
                    let val cv = Vector.sub (coordArr, ax)
                    in SOME (Vector.tabulate (kNnz, fn p => Vector.sub (cv, Vector.sub (keptVec, p)))) end
                | MapIdx _ => NONE
                | MapRange (ax, s, _, stp, _) =>
                    let val cv = Vector.sub (coordArr, ax)
                    in
                      if stp > 0 then
                        SOME (Vector.tabulate (kNnz, fn p => (Vector.sub (cv, Vector.sub (keptVec, p)) - s) div stp))
                      else
                        let
                          val absStp = IntInf.~ (IntInf.fromInt stp)
                        in
                          SOME (Vector.tabulate (kNnz, fn p =>
                            IntInf.toInt (IntInf.div (IntInf.fromInt (s - Vector.sub (cv, Vector.sub (keptVec, p))), absStp))))
                        end
                    end
                | MapNewAxis => SOME (Vector.tabulate (kNnz, fn _ => 0))
              val outCoords = List.mapPartial makeCoordVec maps
              val outVals = S.sliceIndices dt (st, kept)
              val hasNegStep =
                List.exists (fn MapRange (_, _, _, stp, _) => stp < 0 | _ => false) maps
              val outR = List.length outShape
              val outCanon =
                if not hasNegStep then isStrictlySortedCoo (outCoords, kNnz)
                else false
              val outT = {
                dtype = dt,
                shape = outShape,
                repr = RCoo {coords = outCoords, values = outVals, canonical = outCanon}
              }
            in
              if outCanon orelse outR = 0 then outT
              else canonicalize outT
            end
        end
    end

  fun permute (t : 'a t, axes : int list) : 'a t =
    let
      val dt = #dtype t
      val sh = #shape t
      val r = List.length sh
      val permVec = validatePermutation ("permute", r, axes)
      val shVec = Vector.fromList sh
      val newShape = List.tabulate (r, fn i => Vector.sub (shVec, Vector.sub (permVec, i)))
    in
      case #repr t of
        RCoo {coords, values, canonical} =>
          let
            val coordArr = Vector.fromList coords
            val newCoords = List.tabulate (r, fn i => Vector.sub (coordArr, Vector.sub (permVec, i)))
            val n = S.length dt values
            val newCanon = (isIdentityList axes andalso canonical) orelse n <= 1
          in
            {
              dtype = dt,
              shape = newShape,
              repr = RCoo {coords = newCoords, values = values, canonical = newCanon}
            }
          end
      | RCsf {modeOrder, levels, values} =>
          let
            val invArr = Array.array (r, 0)
            fun fillInv i =
              if i >= r then ()
              else (Array.update (invArr, Vector.sub (permVec, i), i); fillInv (i + 1))
            val () = fillInv 0
            val newOrder = List.map (fn m => Array.sub (invArr, m)) modeOrder
          in
            {
              dtype = dt,
              shape = newShape,
              repr = RCsf {modeOrder = newOrder, levels = levels, values = values}
            }
          end
    end

  (* ---- Unfold & Fold (Mode-n Matricization) ---- *)

  fun computeRemainingStrides (sh : int list, mode : int) : int * int vector =
    let
      val r = List.length sh
      val shArr = Vector.fromList sh
      val strides = Array.array (r, 0)
      fun loop (ax, curInf : IntInf.int) : IntInf.int =
        if ax < 0 then curInf
        else if ax = mode then loop (ax - 1, curInf)
        else
          let
            val d = Vector.sub (shArr, ax)
          in
            if IntInf.> (curInf, S.maxIntInf) then
              E.fail (E.LimitExceeded, "unfold/fold column dimension exceeds int range")
            else ();
            Array.update (strides, ax, IntInf.toInt curInf);
            loop (ax - 1, IntInf.* (curInf, IntInf.fromInt d))
          end
      val ncolsInf = loop (r - 1, IntInf.fromInt 1)
      val () =
        if IntInf.> (ncolsInf, IntInf.fromInt (#maxDim L.default)) orelse IntInf.> (ncolsInf, S.maxIntInf) then
          E.fail (E.LimitExceeded,
            ("unfold/fold column dimension " ^ IntInf.toString ncolsInf ^ " exceeds maxDim"))
        else ()
    in
      (IntInf.toInt ncolsInf, Array.vector strides)
    end

  fun unfold (mode : int) (t : 'a t) : 'a SparseMat.t =
    let
      val dt = #dtype t
      val sh = #shape t
      val r = List.length sh
      val () =
        if r = 0 then E.fail (E.DimensionMismatch, "unfold: requires rank >= 1")
        else if mode < 0 orelse mode >= r then
          E.fail (E.InvalidOption,
            ("unfold: mode " ^ Int.toString mode ^ " out of bounds [0, " ^ Int.toString r ^ ")"))
        else ()
      val nrows = List.nth (sh, mode)
      val (ncols, strides) = computeRemainingStrides (sh, mode)
      val canon = canonicalize t
      val (cs, st) =
        case #repr canon of
          RCoo {coords, values, ...} => (coords, values)
        | _ => ([], S.empty dt)
      val n = S.length dt st
    in
      if n = 0 then SparseMat.empty dt (nrows, ncols)
      else
        let
          val coordArr = Vector.fromList cs
          val rowVec = Vector.sub (coordArr, mode)
          val colArr = Array.array (n, 0)
          fun fillCol i =
            if i >= n then ()
            else
              let
                fun sumK (ax, acc) =
                  if ax >= r then acc
                  else if ax = mode then sumK (ax + 1, acc)
                  else
                    sumK (ax + 1,
                          acc + Vector.sub (Vector.sub (coordArr, ax), i) * Vector.sub (strides, ax))
              in
                Array.update (colArr, i, sumK (0, 0));
                fillCol (i + 1)
              end
          val () = fillCol 0
          val matCoo = SparseMat.fromCoo dt {
            rows = nrows,
            cols = ncols,
            rowIdx = rowVec,
            colIdx = Array.vector colArr,
            values = S.toVector dt st
          }
        in
          SparseMat.toCsr matCoo
        end
    end

  fun fold {mode : int, shape = sh : int list} (mat : 'a SparseMat.t) : 'a t =
    let
      val dt = SparseMat.dtype mat
      val () = validateTensorShape L.default sh
      val r = List.length sh
      val () =
        if r = 0 then E.fail (E.DimensionMismatch, "fold: requires rank >= 1")
        else if mode < 0 orelse mode >= r then
          E.fail (E.InvalidOption,
            ("fold: mode " ^ Int.toString mode ^ " out of bounds [0, " ^ Int.toString r ^ ")"))
        else ()
      val expectedRows = List.nth (sh, mode)
      val (expectedCols, strides) = computeRemainingStrides (sh, mode)
      val () =
        if SparseMat.rows mat <> expectedRows orelse SparseMat.cols mat <> expectedCols then
          E.fail (E.DimensionMismatch,
            ("fold: matrix shape (" ^ Int.toString (SparseMat.rows mat) ^ ", "
             ^ Int.toString (SparseMat.cols mat) ^ ") does not match unfolded shape ("
             ^ Int.toString expectedRows ^ ", " ^ Int.toString expectedCols ^ ")"))
        else ()
      val csr = SparseMat.toCsr mat
      val coo = SparseMat.toCoo csr
      val rVec = SparseMat.cooRows coo
      val cVec = SparseMat.cooCols coo
      val n = SparseMat.nnz coo
    in
      if n = 0 then empty dt sh
      else
        let
          val shVec = Vector.fromList sh
          val coordArrs = Array.tabulate (r, fn ax =>
            if ax = mode then Array.tabulate (n, fn i => Vector.sub (rVec, i))
            else Array.array (n, 0))
          val remAxes =
            List.filter (fn ax => ax <> mode) (List.tabulate (r, fn i => i))
          fun decodeEntry i =
            let
              val c0 = Vector.sub (cVec, i)
              fun dec (rem, []) = ()
                | dec (rem, ax :: rest) =
                    let
                      val st = Vector.sub (strides, ax)
                      val d = Vector.sub (shVec, ax)
                      val q = if st = 0 then 0 else rem div st
                      val q' = q mod d
                    in
                      Array.update (Array.sub (coordArrs, ax), i, q');
                      dec (if st = 0 then rem else rem mod st, rest)
                    end
            in
              dec (c0, remAxes)
            end
          fun loop i = if i >= n then () else (decodeEntry i; loop (i + 1))
          val () = loop 0
          val cs = List.tabulate (r, fn ax => Array.vector (Array.sub (coordArrs, ax)))
          val st = S.fromVector dt (SparseMat.values coo)
          val raw = {
            dtype = dt,
            shape = sh,
            repr = RCoo {coords = cs, values = st, canonical = (mode = 0)}
          }
        in
          if mode = 0 then raw else canonicalize raw
        end
    end

  (* ---- Sparse Tensor Arithmetic (Add, Scale, Hadamard) ---- *)

  fun scale (alpha : 'a, t : 'a t) : 'a t =
    let
      val dt = #dtype t
    in
      case #repr t of
        RCoo {coords, values, canonical} =>
          {dtype = dt, shape = #shape t,
           repr = RCoo {coords = coords, values = S.scaleStorage dt (alpha, values), canonical = canonical}}
      | RCsf {modeOrder, levels, values} =>
          {dtype = dt, shape = #shape t,
           repr = RCsf {modeOrder = modeOrder, levels = levels, values = S.scaleStorage dt (alpha, values)}}
    end

  fun mergeBinary (isHadamard : bool) (a : 'a t, b : 'a t) : 'a t =
    let
      val dt = #dtype a
      val () = S.checkSameDtype (dt, #dtype b)
      val shA = #shape a
      val shB = #shape b
      val () =
        if shA <> shB then
          E.fail (E.DimensionMismatch, "sparse tensor shapes do not match")
        else ()
      val r = List.length shA
      val ca = canonicalize a
      val cb = canonicalize b
      val (csA, stA) = case #repr ca of RCoo {coords, values, ...} => (coords, values) | _ => ([], S.empty dt)
      val (csB, stB) = case #repr cb of RCoo {coords, values, ...} => (coords, values) | _ => ([], S.empty dt)
      val nA = S.length dt stA
      val nB = S.length dt stB
    in
      if isHadamard andalso (nA = 0 orelse nB = 0) then empty dt shA
      else if not isHadamard andalso nA = 0 then cb
      else if not isHadamard andalso nB = 0 then ca
      else if r = 0 then
        let
          val ops = S.algOps dt
          val vA = if nA = 0 then #zero ops else S.sub dt (stA, 0)
          val vB = if nB = 0 then #zero ops else S.sub dt (stB, 0)
          val res = if isHadamard then #mul ops (vA, vB) else #add ops (vA, vB)
        in
          {dtype = dt, shape = [], repr = RCoo {coords = [], values = S.fromVector dt (Vector.fromList [res]), canonical = true}}
        end
      else
        let
          val arrA = Vector.fromList csA
          val arrB = Vector.fromList csB
          fun cmpAB (ia, ib) =
            let
              fun lp ax =
                if ax >= r then EQUAL
                else
                  let
                    val x = Vector.sub (Vector.sub (arrA, ax), ia)
                    val y = Vector.sub (Vector.sub (arrB, ax), ib)
                  in
                    if x < y then LESS else if x > y then GREATER else lp (ax + 1)
                  end
            in
              lp 0
            end
          val ops = S.algOps dt
          val addOp = #add ops
          val mulOp = #mul ops
          (* First pass: count output entries *)
          fun countLoop (ia, ib, cnt) =
            if ia >= nA andalso ib >= nB then cnt
            else if ia >= nA then if isHadamard then cnt else cnt + (nB - ib)
            else if ib >= nB then if isHadamard then cnt else cnt + (nA - ia)
            else
              case cmpAB (ia, ib) of
                LESS => countLoop (ia + 1, ib, if isHadamard then cnt else cnt + 1)
              | GREATER => countLoop (ia, ib + 1, if isHadamard then cnt else cnt + 1)
              | EQUAL => countLoop (ia + 1, ib + 1, cnt + 1)
          val outNnz = countLoop (0, 0, 0)
          val () = S.validateNnz L.default outNnz
        in
          if outNnz = 0 then empty dt shA
          else
            let
              val outCoords = Array.tabulate (r, fn _ => Array.array (outNnz, 0))
              fun emitCoordA (dst, ia) =
                let
                  fun w ax =
                    if ax >= r then ()
                    else (Array.update (Array.sub (outCoords, ax), dst, Vector.sub (Vector.sub (arrA, ax), ia));
                          w (ax + 1))
                in w 0 end
              fun emitCoordB (dst, ib) =
                let
                  fun w ax =
                    if ax >= r then ()
                    else (Array.update (Array.sub (outCoords, ax), dst, Vector.sub (Vector.sub (arrB, ax), ib));
                          w (ax + 1))
                in w 0 end
              val outVals =
                case (D.id dt, stA, stB) of
                  (D.F64, S.SReal64 rvA, S.SReal64 rvB) =>
                    let
                      val arr = RealArray.array (outNnz, 0.0)
                      fun lp (ia, ib, dst) =
                        if ia >= nA andalso ib >= nB then ()
                        else if ia >= nA then
                          if isHadamard then ()
                          else (emitCoordB (dst, ib); RealArray.update (arr, dst, RealVector.sub (rvB, ib)); lp (ia, ib + 1, dst + 1))
                        else if ib >= nB then
                          if isHadamard then ()
                          else (emitCoordA (dst, ia); RealArray.update (arr, dst, RealVector.sub (rvA, ia)); lp (ia + 1, ib, dst + 1))
                        else
                          case cmpAB (ia, ib) of
                            LESS =>
                              if isHadamard then lp (ia + 1, ib, dst)
                              else (emitCoordA (dst, ia); RealArray.update (arr, dst, RealVector.sub (rvA, ia)); lp (ia + 1, ib, dst + 1))
                          | GREATER =>
                              if isHadamard then lp (ia, ib + 1, dst)
                              else (emitCoordB (dst, ib); RealArray.update (arr, dst, RealVector.sub (rvB, ib)); lp (ia, ib + 1, dst + 1))
                          | EQUAL =>
                              let
                                val va = RealVector.sub (rvA, ia)
                                val vb = RealVector.sub (rvB, ib)
                                val v = if isHadamard then va * vb else va + vb
                              in
                                emitCoordA (dst, ia);
                                RealArray.update (arr, dst, v);
                                lp (ia + 1, ib + 1, dst + 1)
                              end
                      val () = lp (0, 0, 0)
                    in
                      S.SReal64 (RealArray.vector arr)
                    end
                | _ =>
                    let
                      val outMut = S.mutZero dt outNnz
                      val arr = Array.array (outNnz, #zero ops)
                      val _ = outMut
                      fun lp (ia, ib, dst) =
                        if ia >= nA andalso ib >= nB then ()
                        else if ia >= nA then
                          if isHadamard then ()
                          else (emitCoordB (dst, ib); Array.update (arr, dst, S.sub dt (stB, ib)); lp (ia, ib + 1, dst + 1))
                        else if ib >= nB then
                          if isHadamard then ()
                          else (emitCoordA (dst, ia); Array.update (arr, dst, S.sub dt (stA, ia)); lp (ia + 1, ib, dst + 1))
                        else
                          case cmpAB (ia, ib) of
                            LESS =>
                              if isHadamard then lp (ia + 1, ib, dst)
                              else (emitCoordA (dst, ia); Array.update (arr, dst, S.sub dt (stA, ia)); lp (ia + 1, ib, dst + 1))
                          | GREATER =>
                              if isHadamard then lp (ia, ib + 1, dst)
                              else (emitCoordB (dst, ib); Array.update (arr, dst, S.sub dt (stB, ib)); lp (ia, ib + 1, dst + 1))
                          | EQUAL =>
                              let
                                val va = S.sub dt (stA, ia)
                                val vb = S.sub dt (stB, ib)
                                val v = if isHadamard then mulOp (va, vb) else addOp (va, vb)
                              in
                                emitCoordA (dst, ia);
                                Array.update (arr, dst, v);
                                lp (ia + 1, ib + 1, dst + 1)
                              end
                      val () = lp (0, 0, 0)
                    in
                      S.fromVector dt (Array.vector arr)
                    end
              val cs = List.tabulate (r, fn ax => Array.vector (Array.sub (outCoords, ax)))
            in
              {dtype = dt, shape = shA, repr = RCoo {coords = cs, values = outVals, canonical = true}}
            end
        end
    end

  fun add (a : 'a t, b : 'a t) : 'a t = mergeBinary false (a, b)
  fun hadamard (a : 'a t, b : 'a t) : 'a t = mergeBinary true (a, b)

  (* ---- Tensor-Times-Vector (`ttv`) ---- *)

  fun ttv {mode : int} (t : 'a t, v : 'a T.t) : 'a t =
    let
      val dt = #dtype t
      val () = S.checkSameDtype (dt, T.dtype v)
      val sh = #shape t
      val r = List.length sh
      val () =
        if r = 0 then E.fail (E.DimensionMismatch, "ttv: requires tensor rank >= 1")
        else if mode < 0 orelse mode >= r then
          E.fail (E.InvalidOption,
            ("ttv: mode " ^ Int.toString mode ^ " out of bounds [0, " ^ Int.toString r ^ ")"))
        else ()
      val dimMode = List.nth (sh, mode)
      val () =
        if T.rank v <> 1 orelse T.dim (v, 0) <> dimMode then
          E.fail (E.DimensionMismatch,
            ("ttv: vector must be 1-D of length " ^ Int.toString dimMode))
        else ()
      fun dropNth (_, []) = []
        | dropNth (i, x :: rest) = if i = mode then rest else x :: dropNth (i + 1, rest)
      val outShape = dropNth (0, sh)
      val canon = canonicalize t
      val (cs, st) =
        case #repr canon of
          RCoo {coords, values, ...} => (coords, values)
        | _ => ([], S.empty dt)
      val n = S.length dt st
    in
      if n = 0 then empty dt outShape
      else
        let
          val coordArr = Vector.fromList cs
          val modeVec = Vector.sub (coordArr, mode)
          val vc = T.contiguous v
          val vSt = S.fromTensorFlat vc
          val outValsSt =
            case (D.id dt, st, vSt) of
              (D.F64, S.SReal64 rvT, S.SReal64 rvV) =>
                S.SReal64 (RealVector.tabulate (n, fn i =>
                  RealVector.sub (rvT, i) * RealVector.sub (rvV, Vector.sub (modeVec, i))))
            | _ =>
                let
                  val ops = S.algOps dt
                  val mulOp = #mul ops
                in
                  S.fromVector dt (Vector.tabulate (n, fn i =>
                    mulOp (S.sub dt (st, i), S.sub dt (vSt, Vector.sub (modeVec, i)))))
                end
          val remCoords = dropNth (0, cs)
          val outR = r - 1
          val idOrder = Vector.tabulate (outR, fn i => i)
          val (mergedC, mergedV) = sortAndMerge dt outR remCoords outValsSt idOrder
        in
          {
            dtype = dt,
            shape = outShape,
            repr = RCoo {coords = mergedC, values = mergedV, canonical = true}
          }
        end
    end

  (* ---- Tensor-Times-Matrix (`ttm`) ---- *)

  fun ttm {mode : int} (t : 'a t, u : 'a T.t) : 'a t =
    let
      val dt = #dtype t
      val () = S.checkSameDtype (dt, T.dtype u)
      val sh = #shape t
      val r = List.length sh
      val () =
        if r = 0 then E.fail (E.DimensionMismatch, "ttm: requires tensor rank >= 1")
        else if mode < 0 orelse mode >= r then
          E.fail (E.InvalidOption,
            ("ttm: mode " ^ Int.toString mode ^ " out of bounds [0, " ^ Int.toString r ^ ")"))
        else ()
      val dimMode = List.nth (sh, mode)
      val (jDim, kDim) =
        case T.shape u of
          [j, k] => (j, k)
        | _ => E.fail (E.DimensionMismatch, "ttm: matrix U must be rank-2 [J, I_mode]")
      val () =
        if kDim <> dimMode then
          E.fail (E.DimensionMismatch,
            ("ttm: U columns " ^ Int.toString kDim ^ " != tensor mode extent " ^ Int.toString dimMode))
        else ()
      val () = S.validateDim L.default "ttm output extent" jDim
      val outShape = List.tabulate (r, fn ax => if ax = mode then jDim else List.nth (sh, ax))
      val canon = canonicalize t
      val (cs, st) =
        case #repr canon of
          RCoo {coords, values, ...} => (coords, values)
        | _ => ([], S.empty dt)
      val n = S.length dt st
    in
      if n = 0 orelse jDim = 0 then empty dt outShape
      else
        let
          val coordArr = Vector.fromList cs
          val remAxes = List.filter (fn ax => ax <> mode) (List.tabulate (r, fn i => i))
          val remOrder = Vector.fromList remAxes
          val perm = sortPermByOrder (coordArr, remOrder, n)
          val modeVec = Vector.sub (coordArr, mode)
          val uc = T.contiguous u
          val uSt = S.fromTensorFlat uc
          val ops = S.algOps dt
          val addOp = #add ops
          val mulOp = #mul ops
          val isZeroOp = #isZero ops
          fun sameFiber (i, j) =
            compareIndicesAt (coordArr, remOrder, i, j) = EQUAL
          (* Collect fiber spans [lo, hi) in `perm` *)
          fun collectFibers (k, acc) =
            if k >= n then List.rev acc
            else
              let
                val idx0 = Array.sub (perm, k)
                fun findEnd p =
                  if p < n andalso sameFiber (idx0, Array.sub (perm, p)) then findEnd (p + 1)
                  else p
                val kEnd = findEnd (k + 1)
              in
                collectFibers (kEnd, (k, kEnd) :: acc)
              end
          val fibers = collectFibers (0, [])
          val outCoordAcc = Array.tabulate (r, fn _ => ref ([] : int list))
          val outValAcc = ref ([] : 'a list)
          val outF64Acc = ref ([] : real list)
          val outNnzRef = ref 0
          val maxNnzLim = #maxNnz L.default
          fun pushCoords (repIdx : int, j : int) : unit =
            let
              val nextN = !outNnzRef + 1
              val () =
                if nextN > maxNnzLim then
                  E.fail (E.LimitExceeded,
                    ("ttm nnz " ^ Int.toString nextN ^ " exceeds maxNnz " ^ Int.toString maxNnzLim))
                else ()
              fun pushAx ax =
                if ax >= r then ()
                else
                  let
                    val c = if ax = mode then j else Vector.sub (Vector.sub (coordArr, ax), repIdx)
                    val rRef = Array.sub (outCoordAcc, ax)
                  in
                    rRef := c :: !rRef;
                    pushAx (ax + 1)
                  end
            in
              pushAx 0;
              outNnzRef := nextN
            end
          fun emitEntry (repIdx : int, j : int, v : 'a) : unit =
            (pushCoords (repIdx, j);
             outValAcc := v :: !outValAcc)
          fun emitF64Entry (repIdx : int, j : int, v : real) : unit =
            (pushCoords (repIdx, j);
             outF64Acc := v :: !outF64Acc)
        in
          case (D.id dt, st, uSt) of
            (D.F64, S.SReal64 rvT, S.SReal64 rvU) =>
              let
                fun doFiber (lo, hi) =
                  let
                    val repIdx = Array.sub (perm, lo)
                    fun doRow j =
                      if j >= jDim then ()
                      else
                        let
                          val uOff = j * dimMode
                          fun sumP (p, acc) =
                            if p >= hi then acc
                            else
                              let
                                val idx = Array.sub (perm, p)
                                val im = Vector.sub (modeVec, idx)
                              in
                                sumP (p + 1, acc + RealVector.sub (rvT, idx) * RealVector.sub (rvU, uOff + im))
                              end
                          val res = sumP (lo, 0.0)
                        in
                          if not (Real.== (res, 0.0)) then
                            emitF64Entry (repIdx, j, res)
                          else ();
                          doRow (j + 1)
                        end
                  in
                    doRow 0
                  end
                val () = List.app doFiber fibers
              in
                if !outNnzRef = 0 then empty dt outShape
                else
                  let
                    val outCs = List.tabulate (r, fn ax =>
                      Vector.fromList (List.rev (!(Array.sub (outCoordAcc, ax)))))
                    val rvOut = RealVector.fromList (List.rev (!outF64Acc))
                    val outVs = S.SReal64 rvOut
                    val idOrder = Vector.tabulate (r, fn i => i)
                    val (mc, mv) = sortAndMerge dt r outCs outVs idOrder
                  in
                    {dtype = dt, shape = outShape, repr = RCoo {coords = mc, values = mv, canonical = true}}
                  end
              end
          | _ =>
              let
                fun doFiber (lo, hi) =
                  let
                    val repIdx = Array.sub (perm, lo)
                    fun doRow j =
                      if j >= jDim then ()
                      else
                        let
                          val uOff = j * dimMode
                          fun sumP (p, acc) =
                            if p >= hi then acc
                            else
                              let
                                val idx = Array.sub (perm, p)
                                val im = Vector.sub (modeVec, idx)
                              in
                                sumP (p + 1, addOp (acc, mulOp (S.sub dt (st, idx), S.sub dt (uSt, uOff + im))))
                              end
                          val res = sumP (lo, #zero ops)
                        in
                          if not (isZeroOp res) then emitEntry (repIdx, j, res) else ();
                          doRow (j + 1)
                        end
                  in
                    doRow 0
                  end
                val () = List.app doFiber fibers
              in
                if !outNnzRef = 0 then empty dt outShape
                else
                  let
                    val outCs = List.tabulate (r, fn ax =>
                      Vector.fromList (List.rev (!(Array.sub (outCoordAcc, ax)))))
                    val outVs = S.fromList dt (List.rev (!outValAcc))
                    val idOrder = Vector.tabulate (r, fn i => i)
                    val (mc, mv) = sortAndMerge dt r outCs outVs idOrder
                  in
                    {dtype = dt, shape = outShape, repr = RCoo {coords = mc, values = mv, canonical = true}}
                  end
              end
        end
    end

  (* ---- MTTKRP (with CSF Fiber-Level Product Caching) ---- *)

  fun mttkrp {mode : int} (t : 'a t, factors : 'a T.t list) : 'a T.t =
    let
      val dt = #dtype t
      val sh = #shape t
      val r = List.length sh
      val () =
        if r = 0 then E.fail (E.DimensionMismatch, "mttkrp: requires tensor rank >= 1")
        else if mode < 0 orelse mode >= r then
          E.fail (E.InvalidOption,
            ("mttkrp: mode " ^ Int.toString mode ^ " out of bounds [0, " ^ Int.toString r ^ ")"))
        else if List.length factors <> r then
          E.fail (E.DimensionMismatch,
            ("mttkrp: expected " ^ Int.toString r ^ " factor matrices, got "
             ^ Int.toString (List.length factors)))
        else ()
      val shArr = Vector.fromList sh
      val rRankRef = ref (~1 : int)
      fun checkFactors (_, []) = ()
        | checkFactors (k, fk :: rest) =
            if r > 1 andalso k = mode then
              checkFactors (k + 1, rest)
            else
              let
                val () = S.checkSameDtype (dt, T.dtype fk)
                val (rowsF, colsF) =
                  case T.shape fk of
                    [nr, nc] => (nr, nc)
                  | _ =>
                      E.fail (E.DimensionMismatch,
                        ("mttkrp: factor " ^ Int.toString k ^ " must be rank-2 [dim_k, R]"))
                val expectedRows = Vector.sub (shArr, k)
                val () =
                  if rowsF <> expectedRows then
                    E.fail (E.DimensionMismatch,
                      ("mttkrp: factor " ^ Int.toString k ^ " rows " ^ Int.toString rowsF
                       ^ " != tensor extent " ^ Int.toString expectedRows))
                  else ()
                val () =
                  if !rRankRef < 0 then rRankRef := colsF
                  else if !rRankRef <> colsF then
                    E.fail (E.DimensionMismatch,
                      ("mttkrp: factor " ^ Int.toString k ^ " rank " ^ Int.toString colsF
                       ^ " != " ^ Int.toString (!rRankRef)))
                  else ()
              in
                checkFactors (k + 1, rest)
              end
      val () = checkFactors (0, factors)
      val rankR = !rRankRef
      val dimMode = Vector.sub (shArr, mode)
      val _ = validateDenseTensorLimits L.default dt [dimMode, rankR]
      val n = nnz t
    in
      if n = 0 orelse dimMode = 0 orelse rankR = 0 then
        T.zeros dt [dimMode, rankR]
      else
        let
          val _ = validateDenseTensorLimits L.default dt [r, rankR]
          val factorStores = Vector.fromList (List.tabulate (r, fn k =>
            if r > 1 andalso k = mode then S.empty dt
            else S.fromTensorFlat (T.contiguous (List.nth (factors, k)))))
        in
          case (D.id dt, #repr t) of
            (D.F64, RCsf {modeOrder, levels, values = S.SReal64 rvX}) =>
              let
                val fRvs = Vector.tabulate (r, fn k =>
                  if r > 1 andalso k = mode then RealVector.fromList []
                  else S.toRealVector dt (Vector.sub (factorStores, k)))
                val lvlArr = Vector.fromList levels
                val modeArr = Vector.fromList modeOrder
                fun findTargetLevel l =
                  if l >= r then 0
                  else if Vector.sub (modeArr, l) = mode then l
                  else findTargetLevel (l + 1)
                val targetLvl = findTargetLevel 0
                val outArr = RealArray.array (dimMode * rankR, 0.0)
                val cache = RealArray.array (r * rankR, 1.0)
                val subAcc = RealArray.array (rankR, 0.0)

                fun walkSubtree (sl : int, lo : int, hi : int) : unit =
                  let
                    val {fids, ...} = Vector.sub (lvlArr, sl)
                    val m = Vector.sub (modeArr, sl)
                    val fv = Vector.sub (fRvs, m)
                  in
                    if sl = r - 1 then
                      if sl = targetLvl + 1 then
                        let
                          fun lp j =
                            if j >= hi then ()
                            else
                              let
                                val v = RealVector.sub (rvX, j)
                                val fOff = Vector.sub (fids, j) * rankR
                                fun upS s =
                                  if s >= rankR then ()
                                  else (RealArray.update (subAcc, s,
                                          RealArray.sub (subAcc, s) + v * RealVector.sub (fv, fOff + s));
                                        upS (s + 1))
                              in
                                upS 0;
                                lp (j + 1)
                              end
                        in
                          lp lo
                        end
                      else
                        let
                          val prevBase = (sl - 1) * rankR
                          fun lp j =
                            if j >= hi then ()
                            else
                              let
                                val v = RealVector.sub (rvX, j)
                                val fOff = Vector.sub (fids, j) * rankR
                                fun upS s =
                                  if s >= rankR then ()
                                  else (RealArray.update (subAcc, s,
                                          RealArray.sub (subAcc, s)
                                          + v * RealArray.sub (cache, prevBase + s) * RealVector.sub (fv, fOff + s));
                                        upS (s + 1))
                              in
                                upS 0;
                                lp (j + 1)
                              end
                        in
                          lp lo
                        end
                    else
                      let
                        val {fptr = childPtr, ...} = Vector.sub (lvlArr, sl + 1)
                        val curBase = sl * rankR
                        val prevBase = (sl - 1) * rankR
                        fun lp j =
                          if j >= hi then ()
                          else
                            let
                              val fOff = Vector.sub (fids, j) * rankR
                              val () =
                                if sl = targetLvl + 1 then
                                  let
                                    fun cpS s =
                                      if s >= rankR then ()
                                      else (RealArray.update (cache, curBase + s, RealVector.sub (fv, fOff + s));
                                            cpS (s + 1))
                                  in cpS 0 end
                                else
                                  let
                                    fun mulS s =
                                      if s >= rankR then ()
                                      else (RealArray.update (cache, curBase + s,
                                              RealArray.sub (cache, prevBase + s) * RealVector.sub (fv, fOff + s));
                                            mulS (s + 1))
                                  in mulS 0 end
                            in
                              walkSubtree (sl + 1, Vector.sub (childPtr, j), Vector.sub (childPtr, j + 1));
                              lp (j + 1)
                            end
                      in
                        lp lo
                      end
                  end

                fun walkTop (l : int, lo : int, hi : int) : unit =
                  let
                    val {fids, ...} = Vector.sub (lvlArr, l)
                  in
                    if l = targetLvl then
                      if l = r - 1 then
                        let
                          fun lp j =
                            if j >= hi then ()
                            else
                              let
                                val outOff = Vector.sub (fids, j) * rankR
                                val v = RealVector.sub (rvX, j)
                              in
                                if l = 0 then
                                  let
                                    fun upS s =
                                      if s >= rankR then ()
                                      else (RealArray.update (outArr, outOff + s,
                                              RealArray.sub (outArr, outOff + s) + v);
                                            upS (s + 1))
                                  in upS 0 end
                                else
                                  let
                                    val prevBase = (l - 1) * rankR
                                    fun upS s =
                                      if s >= rankR then ()
                                      else (RealArray.update (outArr, outOff + s,
                                              RealArray.sub (outArr, outOff + s)
                                              + v * RealArray.sub (cache, prevBase + s));
                                            upS (s + 1))
                                  in upS 0 end;
                                lp (j + 1)
                              end
                        in
                          lp lo
                        end
                      else
                        let
                          val {fptr = childPtr, ...} = Vector.sub (lvlArr, l + 1)
                          fun lp j =
                            if j >= hi then ()
                            else
                              let
                                val outOff = Vector.sub (fids, j) * rankR
                                fun clr s =
                                  if s >= rankR then ()
                                  else (RealArray.update (subAcc, s, 0.0); clr (s + 1))
                                val () = clr 0
                                val () = walkSubtree (l + 1, Vector.sub (childPtr, j), Vector.sub (childPtr, j + 1))
                              in
                                if l = 0 then
                                  let
                                    fun upS s =
                                      if s >= rankR then ()
                                      else (RealArray.update (outArr, outOff + s,
                                              RealArray.sub (outArr, outOff + s) + RealArray.sub (subAcc, s));
                                            upS (s + 1))
                                  in upS 0 end
                                else
                                  let
                                    val prevBase = (l - 1) * rankR
                                    fun upS s =
                                      if s >= rankR then ()
                                      else (RealArray.update (outArr, outOff + s,
                                              RealArray.sub (outArr, outOff + s)
                                              + RealArray.sub (cache, prevBase + s) * RealArray.sub (subAcc, s));
                                            upS (s + 1))
                                  in upS 0 end;
                                lp (j + 1)
                              end
                        in
                          lp lo
                        end
                    else
                      let
                        val m = Vector.sub (modeArr, l)
                        val fv = Vector.sub (fRvs, m)
                        val {fptr = childPtr, ...} = Vector.sub (lvlArr, l + 1)
                        val curBase = l * rankR
                        val prevBase = (l - 1) * rankR
                        fun lp j =
                          if j >= hi then ()
                          else
                            let
                              val fOff = Vector.sub (fids, j) * rankR
                              val () =
                                if l = 0 then
                                  let
                                    fun cpS s =
                                      if s >= rankR then ()
                                      else (RealArray.update (cache, curBase + s, RealVector.sub (fv, fOff + s));
                                            cpS (s + 1))
                                  in cpS 0 end
                                else
                                  let
                                    fun mulS s =
                                      if s >= rankR then ()
                                      else (RealArray.update (cache, curBase + s,
                                              RealArray.sub (cache, prevBase + s) * RealVector.sub (fv, fOff + s));
                                            mulS (s + 1))
                                  in mulS 0 end
                            in
                              walkTop (l + 1, Vector.sub (childPtr, j), Vector.sub (childPtr, j + 1));
                              lp (j + 1)
                            end
                      in
                        lp lo
                      end
                  end
                val {fptr = rootPtr, ...} = Vector.sub (lvlArr, 0)
                val () = walkTop (0, Vector.sub (rootPtr, 0), Vector.sub (rootPtr, 1))
              in
                DT.unpackExn dt (DT.F64 (T.fromRealVector ([dimMode, rankR], RealArray.vector outArr)))
              end
          | (D.F64, RCoo {coords = cs, values = S.SReal64 rvX, ...}) =>
              let
                val fRvs = Vector.tabulate (r, fn k =>
                  if r > 1 andalso k = mode then RealVector.fromList []
                  else S.toRealVector dt (Vector.sub (factorStores, k)))
                val coordArr = Vector.fromList cs
                val modeVec = Vector.sub (coordArr, mode)
                val otherAxes = Vector.fromList (List.filter (fn k => k <> mode) (List.tabulate (r, fn i => i)))
                val numOther = Vector.length otherAxes
                val outArr = RealArray.array (dimMode * rankR, 0.0)
                val tmp = RealArray.array (rankR, 0.0)
                fun loop i =
                  if i >= n then ()
                  else
                    let
                      val v = RealVector.sub (rvX, i)
                      val outOff = Vector.sub (modeVec, i) * rankR
                      fun initS s =
                        if s >= rankR then ()
                        else (RealArray.update (tmp, s, v); initS (s + 1))
                      val () = initS 0
                      fun prodOther mIdx =
                        if mIdx >= numOther then ()
                        else
                          let
                            val ax = Vector.sub (otherAxes, mIdx)
                            val fv = Vector.sub (fRvs, ax)
                            val fOff = Vector.sub (Vector.sub (coordArr, ax), i) * rankR
                            fun mulS s =
                              if s >= rankR then ()
                              else (RealArray.update (tmp, s,
                                      RealArray.sub (tmp, s) * RealVector.sub (fv, fOff + s));
                                    mulS (s + 1))
                          in
                            mulS 0;
                            prodOther (mIdx + 1)
                          end
                      val () = prodOther 0
                      fun addOut s =
                        if s >= rankR then ()
                        else (RealArray.update (outArr, outOff + s,
                                RealArray.sub (outArr, outOff + s) + RealArray.sub (tmp, s));
                              addOut (s + 1))
                    in
                      addOut 0;
                      loop (i + 1)
                    end
                val () = loop 0
              in
                DT.unpackExn dt (DT.F64 (T.fromRealVector ([dimMode, rankR], RealArray.vector outArr)))
              end
          | (_, RCsf {modeOrder, levels, values = stX}) =>
              let
                val ops = S.algOps dt
                val addOp = #add ops
                val mulOp = #mul ops
                val lvlArr = Vector.fromList levels
                val modeArr = Vector.fromList modeOrder
                fun findTargetLevel l =
                  if l >= r then 0
                  else if Vector.sub (modeArr, l) = mode then l
                  else findTargetLevel (l + 1)
                val targetLvl = findTargetLevel 0
                val outArr = Array.array (dimMode * rankR, #zero ops)
                val cache = Array.array (r * rankR, #one ops)
                val subAcc = Array.array (rankR, #zero ops)

                fun walkSubtree (sl : int, lo : int, hi : int) : unit =
                  let
                    val {fids, ...} = Vector.sub (lvlArr, sl)
                    val m = Vector.sub (modeArr, sl)
                    val fs = Vector.sub (factorStores, m)
                  in
                    if sl = r - 1 then
                      let
                        val prevBase = (sl - 1) * rankR
                        fun lp j =
                          if j >= hi then ()
                          else
                            let
                              val v = S.sub dt (stX, j)
                              val fOff = Vector.sub (fids, j) * rankR
                              fun upS s =
                                if s >= rankR then ()
                                else
                                  let
                                    val fv = S.sub dt (fs, fOff + s)
                                    val prod =
                                      if sl = targetLvl + 1 then mulOp (v, fv)
                                      else mulOp (v, mulOp (Array.sub (cache, prevBase + s), fv))
                                  in
                                    Array.update (subAcc, s, addOp (Array.sub (subAcc, s), prod));
                                    upS (s + 1)
                                  end
                            in
                              upS 0;
                              lp (j + 1)
                            end
                      in
                        lp lo
                      end
                    else
                      let
                        val {fptr = childPtr, ...} = Vector.sub (lvlArr, sl + 1)
                        val curBase = sl * rankR
                        val prevBase = (sl - 1) * rankR
                        fun lp j =
                          if j >= hi then ()
                          else
                            let
                              val fOff = Vector.sub (fids, j) * rankR
                              fun updS s =
                                if s >= rankR then ()
                                else
                                  let
                                    val fv = S.sub dt (fs, fOff + s)
                                    val v' =
                                      if sl = targetLvl + 1 then fv
                                      else mulOp (Array.sub (cache, prevBase + s), fv)
                                  in
                                    Array.update (cache, curBase + s, v');
                                    updS (s + 1)
                                  end
                            in
                              updS 0;
                              walkSubtree (sl + 1, Vector.sub (childPtr, j), Vector.sub (childPtr, j + 1));
                              lp (j + 1)
                            end
                      in
                        lp lo
                      end
                  end

                fun walkTop (l : int, lo : int, hi : int) : unit =
                  let
                    val {fids, ...} = Vector.sub (lvlArr, l)
                  in
                    if l = targetLvl then
                      if l = r - 1 then
                        let
                          val prevBase = (l - 1) * rankR
                          fun lp j =
                            if j >= hi then ()
                            else
                              let
                                val outOff = Vector.sub (fids, j) * rankR
                                val v = S.sub dt (stX, j)
                                fun upS s =
                                  if s >= rankR then ()
                                  else
                                    let
                                      val term =
                                        if l = 0 then v
                                        else mulOp (v, Array.sub (cache, prevBase + s))
                                    in
                                      Array.update (outArr, outOff + s, addOp (Array.sub (outArr, outOff + s), term));
                                      upS (s + 1)
                                    end
                              in
                                upS 0;
                                lp (j + 1)
                              end
                        in
                          lp lo
                        end
                      else
                        let
                          val {fptr = childPtr, ...} = Vector.sub (lvlArr, l + 1)
                          val prevBase = (l - 1) * rankR
                          fun lp j =
                            if j >= hi then ()
                            else
                              let
                                val outOff = Vector.sub (fids, j) * rankR
                                fun clr s =
                                  if s >= rankR then ()
                                  else (Array.update (subAcc, s, #zero ops); clr (s + 1))
                                val () = clr 0
                                val () = walkSubtree (l + 1, Vector.sub (childPtr, j), Vector.sub (childPtr, j + 1))
                                fun upS s =
                                  if s >= rankR then ()
                                  else
                                    let
                                      val term =
                                        if l = 0 then Array.sub (subAcc, s)
                                        else mulOp (Array.sub (cache, prevBase + s), Array.sub (subAcc, s))
                                    in
                                      Array.update (outArr, outOff + s, addOp (Array.sub (outArr, outOff + s), term));
                                      upS (s + 1)
                                    end
                              in
                                upS 0;
                                lp (j + 1)
                              end
                        in
                          lp lo
                        end
                    else
                      let
                        val m = Vector.sub (modeArr, l)
                        val fs = Vector.sub (factorStores, m)
                        val {fptr = childPtr, ...} = Vector.sub (lvlArr, l + 1)
                        val curBase = l * rankR
                        val prevBase = (l - 1) * rankR
                        fun lp j =
                          if j >= hi then ()
                          else
                            let
                              val fOff = Vector.sub (fids, j) * rankR
                              fun updS s =
                                if s >= rankR then ()
                                else
                                  let
                                    val fv = S.sub dt (fs, fOff + s)
                                    val v' = if l = 0 then fv else mulOp (Array.sub (cache, prevBase + s), fv)
                                  in
                                    Array.update (cache, curBase + s, v');
                                    updS (s + 1)
                                  end
                            in
                              updS 0;
                              walkTop (l + 1, Vector.sub (childPtr, j), Vector.sub (childPtr, j + 1));
                              lp (j + 1)
                            end
                      in
                        lp lo
                      end
                  end
                val {fptr = rootPtr, ...} = Vector.sub (lvlArr, 0)
                val () = walkTop (0, Vector.sub (rootPtr, 0), Vector.sub (rootPtr, 1))
              in
                T.fromVector dt ([dimMode, rankR], Array.vector outArr)
              end
          | (_, RCoo {coords = cs, values = stX, ...}) =>
              let
                val ops = S.algOps dt
                val addOp = #add ops
                val mulOp = #mul ops
                val coordArr = Vector.fromList cs
                val modeVec = Vector.sub (coordArr, mode)
                val otherAxes = Vector.fromList (List.filter (fn k => k <> mode) (List.tabulate (r, fn i => i)))
                val numOther = Vector.length otherAxes
                val outArr = Array.array (dimMode * rankR, #zero ops)
                val tmp = Array.array (rankR, #zero ops)
                fun loop i =
                  if i >= n then ()
                  else
                    let
                      val v = S.sub dt (stX, i)
                      val outOff = Vector.sub (modeVec, i) * rankR
                      fun initS s = if s >= rankR then () else (Array.update (tmp, s, v); initS (s + 1))
                      val () = initS 0
                      fun prodOther mIdx =
                        if mIdx >= numOther then ()
                        else
                          let
                            val ax = Vector.sub (otherAxes, mIdx)
                            val fs = Vector.sub (factorStores, ax)
                            val fOff = Vector.sub (Vector.sub (coordArr, ax), i) * rankR
                            fun mulS s =
                              if s >= rankR then ()
                              else (Array.update (tmp, s, mulOp (Array.sub (tmp, s), S.sub dt (fs, fOff + s)));
                                    mulS (s + 1))
                          in
                            mulS 0;
                            prodOther (mIdx + 1)
                          end
                      val () = prodOther 0
                      fun addOut s =
                        if s >= rankR then ()
                        else (Array.update (outArr, outOff + s,
                                addOp (Array.sub (outArr, outOff + s), Array.sub (tmp, s)));
                              addOut (s + 1))
                    in
                      addOut 0;
                      loop (i + 1)
                    end
                val () = loop 0
              in
                T.fromVector dt ([dimMode, rankR], Array.vector outArr)
              end
        end
    end

  (* ---- Contractions (`contract` and `contractDense`) ---- *)

  fun validateContractAxes (shA : int list, shB : int list, axesA : int list, axesB : int list)
      : int list * int list =
    let
      val rA = List.length shA
      val rB = List.length shB
      val () =
        if List.length axesA <> List.length axesB then
          E.fail (E.DimensionMismatch,
            ("contract: axesA length " ^ Int.toString (List.length axesA)
             ^ " != axesB length " ^ Int.toString (List.length axesB)))
        else ()
      val seenA = Array.array (rA, false)
      val seenB = Array.array (rB, false)
      val shArrA = Vector.fromList shA
      val shArrB = Vector.fromList shB
      fun chk ([], []) = ()
        | chk (a :: ra, b :: rb) =
            (if a < 0 orelse a >= rA then
               E.fail (E.InvalidOption, ("contract: axisA " ^ Int.toString a ^ " out of bounds"))
             else if b < 0 orelse b >= rB then
               E.fail (E.InvalidOption, ("contract: axisB " ^ Int.toString b ^ " out of bounds"))
             else if Array.sub (seenA, a) then
               E.fail (E.InvalidOption, ("contract: duplicate axisA " ^ Int.toString a))
             else if Array.sub (seenB, b) then
               E.fail (E.InvalidOption, ("contract: duplicate axisB " ^ Int.toString b))
             else if Vector.sub (shArrA, a) <> Vector.sub (shArrB, b) then
               E.fail (E.DimensionMismatch,
                 ("contract: axisA " ^ Int.toString a ^ " extent " ^ Int.toString (Vector.sub (shArrA, a))
                  ^ " != axisB " ^ Int.toString b ^ " extent " ^ Int.toString (Vector.sub (shArrB, b))))
             else
               (Array.update (seenA, a, true);
                Array.update (seenB, b, true);
                chk (ra, rb)))
        | chk _ = ()
      val () = chk (axesA, axesB)
      val freeA = List.filter (fn i => not (Array.sub (seenA, i))) (List.tabulate (rA, fn i => i))
      val freeB = List.filter (fn i => not (Array.sub (seenB, i))) (List.tabulate (rB, fn i => i))
    in
      (freeA, freeB)
    end

  fun contract {axesA : int list, axesB : int list} (a : 'a t, b : 'a t) : 'a t =
    let
      val dt = #dtype a
      val () = S.checkSameDtype (dt, #dtype b)
      val shA = #shape a
      val shB = #shape b
      val (freeA, freeB) = validateContractAxes (shA, shB, axesA, axesB)
      val shArrA = Vector.fromList shA
      val shArrB = Vector.fromList shB
      val outShape =
        List.map (fn i => Vector.sub (shArrA, i)) freeA
        @ List.map (fn i => Vector.sub (shArrB, i)) freeB
      val () = validateTensorShape L.default outShape
      val ca = canonicalize a
      val cb = canonicalize b
      val (csA, stA) = case #repr ca of RCoo {coords, values, ...} => (coords, values) | _ => ([], S.empty dt)
      val (csB, stB) = case #repr cb of RCoo {coords, values, ...} => (coords, values) | _ => ([], S.empty dt)
      val nA = S.length dt stA
      val nB = S.length dt stB
    in
      if nA = 0 orelse nB = 0 then empty dt outShape
      else
        let
          val kLen = List.length axesA
          val arrA = Vector.fromList csA
          val arrB = Vector.fromList csB
          val axAVec = Vector.fromList axesA
          val axBVec = Vector.fromList axesB
          val permA = sortPermByOrder (arrA, axAVec, nA)
          val permB = sortPermByOrder (arrB, axBVec, nB)
          fun cmpKey (ia, ib) =
            let
              fun lp k =
                if k >= kLen then EQUAL
                else
                  let
                    val x = Vector.sub (Vector.sub (arrA, Vector.sub (axAVec, k)), ia)
                    val y = Vector.sub (Vector.sub (arrB, Vector.sub (axBVec, k)), ib)
                  in
                    if x < y then LESS else if x > y then GREATER else lp (k + 1)
                  end
            in
              lp 0
            end
          fun sameKeyA (i, j) = compareIndicesAt (arrA, axAVec, i, j) = EQUAL
          fun sameKeyB (i, j) = compareIndicesAt (arrB, axBVec, i, j) = EQUAL
          val outR = List.length outShape
          val outCoordAcc = Array.tabulate (outR, fn _ => ref ([] : int list))
          val outValAcc = ref ([] : 'a list)
          val outNnzRef = ref 0
          val freeAVec = Vector.fromList freeA
          val freeBVec = Vector.fromList freeB
          val nFA = Vector.length freeAVec
          val nFB = Vector.length freeBVec
          val ops = S.algOps dt
          val mulOp = #mul ops
          fun emitPair (ia, ib, prodVal) =
            let
              val nextN = !outNnzRef + 1
              val () = S.validateNnz L.default nextN
              fun pushA u =
                if u >= nFA then ()
                else
                  let
                    val c = Vector.sub (Vector.sub (arrA, Vector.sub (freeAVec, u)), ia)
                    val rRef = Array.sub (outCoordAcc, u)
                  in
                    rRef := c :: !rRef;
                    pushA (u + 1)
                  end
              fun pushB u =
                if u >= nFB then ()
                else
                  let
                    val c = Vector.sub (Vector.sub (arrB, Vector.sub (freeBVec, u)), ib)
                    val rRef = Array.sub (outCoordAcc, nFA + u)
                  in
                    rRef := c :: !rRef;
                    pushB (u + 1)
                  end
            in
              pushA 0;
              pushB 0;
              outValAcc := prodVal :: !outValAcc;
              outNnzRef := nextN
            end
          fun joinGroups (pa, pb) =
            if pa >= nA orelse pb >= nB then ()
            else
              let
                val ia0 = Array.sub (permA, pa)
                val ib0 = Array.sub (permB, pb)
              in
                case cmpKey (ia0, ib0) of
                  LESS =>
                    let
                      fun skipA p = if p < nA andalso sameKeyA (ia0, Array.sub (permA, p)) then skipA (p + 1) else p
                    in joinGroups (skipA (pa + 1), pb) end
                | GREATER =>
                    let
                      fun skipB p = if p < nB andalso sameKeyB (ib0, Array.sub (permB, p)) then skipB (p + 1) else p
                    in joinGroups (pa, skipB (pb + 1)) end
                | EQUAL =>
                    let
                      fun endA p = if p < nA andalso sameKeyA (ia0, Array.sub (permA, p)) then endA (p + 1) else p
                      fun endB p = if p < nB andalso sameKeyB (ib0, Array.sub (permB, p)) then endB (p + 1) else p
                      val paEnd = endA (pa + 1)
                      val pbEnd = endB (pb + 1)
                      fun loopA p =
                        if p >= paEnd then ()
                        else
                          let
                            val ia = Array.sub (permA, p)
                            val va = S.sub dt (stA, ia)
                            fun loopB q =
                              if q >= pbEnd then ()
                              else
                                let
                                  val ib = Array.sub (permB, q)
                                  val vb = S.sub dt (stB, ib)
                                in
                                  emitPair (ia, ib, mulOp (va, vb));
                                  loopB (q + 1)
                                end
                          in
                            loopB pb;
                            loopA (p + 1)
                          end
                    in
                      loopA pa;
                      joinGroups (paEnd, pbEnd)
                    end
              end
          val () = joinGroups (0, 0)
        in
          if !outNnzRef = 0 then empty dt outShape
          else
            let
              val rawCs = List.tabulate (outR, fn ax =>
                Vector.fromList (List.rev (!(Array.sub (outCoordAcc, ax)))))
              val rawVs = S.fromList dt (List.rev (!outValAcc))
              val idOrder = Vector.tabulate (outR, fn i => i)
              val (mc, mv) = sortAndMerge dt outR rawCs rawVs idOrder
            in
              {dtype = dt, shape = outShape, repr = RCoo {coords = mc, values = mv, canonical = true}}
            end
        end
    end

  fun contractDense {axesA : int list, axesB : int list} (a : 'a t, b : 'a T.t) : 'a T.t =
    let
      val dt = #dtype a
      val () = S.checkSameDtype (dt, T.dtype b)
      val shA = #shape a
      val shB = T.shape b
      val (freeA, freeB) = validateContractAxes (shA, shB, axesA, axesB)
      val shArrA = Vector.fromList shA
      val shArrB = Vector.fromList shB
      val outShape =
        List.map (fn i => Vector.sub (shArrA, i)) freeA
        @ List.map (fn i => Vector.sub (shArrB, i)) freeB
      val outTotal = validateDenseTensorLimits L.default dt outShape
      val ca = canonicalize a
      val (csA, stA) = case #repr ca of RCoo {coords, values, ...} => (coords, values) | _ => ([], S.empty dt)
      val nA = S.length dt stA
    in
      if outTotal = 0 orelse nA = 0 orelse T.size b = 0 then
        T.zeros dt outShape
      else
        let
          (* Permute B so layout is [axesB ..., freeB ...] C-contiguous *)
          val bPerm = T.contiguous (T.permute (b, axesB @ freeB))
          val bSt = S.fromTensorFlat bPerm
          val freeBSize = List.foldl (fn (i, acc) => acc * Vector.sub (shArrB, i)) 1 freeB
          val kLen = List.length axesA
          val nFA = List.length freeA
          val freeAVec = Vector.fromList freeA
          val axAVec = Vector.fromList axesA
          val arrA = Vector.fromList csA
          val freeAStrides = Array.array (nFA, 1)
          fun buildOutStrides (u, acc) =
            if u < 0 then ()
            else
              (Array.update (freeAStrides, u, acc);
               buildOutStrides (u - 1, acc * Vector.sub (shArrA, Vector.sub (freeAVec, u))))
          val () = buildOutStrides (nFA - 1, freeBSize)
          val bContractStrides = Array.array (kLen, 1)
          fun buildBStrides (k, acc) =
            if k < 0 then ()
            else
              (Array.update (bContractStrides, k, acc);
               buildBStrides (k - 1, acc * Vector.sub (shArrA, Vector.sub (axAVec, k))))
          val () = buildBStrides (kLen - 1, freeBSize)
          fun outOffset i =
            let
              fun lp (u, acc) =
                if u >= nFA then acc
                else lp (u + 1, acc + Vector.sub (Vector.sub (arrA, Vector.sub (freeAVec, u)), i)
                                       * Array.sub (freeAStrides, u))
            in lp (0, 0) end
          fun bOffset i =
            let
              fun lp (k, acc) =
                if k >= kLen then acc
                else lp (k + 1, acc + Vector.sub (Vector.sub (arrA, Vector.sub (axAVec, k)), i)
                                       * Array.sub (bContractStrides, k))
            in lp (0, 0) end
        in
          case (D.id dt, stA, bSt) of
            (D.F64, S.SReal64 rvA, S.SReal64 rvB) =>
              let
                val outArr = RealArray.array (outTotal, 0.0)
                fun lp i =
                  if i >= nA then ()
                  else
                    let
                      val va = RealVector.sub (rvA, i)
                      val oOff = outOffset i
                      val bOff = bOffset i
                      fun inner j =
                        if j >= freeBSize then ()
                        else (RealArray.update (outArr, oOff + j,
                                RealArray.sub (outArr, oOff + j) + va * RealVector.sub (rvB, bOff + j));
                              inner (j + 1))
                    in
                      inner 0;
                      lp (i + 1)
                    end
                val () = lp 0
              in
                DT.unpackExn dt (DT.F64 (T.fromRealVector (outShape, RealArray.vector outArr)))
              end
          | _ =>
              let
                val ops = S.algOps dt
                val addOp = #add ops
                val mulOp = #mul ops
                val outArr = Array.array (outTotal, #zero ops)
                fun lp i =
                  if i >= nA then ()
                  else
                    let
                      val va = S.sub dt (stA, i)
                      val oOff = outOffset i
                      val bOff = bOffset i
                      fun inner j =
                        if j >= freeBSize then ()
                        else (Array.update (outArr, oOff + j,
                                addOp (Array.sub (outArr, oOff + j), mulOp (va, S.sub dt (bSt, bOff + j))));
                              inner (j + 1))
                    in
                      inner 0;
                      lp (i + 1)
                    end
                val () = lp 0
              in
                T.fromVector dt (outShape, Array.vector outArr)
              end
        end
    end

  (* ---- Frobenius Norm ---- *)

  fun normFro (t : 'a t) : real =
    let
      val dt = #dtype t
      val rawSt =
        case #repr t of
          RCoo {values, ...} => values
        | RCsf {values, ...} => values
      val () =
        if D.isFloat (D.id dt) orelse D.isComplex (D.id dt) then
          S.checkFiniteStorage dt rawSt
        else ()
      val canon = canonicalize t
      val st =
        case #repr canon of
          RCoo {values, ...} => values
        | RCsf {values, ...} => values
      val () =
        if D.isFloat (D.id dt) orelse D.isComplex (D.id dt) then
          S.checkFiniteStorage dt st
        else ()
      val n = S.length dt st
      val absAt = S.makeAbsRealAt dt
      fun loopMax (i, mx) =
        if i >= n then mx
        else
          let val v = absAt (st, i)
          in loopMax (i + 1, if not (Real.isFinite v) then v else Real.max (mx, v)) end
      val scale = loopMax (0, 0.0)
    in
      if not (Real.isFinite scale) then scale
      else if Real.== (scale, 0.0) then 0.0
      else
        let
          fun loopSum (i, acc) =
            if i >= n then acc
            else
              let val r = absAt (st, i) / scale
              in loopSum (i + 1, acc + r * r) end
        in
          scale * Math.sqrt (loopSum (0, 0.0))
        end
    end
end
