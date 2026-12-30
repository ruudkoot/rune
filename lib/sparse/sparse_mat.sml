(* Witness-typed multi-format 2-D sparse matrices (`CSR`, `CSC`, `COO`, `BSR`,
   `BSC`, `DIA`), explicit structural zero preservation, Gustavson SpGEMM,
   SpADD, SpMV/SpMM, Kronecker products, slicing, and matrix norms.

   Implements: SPARSE_MAT *)
structure SparseMat :> SPARSE_MAT =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure B = SparseBackend
  structure S = SparseStorage

  datatype format =
      Csr
    | Csc
    | Coo
    | Bsr of int * int
    | Bsc of int * int
    | Dia

  datatype 'a repr =
      RCsr of {
        rowPtr : int vector,
        colIdx : int vector,
        values : 'a S.storage,
        canonical : bool
      }
    | RCsc of {
        colPtr : int vector,
        rowIdx : int vector,
        values : 'a S.storage,
        canonical : bool
      }
    | RCoo of {
        rowIdx : int vector,
        colIdx : int vector,
        values : 'a S.storage,
        canonical : bool
      }
    | RBsr of {
        br : int,
        bc : int,
        blockPtr : int vector,
        blockIdx : int vector,
        blocks : 'a T.t,
        canonical : bool
      }
    | RBsc of {
        br : int,
        bc : int,
        blockPtr : int vector,
        blockIdx : int vector,
        blocks : 'a T.t,
        canonical : bool
      }
    | RDia of {
        offsets : int vector,
        diags : 'a T.t,
        nnzCount : int
      }

  type 'a t = {
    dtype : 'a D.dtype,
    nrows : int,
    ncols : int,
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

  (* ---- Small Internal Utilities ---- *)

  fun sortPairsAsc (arr : (int * int) array, lo : int, hi : int) : unit =
    if hi - lo <= 1 then ()
    else
      ArraySort.sortSlice
        (fn ((c1, i1), (c2, i2)) =>
           case Int.compare (c1, c2) of
             EQUAL => Int.compare (i1, i2)
           | ord => ord)
        (arr, lo, hi - lo)

  fun sortIntsAsc (arr : int array, lo : int, hi : int) : unit =
    if hi - lo <= 1 then ()
    else ArraySort.sortSlice Int.compare (arr, lo, hi - lo)

  fun sortAssocAsc (xs : (int * 'a) list) : (int * 'a) list =
    ListSort.sort (fn ((a, _), (b, _)) => Int.compare (a, b)) xs

  fun bsearch (idxVec : int vector, lo : int, hi : int, target : int) : int option =
    let
      fun go (l, r) =
        if l >= r then NONE
        else
          let
            val m = l + (r - l) div 2
            val v = Vector.sub (idxVec, m)
          in
            if v = target then SOME m
            else if v < target then go (m + 1, r)
            else go (l, m)
          end
    in
      go (lo, hi)
    end

  fun diaBounds (nrows : int, ncols : int, L : int, k : int) : int * int =
    if nrows <= 0 orelse ncols <= 0 orelse L <= 0 then (0, 0)
    else
      let
        val cLo = Int.max (0, k)
        val nrPlusK = IntInf.+ (IntInf.fromInt nrows, IntInf.fromInt k)
        val cHiInf = IntInf.min (IntInf.fromInt L, IntInf.min (IntInf.fromInt ncols, nrPlusK))
      in
        if IntInf.<= (cHiInf, IntInf.fromInt cLo) then (0, 0)
        else (cLo, IntInf.toInt cHiInf)
      end

  fun computeDiaNnzInf (lim : L.t) (nrows : int, ncols : int, L : int, offsets : int vector) : int =
    let
      val nd = Vector.length offsets
      fun loop (d, accInf) =
        if d >= nd then accInf
        else
          let
            val k = Vector.sub (offsets, d)
            val (cLo, cHi) = diaBounds (nrows, ncols, L, k)
          in
            loop (d + 1, IntInf.+ (accInf, IntInf.fromInt (cHi - cLo)))
          end
    in
      S.validateNnzInf lim (loop (0, IntInf.fromInt 0))
    end

  fun validateDiaOffsets (label : string, nrows : int, ncols : int, offsets : int vector) : unit =
    let
      val nd = Vector.length offsets
      val () =
        if (nrows = 0 orelse ncols = 0) andalso nd > 0 then
          E.fail (E.IndexOutOfBounds, (label ^ ": non-empty offsets for empty matrix"))
        else ()
      val nrInf = IntInf.fromInt nrows
      val ncInf = IntInf.fromInt ncols
      val negNrInf = IntInf.~ nrInf
      fun checkBounds i =
        if i >= nd then ()
        else
          let
            val k = Vector.sub (offsets, i)
            val kInf = IntInf.fromInt k
          in
            if nrows > 0 andalso ncols > 0
               andalso (IntInf.<= (kInf, negNrInf) orelse IntInf.>= (kInf, ncInf)) then
              E.fail (E.IndexOutOfBounds, (label ^ ": offset " ^ Int.toString k ^ " out of bounds"))
            else checkBounds (i + 1)
          end
      val () = checkBounds 0
    in
      if nd <= 1 then ()
      else
        let
          val tmp = Array.tabulate (nd, fn i => Vector.sub (offsets, i))
          val () = sortIntsAsc (tmp, 0, nd)
          fun checkAdj i =
            if i >= nd - 1 then ()
            else if Array.sub (tmp, i) = Array.sub (tmp, i + 1) then
              E.fail (E.InvalidFormat,
                (label ^ ": duplicate offset " ^ Int.toString (Array.sub (tmp, i))))
            else checkAdj (i + 1)
        in
          checkAdj 0
        end
    end

  fun diaMaxLen (nrows : int, ncols : int, offsets : int vector) : int =
    let
      val nd = Vector.length offsets
      val zeroInf = IntInf.fromInt 0
      val nrInf = IntInf.fromInt nrows
      val ncInf = IntInf.fromInt ncols
      fun loop (d, mx) =
        if d >= nd then mx
        else
          let
            val k = Vector.sub (offsets, d)
            val cHiInf = IntInf.max (zeroInf, IntInf.min (ncInf, IntInf.+ (nrInf, IntInf.fromInt k)))
          in
            loop (d + 1, Int.max (mx, IntInf.toInt cHiInf))
          end
    in
      if nrows <= 0 orelse ncols <= 0 then 0 else loop (0, 0)
    end

  fun validateCompressed (lim : L.t) (major : int, minor : int, ptr : int vector, idx : int vector, valLen : int, name : string) : bool =
    let
      val () =
        if Vector.length ptr <> major + 1 then
          E.fail (E.InvalidFormat, (name ^ " pointer length mismatch: expected " ^ Int.toString (major + 1) ^ ", got " ^ Int.toString (Vector.length ptr)))
        else ()
      val nnz = Vector.length idx
      val () = S.validateNnz lim nnz
      val () =
        if valLen <> nnz then
          E.fail (E.InvalidFormat, (name ^ " values length " ^ Int.toString valLen ^ " does not match index length " ^ Int.toString nnz))
        else ()
      val () =
        if Vector.sub (ptr, 0) <> 0 then
          E.fail (E.InvalidFormat, (name ^ " pointer[0] must be 0"))
        else ()
      val () =
        if Vector.sub (ptr, major) <> nnz then
          E.fail (E.InvalidFormat, (name ^ " pointer[last] " ^ Int.toString (Vector.sub (ptr, major)) ^ " <> nnz " ^ Int.toString nnz))
        else ()
      fun checkRows (r, canon) =
        if r >= major then canon
        else
          let
            val s = Vector.sub (ptr, r)
            val e = Vector.sub (ptr, r + 1)
            val () =
              if e < s orelse s < 0 orelse e > nnz then
                E.fail (E.InvalidFormat, (name ^ " pointers not monotonic at " ^ Int.toString r))
              else ()
            fun checkCols (k, prev, rowCanon) =
              if k >= e then rowCanon
              else
                let
                  val c = Vector.sub (idx, k)
                in
                  if c < 0 orelse c >= minor then
                    E.fail (E.IndexOutOfBounds, (name ^ " index " ^ Int.toString c ^ " out of range [0, " ^ Int.toString minor ^ ")"))
                  else
                    checkCols (k + 1, c, rowCanon andalso (prev < c))
                end
            val c' = checkCols (s, ~1, canon)
          in
            checkRows (r + 1, c')
          end
    in
      checkRows (0, true)
    end

  (* ---- Metadata Queries ---- *)

  fun dtype (a : 'a t) = #dtype a
  fun rows (a : 'a t) = #nrows a
  fun cols (a : 'a t) = #ncols a
  fun shape (a : 'a t) = (#nrows a, #ncols a)

  fun format (a : 'a t) : format =
    case #repr a of
      RCsr _ => Csr
    | RCsc _ => Csc
    | RCoo _ => Coo
    | RBsr {br, bc, ...} => Bsr (br, bc)
    | RBsc {br, bc, ...} => Bsc (br, bc)
    | RDia _ => Dia

  fun nnz (a : 'a t) : int =
    case #repr a of
      RCsr {colIdx, ...} => Vector.length colIdx
    | RCsc {rowIdx, ...} => Vector.length rowIdx
    | RCoo {rowIdx, ...} => Vector.length rowIdx
    | RBsr {blocks, ...} => T.size blocks
    | RBsc {blocks, ...} => T.size blocks
    | RDia {nnzCount, ...} => nnzCount

  fun density (a : 'a t) : real =
    let
      val total = IntInf.* (IntInf.fromInt (#nrows a), IntInf.fromInt (#ncols a))
    in
      if total <= IntInf.fromInt 0 then 0.0
      else Real.fromInt (nnz a) / Real.fromLargeInt total
    end

  fun isCanonical (a : 'a t) : bool =
    case #repr a of
      RCsr {canonical, ...} => canonical
    | RCsc {canonical, ...} => canonical
    | RCoo {canonical, ...} => canonical
    | RBsr {canonical, ...} => canonical
    | RBsc {canonical, ...} => canonical
    | RDia _ => true

  (* ---- Format-Specific Raw Accessors ---- *)

  fun rowPtr (a : 'a t) : int vector =
    case #repr a of
      RCsr {rowPtr, ...} => rowPtr
    | _ => E.fail (E.InvalidFormat, "rowPtr requires Csr format")

  fun colIdx (a : 'a t) : int vector =
    case #repr a of
      RCsr {colIdx, ...} => colIdx
    | _ => E.fail (E.InvalidFormat, "colIdx requires Csr format")

  fun colPtr (a : 'a t) : int vector =
    case #repr a of
      RCsc {colPtr, ...} => colPtr
    | _ => E.fail (E.InvalidFormat, "colPtr requires Csc format")

  fun rowIdx (a : 'a t) : int vector =
    case #repr a of
      RCsc {rowIdx, ...} => rowIdx
    | _ => E.fail (E.InvalidFormat, "rowIdx requires Csc format")

  fun cooRows (a : 'a t) : int vector =
    case #repr a of
      RCoo {rowIdx, ...} => rowIdx
    | _ => E.fail (E.InvalidFormat, "cooRows requires Coo format")

  fun cooCols (a : 'a t) : int vector =
    case #repr a of
      RCoo {colIdx, ...} => colIdx
    | _ => E.fail (E.InvalidFormat, "cooCols requires Coo format")

  fun blockPtr (a : 'a t) : int vector =
    case #repr a of
      RBsr {blockPtr, ...} => blockPtr
    | RBsc {blockPtr, ...} => blockPtr
    | _ => E.fail (E.InvalidFormat, "blockPtr requires Bsr or Bsc format")

  fun blockIdx (a : 'a t) : int vector =
    case #repr a of
      RBsr {blockIdx, ...} => blockIdx
    | RBsc {blockIdx, ...} => blockIdx
    | _ => E.fail (E.InvalidFormat, "blockIdx requires Bsr or Bsc format")

  fun blocks (a : 'a t) : 'a T.t =
    case #repr a of
      RBsr {blocks, ...} => blocks
    | RBsc {blocks, ...} => blocks
    | _ => E.fail (E.InvalidFormat, "blocks requires Bsr or Bsc format")

  fun blockShape (a : 'a t) : (int * int) option =
    case #repr a of
      RBsr {br, bc, ...} => SOME (br, bc)
    | RBsc {br, bc, ...} => SOME (br, bc)
    | _ => NONE

  fun diaOffsets (a : 'a t) : int vector =
    case #repr a of
      RDia {offsets, ...} => offsets
    | _ => E.fail (E.InvalidFormat, "diaOffsets requires Dia format")

  fun diaData (a : 'a t) : 'a T.t =
    case #repr a of
      RDia {diags, ...} => diags
    | _ => E.fail (E.InvalidFormat, "diaData requires Dia format")

  fun rawStorage (a : 'a t) : 'a S.storage =
    case #repr a of
      RCsr {values, ...} => values
    | RCsc {values, ...} => values
    | RCoo {values, ...} => values
    | RBsr {blocks, ...} => S.fromTensorFlat (T.contiguous blocks)
    | RBsc {blocks, ...} => S.fromTensorFlat (T.contiguous blocks)
    | RDia {diags, ...} => S.fromTensorFlat (T.contiguous diags)

  fun valuesReal (a : f64) : RealVector.vector =
    S.unwrapF64Store (#dtype a) (rawStorage a)

  fun values (a : 'a t) : 'a vector =
    S.toVector (#dtype a) (rawStorage a)

  (* ---- Canonicalization & Conversion Core ---- *)

  fun empty (dt : 'a D.dtype) (nrows : int, ncols : int) : 'a t =
    let
      val () = S.validateShape L.default (nrows, ncols)
    in
      {
        dtype = dt,
        nrows = nrows,
        ncols = ncols,
        repr = RCsr {
          rowPtr = Vector.tabulate (nrows + 1, fn _ => 0),
          colIdx = Vector.fromList [],
          values = S.empty dt,
          canonical = true
        }
      }
    end

  fun fromCooWithLimits (lim : L.t) (dt : 'a D.dtype)
      {rows = nrows : int, cols = ncols : int, rowIdx : int vector, colIdx : int vector, values : 'a vector} : 'a t =
    let
      val () = S.validateShape lim (nrows, ncols)
      val n = Vector.length rowIdx
      val () = S.validateNnz lim n
      val () =
        if Vector.length colIdx <> n orelse Vector.length values <> n then
          E.fail (E.DimensionMismatch, "fromCoo: rowIdx, colIdx, and values must have equal length")
        else ()
      fun check (i, canon, prevR, prevC) =
        if i >= n then canon
        else
          let
            val r = Vector.sub (rowIdx, i)
            val c = Vector.sub (colIdx, i)
          in
            if r < 0 orelse r >= nrows orelse c < 0 orelse c >= ncols then
              E.fail (E.IndexOutOfBounds,
                ("fromCoo index (" ^ Int.toString r ^ ", " ^ Int.toString c
                 ^ ") out of bounds for (" ^ Int.toString nrows ^ ", " ^ Int.toString ncols ^ ")"))
            else
              let
                val ordered =
                  prevR < r orelse (prevR = r andalso prevC < c)
              in
                check (i + 1, canon andalso ordered, r, c)
              end
          end
      val canon = check (0, true, ~1, ~1)
    in
      {
        dtype = dt,
        nrows = nrows,
        ncols = ncols,
        repr = RCoo {
          rowIdx = rowIdx,
          colIdx = colIdx,
          values = S.fromVector dt values,
          canonical = canon
        }
      }
    end

  fun fromCoo dt spec = fromCooWithLimits L.default dt spec

  fun cooArraysToCsr (lim : L.t) (dt : 'a D.dtype) (nrows : int, ncols : int)
      (rVec : int vector, cVec : int vector, st : 'a S.storage, sumDups : bool) : 'a t =
    let
      val n = Vector.length rVec
      val () = S.validateShape lim (nrows, ncols)
      val () = S.validateNnz lim n
    in
      if n = 0 then
        {
          dtype = dt,
          nrows = nrows,
          ncols = ncols,
          repr = RCsr {
            rowPtr = Vector.tabulate (nrows + 1, fn _ => 0),
            colIdx = Vector.fromList [],
            values = S.empty dt,
            canonical = true
          }
        }
      else
        let
          val counts = Array.array (nrows, 0)
          fun cntLoop i =
            if i >= n then ()
            else
              let
                val r = Vector.sub (rVec, i)
                val c = Vector.sub (cVec, i)
                val () =
                  if r < 0 orelse r >= nrows orelse c < 0 orelse c >= ncols then
                    E.fail (E.IndexOutOfBounds,
                      ("sparse index (" ^ Int.toString r ^ ", " ^ Int.toString c
                       ^ ") out of bounds for (" ^ Int.toString nrows ^ ", " ^ Int.toString ncols ^ ")"))
                  else ()
              in
                Array.update (counts, r, Array.sub (counts, r) + 1);
                cntLoop (i + 1)
              end
          val () = cntLoop 0
          val rpArr = Array.array (nrows + 1, 0)
          val cursor = Array.array (nrows, 0)
          fun pref (r, acc) =
            if r >= nrows then Array.update (rpArr, nrows, acc)
            else (Array.update (rpArr, r, acc);
                  Array.update (cursor, r, acc);
                  pref (r + 1, acc + Array.sub (counts, r)))
          val () = pref (0, 0)
          val pairs = Array.array (n, (0, 0))
          fun scat i =
            if i >= n then ()
            else
              let
                val r = Vector.sub (rVec, i)
                val c = Vector.sub (cVec, i)
                val pos = Array.sub (cursor, r)
              in
                Array.update (cursor, r, pos + 1);
                Array.update (pairs, pos, (c, i));
                scat (i + 1)
              end
          val () = scat 0
          fun sortRows r =
            if r >= nrows then ()
            else
              (sortPairsAsc (pairs, Array.sub (rpArr, r), Array.sub (rpArr, r + 1));
               sortRows (r + 1))
          val () = sortRows 0
        in
          if not sumDups then
            let
              val outCols = Vector.tabulate (n, fn i => #1 (Array.sub (pairs, i)))
              val idxs = List.tabulate (n, fn i => #2 (Array.sub (pairs, i)))
              val outSt = S.sliceIndices dt (st, idxs)
              fun checkCanon (r, ok) =
                if r >= nrows orelse not ok then ok
                else
                  let
                    val s = Array.sub (rpArr, r)
                    val e = Array.sub (rpArr, r + 1)
                    fun chk (k, prev) =
                      if k >= e then true
                      else
                        let val c = Vector.sub (outCols, k)
                        in prev < c andalso chk (k + 1, c) end
                  in
                    checkCanon (r + 1, chk (s, ~1))
                  end
            in
              {
                dtype = dt,
                nrows = nrows,
                ncols = ncols,
                repr = RCsr {
                  rowPtr = Array.vector rpArr,
                  colIdx = outCols,
                  values = outSt,
                  canonical = checkCanon (0, true)
                }
              }
            end
          else
            (* Fast path for F64, C128, or general ring *)
            let
              val newRp = Array.array (nrows + 1, 0)
              fun countUnique (r, outPos) =
                if r >= nrows then Array.update (newRp, nrows, outPos)
                else
                  let
                    val () = Array.update (newRp, r, outPos)
                    val s = Array.sub (rpArr, r)
                    val e = Array.sub (rpArr, r + 1)
                    fun step (k, prevC, acc) =
                      if k >= e then acc
                      else
                        let val c = #1 (Array.sub (pairs, k))
                        in
                          if c = prevC then step (k + 1, prevC, acc)
                          else step (k + 1, c, acc + 1)
                        end
                  in
                    countUnique (r + 1, step (s, ~1, outPos))
                  end
              val () = countUnique (0, 0)
              val outNnz = Array.sub (newRp, nrows)
              val outCols = Array.array (outNnz, 0)
              val outSt =
                case (D.id dt, st) of
                  (D.F64, S.SReal64 rv) =>
                    let
                      val outArr = RealArray.array (outNnz, 0.0)
                      fun fillRow (r, dst) =
                        if r >= nrows then ()
                        else
                          let
                            val s = Array.sub (rpArr, r)
                            val e = Array.sub (rpArr, r + 1)
                            fun step (k, d) =
                              if k >= e then d
                              else
                                let
                                  val (c, orig) = Array.sub (pairs, k)
                                  val v0 = RealVector.sub (rv, orig)
                                  fun mergeDups (kk, sumAcc) =
                                    if kk >= e then (kk, sumAcc)
                                    else
                                      let val (c2, orig2) = Array.sub (pairs, kk)
                                      in
                                        if c2 = c then mergeDups (kk + 1, sumAcc + RealVector.sub (rv, orig2))
                                        else (kk, sumAcc)
                                      end
                                  val (nextK, totalV) = mergeDups (k + 1, v0)
                                in
                                  Array.update (outCols, d, c);
                                  RealArray.update (outArr, d, totalV);
                                  step (nextK, d + 1)
                                end
                          in
                            fillRow (r + 1, step (s, dst))
                          end
                      val () = fillRow (0, 0)
                    in
                      S.SReal64 (RealArray.vector outArr)
                    end
                | (D.C128, S.SC128 rv) =>
                    let
                      val outArr = RealArray.array (2 * outNnz, 0.0)
                      fun fillRow (r, dst) =
                        if r >= nrows then ()
                        else
                          let
                            val s = Array.sub (rpArr, r)
                            val e = Array.sub (rpArr, r + 1)
                            fun step (k, d) =
                              if k >= e then d
                              else
                                let
                                  val (c, orig) = Array.sub (pairs, k)
                                  val re0 = RealVector.sub (rv, 2 * orig)
                                  val im0 = RealVector.sub (rv, 2 * orig + 1)
                                  fun mergeDups (kk, sr, si) =
                                    if kk >= e then (kk, sr, si)
                                    else
                                      let val (c2, orig2) = Array.sub (pairs, kk)
                                      in
                                        if c2 = c then
                                          mergeDups (kk + 1,
                                            sr + RealVector.sub (rv, 2 * orig2),
                                            si + RealVector.sub (rv, 2 * orig2 + 1))
                                        else (kk, sr, si)
                                      end
                                  val (nextK, tr, ti) = mergeDups (k + 1, re0, im0)
                                in
                                  Array.update (outCols, d, c);
                                  RealArray.update (outArr, 2 * d, tr);
                                  RealArray.update (outArr, 2 * d + 1, ti);
                                  step (nextK, d + 1)
                                end
                          in
                            fillRow (r + 1, step (s, dst))
                          end
                      val () = fillRow (0, 0)
                    in
                      S.SC128 (RealArray.vector outArr)
                    end
                | _ =>
                    if outNnz = n then
                      let
                        val idxs = List.tabulate (n, fn i =>
                          (Array.update (outCols, i, #1 (Array.sub (pairs, i)));
                           #2 (Array.sub (pairs, i))))
                      in
                        S.sliceIndices dt (st, idxs)
                      end
                    else
                      let
                        val ops = S.algOps dt
                        val addOp = #add ops
                        val inVec = S.toVector dt st
                        val outArr = Array.array (outNnz, #zero ops)
                        fun fillRow (r, dst) =
                          if r >= nrows then ()
                          else
                            let
                              val s = Array.sub (rpArr, r)
                              val e = Array.sub (rpArr, r + 1)
                              fun step (k, d) =
                                if k >= e then d
                                else
                                  let
                                    val (c, orig) = Array.sub (pairs, k)
                                    val v0 = Vector.sub (inVec, orig)
                                    fun mergeDups (kk, acc) =
                                      if kk >= e then (kk, acc)
                                      else
                                        let val (c2, orig2) = Array.sub (pairs, kk)
                                        in
                                          if c2 = c then mergeDups (kk + 1, addOp (acc, Vector.sub (inVec, orig2)))
                                          else (kk, acc)
                                        end
                                    val (nextK, tv) = mergeDups (k + 1, v0)
                                  in
                                    Array.update (outCols, d, c);
                                    Array.update (outArr, d, tv);
                                    step (nextK, d + 1)
                                  end
                            in
                              fillRow (r + 1, step (s, dst))
                            end
                        val () = fillRow (0, 0)
                      in
                        S.fromVector dt (Array.vector outArr)
                      end
            in
              {
                dtype = dt,
                nrows = nrows,
                ncols = ncols,
                repr = RCsr {
                  rowPtr = Array.vector newRp,
                  colIdx = Array.vector outCols,
                  values = outSt,
                  canonical = true
                }
              }
            end
        end
    end

  fun fromTripletsWithLimits (lim : L.t) (dt : 'a D.dtype)
      {rows = nrows : int, cols = ncols : int, entries : (int * int * 'a) list} : 'a t =
    let
      val n = List.length entries
      val () = S.validateShape lim (nrows, ncols)
      val () = S.validateNnz lim n
      val rArr = Array.array (n, 0)
      val cArr = Array.array (n, 0)
      val vArr = Array.array (n, D.zeroOf dt)
      fun fill (_, []) = ()
        | fill (i, (r, c, v) :: rest) =
            (Array.update (rArr, i, r);
             Array.update (cArr, i, c);
             Array.update (vArr, i, v);
             fill (i + 1, rest))
      val () = fill (0, entries)
      val st = S.fromVector dt (Array.vector vArr)
    in
      cooArraysToCsr lim dt (nrows, ncols) (Array.vector rArr, Array.vector cArr, st, true)
    end

  fun fromTriplets dt spec = fromTripletsWithLimits L.default dt spec

  fun fromCsrWithLimits (lim : L.t) (dt : 'a D.dtype)
      {rows = nrows : int, cols = ncols : int, rowPtr : int vector, colIdx : int vector, values : 'a vector} : 'a t =
    let
      val () = S.validateShape lim (nrows, ncols)
      val canon = validateCompressed lim (nrows, ncols, rowPtr, colIdx, Vector.length values, "CSR")
    in
      {
        dtype = dt,
        nrows = nrows,
        ncols = ncols,
        repr = RCsr {
          rowPtr = rowPtr,
          colIdx = colIdx,
          values = S.fromVector dt values,
          canonical = canon
        }
      }
    end

  fun fromCsr dt spec = fromCsrWithLimits L.default dt spec

  fun fromCsrReal {rows = nrows : int, cols = ncols : int, rowPtr : int vector, colIdx : int vector, values : RealVector.vector} : f64 =
    let
      val () = S.validateShape L.default (nrows, ncols)
      val canon = validateCompressed L.default (nrows, ncols, rowPtr, colIdx, RealVector.length values, "CSR")
    in
      {
        dtype = D.f64,
        nrows = nrows,
        ncols = ncols,
        repr = RCsr {
          rowPtr = rowPtr,
          colIdx = colIdx,
          values = S.SReal64 values,
          canonical = canon
        }
      }
    end

  fun fromCscWithLimits (lim : L.t) (dt : 'a D.dtype)
      {rows = nrows : int, cols = ncols : int, colPtr : int vector, rowIdx : int vector, values : 'a vector} : 'a t =
    let
      val () = S.validateShape lim (nrows, ncols)
      val canon = validateCompressed lim (ncols, nrows, colPtr, rowIdx, Vector.length values, "CSC")
    in
      {
        dtype = dt,
        nrows = nrows,
        ncols = ncols,
        repr = RCsc {
          colPtr = colPtr,
          rowIdx = rowIdx,
          values = S.fromVector dt values,
          canonical = canon
        }
      }
    end

  fun fromCsc dt spec = fromCscWithLimits L.default dt spec

  fun fromCscReal {rows = nrows : int, cols = ncols : int, colPtr : int vector, rowIdx : int vector, values : RealVector.vector} : f64 =
    let
      val () = S.validateShape L.default (nrows, ncols)
      val canon = validateCompressed L.default (ncols, nrows, colPtr, rowIdx, RealVector.length values, "CSC")
    in
      {
        dtype = D.f64,
        nrows = nrows,
        ncols = ncols,
        repr = RCsc {
          colPtr = colPtr,
          rowIdx = rowIdx,
          values = S.SReal64 values,
          canonical = canon
        }
      }
    end

  fun validateBlockArgs (lim : L.t) (dt : 'a D.dtype)
      {rows = nrows : int, cols = ncols : int, blockShape = (br, bc),
       blockPtr : int vector, blockIdx : int vector, blocks : 'a T.t, isBsr : bool} : bool =
    let
      val () = S.validateShape lim (nrows, ncols)
      val () = S.validateBlockSize lim (br, bc)
      val () = S.checkSameDtype (dt, T.dtype blocks)
      val () =
        if nrows mod br <> 0 orelse ncols mod bc <> 0 then
          E.fail (E.DimensionMismatch,
            ("blockShape (" ^ Int.toString br ^ ", " ^ Int.toString bc
             ^ ") must divide matrix shape (" ^ Int.toString nrows ^ ", " ^ Int.toString ncols ^ ")"))
        else ()
      val mb = nrows div br
      val nb = ncols div bc
      val (major, minor) = if isBsr then (mb, nb) else (nb, mb)
      val nblocks = Vector.length blockIdx
      val () =
        if T.rank blocks <> 3 then
          E.fail (E.InvalidFormat, "blocks tensor must have rank 3 [nblocks, br, bc]")
        else ()
      val () =
        case T.shape blocks of
          [nb2, br2, bc2] =>
            if nb2 <> nblocks orelse br2 <> br orelse bc2 <> bc then
              E.fail (E.InvalidFormat, "blocks tensor shape does not match [nblocks, br, bc]")
            else ()
        | _ => E.fail (E.InvalidFormat, "blocks tensor shape mismatch")
      val totalNnzInf = IntInf.* (IntInf.fromInt nblocks, IntInf.* (IntInf.fromInt br, IntInf.fromInt bc))
      val _ = S.validateNnzInf lim totalNnzInf
    in
      validateCompressed lim (major, minor, blockPtr, blockIdx, nblocks, if isBsr then "BSR" else "BSC")
    end

  fun fromBsrWithLimits (lim : L.t) (dt : 'a D.dtype)
      {rows = nrows : int, cols = ncols : int, blockShape = (br, bc),
       blockPtr : int vector, blockIdx : int vector, blocks : 'a T.t} : 'a t =
    let
      val canon = validateBlockArgs lim dt {
        rows = nrows, cols = ncols, blockShape = (br, bc),
        blockPtr = blockPtr, blockIdx = blockIdx, blocks = blocks, isBsr = true
      }
    in
      {
        dtype = dt,
        nrows = nrows,
        ncols = ncols,
        repr = RBsr {
          br = br, bc = bc, blockPtr = blockPtr, blockIdx = blockIdx,
          blocks = T.contiguous blocks, canonical = canon
        }
      }
    end

  fun fromBsr dt spec = fromBsrWithLimits L.default dt spec

  fun fromBsc (dt : 'a D.dtype)
      {rows = nrows : int, cols = ncols : int, blockShape = (br, bc),
       blockPtr : int vector, blockIdx : int vector, blocks : 'a T.t} : 'a t =
    let
      val canon = validateBlockArgs L.default dt {
        rows = nrows, cols = ncols, blockShape = (br, bc),
        blockPtr = blockPtr, blockIdx = blockIdx, blocks = blocks, isBsr = false
      }
    in
      {
        dtype = dt,
        nrows = nrows,
        ncols = ncols,
        repr = RBsc {
          br = br, bc = bc, blockPtr = blockPtr, blockIdx = blockIdx,
          blocks = T.contiguous blocks, canonical = canon
        }
      }
    end

  fun fromDia (dt : 'a D.dtype) {rows = nrows : int, cols = ncols : int, offsets : int vector, diags : 'a T.t} : 'a t =
    let
      val () = S.validateShape L.default (nrows, ncols)
      val () = S.checkSameDtype (dt, T.dtype diags)
      val () =
        if T.rank diags <> 2 then
          E.fail (E.InvalidFormat, "fromDia: diags tensor must have rank 2 [numDiags, L]")
        else ()
      val nd = Vector.length offsets
      val (nd2, l) = case T.shape diags of [a, b] => (a, b) | _ => (0, 0)
      val () =
        if nd2 <> nd then
          E.fail (E.DimensionMismatch, "fromDia: offsets length does not match diags rows")
        else ()
      val () = validateDiaOffsets ("fromDia", nrows, ncols, offsets)
      val nnzCount = computeDiaNnzInf L.default (nrows, ncols, l, offsets)
    in
      {
        dtype = dt,
        nrows = nrows,
        ncols = ncols,
        repr = RDia {
          offsets = offsets,
          diags = T.contiguous diags,
          nnzCount = nnzCount
        }
      }
    end

  fun eye (dt : 'a D.dtype) (n : int) : 'a t =
    let
      val () = S.validateDim L.default "n" n
      val ops = S.algOps dt
      val one = #one ops
      val () =
        if D.id dt <> D.Bool andalso not (Option.isSome (D.ringOps dt)) then
          E.fail (E.InvalidDtype, ("eye: dtype " ^ D.name dt ^ " has no multiplicative identity"))
        else ()
    in
      if n = 0 then empty dt (0, 0)
      else
        let
          val rp = Vector.tabulate (n + 1, fn i => i)
          val ci = Vector.tabulate (n, fn i => i)
          val vals = Vector.tabulate (n, fn _ => one)
        in
          {
            dtype = dt,
            nrows = n,
            ncols = n,
            repr = RCsr {
              rowPtr = rp,
              colIdx = ci,
              values = S.fromVector dt vals,
              canonical = true
            }
          }
        end
    end

  fun diags (dt : 'a D.dtype) {shape = (nrows, ncols), offsets : int vector, diags : 'a T.t list} : 'a t =
    let
      val () = S.validateShape L.default (nrows, ncols)
      val nd = Vector.length offsets
      val () =
        if nd <> List.length diags then
          E.fail (E.DimensionMismatch, "diags: offsets length must match diags list length")
        else ()
      val () = validateDiaOffsets ("diags", nrows, ncols, offsets)
      val l = diaMaxLen (nrows, ncols, offsets)
      val totalSlotsInf = IntInf.* (IntInf.fromInt nd, IntInf.fromInt l)
      val totalSlots = S.validateNnzInf L.default totalSlotsInf
      val _ = S.validateDenseBytes L.default dt (nd, l)
      val arr = S.mutZero dt totalSlots
      val nrInf = IntInf.fromInt nrows
      val ncInf = IntInf.fromInt ncols
      val zeroInf = IntInf.fromInt 0
      fun fillDiag (dIdx, []) = ()
        | fillDiag (dIdx, dTen :: rest) =
            let
              val () = S.checkSameDtype (dt, T.dtype dTen)
              val () =
                if T.rank dTen <> 1 then
                  E.fail (E.DimensionMismatch, "diags: each diagonal tensor must be 1-D")
                else ()
              val k = Vector.sub (offsets, dIdx)
              val kInf = IntInf.fromInt k
              val actualLen =
                if nrows <= 0 orelse ncols <= 0 then 0
                else if k >= 0 then
                  IntInf.toInt (IntInf.max (zeroInf, IntInf.min (nrInf, IntInf.- (ncInf, kInf))))
                else
                  IntInf.toInt (IntInf.max (zeroInf, IntInf.min (IntInf.+ (nrInf, kInf), ncInf)))
              val () =
                if T.size dTen <> actualLen then
                  E.fail (E.DimensionMismatch,
                    ("diags: diagonal at offset " ^ Int.toString k ^ " requires length "
                     ^ Int.toString actualLen ^ ", got " ^ Int.toString (T.size dTen)))
                else ()
              val st = S.fromTensorFlat (T.contiguous dTen)
              val cStart = if k >= 0 then k else 0
              val rowOff = dIdx * l
              fun cp i =
                if i >= actualLen then ()
                else (S.mutCopyAt dt (st, i, arr, rowOff + cStart + i); cp (i + 1))
              val () = cp 0
            in
              fillDiag (dIdx + 1, rest)
            end
      val () = fillDiag (0, diags)
      val flatTen = S.toTensor1D dt (S.mutFreeze arr)
      val dataTen = T.reshape (flatTen, [nd, l])
    in
      fromDia dt {rows = nrows, cols = ncols, offsets = offsets, diags = dataTen}
    end

  (* ---- Format Conversions ---- *)

  fun toCoo (a : 'a t) : 'a t =
    case #repr a of
      RCoo _ => a
    | RCsr {rowPtr, colIdx, values, canonical} =>
        let
          val nrows = #nrows a
          val nnz = Vector.length colIdx
          val rArr = Array.array (nnz, 0)
          fun fillR r =
            if r >= nrows then ()
            else
              let
                val s = Vector.sub (rowPtr, r)
                val e = Vector.sub (rowPtr, r + 1)
                fun fillK k =
                  if k >= e then ()
                  else (Array.update (rArr, k, r); fillK (k + 1))
              in
                fillK s;
                fillR (r + 1)
              end
          val () = fillR 0
        in
          {
            dtype = #dtype a,
            nrows = nrows,
            ncols = #ncols a,
            repr = RCoo {
              rowIdx = Array.vector rArr,
              colIdx = colIdx,
              values = values,
              canonical = canonical
            }
          }
        end
    | RCsc {colPtr, rowIdx, values, ...} =>
        let
          val ncols = #ncols a
          val nnz = Vector.length rowIdx
          val cArr = Array.array (nnz, 0)
          fun fillC c =
            if c >= ncols then ()
            else
              let
                val s = Vector.sub (colPtr, c)
                val e = Vector.sub (colPtr, c + 1)
                fun fillK k =
                  if k >= e then ()
                  else (Array.update (cArr, k, c); fillK (k + 1))
              in
                fillK s;
                fillC (c + 1)
              end
          val () = fillC 0
        in
          {
            dtype = #dtype a,
            nrows = #nrows a,
            ncols = ncols,
            repr = RCoo {
              rowIdx = rowIdx,
              colIdx = Array.vector cArr,
              values = values,
              canonical = false
            }
          }
        end
    | RBsr {br, bc, blockPtr, blockIdx, blocks, ...} =>
        let
          val dt = #dtype a
          val nrows = #nrows a
          val ncols = #ncols a
          val mb = nrows div br
          val nblocks = Vector.length blockIdx
          val totalNnz = nblocks * br * bc
          val st = S.fromTensorFlat (T.contiguous blocks)
          val rArr = Array.array (totalNnz, 0)
          val cArr = Array.array (totalNnz, 0)
          val outArr = S.mutZero dt totalNnz
          val bSize = br * bc
          fun loopB (bi, dst) =
            if bi >= mb then ()
            else
              let
                val s = Vector.sub (blockPtr, bi)
                val e = Vector.sub (blockPtr, bi + 1)
                fun loopK (k, d) =
                  if k >= e then d
                  else
                    let
                      val bj = Vector.sub (blockIdx, k)
                      val rBase = bi * br
                      val cBase = bj * bc
                      val srcBase = k * bSize
                      fun loopDr (dr, dd) =
                        if dr >= br then dd
                        else
                          let
                            fun loopDc (dc, ddd) =
                              if dc >= bc then ddd
                              else
                                (Array.update (rArr, ddd, rBase + dr);
                                 Array.update (cArr, ddd, cBase + dc);
                                 S.mutCopyAt dt (st, srcBase + dr * bc + dc, outArr, ddd);
                                 loopDc (dc + 1, ddd + 1))
                          in
                            loopDr (dr + 1, loopDc (0, dd))
                          end
                    in
                      loopK (k + 1, loopDr (0, d))
                    end
              in
                loopB (bi + 1, loopK (s, dst))
              end
          val () = loopB (0, 0)
        in
          {
            dtype = dt,
            nrows = nrows,
            ncols = ncols,
            repr = RCoo {
              rowIdx = Array.vector rArr,
              colIdx = Array.vector cArr,
              values = S.mutFreeze outArr,
              canonical = false
            }
          }
        end
    | RBsc {br, bc, blockPtr, blockIdx, blocks, ...} =>
        let
          val dt = #dtype a
          val nrows = #nrows a
          val ncols = #ncols a
          val nb = ncols div bc
          val nblocks = Vector.length blockIdx
          val totalNnz = nblocks * br * bc
          val st = S.fromTensorFlat (T.contiguous blocks)
          val rArr = Array.array (totalNnz, 0)
          val cArr = Array.array (totalNnz, 0)
          val outArr = S.mutZero dt totalNnz
          val bSize = br * bc
          fun loopB (bj, dst) =
            if bj >= nb then ()
            else
              let
                val s = Vector.sub (blockPtr, bj)
                val e = Vector.sub (blockPtr, bj + 1)
                fun loopK (k, d) =
                  if k >= e then d
                  else
                    let
                      val bi = Vector.sub (blockIdx, k)
                      val rBase = bi * br
                      val cBase = bj * bc
                      val srcBase = k * bSize
                      fun loopDr (dr, dd) =
                        if dr >= br then dd
                        else
                          let
                            fun loopDc (dc, ddd) =
                              if dc >= bc then ddd
                              else
                                (Array.update (rArr, ddd, rBase + dr);
                                 Array.update (cArr, ddd, cBase + dc);
                                 S.mutCopyAt dt (st, srcBase + dr * bc + dc, outArr, ddd);
                                 loopDc (dc + 1, ddd + 1))
                          in
                            loopDr (dr + 1, loopDc (0, dd))
                          end
                    in
                      loopK (k + 1, loopDr (0, d))
                    end
              in
                loopB (bj + 1, loopK (s, dst))
              end
          val () = loopB (0, 0)
        in
          {
            dtype = dt,
            nrows = nrows,
            ncols = ncols,
            repr = RCoo {
              rowIdx = Array.vector rArr,
              colIdx = Array.vector cArr,
              values = S.mutFreeze outArr,
              canonical = false
            }
          }
        end
    | RDia {offsets, diags, nnzCount} =>
        let
          val dt = #dtype a
          val nrows = #nrows a
          val ncols = #ncols a
          val l = case T.shape diags of [_, ll] => ll | _ => 0
          val nd = Vector.length offsets
          val st = S.fromTensorFlat (T.contiguous diags)
          val rArr = Array.array (nnzCount, 0)
          val cArr = Array.array (nnzCount, 0)
          val outArr = S.mutZero dt nnzCount
          fun loopD (d, dst) =
            if d >= nd then ()
            else
              let
                val k = Vector.sub (offsets, d)
                val (cLo, cHi) = diaBounds (nrows, ncols, l, k)
                val rowOff = d * l
                fun loopC (c, dd) =
                  if c >= cHi then dd
                  else
                    (Array.update (rArr, dd, c - k);
                     Array.update (cArr, dd, c);
                     S.mutCopyAt dt (st, rowOff + c, outArr, dd);
                     loopC (c + 1, dd + 1))
              in
                loopD (d + 1, loopC (cLo, dst))
              end
          val () = loopD (0, 0)
        in
          {
            dtype = dt,
            nrows = nrows,
            ncols = ncols,
            repr = RCoo {
              rowIdx = Array.vector rArr,
              colIdx = Array.vector cArr,
              values = S.mutFreeze outArr,
              canonical = false
            }
          }
        end

  fun csrToCscCanonical (a : 'a t) : 'a t =
    case #repr a of
      RCsr {rowPtr, colIdx, values, ...} =>
        let
          val dt = #dtype a
          val nrows = #nrows a
          val ncols = #ncols a
          val nnz = Vector.length colIdx
          val counts = Array.array (ncols, 0)
          fun cnt i =
            if i >= nnz then ()
            else
              let val c = Vector.sub (colIdx, i)
              in Array.update (counts, c, Array.sub (counts, c) + 1); cnt (i + 1) end
          val () = cnt 0
          val cpArr = Array.array (ncols + 1, 0)
          val cursor = Array.array (ncols, 0)
          fun pref (c, acc) =
            if c >= ncols then Array.update (cpArr, ncols, acc)
            else (Array.update (cpArr, c, acc);
                  Array.update (cursor, c, acc);
                  pref (c + 1, acc + Array.sub (counts, c)))
          val () = pref (0, 0)
          val outRows = Array.array (nnz, 0)
          val outArr = S.mutZero dt nnz
          fun scat r =
            if r >= nrows then ()
            else
              let
                val s = Vector.sub (rowPtr, r)
                val e = Vector.sub (rowPtr, r + 1)
                fun step k =
                  if k >= e then ()
                  else
                    let
                      val c = Vector.sub (colIdx, k)
                      val dst = Array.sub (cursor, c)
                    in
                      Array.update (cursor, c, dst + 1);
                      Array.update (outRows, dst, r);
                      S.mutCopyAt dt (values, k, outArr, dst);
                      step (k + 1)
                    end
              in
                step s;
                scat (r + 1)
              end
          val () = scat 0
        in
          {
            dtype = dt,
            nrows = nrows,
            ncols = ncols,
            repr = RCsc {
              colPtr = Array.vector cpArr,
              rowIdx = Array.vector outRows,
              values = S.mutFreeze outArr,
              canonical = true
            }
          }
        end
    | _ => E.fail (E.InvalidFormat, "internal csrToCscCanonical expects CSR")

  fun toCsr (a : 'a t) : 'a t =
    case #repr a of
      RCsr {canonical = true, ...} => a
    | RCsr _ =>
        let
          val coo = toCoo a
        in
          case #repr coo of
            RCoo {rowIdx, colIdx, values, ...} =>
              cooArraysToCsr L.unlimited (#dtype a) (#nrows a, #ncols a) (rowIdx, colIdx, values, true)
          | _ => a
        end
    | RCsc {canonical = true, colPtr, rowIdx, values, ...} =>
        (* Transpose to CSR, use csrToCscCanonical, transpose back! *)
        let
          val transposedCsr : 'a t = {
            dtype = #dtype a,
            nrows = #ncols a,
            ncols = #nrows a,
            repr = RCsr {rowPtr = colPtr, colIdx = rowIdx, values = values, canonical = true}
          }
          val cscOfT = csrToCscCanonical transposedCsr
        in
          case #repr cscOfT of
            RCsc {colPtr = rp, rowIdx = ci, values = vs, canonical} =>
              {dtype = #dtype a, nrows = #nrows a, ncols = #ncols a,
               repr = RCsr {rowPtr = rp, colIdx = ci, values = vs, canonical = canonical}}
          | _ => cscOfT
        end
    | _ =>
        let
          val coo = toCoo a
        in
          case #repr coo of
            RCoo {rowIdx, colIdx, values, ...} =>
              cooArraysToCsr L.unlimited (#dtype a) (#nrows a, #ncols a) (rowIdx, colIdx, values, true)
          | _ => a
        end

  fun toCsc (a : 'a t) : 'a t =
    case #repr a of
      RCsc {canonical = true, ...} => a
    | _ => csrToCscCanonical (toCsr a)

  fun transpose (a : 'a t) : 'a t =
    case #repr a of
      RCsr {rowPtr, colIdx, values, canonical} =>
        {
          dtype = #dtype a,
          nrows = #ncols a,
          ncols = #nrows a,
          repr = RCsc {colPtr = rowPtr, rowIdx = colIdx, values = values, canonical = canonical}
        }
    | RCsc {colPtr, rowIdx, values, canonical} =>
        {
          dtype = #dtype a,
          nrows = #ncols a,
          ncols = #nrows a,
          repr = RCsr {rowPtr = colPtr, colIdx = rowIdx, values = values, canonical = canonical}
        }
    | RCoo {rowIdx, colIdx, values, canonical} =>
        {
          dtype = #dtype a,
          nrows = #ncols a,
          ncols = #nrows a,
          repr = RCoo {rowIdx = colIdx, colIdx = rowIdx, values = values, canonical = (Vector.length rowIdx <= 1) andalso canonical}
        }
    | RBsr {br, bc, blockPtr, blockIdx, blocks, canonical} =>
        let
          val bT = T.contiguous (T.permute (blocks, [0, 2, 1]))
        in
          {
            dtype = #dtype a,
            nrows = #ncols a,
            ncols = #nrows a,
            repr = RBsc {br = bc, bc = br, blockPtr = blockPtr, blockIdx = blockIdx, blocks = bT, canonical = canonical}
          }
        end
    | RBsc {br, bc, blockPtr, blockIdx, blocks, canonical} =>
        let
          val bT = T.contiguous (T.permute (blocks, [0, 2, 1]))
        in
          {
            dtype = #dtype a,
            nrows = #ncols a,
            ncols = #nrows a,
            repr = RBsr {br = bc, bc = br, blockPtr = blockPtr, blockIdx = blockIdx, blocks = bT, canonical = canonical}
          }
        end
    | RDia {offsets, diags, ...} =>
        let
          val dt = #dtype a
          val nrT = #ncols a
          val ncT = #nrows a
          val nd = Vector.length offsets
          val lOld = case T.shape diags of [_, ll] => ll | _ => 0
          val offT = Vector.map Int.~ offsets
          val lNew = diaMaxLen (nrT, ncT, offT)
          val totalSlotsInf = IntInf.* (IntInf.fromInt nd, IntInf.fromInt lNew)
          val totalSlots = S.validateNnzInf L.default totalSlotsInf
          val _ = S.validateDenseBytes L.default dt (nd, lNew)
          val nnzCountNew = computeDiaNnzInf L.default (nrT, ncT, lNew, offT)
          val st = S.fromTensorFlat (T.contiguous diags)
          val arr = S.mutZero dt totalSlots
          fun loopD d =
            if d >= nd then ()
            else
              let
                val k = Vector.sub (offsets, d)
                val (cLo, cHi) = diaBounds (#nrows a, #ncols a, lOld, k)
                val srcOff = d * lOld
                val dstOff = d * lNew
                fun loopC c =
                  if c >= cHi then ()
                  else
                    let
                      val cT = c - k
                    in
                      if cT >= 0 andalso cT < lNew then
                        S.mutCopyAt dt (st, srcOff + c, arr, dstOff + cT)
                      else ();
                      loopC (c + 1)
                    end
              in
                loopC cLo;
                loopD (d + 1)
              end
          val () = loopD 0
          val newDiags = T.reshape (S.toTensor1D dt (S.mutFreeze arr), [nd, lNew])
        in
          {
            dtype = dt,
            nrows = nrT,
            ncols = ncT,
            repr = RDia {offsets = offT, diags = newDiags, nnzCount = nnzCountNew}
          }
        end

  fun toBsr (br : int, bc : int) (a : 'a t) : 'a t =
    case #repr a of
      RBsr {br = br0, bc = bc0, canonical = true, ...} =>
        if br = br0 andalso bc = bc0 then a
        else toBsr (br, bc) (toCsr a)
    | _ =>
        let
          val dt = #dtype a
          val nrows = #nrows a
          val ncols = #ncols a
          val () = S.validateBlockSize L.default (br, bc)
          val () =
            if nrows mod br <> 0 orelse ncols mod bc <> 0 then
              E.fail (E.DimensionMismatch,
                ("toBsr: blockShape (" ^ Int.toString br ^ ", " ^ Int.toString bc
                 ^ ") does not divide (" ^ Int.toString nrows ^ ", " ^ Int.toString ncols ^ ")"))
            else ()
          val csr = toCsr a
          val (rp, ci, st) =
            case #repr csr of
              RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
            | _ => E.fail (E.InvalidFormat, "internal CSR expected")
          val mb = nrows div br
          val nb = ncols div bc
          val nnzIn = Vector.length ci
        in
          if nnzIn = 0 orelse mb = 0 orelse nb = 0 then
            {
              dtype = dt,
              nrows = nrows,
              ncols = ncols,
              repr = RBsr {
                br = br, bc = bc,
                blockPtr = Vector.tabulate (mb + 1, fn _ => 0),
                blockIdx = Vector.fromList [],
                blocks = T.zeros dt [0, br, bc],
                canonical = true
              }
            }
          else
            let
              val bSize = br * bc
              val bpArr = Array.array (mb + 1, 0)
            in
              if nb > 65536 andalso nb div 2 > nnzIn then
                (* Sparse-column path: avoid O(nb) workspace when ncols >> nnz *)
                let
                  val rowBlockLists = Array.array (mb, Vector.fromList [] : int vector)
                  fun scanBlockRow (bi, totalB) =
                    if bi >= mb then Array.update (bpArr, mb, totalB)
                    else
                      let
                        val () = Array.update (bpArr, bi, totalB)
                        val rStart = bi * br
                        val rEnd = rStart + br
                        val lo = Vector.sub (rp, rStart)
                        val hi = Vector.sub (rp, rEnd)
                        val cntRaw = hi - lo
                      in
                        if cntRaw = 0 then scanBlockRow (bi + 1, totalB)
                        else
                          let
                            val tmp = Array.tabulate (cntRaw, fn t => Vector.sub (ci, lo + t) div bc)
                            val () = sortIntsAsc (tmp, 0, cntRaw)
                            fun countUniq (k, prev, u) =
                              if k >= cntRaw then u
                              else
                                let val v = Array.sub (tmp, k)
                                in
                                  if v = prev then countUniq (k + 1, prev, u)
                                  else countUniq (k + 1, v, u + 1)
                                end
                            val uniq = countUniq (1, Array.sub (tmp, 0), 1)
                            val uArr = Array.array (uniq, 0)
                            val () = Array.update (uArr, 0, Array.sub (tmp, 0))
                            fun fillUniq (k, prev, dst) =
                              if k >= cntRaw then ()
                              else
                                let val v = Array.sub (tmp, k)
                                in
                                  if v = prev then fillUniq (k + 1, prev, dst)
                                  else (Array.update (uArr, dst, v); fillUniq (k + 1, v, dst + 1))
                                end
                            val () = fillUniq (1, Array.sub (tmp, 0), 1)
                          in
                            Array.update (rowBlockLists, bi, Array.vector uArr);
                            scanBlockRow (bi + 1, totalB + uniq)
                          end
                      end
                  val () = scanBlockRow (0, 0)
                  val nblocks = Array.sub (bpArr, mb)
                  val totalNnzInf = IntInf.* (IntInf.fromInt nblocks, IntInf.fromInt bSize)
                  val totalNnz = S.validateNnzInf L.default totalNnzInf
                  val bIdxArr = Array.array (nblocks, 0)
                  val outMut = S.mutZero dt totalNnz
                  fun fillB bi =
                    if bi >= mb then ()
                    else
                      let
                        val bBase = Array.sub (bpArr, bi)
                        val bVec = Array.sub (rowBlockLists, bi)
                        val cnt = Vector.length bVec
                        fun cpIdx j =
                          if j >= cnt then ()
                          else (Array.update (bIdxArr, bBase + j, Vector.sub (bVec, j)); cpIdx (j + 1))
                        val () = cpIdx 0
                        val rStart = bi * br
                        val rEnd = rStart + br
                        fun fillRows r =
                          if r >= rEnd then ()
                          else
                            let
                              val dr = r - rStart
                              val s = Vector.sub (rp, r)
                              val e = Vector.sub (rp, r + 1)
                              fun step k =
                                if k >= e then ()
                                else
                                  let
                                    val c = Vector.sub (ci, k)
                                    val bj = c div bc
                                    val dc = c mod bc
                                    val localSlot =
                                      case bsearch (bVec, 0, cnt, bj) of
                                        SOME p => p
                                      | NONE => 0
                                    val idx = (bBase + localSlot) * bSize + dr * bc + dc
                                  in
                                    S.mutCopyAt dt (st, k, outMut, idx);
                                    step (k + 1)
                                  end
                            in
                              step s;
                              fillRows (r + 1)
                            end
                      in
                        if cnt > 0 then fillRows rStart else ();
                        fillB (bi + 1)
                      end
                  val () = fillB 0
                  val blocksTen = T.reshape (S.toTensor1D dt (S.mutFreeze outMut), [nblocks, br, bc])
                in
                  {
                    dtype = dt,
                    nrows = nrows,
                    ncols = ncols,
                    repr = RBsr {
                      br = br, bc = bc,
                      blockPtr = Array.vector bpArr,
                      blockIdx = Array.vector bIdxArr,
                      blocks = blocksTen,
                      canonical = true
                    }
                  }
                end
              else
                let
                  val marker = Array.array (nb, ~1)
                  fun countB (bi, totalB) =
                    if bi >= mb then Array.update (bpArr, mb, totalB)
                    else
                      let
                        val () = Array.update (bpArr, bi, totalB)
                        val rStart = bi * br
                        val rEnd = rStart + br
                        fun scanRow (r, cnt) =
                          if r >= rEnd then cnt
                          else
                            let
                              val s = Vector.sub (rp, r)
                              val e = Vector.sub (rp, r + 1)
                              fun scanK (k, cAcc) =
                                if k >= e then cAcc
                                else
                                  let val bj = Vector.sub (ci, k) div bc
                                  in
                                    if Array.sub (marker, bj) <> bi then
                                      (Array.update (marker, bj, bi); scanK (k + 1, cAcc + 1))
                                    else scanK (k + 1, cAcc)
                                  end
                            in
                              scanRow (r + 1, scanK (s, cnt))
                            end
                      in
                        countB (bi + 1, totalB + scanRow (rStart, 0))
                      end
                  val () = countB (0, 0)
                  val nblocks = Array.sub (bpArr, mb)
                  val totalNnzInf = IntInf.* (IntInf.fromInt nblocks, IntInf.fromInt bSize)
                  val totalNnz = S.validateNnzInf L.default totalNnzInf
                  val bIdxArr = Array.array (nblocks, 0)
                  val blockSlot = Array.array (nb, ~1)
                  val outMut = S.mutZero dt totalNnz
                  val rowBlocksScratch = Array.array (nb, 0)
                  fun fillB (bi, bPos) =
                    if bi >= mb then ()
                    else
                      let
                        val epoch = ~2 - bi
                        val rStart = bi * br
                        val rEnd = rStart + br
                        fun gatherCols (r, cnt) =
                          if r >= rEnd then cnt
                          else
                            let
                              val s = Vector.sub (rp, r)
                              val e = Vector.sub (rp, r + 1)
                              fun step (k, cAcc) =
                                if k >= e then cAcc
                                else
                                  let val bj = Vector.sub (ci, k) div bc
                                  in
                                    if Array.sub (marker, bj) <> epoch then
                                      (Array.update (marker, bj, epoch);
                                       Array.update (rowBlocksScratch, cAcc, bj);
                                       step (k + 1, cAcc + 1))
                                    else step (k + 1, cAcc)
                                  end
                            in
                              gatherCols (r + 1, step (s, cnt))
                            end
                        val cnt = gatherCols (rStart, 0)
                        val () = sortIntsAsc (rowBlocksScratch, 0, cnt)
                        fun assignSlots j =
                          if j >= cnt then ()
                          else
                            let val bj = Array.sub (rowBlocksScratch, j)
                            in
                              Array.update (bIdxArr, bPos + j, bj);
                              Array.update (blockSlot, bj, bPos + j);
                              assignSlots (j + 1)
                            end
                        val () = assignSlots 0
                        fun fillRows r =
                          if r >= rEnd then ()
                          else
                            let
                              val dr = r - rStart
                              val s = Vector.sub (rp, r)
                              val e = Vector.sub (rp, r + 1)
                              fun step k =
                                if k >= e then ()
                                else
                                  let
                                    val c = Vector.sub (ci, k)
                                    val bj = c div bc
                                    val dc = c mod bc
                                    val slot = Array.sub (blockSlot, bj)
                                    val idx = slot * bSize + dr * bc + dc
                                  in
                                    S.mutCopyAt dt (st, k, outMut, idx);
                                    step (k + 1)
                                  end
                            in
                              step s;
                              fillRows (r + 1)
                            end
                        val () = fillRows rStart
                      in
                        fillB (bi + 1, bPos + cnt)
                      end
                  val () = fillB (0, 0)
                  val blocksTen = T.reshape (S.toTensor1D dt (S.mutFreeze outMut), [nblocks, br, bc])
                in
                  {
                    dtype = dt,
                    nrows = nrows,
                    ncols = ncols,
                    repr = RBsr {
                      br = br, bc = bc,
                      blockPtr = Array.vector bpArr,
                      blockIdx = Array.vector bIdxArr,
                      blocks = blocksTen,
                      canonical = true
                    }
                  }
                end
            end
        end

  fun toBsc (br : int, bc : int) (a : 'a t) : 'a t =
    case #repr a of
      RBsc {br = br0, bc = bc0, canonical = true, ...} =>
        if br = br0 andalso bc = bc0 then a
        else transpose (toBsr (bc, br) (transpose a))
    | _ => transpose (toBsr (bc, br) (transpose a))

  fun toDia (a : 'a t) : 'a t =
    case #repr a of
      RDia _ => a
    | _ =>
        let
          val dt = #dtype a
          val nrows = #nrows a
          val ncols = #ncols a
          val csr = toCsr a
          val (rp, ci, st) =
            case #repr csr of
              RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
            | _ => E.fail (E.InvalidFormat, "internal CSR expected")
          val nnz = Vector.length ci
        in
          if nnz = 0 orelse nrows = 0 orelse ncols = 0 then
            fromDia dt {rows = nrows, cols = ncols, offsets = Vector.fromList [], diags = T.zeros dt [0, 0]}
          else
            let
              val rawOffs = Array.array (nnz, 0)
              fun collectRow r =
                if r >= nrows then ()
                else
                  let
                    val s = Vector.sub (rp, r)
                    val e = Vector.sub (rp, r + 1)
                    fun step k =
                      if k >= e then ()
                      else (Array.update (rawOffs, k, Vector.sub (ci, k) - r); step (k + 1))
                  in
                    step s;
                    collectRow (r + 1)
                  end
              val () = collectRow 0
              val () = sortIntsAsc (rawOffs, 0, nnz)
              fun countUniq (k, prev, u) =
                if k >= nnz then u
                else
                  let val v = Array.sub (rawOffs, k)
                  in
                    if v = prev then countUniq (k + 1, prev, u)
                    else countUniq (k + 1, v, u + 1)
                  end
              val nd = countUniq (1, Array.sub (rawOffs, 0), 1)
              val offArr = Array.array (nd, 0)
              val () = Array.update (offArr, 0, Array.sub (rawOffs, 0))
              fun fillUniq (k, prev, dst) =
                if k >= nnz then ()
                else
                  let val v = Array.sub (rawOffs, k)
                  in
                    if v = prev then fillUniq (k + 1, prev, dst)
                    else (Array.update (offArr, dst, v); fillUniq (k + 1, v, dst + 1))
                  end
              val () = fillUniq (1, Array.sub (rawOffs, 0), 1)
              val offsets = Array.vector offArr
              val l = diaMaxLen (nrows, ncols, offsets)
              val totalSlotsInf = IntInf.* (IntInf.fromInt nd, IntInf.fromInt l)
              val totalSlots = S.validateNnzInf L.default totalSlotsInf
              val _ = S.validateDenseBytes L.default dt (nd, l)
              val outArr = S.mutZero dt totalSlots
              fun fillRow r =
                if r >= nrows then ()
                else
                  let
                    val s = Vector.sub (rp, r)
                    val e = Vector.sub (rp, r + 1)
                    fun step k =
                      if k >= e then ()
                      else
                        let
                          val c = Vector.sub (ci, k)
                          val dSlot =
                            case bsearch (offsets, 0, nd, c - r) of
                              SOME p => p
                            | NONE => 0
                        in
                          S.mutCopyAt dt (st, k, outArr, dSlot * l + c);
                          step (k + 1)
                        end
                  in
                    step s;
                    fillRow (r + 1)
                  end
              val () = fillRow 0
              val dataTen = T.reshape (S.toTensor1D dt (S.mutFreeze outArr), [nd, l])
            in
              fromDia dt {rows = nrows, cols = ncols, offsets = offsets, diags = dataTen}
            end
        end

  fun convert (fmt : format) (a : 'a t) : 'a t =
    case fmt of
      Csr => toCsr a
    | Csc => toCsc a
    | Coo => toCoo a
    | Bsr (br, bc) => toBsr (br, bc) a
    | Bsc (br, bc) => toBsc (br, bc) a
    | Dia => toDia a

  fun cast (dstDt : 'b D.dtype) (a : 'a t) : 'b t =
    let
      val srcDt = #dtype a
      val newRepr =
        case #repr a of
          RCsr {rowPtr, colIdx, values, canonical} =>
            RCsr {rowPtr = rowPtr, colIdx = colIdx, values = S.castStorage srcDt dstDt values, canonical = canonical}
        | RCsc {colPtr, rowIdx, values, canonical} =>
            RCsc {colPtr = colPtr, rowIdx = rowIdx, values = S.castStorage srcDt dstDt values, canonical = canonical}
        | RCoo {rowIdx, colIdx, values, canonical} =>
            RCoo {rowIdx = rowIdx, colIdx = colIdx, values = S.castStorage srcDt dstDt values, canonical = canonical}
        | RBsr {br, bc, blockPtr, blockIdx, blocks, canonical} =>
            RBsr {br = br, bc = bc, blockPtr = blockPtr, blockIdx = blockIdx, blocks = T.cast dstDt blocks, canonical = canonical}
        | RBsc {br, bc, blockPtr, blockIdx, blocks, canonical} =>
            RBsc {br = br, bc = bc, blockPtr = blockPtr, blockIdx = blockIdx, blocks = T.cast dstDt blocks, canonical = canonical}
        | RDia {offsets, diags, nnzCount} =>
            RDia {offsets = offsets, diags = T.cast dstDt diags, nnzCount = nnzCount}
    in
      {dtype = dstDt, nrows = #nrows a, ncols = #ncols a, repr = newRepr}
    end

  (* ---- Dense Interop ---- *)

  fun fromTensor {tol : real} (t : 'a T.t) : 'a t =
    let
      val () = S.validateFiniteTol tol
      val () =
        if T.rank t <> 2 then
          E.fail (E.DimensionMismatch, ("fromTensor requires a rank-2 tensor, got rank " ^ Int.toString (T.rank t)))
        else ()
      val (nrows, ncols) = case T.shape t of [r, c] => (r, c) | _ => (0, 0)
      val () = S.validateShape L.default (nrows, ncols)
      val dt = T.dtype t
      val id = D.id dt
      val tc = T.contiguous t
      val flatSt = S.fromTensorFlat tc
      val () = S.checkFiniteStorage dt flatSt
      val total = nrows * ncols
    in
      if total = 0 then empty dt (nrows, ncols)
      else
        let
          val isFloatOrComplex = D.isFloat id orelse D.isComplex id
          val absAt = S.makeAbsRealAt dt
          val isZAt = S.makeIsZeroAt dt
          fun keepAt idx =
            if isFloatOrComplex then absAt (flatSt, idx) > tol
            else not (isZAt (flatSt, idx))
          val rpArr = Array.array (nrows + 1, 0)
          fun countRows (r, acc) =
            if r >= nrows then Array.update (rpArr, nrows, acc)
            else
              let
                val () = Array.update (rpArr, r, acc)
                val base = r * ncols
                fun countCols (c, rowN) =
                  if c >= ncols then rowN
                  else countCols (c + 1, if keepAt (base + c) then rowN + 1 else rowN)
              in
                countRows (r + 1, acc + countCols (0, 0))
              end
          val () = countRows (0, 0)
          val nnz = Array.sub (rpArr, nrows)
          val () = S.validateNnz L.default nnz
          val ciArr = Array.array (nnz, 0)
          val outArr = S.mutZero dt nnz
          fun fillRows (r, dst) =
            if r >= nrows then ()
            else
              let
                val base = r * ncols
                fun fillCols (c, d) =
                  if c >= ncols then d
                  else if keepAt (base + c) then
                    (Array.update (ciArr, d, c);
                     S.mutCopyAt dt (flatSt, base + c, outArr, d);
                     fillCols (c + 1, d + 1))
                  else fillCols (c + 1, d)
              in
                fillRows (r + 1, fillCols (0, dst))
              end
          val () = fillRows (0, 0)
        in
          {
            dtype = dt,
            nrows = nrows,
            ncols = ncols,
            repr = RCsr {
              rowPtr = Array.vector rpArr,
              colIdx = Array.vector ciArr,
              values = S.mutFreeze outArr,
              canonical = true
            }
          }
        end
    end

  fun toTensorWithLimits (lim : L.t) (a : 'a t) : 'a T.t =
    let
      val dt = #dtype a
      val nrows = #nrows a
      val ncols = #ncols a
      val total = S.validateDenseBytes lim dt (nrows, ncols)
    in
      if total = 0 then T.zeros dt [nrows, ncols]
      else
        let
          val csr = toCsr a
          val (rp, ci, st) =
            case #repr csr of
              RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
            | _ => E.fail (E.InvalidFormat, "internal CSR expected")
        in
          case (D.id dt, st) of
            (D.F64, S.SReal64 rv) =>
              let
                val arr = RealArray.array (total, 0.0)
                fun loopR r =
                  if r >= nrows then ()
                  else
                    let
                      val s = Vector.sub (rp, r)
                      val e = Vector.sub (rp, r + 1)
                      val base = r * ncols
                      fun loopK k =
                        if k >= e then ()
                        else
                          (RealArray.update (arr, base + Vector.sub (ci, k), RealVector.sub (rv, k));
                           loopK (k + 1))
                    in
                      loopK s;
                      loopR (r + 1)
                    end
                val () = loopR 0
              in
                DT.unpackExn dt (DT.F64 (T.fromRealVector ([nrows, ncols], RealArray.vector arr)))
              end
          | _ =>
              let
                val outArr = S.mutZero dt total
                fun loopR r =
                  if r >= nrows then ()
                  else
                    let
                      val s = Vector.sub (rp, r)
                      val e = Vector.sub (rp, r + 1)
                      val base = r * ncols
                      fun loopK k =
                        if k >= e then ()
                        else
                          (S.mutCopyAt dt (st, k, outArr, base + Vector.sub (ci, k));
                           loopK (k + 1))
                    in
                      loopK s;
                      loopR (r + 1)
                    end
                val () = loopR 0
              in
                T.reshape (S.toTensor1D dt (S.mutFreeze outArr), [nrows, ncols])
              end
        end
    end

  fun toTensor a = toTensorWithLimits L.default a

  (* ---- Structural Inspection & Explicit Zeros ---- *)

  fun canonicalize (a : 'a t) : 'a t =
    case #repr a of
      RCsr {canonical = true, ...} => a
    | RCsr _ => toCsr a
    | RCsc {canonical = true, ...} => a
    | RCsc _ => toCsc a
    | RCoo {canonical = true, ...} => a
    | RCoo _ => toCoo (toCsr a)
    | RBsr {br, bc, canonical = true, ...} => a
    | RBsr {br, bc, ...} => toBsr (br, bc) a
    | RBsc {br, bc, canonical = true, ...} => a
    | RBsc {br, bc, ...} => toBsc (br, bc) a
    | RDia _ => a

  fun sumDuplicates (a : 'a t) : 'a t =
    case #repr a of
      RCsr {canonical = true, ...} => a
    | RCsr _ => toCsr a
    | RCsc {canonical = true, ...} => a
    | RCsc _ => toCsc a
    | RCoo {canonical = true, ...} => a
    | RCoo _ => toCoo (toCsr a)
    | RBsr {br, bc, canonical = true, ...} => a
    | RBsr {br, bc, ...} => toBsr (br, bc) a
    | RBsc {br, bc, canonical = true, ...} => a
    | RBsc {br, bc, ...} => toBsc (br, bc) a
    | RDia _ => a

  fun filterCompressed (dt : 'a D.dtype) (major : int, ptr : int vector, idx : int vector, st : 'a S.storage, keep : int -> bool)
      : int vector * int vector * 'a S.storage =
    let
      val nnz = Vector.length idx
      val newPtr = Array.array (major + 1, 0)
      val keepIdxs = ref ([] : int list)
      fun scan (r, outPos) =
        if r >= major then Array.update (newPtr, major, outPos)
        else
          let
            val () = Array.update (newPtr, r, outPos)
            val s = Vector.sub (ptr, r)
            val e = Vector.sub (ptr, r + 1)
            fun step (k, cnt) =
              if k >= e then cnt
              else if keep k then (keepIdxs := k :: !keepIdxs; step (k + 1, cnt + 1))
              else step (k + 1, cnt)
          in
            scan (r + 1, outPos + step (s, 0))
          end
      val () = scan (0, 0)
      val idxs = List.rev (!keepIdxs)
      val newIdx = Vector.fromList (List.map (fn k => Vector.sub (idx, k)) idxs)
      val newSt = S.sliceIndices dt (st, idxs)
    in
      (Array.vector newPtr, newIdx, newSt)
    end

  fun filterStored (zeroDropped : bool) (keepFn : 'a S.storage * int -> bool) (a : 'a t) : 'a t =
    let
      val dt = #dtype a
    in
      case #repr a of
        RCsr {rowPtr, colIdx, values, canonical} =>
          let
            val (rp, ci, vs) = filterCompressed dt (#nrows a, rowPtr, colIdx, values, fn k => keepFn (values, k))
          in
            {dtype = dt, nrows = #nrows a, ncols = #ncols a,
             repr = RCsr {rowPtr = rp, colIdx = ci, values = vs, canonical = canonical}}
          end
      | RCsc {colPtr, rowIdx, values, canonical} =>
          let
            val (cp, ri, vs) = filterCompressed dt (#ncols a, colPtr, rowIdx, values, fn k => keepFn (values, k))
          in
            {dtype = dt, nrows = #nrows a, ncols = #ncols a,
             repr = RCsc {colPtr = cp, rowIdx = ri, values = vs, canonical = canonical}}
          end
      | RCoo {rowIdx, colIdx, values, canonical} =>
          let
            val n = Vector.length rowIdx
            fun gather (i, acc) =
              if i >= n then List.rev acc
              else if keepFn (values, i) then gather (i + 1, i :: acc)
              else gather (i + 1, acc)
            val idxs = gather (0, [])
          in
            {dtype = dt, nrows = #nrows a, ncols = #ncols a,
             repr = RCoo {
               rowIdx = Vector.fromList (List.map (fn i => Vector.sub (rowIdx, i)) idxs),
               colIdx = Vector.fromList (List.map (fn i => Vector.sub (colIdx, i)) idxs),
               values = S.sliceIndices dt (values, idxs),
               canonical = canonical
             }}
          end
      | RBsr {br, bc, blockPtr, blockIdx, blocks, canonical} =>
          let
            val mb = #nrows a div br
            val bSize = br * bc
            val st = S.fromTensorFlat (T.contiguous blocks)
            fun blockKeep b =
              let
                val base = b * bSize
                fun loop j =
                  if j >= bSize then false
                  else keepFn (st, base + j) orelse loop (j + 1)
              in
                loop 0
              end
            val nblocks = Vector.length blockIdx
            val newBp = Array.array (mb + 1, 0)
            val keptB = ref ([] : int list)
            fun scan (bi, outPos) =
              if bi >= mb then Array.update (newBp, mb, outPos)
              else
                let
                  val () = Array.update (newBp, bi, outPos)
                  val s = Vector.sub (blockPtr, bi)
                  val e = Vector.sub (blockPtr, bi + 1)
                  fun step (k, cnt) =
                    if k >= e then cnt
                    else if blockKeep k then (keptB := k :: !keptB; step (k + 1, cnt + 1))
                    else step (k + 1, cnt)
                in
                  scan (bi + 1, outPos + step (s, 0))
                end
            val () = scan (0, 0)
            val bList = List.rev (!keptB)
            val newNBlocks = List.length bList
            val newBIdx = Vector.fromList (List.map (fn b => Vector.sub (blockIdx, b)) bList)
            val newBlocks =
              if newNBlocks = 0 then T.zeros dt [0, br, bc]
              else if not zeroDropped then
                if newNBlocks = nblocks then blocks
                else T.indexSelect {axis = 0} (blocks, Vector.fromList bList)
              else
                let
                  val outMut = S.mutZero dt (newNBlocks * bSize)
                  fun copyBlocks (_, []) = ()
                    | copyBlocks (dstB, srcB :: rest) =
                        let
                          val srcBase = srcB * bSize
                          val dstBase = dstB * bSize
                          fun cp j =
                            if j >= bSize then ()
                            else
                              (if keepFn (st, srcBase + j) then
                                 S.mutCopyAt dt (st, srcBase + j, outMut, dstBase + j)
                               else ();
                               cp (j + 1))
                        in
                          cp 0;
                          copyBlocks (dstB + 1, rest)
                        end
                  val () = copyBlocks (0, bList)
                in
                  T.reshape (S.toTensor1D dt (S.mutFreeze outMut), [newNBlocks, br, bc])
                end
          in
            {dtype = dt, nrows = #nrows a, ncols = #ncols a,
             repr = RBsr {br = br, bc = bc, blockPtr = Array.vector newBp,
                          blockIdx = newBIdx, blocks = newBlocks, canonical = canonical}}
          end
      | RBsc {br, bc, blockPtr, blockIdx, blocks, canonical} =>
          let
            val nb = #ncols a div bc
            val bSize = br * bc
            val st = S.fromTensorFlat (T.contiguous blocks)
            fun blockKeep b =
              let
                val base = b * bSize
                fun loop j =
                  if j >= bSize then false
                  else keepFn (st, base + j) orelse loop (j + 1)
              in
                loop 0
              end
            val nblocks = Vector.length blockIdx
            val newBp = Array.array (nb + 1, 0)
            val keptB = ref ([] : int list)
            fun scan (bj, outPos) =
              if bj >= nb then Array.update (newBp, nb, outPos)
              else
                let
                  val () = Array.update (newBp, bj, outPos)
                  val s = Vector.sub (blockPtr, bj)
                  val e = Vector.sub (blockPtr, bj + 1)
                  fun step (k, cnt) =
                    if k >= e then cnt
                    else if blockKeep k then (keptB := k :: !keptB; step (k + 1, cnt + 1))
                    else step (k + 1, cnt)
                in
                  scan (bj + 1, outPos + step (s, 0))
                end
            val () = scan (0, 0)
            val bList = List.rev (!keptB)
            val newNBlocks = List.length bList
            val newBIdx = Vector.fromList (List.map (fn b => Vector.sub (blockIdx, b)) bList)
            val newBlocks =
              if newNBlocks = 0 then T.zeros dt [0, br, bc]
              else if not zeroDropped then
                if newNBlocks = nblocks then blocks
                else T.indexSelect {axis = 0} (blocks, Vector.fromList bList)
              else
                let
                  val outMut = S.mutZero dt (newNBlocks * bSize)
                  fun copyBlocks (_, []) = ()
                    | copyBlocks (dstB, srcB :: rest) =
                        let
                          val srcBase = srcB * bSize
                          val dstBase = dstB * bSize
                          fun cp j =
                            if j >= bSize then ()
                            else
                              (if keepFn (st, srcBase + j) then
                                 S.mutCopyAt dt (st, srcBase + j, outMut, dstBase + j)
                               else ();
                               cp (j + 1))
                        in
                          cp 0;
                          copyBlocks (dstB + 1, rest)
                        end
                  val () = copyBlocks (0, bList)
                in
                  T.reshape (S.toTensor1D dt (S.mutFreeze outMut), [newNBlocks, br, bc])
                end
          in
            {dtype = dt, nrows = #nrows a, ncols = #ncols a,
             repr = RBsc {br = br, bc = bc, blockPtr = Array.vector newBp,
                          blockIdx = newBIdx, blocks = newBlocks, canonical = canonical}}
          end
      | RDia {offsets, diags, ...} =>
          let
            val l = case T.shape diags of [_, ll] => ll | _ => 0
            val nd = Vector.length offsets
            val st = S.fromTensorFlat (T.contiguous diags)
            fun diagKeep d =
              let
                val k = Vector.sub (offsets, d)
                val (cLo, cHi) = diaBounds (#nrows a, #ncols a, l, k)
                val rowOff = d * l
                fun loop c =
                  if c >= cHi then false
                  else keepFn (st, rowOff + c) orelse loop (c + 1)
              in
                loop cLo
              end
            fun gather (d, acc) =
              if d >= nd then List.rev acc
              else if diagKeep d then gather (d + 1, d :: acc)
              else gather (d + 1, acc)
            val kept = gather (0, [])
            val newNd = List.length kept
            val newOff = Vector.fromList (List.map (fn d => Vector.sub (offsets, d)) kept)
            val newDiags =
              if newNd = 0 then T.zeros dt [0, 0]
              else if not zeroDropped then
                if newNd = nd then diags
                else T.indexSelect {axis = 0} (diags, Vector.fromList kept)
              else
                let
                  val outMut = S.mutZero dt (newNd * l)
                  fun copyDiags (_, []) = ()
                    | copyDiags (dstD, srcD :: rest) =
                        let
                          val k = Vector.sub (offsets, srcD)
                          val (cLo, cHi) = diaBounds (#nrows a, #ncols a, l, k)
                          val srcOff = srcD * l
                          val dstOff = dstD * l
                          fun cp c =
                            if c >= cHi then ()
                            else
                              (if keepFn (st, srcOff + c) then
                                 S.mutCopyAt dt (st, srcOff + c, outMut, dstOff + c)
                               else ();
                               cp (c + 1))
                        in
                          cp cLo;
                          copyDiags (dstD + 1, rest)
                        end
                  val () = copyDiags (0, kept)
                in
                  T.reshape (S.toTensor1D dt (S.mutFreeze outMut), [newNd, l])
                end
          in
            fromDia dt {rows = #nrows a, cols = #ncols a, offsets = newOff, diags = newDiags}
          end
    end

  fun eliminateZeros (a : 'a t) : 'a t =
    let
      val dt = #dtype a
      val isZAt = S.makeIsZeroAt dt
    in
      filterStored false (fn (st, i) => not (isZAt (st, i))) a
    end

  fun prune {tol : real} (a : 'a t) : 'a t =
    let
      val () = S.validateFiniteTol tol
      val dt = #dtype a
      val absAt = S.makeAbsRealAt dt
    in
      filterStored true (fn (st, i) =>
        let
          val v = absAt (st, i)
        in
          Real.isNan v orelse v > tol
        end) a
    end

  fun rowEntries (a : 'a t, r : int) : (int * 'a) list =
    let
      val nrows = #nrows a
      val () =
        if r < 0 orelse r >= nrows then
          E.fail (E.IndexOutOfBounds, ("rowEntries: row " ^ Int.toString r ^ " out of bounds"))
        else ()
      val dt = #dtype a
    in
      case #repr a of
        RCsr {rowPtr, colIdx, values, canonical = true} =>
          let
            val s = Vector.sub (rowPtr, r)
            val e = Vector.sub (rowPtr, r + 1)
            val slice = S.sliceRange dt (values, s, e)
            val vec = S.toVector dt slice
          in
            List.tabulate (e - s, fn k => (Vector.sub (colIdx, s + k), Vector.sub (vec, k)))
          end
      | RDia {offsets, diags, ...} =>
          let
            val l = case T.shape diags of [_, ll] => ll | _ => 0
            val nd = Vector.length offsets
            val st = S.fromTensorFlat (T.contiguous diags)
            fun loop (d, acc) =
              if d >= nd then acc
              else
                let
                  val k = Vector.sub (offsets, d)
                  val c = r + k
                in
                  if c >= 0 andalso c < #ncols a andalso c < l then
                    loop (d + 1, (c, S.sub dt (st, d * l + c)) :: acc)
                  else loop (d + 1, acc)
                end
            val entries = loop (0, [])
          in
            sortAssocAsc entries
          end
      | _ =>
          let
            val csr = toCsr a
          in
            rowEntries (csr, r)
          end
    end

  fun colEntries (a : 'a t, c : int) : (int * 'a) list =
    let
      val ncols = #ncols a
      val () =
        if c < 0 orelse c >= ncols then
          E.fail (E.IndexOutOfBounds, ("colEntries: col " ^ Int.toString c ^ " out of bounds"))
        else ()
      val dt = #dtype a
    in
      case #repr a of
        RCsc {colPtr, rowIdx, values, canonical = true} =>
          let
            val s = Vector.sub (colPtr, c)
            val e = Vector.sub (colPtr, c + 1)
            val slice = S.sliceRange dt (values, s, e)
            val vec = S.toVector dt slice
          in
            List.tabulate (e - s, fn k => (Vector.sub (rowIdx, s + k), Vector.sub (vec, k)))
          end
      | RDia {offsets, diags, ...} =>
          let
            val l = case T.shape diags of [_, ll] => ll | _ => 0
            val nd = Vector.length offsets
            val st = S.fromTensorFlat (T.contiguous diags)
            fun loop (d, acc) =
              if d >= nd then acc
              else
                let
                  val k = Vector.sub (offsets, d)
                  val r = c - k
                in
                  if c < l andalso r >= 0 andalso r < #nrows a then
                    loop (d + 1, (r, S.sub dt (st, d * l + c)) :: acc)
                  else loop (d + 1, acc)
                end
            val entries = loop (0, [])
          in
            sortAssocAsc entries
          end
      | _ =>
          let
            val csc = toCsc a
          in
            colEntries (csc, c)
          end
    end

  fun sub (a : 'a t, r : int, c : int) : 'a =
    let
      val nrows = #nrows a
      val ncols = #ncols a
      val () =
        if r < 0 orelse r >= nrows orelse c < 0 orelse c >= ncols then
          E.fail (E.IndexOutOfBounds,
            ("sub (" ^ Int.toString r ^ ", " ^ Int.toString c ^ ") out of bounds"))
        else ()
      val dt = #dtype a
      val ops = S.algOps dt
    in
      case #repr a of
        RCsr {rowPtr, colIdx, values, canonical = true} =>
          (case bsearch (colIdx, Vector.sub (rowPtr, r), Vector.sub (rowPtr, r + 1), c) of
             SOME idx => S.sub dt (values, idx)
           | NONE => #zero ops)
      | RCsc {colPtr, rowIdx, values, canonical = true} =>
          (case bsearch (rowIdx, Vector.sub (colPtr, c), Vector.sub (colPtr, c + 1), r) of
             SOME idx => S.sub dt (values, idx)
           | NONE => #zero ops)
      | RDia {offsets, diags, ...} =>
          let
            val l = case T.shape diags of [_, ll] => ll | _ => 0
            val nd = Vector.length offsets
            val kTarget = c - r
            fun findD d =
              if d >= nd then NONE
              else if Vector.sub (offsets, d) = kTarget then SOME d
              else findD (d + 1)
          in
            if c >= l then #zero ops
            else
              case findD 0 of
                SOME d => T.get (diags, [d, c])
              | NONE => #zero ops
          end
      | RBsr {br, bc, blockPtr, blockIdx, blocks, canonical = true} =>
          let
            val bi = r div br
            val bj = c div bc
          in
            case bsearch (blockIdx, Vector.sub (blockPtr, bi), Vector.sub (blockPtr, bi + 1), bj) of
              SOME slot => T.get (blocks, [slot, r mod br, c mod bc])
            | NONE => #zero ops
          end
      | RBsc {br, bc, blockPtr, blockIdx, blocks, canonical = true} =>
          let
            val bi = r div br
            val bj = c div bc
          in
            case bsearch (blockIdx, Vector.sub (blockPtr, bj), Vector.sub (blockPtr, bj + 1), bi) of
              SOME slot => T.get (blocks, [slot, r mod br, c mod bc])
            | NONE => #zero ops
          end
      | _ =>
          let
            val csr = toCsr a
          in
            sub (csr, r, c)
          end
    end

  fun diag (k : int) (a : 'a t) : 'a T.t =
    let
      val dt = #dtype a
      val nrows = #nrows a
      val ncols = #ncols a
      val zeroInf = IntInf.fromInt 0
      val nrInf = IntInf.fromInt nrows
      val ncInf = IntInf.fromInt ncols
      val kInf = IntInf.fromInt k
      val lenInf =
        if nrows <= 0 orelse ncols <= 0 then zeroInf
        else if k >= 0 then IntInf.max (zeroInf, IntInf.min (nrInf, IntInf.- (ncInf, kInf)))
        else IntInf.max (zeroInf, IntInf.min (IntInf.+ (nrInf, kInf), ncInf))
      val len = IntInf.toInt lenInf
    in
      if len = 0 then T.zeros dt [0]
      else
        let
          val csr = toCsr a
          val (rp, ci, st) =
            case #repr csr of
              RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
            | _ => E.fail (E.InvalidFormat, "internal CSR expected")
          val outArr = S.mutZero dt len
          val rStart = if k >= 0 then 0 else IntInf.toInt (IntInf.~ kInf)
          fun loop i =
            if i >= len then ()
            else
              let
                val r = rStart + i
                val c = IntInf.toInt (IntInf.+ (IntInf.fromInt r, kInf))
              in
                (case bsearch (ci, Vector.sub (rp, r), Vector.sub (rp, r + 1), c) of
                   SOME idx => S.mutCopyAt dt (st, idx, outArr, i)
                 | NONE => ());
                loop (i + 1)
              end
          val () = loop 0
        in
          S.toTensor1D dt (S.mutFreeze outArr)
        end
    end

  (* ---- Symmetry & Hermitian Checks ---- *)

  fun isStructurallySymmetric (a : 'a t) : bool =
    if #nrows a <> #ncols a then false
    else
      let
        val csr = toCsr a
        val csc = toCsc csr
        val (rp, ci) =
          case #repr csr of RCsr {rowPtr, colIdx, ...} => (rowPtr, colIdx) | _ => (Vector.fromList [], Vector.fromList [])
        val (cp, ri) =
          case #repr csc of RCsc {colPtr, rowIdx, ...} => (colPtr, rowIdx) | _ => (Vector.fromList [], Vector.fromList [])
      in
        rp = cp andalso ci = ri
      end

  fun checkSymmetryAux (conjCheck : bool) (tol : real) (a : 'a t) : bool =
    let
      val () = S.validateFiniteTol tol
    in
      if #nrows a <> #ncols a then false
      else
        let
          val dt = #dtype a
          val csr = toCsr a
          val csc = toCsc csr
          val n = #nrows a
        in
          case (D.id dt, #repr csr, #repr csc) of
            (D.F64,
             RCsr {rowPtr = rp, colIdx = ci, values = S.SReal64 rvR, ...},
             RCsc {colPtr = cp, rowIdx = ri, values = S.SReal64 rvC, ...}) =>
              let
                fun checkRow r =
                  if r >= n then true
                  else
                    let
                      val rs = Vector.sub (rp, r)
                      val re = Vector.sub (rp, r + 1)
                      val cs = Vector.sub (cp, r)
                      val ce = Vector.sub (cp, r + 1)
                      fun merge (kr, kc) =
                        if kr >= re andalso kc >= ce then true
                        else if kr < re andalso (kc >= ce orelse Vector.sub (ci, kr) < Vector.sub (ri, kc)) then
                          Real.abs (RealVector.sub (rvR, kr)) <= tol andalso merge (kr + 1, kc)
                        else if kc < ce andalso (kr >= re orelse Vector.sub (ri, kc) < Vector.sub (ci, kr)) then
                          Real.abs (RealVector.sub (rvC, kc)) <= tol andalso merge (kr, kc + 1)
                        else
                          let
                            val d = Real.abs (RealVector.sub (rvR, kr) - RealVector.sub (rvC, kc))
                          in
                            Real.isFinite d andalso d <= tol andalso merge (kr + 1, kc + 1)
                          end
                    in
                      merge (rs, cs) andalso checkRow (r + 1)
                    end
              in
                checkRow 0
              end
          | (D.C128,
             RCsr {rowPtr = rp, colIdx = ci, values = S.SC128 rvR, ...},
             RCsc {colPtr = cp, rowIdx = ri, values = S.SC128 rvC, ...}) =>
              let
                fun checkRow r =
                  if r >= n then true
                  else
                    let
                      val rs = Vector.sub (rp, r)
                      val re = Vector.sub (rp, r + 1)
                      val cs = Vector.sub (cp, r)
                      val ce = Vector.sub (cp, r + 1)
                      fun merge (kr, kc) =
                        if kr >= re andalso kc >= ce then true
                        else if kr < re andalso (kc >= ce orelse Vector.sub (ci, kr) < Vector.sub (ri, kc)) then
                          let
                            val m = S.hypot (RealVector.sub (rvR, 2 * kr), RealVector.sub (rvR, 2 * kr + 1))
                          in
                            Real.isFinite m andalso m <= tol andalso merge (kr + 1, kc)
                          end
                        else if kc < ce andalso (kr >= re orelse Vector.sub (ri, kc) < Vector.sub (ci, kr)) then
                          let
                            val m = S.hypot (RealVector.sub (rvC, 2 * kc), RealVector.sub (rvC, 2 * kc + 1))
                          in
                            Real.isFinite m andalso m <= tol andalso merge (kr, kc + 1)
                          end
                        else
                          let
                            val r1 = RealVector.sub (rvR, 2 * kr)
                            val i1 = RealVector.sub (rvR, 2 * kr + 1)
                            val r2 = RealVector.sub (rvC, 2 * kc)
                            val i2 =
                              if conjCheck then ~ (RealVector.sub (rvC, 2 * kc + 1))
                              else RealVector.sub (rvC, 2 * kc + 1)
                            val d = S.hypot (r1 - r2, i1 - i2)
                          in
                            Real.isFinite d andalso d <= tol andalso merge (kr + 1, kc + 1)
                          end
                    in
                      merge (rs, cs) andalso checkRow (r + 1)
                    end
              in
                checkRow 0
              end
          | (_,
             RCsr {rowPtr = rp, colIdx = ci, values = stR, ...},
             RCsc {colPtr = cp, rowIdx = ri, values = stC, ...}) =>
              let
                val absAt = S.makeAbsRealAt dt
                val intAtOpt = S.makeIntInfAtOpt dt
                val ops = S.algOps dt
                val subOp = #sub ops
                val conjOp = #conj ops
                val absReal = #absReal ops
                fun pairDiff (kr, kc) =
                  case intAtOpt of
                    SOME getZ =>
                      Real.fromLargeInt (IntInf.abs (IntInf.- (getZ (stR, kr), getZ (stC, kc))))
                  | NONE =>
                      let
                        val v1 = S.sub dt (stR, kr)
                        val v2 = S.sub dt (stC, kc)
                        val v2' = if conjCheck then conjOp v2 else v2
                      in
                        absReal (subOp (v1, v2'))
                      end
                fun checkRow r =
                  if r >= n then true
                  else
                    let
                      val rs = Vector.sub (rp, r)
                      val re = Vector.sub (rp, r + 1)
                      val cs = Vector.sub (cp, r)
                      val ce = Vector.sub (cp, r + 1)
                      fun merge (kr, kc) =
                        if kr >= re andalso kc >= ce then true
                        else if kr < re andalso (kc >= ce orelse Vector.sub (ci, kr) < Vector.sub (ri, kc)) then
                          absAt (stR, kr) <= tol andalso merge (kr + 1, kc)
                        else if kc < ce andalso (kr >= re orelse Vector.sub (ri, kc) < Vector.sub (ci, kr)) then
                          absAt (stC, kc) <= tol andalso merge (kr, kc + 1)
                        else
                          let
                            val diff = pairDiff (kr, kc)
                          in
                            Real.isFinite diff andalso diff <= tol andalso merge (kr + 1, kc + 1)
                          end
                    in
                      merge (rs, cs) andalso checkRow (r + 1)
                    end
              in
                checkRow 0
              end
          | _ => E.fail (E.InvalidFormat, "internal CSR/CSC mismatch")
        end
    end

  fun isSymmetric {tol : real} (a : 'a t) : bool =
    checkSymmetryAux false tol a

  fun isHermitian {tol : real} (a : 'a t) : bool =
    checkSymmetryAux true tol a

  (* ---- Conj, Adjoint, Tril, Triu, Slicing, Permute, Scaling ---- *)

  fun conj (a : 'a t) : 'a t =
    let
      val dt = #dtype a
    in
      if not (D.isComplex (D.id dt)) then a
      else
        let
          val newRepr =
            case #repr a of
              RCsr {rowPtr, colIdx, values, canonical} =>
                RCsr {rowPtr = rowPtr, colIdx = colIdx, values = S.conjStorage dt values, canonical = canonical}
            | RCsc {colPtr, rowIdx, values, canonical} =>
                RCsc {colPtr = colPtr, rowIdx = rowIdx, values = S.conjStorage dt values, canonical = canonical}
            | RCoo {rowIdx, colIdx, values, canonical} =>
                RCoo {rowIdx = rowIdx, colIdx = colIdx, values = S.conjStorage dt values, canonical = canonical}
            | RBsr {br, bc, blockPtr, blockIdx, blocks, canonical} =>
                RBsr {br = br, bc = bc, blockPtr = blockPtr, blockIdx = blockIdx, blocks = T.conj blocks, canonical = canonical}
            | RBsc {br, bc, blockPtr, blockIdx, blocks, canonical} =>
                RBsc {br = br, bc = bc, blockPtr = blockPtr, blockIdx = blockIdx, blocks = T.conj blocks, canonical = canonical}
            | RDia {offsets, diags, nnzCount} =>
                RDia {offsets = offsets, diags = T.conj diags, nnzCount = nnzCount}
        in
          {dtype = dt, nrows = #nrows a, ncols = #ncols a, repr = newRepr}
        end
    end

  fun adjoint (a : 'a t) : 'a t = conj (transpose a)

  fun tril (k : int) (a : 'a t) : 'a t =
    let
      val csr = toCsr a
      val dt = #dtype csr
      val nrows = #nrows csr
      val ncols = #ncols csr
      val kInf = IntInf.fromInt k
      val zeroInf = IntInf.fromInt 0
      val lastColInf = IntInf.fromInt (ncols - 1)
    in
      case #repr csr of
        RCsr {rowPtr, colIdx, values, canonical} =>
          let
            val newRp = Array.array (nrows + 1, 0)
            val kept = ref ([] : int list)
            fun scan (r, outPos) =
              if r >= nrows then Array.update (newRp, nrows, outPos)
              else
                let
                  val () = Array.update (newRp, r, outPos)
                  val s = Vector.sub (rowPtr, r)
                  val e = Vector.sub (rowPtr, r + 1)
                  val cLimitInf = IntInf.+ (IntInf.fromInt r, kInf)
                  val cnt =
                    if IntInf.< (cLimitInf, zeroInf) then 0
                    else if IntInf.>= (cLimitInf, lastColInf) then
                      let
                        fun keepAll idx =
                          if idx >= e then e - s
                          else (kept := idx :: !kept; keepAll (idx + 1))
                      in
                        keepAll s
                      end
                    else
                      let
                        val cLimit = IntInf.toInt cLimitInf
                        fun step (idx, cnt) =
                          if idx >= e then cnt
                          else if Vector.sub (colIdx, idx) <= cLimit then
                            (kept := idx :: !kept; step (idx + 1, cnt + 1))
                          else cnt
                      in
                        step (s, 0)
                      end
                in
                  scan (r + 1, outPos + cnt)
                end
            val () = scan (0, 0)
            val idxs = List.rev (!kept)
            val newCi = Vector.fromList (List.map (fn idx => Vector.sub (colIdx, idx)) idxs)
            val newVs = S.sliceIndices dt (values, idxs)
          in
            {dtype = dt, nrows = nrows, ncols = ncols,
             repr = RCsr {rowPtr = Array.vector newRp, colIdx = newCi, values = newVs, canonical = canonical}}
          end
      | _ => csr
    end

  fun triu (k : int) (a : 'a t) : 'a t =
    let
      val csr = toCsr a
      val dt = #dtype csr
      val nrows = #nrows csr
      val ncols = #ncols csr
      val kInf = IntInf.fromInt k
      val zeroInf = IntInf.fromInt 0
      val ncInf = IntInf.fromInt ncols
    in
      case #repr csr of
        RCsr {rowPtr, colIdx, values, canonical} =>
          let
            val newRp = Array.array (nrows + 1, 0)
            val kept = ref ([] : int list)
            fun scan (r, outPos) =
              if r >= nrows then Array.update (newRp, nrows, outPos)
              else
                let
                  val () = Array.update (newRp, r, outPos)
                  val s = Vector.sub (rowPtr, r)
                  val e = Vector.sub (rowPtr, r + 1)
                  val cMinInf = IntInf.+ (IntInf.fromInt r, kInf)
                  val cnt =
                    if IntInf.>= (cMinInf, ncInf) then 0
                    else if IntInf.<= (cMinInf, zeroInf) then
                      let
                        fun keepAll idx =
                          if idx >= e then e - s
                          else (kept := idx :: !kept; keepAll (idx + 1))
                      in
                        keepAll s
                      end
                    else
                      let
                        val cMin = IntInf.toInt cMinInf
                        fun step (idx, cnt) =
                          if idx >= e then cnt
                          else if Vector.sub (colIdx, idx) >= cMin then
                            (kept := idx :: !kept; step (idx + 1, cnt + 1))
                          else step (idx + 1, cnt)
                      in
                        step (s, 0)
                      end
                in
                  scan (r + 1, outPos + cnt)
                end
            val () = scan (0, 0)
            val idxs = List.rev (!kept)
            val newCi = Vector.fromList (List.map (fn idx => Vector.sub (colIdx, idx)) idxs)
            val newVs = S.sliceIndices dt (values, idxs)
          in
            {dtype = dt, nrows = nrows, ncols = ncols,
             repr = RCsr {rowPtr = Array.vector newRp, colIdx = newCi, values = newVs, canonical = canonical}}
          end
      | _ => csr
    end

  fun sliceRows (a : 'a t, idxs : int vector) : 'a t =
    let
      val csr = toCsr a
      val dt = #dtype csr
      val nrows = #nrows csr
      val ncols = #ncols csr
      val outRows = Vector.length idxs
      val () = S.validateDim L.default "rows" outRows
      val (rp, ci, st) =
        case #repr csr of
          RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
        | _ => E.fail (E.InvalidFormat, "internal CSR")
      val newRp = Array.array (outRows + 1, 0)
      val maxNnzInf = IntInf.fromInt (#maxNnz L.default)
      fun countOut (i, accInf) =
        if i >= outRows then Array.update (newRp, outRows, IntInf.toInt accInf)
        else
          let
            val r = Vector.sub (idxs, i)
            val () =
              if r < 0 orelse r >= nrows then
                E.fail (E.IndexOutOfBounds, ("sliceRows: index " ^ Int.toString r ^ " out of bounds"))
              else ()
            val () = Array.update (newRp, i, IntInf.toInt accInf)
            val len = Vector.sub (rp, r + 1) - Vector.sub (rp, r)
            val nextInf = IntInf.+ (accInf, IntInf.fromInt len)
            val () =
              if IntInf.> (nextInf, maxNnzInf) orelse IntInf.> (nextInf, S.maxIntInf) then
                E.fail (E.LimitExceeded,
                  ("sliceRows nnz " ^ IntInf.toString nextInf
                   ^ " exceeds maxNnz " ^ Int.toString (#maxNnz L.default)))
              else ()
          in
            countOut (i + 1, nextInf)
          end
      val () = countOut (0, IntInf.fromInt 0)
      val outNnz = Array.sub (newRp, outRows)
      val newCi = Array.array (outNnz, 0)
      val outArr = S.mutZero dt outNnz
      fun fillOut (i, dst) =
        if i >= outRows then ()
        else
          let
            val r = Vector.sub (idxs, i)
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun cp (k, d) =
              if k >= e then d
              else
                (Array.update (newCi, d, Vector.sub (ci, k));
                 S.mutCopyAt dt (st, k, outArr, d);
                 cp (k + 1, d + 1))
          in
            fillOut (i + 1, cp (s, dst))
          end
      val () = fillOut (0, 0)
    in
      {
        dtype = dt,
        nrows = outRows,
        ncols = ncols,
        repr = RCsr {
          rowPtr = Array.vector newRp,
          colIdx = Array.vector newCi,
          values = S.mutFreeze outArr,
          canonical = true
        }
      }
    end

  fun sliceCols (a : 'a t, idxs : int vector) : 'a t =
    transpose (sliceRows (transpose a, idxs))

  fun validatePerm (n : int, p : int vector, label : string) : int vector =
    let
      val () =
        if Vector.length p <> n then
          E.fail (E.DimensionMismatch, (label ^ " length " ^ Int.toString (Vector.length p) ^ " <> " ^ Int.toString n))
        else ()
      val inv = Array.array (n, ~1)
      fun loop i =
        if i >= n then ()
        else
          let
            val v = Vector.sub (p, i)
          in
            if v < 0 orelse v >= n then
              E.fail (E.IndexOutOfBounds, (label ^ " index " ^ Int.toString v ^ " out of bounds"))
            else if Array.sub (inv, v) <> ~1 then
              E.fail (E.InvalidOption, (label ^ " is not a valid permutation (duplicate " ^ Int.toString v ^ ")"))
            else
              (Array.update (inv, v, i); loop (i + 1))
          end
      val () = loop 0
    in
      Array.vector inv
    end

  fun permute {rowPerm : int vector option, colPerm : int vector option} (a : 'a t) : 'a t =
    let
      val nrows = #nrows a
      val ncols = #ncols a
      val rowSel =
        case rowPerm of
          NONE => a
        | SOME p =>
            let val _ = validatePerm (nrows, p, "rowPerm")
            in sliceRows (a, p) end
    in
      case colPerm of
        NONE => rowSel
      | SOME q =>
          let
            val invQ = validatePerm (ncols, q, "colPerm")
            val csr = toCsr rowSel
            val dt = #dtype csr
            val (rp, ci, st) =
              case #repr csr of
                RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
              | _ => E.fail (E.InvalidFormat, "internal CSR")
            val nnz = Vector.length ci
            val pairs = Array.array (nnz, (0, 0))
            fun mapCol i =
              if i >= nnz then ()
              else (Array.update (pairs, i, (Vector.sub (invQ, Vector.sub (ci, i)), i)); mapCol (i + 1))
            val () = mapCol 0
            fun sortRows r =
              if r >= nrows then ()
              else
                (sortPairsAsc (pairs, Vector.sub (rp, r), Vector.sub (rp, r + 1));
                 sortRows (r + 1))
            val () = sortRows 0
            val newCi = Vector.tabulate (nnz, fn i => #1 (Array.sub (pairs, i)))
            val idxs = List.tabulate (nnz, fn i => #2 (Array.sub (pairs, i)))
            val newSt = S.sliceIndices dt (st, idxs)
          in
            {
              dtype = dt,
              nrows = nrows,
              ncols = ncols,
              repr = RCsr {
                rowPtr = rp,
                colIdx = newCi,
                values = newSt,
                canonical = true
              }
            }
          end
    end

  fun scaleRows (a : 'a t, w : 'a T.t) : 'a t =
    let
      val dt = #dtype a
      val () = S.checkSameDtype (dt, T.dtype w)
      val () =
        if T.rank w <> 1 orelse T.size w <> #nrows a then
          E.fail (E.DimensionMismatch, "scaleRows: weight tensor must be 1-D of length rows")
        else ()
      val () = S.checkFiniteTensor w
      val csr = toCsr a
      val nrows = #nrows csr
      val (rp, ci, st) =
        case #repr csr of
          RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
        | _ => E.fail (E.InvalidFormat, "internal CSR")
      val nnz = Vector.length ci
      val wC = T.contiguous w
      val newSt =
        case (D.id dt, st) of
          (D.F64, S.SReal64 rv) =>
            let
              val wRv = T.toRealVector (DT.unpackExn D.f64 (DT.pack wC))
              val out = RealArray.array (nnz, 0.0)
              fun loopR r =
                if r >= nrows then ()
                else
                  let
                    val wr = RealVector.sub (wRv, r)
                    val s = Vector.sub (rp, r)
                    val e = Vector.sub (rp, r + 1)
                    fun loopK k =
                      if k >= e then ()
                      else (RealArray.update (out, k, RealVector.sub (rv, k) * wr); loopK (k + 1))
                  in
                    loopK s;
                    loopR (r + 1)
                  end
              val () = loopR 0
            in
              S.SReal64 (RealArray.vector out)
            end
        | (D.C128, S.SC128 rv) =>
            let
              val wVec = T.toVector (DT.unpackExn D.c128 (DT.pack wC))
              val out = RealArray.array (2 * nnz, 0.0)
              fun loopR r =
                if r >= nrows then ()
                else
                  let
                    val {re = wr, im = wi} = Vector.sub (wVec, r)
                    val s = Vector.sub (rp, r)
                    val e = Vector.sub (rp, r + 1)
                    fun loopK k =
                      if k >= e then ()
                      else
                        let
                          val ar = RealVector.sub (rv, 2 * k)
                          val ai = RealVector.sub (rv, 2 * k + 1)
                        in
                          RealArray.update (out, 2 * k, ar * wr - ai * wi);
                          RealArray.update (out, 2 * k + 1, ar * wi + ai * wr);
                          loopK (k + 1)
                        end
                  in
                    loopK s;
                    loopR (r + 1)
                  end
              val () = loopR 0
            in
              S.SC128 (RealArray.vector out)
            end
        | _ =>
            let
              val ops = S.algOps dt
              val mulOp = #mul ops
              val wVec = T.toVector wC
              val vVec = S.toVector dt st
              val out = Array.array (nnz, #zero ops)
              fun loopR r =
                if r >= nrows then ()
                else
                  let
                    val wr = Vector.sub (wVec, r)
                    val s = Vector.sub (rp, r)
                    val e = Vector.sub (rp, r + 1)
                    fun loopK k =
                      if k >= e then ()
                      else (Array.update (out, k, mulOp (Vector.sub (vVec, k), wr)); loopK (k + 1))
                  in
                    loopK s;
                    loopR (r + 1)
                  end
              val () = loopR 0
            in
              S.fromVector dt (Array.vector out)
            end
    in
      {
        dtype = dt,
        nrows = nrows,
        ncols = #ncols csr,
        repr = RCsr {rowPtr = rp, colIdx = ci, values = newSt, canonical = true}
      }
    end

  fun scaleCols (a : 'a t, w : 'a T.t) : 'a t =
    let
      val dt = #dtype a
      val () = S.checkSameDtype (dt, T.dtype w)
      val () =
        if T.rank w <> 1 orelse T.size w <> #ncols a then
          E.fail (E.DimensionMismatch, "scaleCols: weight tensor must be 1-D of length cols")
        else ()
      val () = S.checkFiniteTensor w
      val csr = toCsr a
      val nrows = #nrows csr
      val (rp, ci, st) =
        case #repr csr of
          RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
        | _ => E.fail (E.InvalidFormat, "internal CSR")
      val nnz = Vector.length ci
      val wC = T.contiguous w
      val newSt =
        case (D.id dt, st) of
          (D.F64, S.SReal64 rv) =>
            let
              val wRv = T.toRealVector (DT.unpackExn D.f64 (DT.pack wC))
              val out = RealArray.array (nnz, 0.0)
              fun loopK k =
                if k >= nnz then ()
                else
                  (RealArray.update (out, k, RealVector.sub (rv, k) * RealVector.sub (wRv, Vector.sub (ci, k)));
                   loopK (k + 1))
              val () = loopK 0
            in
              S.SReal64 (RealArray.vector out)
            end
        | (D.C128, S.SC128 rv) =>
            let
              val wVec = T.toVector (DT.unpackExn D.c128 (DT.pack wC))
              val out = RealArray.array (2 * nnz, 0.0)
              fun loopK k =
                if k >= nnz then ()
                else
                  let
                    val {re = wr, im = wi} = Vector.sub (wVec, Vector.sub (ci, k))
                    val ar = RealVector.sub (rv, 2 * k)
                    val ai = RealVector.sub (rv, 2 * k + 1)
                  in
                    RealArray.update (out, 2 * k, ar * wr - ai * wi);
                    RealArray.update (out, 2 * k + 1, ar * wi + ai * wr);
                    loopK (k + 1)
                  end
              val () = loopK 0
            in
              S.SC128 (RealArray.vector out)
            end
        | _ =>
            let
              val ops = S.algOps dt
              val mulOp = #mul ops
              val wVec = T.toVector wC
              val vVec = S.toVector dt st
              val out = Array.array (nnz, #zero ops)
              fun loopK k =
                if k >= nnz then ()
                else
                  (Array.update (out, k, mulOp (Vector.sub (vVec, k), Vector.sub (wVec, Vector.sub (ci, k))));
                   loopK (k + 1))
              val () = loopK 0
            in
              S.fromVector dt (Array.vector out)
            end
    in
      {
        dtype = dt,
        nrows = nrows,
        ncols = #ncols csr,
        repr = RCsr {rowPtr = rp, colIdx = ci, values = newSt, canonical = true}
      }
    end

  fun colNormsSq (a : f64) : Tensor.f64 =
    let
      val csr = toCsr a
      val ncols = #ncols csr
      val (ci, rv) =
        case #repr csr of
          RCsr {colIdx, values = S.SReal64 rv, ...} => (colIdx, rv)
        | _ => (Vector.fromList [], RealVector.fromList [])
      val nnz = Vector.length ci
      val acc = RealArray.array (ncols, 0.0)
      fun loop k =
        if k >= nnz then ()
        else
          let
            val c = Vector.sub (ci, k)
            val v = RealVector.sub (rv, k)
          in
            RealArray.update (acc, c, RealArray.sub (acc, c) + v * v);
            loop (k + 1)
          end
      val () = loop 0
    in
      T.fromRealVector ([ncols], RealArray.vector acc)
    end

  fun rowNormsSq (a : f64) : Tensor.f64 =
    let
      val csr = toCsr a
      val nrows = #nrows csr
      val (rp, rv) =
        case #repr csr of
          RCsr {rowPtr, values = S.SReal64 rv, ...} => (rowPtr, rv)
        | _ => (Vector.fromList [], RealVector.fromList [])
      val acc = RealArray.array (nrows, 0.0)
      fun loopR r =
        if r >= nrows then ()
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun sumK (k, accV) =
              if k >= e then accV
              else
                let val v = RealVector.sub (rv, k)
                in sumK (k + 1, accV + v * v) end
          in
            RealArray.update (acc, r, sumK (s, 0.0));
            loopR (r + 1)
          end
      val () = loopR 0
    in
      T.fromRealVector ([nrows], RealArray.vector acc)
    end

  (* ---- Stacking, Block Matrices & Kronecker ---- *)

  fun hstack (ms : 'a t list) : 'a t =
    case ms of
      [] => E.fail (E.InvalidOption, "hstack requires a non-empty list of matrices")
    | m0 :: rest =>
        let
          val dt = #dtype m0
          val nrows = #nrows m0
          val csrs = List.map (fn m =>
            let
              val () = S.checkSameDtype (dt, #dtype m)
              val () =
                if #nrows m <> nrows then
                  E.fail (E.DimensionMismatch, "hstack: all matrices must have identical row count")
                else ()
            in
              toCsr m
            end) ms
          val totalColsInf = List.foldl (fn (m, acc) => IntInf.+ (acc, IntInf.fromInt (#ncols m))) (IntInf.fromInt 0) csrs
          val () =
            if IntInf.> (totalColsInf, IntInf.fromInt (#maxDim L.default)) orelse IntInf.> (totalColsInf, S.maxIntInf) then
              E.fail (E.LimitExceeded, "hstack total columns exceed maxDim")
            else ()
          val totalCols = IntInf.toInt totalColsInf
          val totalNnzInf = List.foldl (fn (m, acc) => IntInf.+ (acc, IntInf.fromInt (nnz m))) (IntInf.fromInt 0) csrs
          val totalNnz = S.validateNnzInf L.default totalNnzInf
          val newRp = Array.array (nrows + 1, 0)
          val newCi = Array.array (totalNnz, 0)
          val outArr = S.mutZero dt totalNnz
          fun fillRow (r, dst) =
            if r >= nrows then Array.update (newRp, nrows, dst)
            else
              let
                val () = Array.update (newRp, r, dst)
                fun loopBlocks ([] : 'a t list, _ : int, d : int) : int = d
                  | loopBlocks (m :: rem, colOff, d) =
                      (case #repr m of
                         RCsr {rowPtr, colIdx, values, ...} =>
                           let
                             val s = Vector.sub (rowPtr, r)
                             val e = Vector.sub (rowPtr, r + 1)
                             fun cp (k, dd) =
                               if k >= e then dd
                               else
                                 (Array.update (newCi, dd, colOff + Vector.sub (colIdx, k));
                                  S.mutCopyAt dt (values, k, outArr, dd);
                                  cp (k + 1, dd + 1))
                           in
                             loopBlocks (rem, colOff + #ncols m, cp (s, d))
                           end
                       | _ => d)
              in
                fillRow (r + 1, loopBlocks (csrs, 0, dst))
              end
          val () = fillRow (0, 0)
        in
          {
            dtype = dt,
            nrows = nrows,
            ncols = totalCols,
            repr = RCsr {
              rowPtr = Array.vector newRp,
              colIdx = Array.vector newCi,
              values = S.mutFreeze outArr,
              canonical = true
            }
          }
        end

  fun vstack (ms : 'a t list) : 'a t =
    case ms of
      [] => E.fail (E.InvalidOption, "vstack requires a non-empty list of matrices")
    | m0 :: _ =>
        let
          val dt = #dtype m0
          val ncols = #ncols m0
          val csrs = List.map (fn m =>
            let
              val () = S.checkSameDtype (dt, #dtype m)
              val () =
                if #ncols m <> ncols then
                  E.fail (E.DimensionMismatch, "vstack: all matrices must have identical column count")
                else ()
            in
              toCsr m
            end) ms
          val totalRowsInf = List.foldl (fn (m, acc) => IntInf.+ (acc, IntInf.fromInt (#nrows m))) (IntInf.fromInt 0) csrs
          val () =
            if IntInf.> (totalRowsInf, IntInf.fromInt (#maxDim L.default)) orelse IntInf.> (totalRowsInf, S.maxIntInf) then
              E.fail (E.LimitExceeded, "vstack total rows exceed maxDim")
            else ()
          val totalRows = IntInf.toInt totalRowsInf
          val totalNnzInf = List.foldl (fn (m, acc) => IntInf.+ (acc, IntInf.fromInt (nnz m))) (IntInf.fromInt 0) csrs
          val totalNnz = S.validateNnzInf L.default totalNnzInf
          val newRp = Array.array (totalRows + 1, 0)
          fun buildRp ([] : 'a t list, _ : int, nnzOff : int, ciAcc : int vector list, stAcc : 'a S.storage list) : int vector * 'a S.storage =
                (Array.update (newRp, totalRows, nnzOff);
                 (Vector.concat (List.rev ciAcc), S.concat dt (List.rev stAcc)))
            | buildRp (m :: rem, rPos, nnzOff, ciAcc, stAcc) =
                (case #repr m of
                   RCsr {rowPtr, colIdx, values, ...} =>
                     let
                       val mr = #nrows m
                       fun fill i =
                         if i >= mr then ()
                         else (Array.update (newRp, rPos + i, nnzOff + Vector.sub (rowPtr, i)); fill (i + 1))
                       val () = fill 0
                     in
                       buildRp (rem, rPos + mr, nnzOff + Vector.length colIdx, colIdx :: ciAcc, values :: stAcc)
                     end
                 | _ => buildRp (rem, rPos, nnzOff, ciAcc, stAcc))
          val (newCi, newSt) = buildRp (csrs, 0, 0, [], [])
        in
          {
            dtype = dt,
            nrows = totalRows,
            ncols = ncols,
            repr = RCsr {
              rowPtr = Array.vector newRp,
              colIdx = newCi,
              values = newSt,
              canonical = true
            }
          }
        end

  fun blockDiag (ms : 'a t list) : 'a t =
    case ms of
      [] => E.fail (E.InvalidOption, "blockDiag requires a non-empty list of matrices")
    | m0 :: _ =>
        let
          val dt = #dtype m0
          val csrs = List.map (fn m => (S.checkSameDtype (dt, #dtype m); toCsr m)) ms
          val totalRowsInf = List.foldl (fn (m, acc) => IntInf.+ (acc, IntInf.fromInt (#nrows m))) (IntInf.fromInt 0) csrs
          val totalColsInf = List.foldl (fn (m, acc) => IntInf.+ (acc, IntInf.fromInt (#ncols m))) (IntInf.fromInt 0) csrs
          val () =
            if IntInf.> (totalRowsInf, IntInf.fromInt (#maxDim L.default)) orelse IntInf.> (totalColsInf, IntInf.fromInt (#maxDim L.default)) then
              E.fail (E.LimitExceeded, "blockDiag dimensions exceed maxDim")
            else ()
          val totalRows = IntInf.toInt totalRowsInf
          val totalCols = IntInf.toInt totalColsInf
          val totalNnzInf = List.foldl (fn (m, acc) => IntInf.+ (acc, IntInf.fromInt (nnz m))) (IntInf.fromInt 0) csrs
          val totalNnz = S.validateNnzInf L.default totalNnzInf
          val newRp = Array.array (totalRows + 1, 0)
          val newCi = Array.array (totalNnz, 0)
          fun fill ([] : 'a t list, _ : int, _ : int, nnzOff : int, stAcc : 'a S.storage list) : 'a S.storage =
                (Array.update (newRp, totalRows, nnzOff);
                 S.concat dt (List.rev stAcc))
            | fill (m :: rem, rOff, cOff, nnzOff, stAcc) =
                (case #repr m of
                   RCsr {rowPtr, colIdx, values, ...} =>
                     let
                       val mr = #nrows m
                       val mn = Vector.length colIdx
                       fun fillR i =
                         if i >= mr then ()
                         else (Array.update (newRp, rOff + i, nnzOff + Vector.sub (rowPtr, i)); fillR (i + 1))
                       val () = fillR 0
                       fun fillC k =
                         if k >= mn then ()
                         else (Array.update (newCi, nnzOff + k, cOff + Vector.sub (colIdx, k)); fillC (k + 1))
                       val () = fillC 0
                     in
                       fill (rem, rOff + mr, cOff + #ncols m, nnzOff + mn, values :: stAcc)
                     end
                 | _ => fill (rem, rOff, cOff, nnzOff, stAcc))
          val newSt = fill (csrs, 0, 0, 0, [])
        in
          {
            dtype = dt,
            nrows = totalRows,
            ncols = totalCols,
            repr = RCsr {
              rowPtr = Array.vector newRp,
              colIdx = Array.vector newCi,
              values = newSt,
              canonical = true
            }
          }
        end

  fun bmat (grid : 'a t option list list) : 'a t =
    let
      val nBlockRows = List.length grid
      val () = if nBlockRows = 0 then E.fail (E.InvalidOption, "bmat requires a non-empty grid") else ()
      val nBlockCols = List.length (hd grid)
      val () = if nBlockCols = 0 then E.fail (E.InvalidOption, "bmat requires non-empty grid rows") else ()
      val () =
        if List.exists (fn row => List.length row <> nBlockCols) grid then
          E.fail (E.DimensionMismatch, "bmat grid rows must have equal length")
        else ()
      val rowHeights = Array.array (nBlockRows, ~1)
      val colWidths = Array.array (nBlockCols, ~1)
      val dtOpt : 'a D.dtype option ref = ref NONE
      fun checkGrid (_ : int, [] : 'a t option list list) : unit = ()
        | checkGrid (ri, row :: remRows) =
            let
              fun checkRow (_ : int, [] : 'a t option list) : unit = ()
                | checkRow (ci, NONE :: remCols) = checkRow (ci + 1, remCols)
                | checkRow (ci, SOME (m : 'a t) :: remCols) =
                    let
                      val () =
                        case !dtOpt of
                          NONE => dtOpt := SOME (#dtype m)
                        | SOME dt => S.checkSameDtype (dt, #dtype m)
                      val hr = Array.sub (rowHeights, ri)
                      val wc = Array.sub (colWidths, ci)
                      val () =
                        if hr = ~1 then Array.update (rowHeights, ri, #nrows m)
                        else if hr <> #nrows m then E.fail (E.DimensionMismatch, "bmat row height mismatch")
                        else ()
                      val () =
                        if wc = ~1 then Array.update (colWidths, ci, #ncols m)
                        else if wc <> #ncols m then E.fail (E.DimensionMismatch, "bmat column width mismatch")
                        else ()
                    in
                      checkRow (ci + 1, remCols)
                    end
            in
              checkRow (0, row);
              checkGrid (ri + 1, remRows)
            end
      val () = checkGrid (0, grid)
      val dt =
        case !dtOpt of
          SOME d => d
        | NONE => E.fail (E.InvalidOption, "bmat grid must contain at least one SOME block")
      fun checkResolved (arr, n, label) =
        let
          fun loop i =
            if i >= n then ()
            else if Array.sub (arr, i) < 0 then
              E.fail (E.DimensionMismatch, ("bmat " ^ label ^ " " ^ Int.toString i ^ " is completely NONE"))
            else loop (i + 1)
        in
          loop 0
        end
      val () = checkResolved (rowHeights, nBlockRows, "row")
      val () = checkResolved (colWidths, nBlockCols, "column")
      fun buildRow (ri, row) =
        let
          val hr = Array.sub (rowHeights, ri)
          fun mapCol (ci, opt) =
            case opt of
              SOME m => m
            | NONE => empty dt (hr, Array.sub (colWidths, ci))
          fun pairCols (_, []) = []
            | pairCols (ci, opt :: rest) = mapCol (ci, opt) :: pairCols (ci + 1, rest)
        in
          hstack (pairCols (0, row))
        end
      fun buildRows (_, []) = []
        | buildRows (ri, row :: rem) = buildRow (ri, row) :: buildRows (ri + 1, rem)
    in
      vstack (buildRows (0, grid))
    end

  (* ---- Sparse Arithmetic: Scale, Neg, SpADD, Hadamard ---- *)

  fun scale (alpha : 'a, a : 'a t) : 'a t =
    let
      val dt = #dtype a
      fun scaleDenseTen (ten : 'a T.t) : 'a T.t =
        if D.id dt = D.Bool then
          let
            val b =
              case DT.pack (T.fromVector dt ([1], Vector.fromList [alpha])) of
                DT.Bool tb => T.item tb
              | _ => false
          in
            if b then ten else T.zeros dt (T.shape ten)
          end
        else
          T.mul (T.scalar dt alpha, ten)
          handle TensorError.TensorError {message, ...} =>
            E.fail (E.InvalidDtype, message)
      val newRepr =
        case #repr a of
          RCsr {rowPtr, colIdx, values, canonical} =>
            RCsr {rowPtr = rowPtr, colIdx = colIdx, values = S.scaleStorage dt (alpha, values), canonical = canonical}
        | RCsc {colPtr, rowIdx, values, canonical} =>
            RCsc {colPtr = colPtr, rowIdx = rowIdx, values = S.scaleStorage dt (alpha, values), canonical = canonical}
        | RCoo {rowIdx, colIdx, values, canonical} =>
            RCoo {rowIdx = rowIdx, colIdx = colIdx, values = S.scaleStorage dt (alpha, values), canonical = canonical}
        | RBsr {br, bc, blockPtr, blockIdx, blocks, canonical} =>
            RBsr {br = br, bc = bc, blockPtr = blockPtr, blockIdx = blockIdx,
                  blocks = scaleDenseTen blocks, canonical = canonical}
        | RBsc {br, bc, blockPtr, blockIdx, blocks, canonical} =>
            RBsc {br = br, bc = bc, blockPtr = blockPtr, blockIdx = blockIdx,
                  blocks = scaleDenseTen blocks, canonical = canonical}
        | RDia {offsets, diags, nnzCount} =>
            RDia {offsets = offsets, diags = scaleDenseTen diags, nnzCount = nnzCount}
    in
      {dtype = dt, nrows = #nrows a, ncols = #ncols a, repr = newRepr}
    end

  fun neg (a : 'a t) : 'a t =
    let
      val dt = #dtype a
      val () =
        if not (Option.isSome (D.ringOps dt)) then
          E.fail (E.InvalidDtype, ("neg: dtype " ^ D.name dt ^ " has no additive inverse"))
        else ()
      val newRepr =
        case #repr a of
          RCsr {rowPtr, colIdx, values, canonical} =>
            RCsr {rowPtr = rowPtr, colIdx = colIdx, values = S.negStorage dt values, canonical = canonical}
        | RCsc {colPtr, rowIdx, values, canonical} =>
            RCsc {colPtr = colPtr, rowIdx = rowIdx, values = S.negStorage dt values, canonical = canonical}
        | RCoo {rowIdx, colIdx, values, canonical} =>
            RCoo {rowIdx = rowIdx, colIdx = colIdx, values = S.negStorage dt values, canonical = canonical}
        | RBsr {br, bc, blockPtr, blockIdx, blocks, canonical} =>
            RBsr {br = br, bc = bc, blockPtr = blockPtr, blockIdx = blockIdx, blocks = T.neg blocks, canonical = canonical}
        | RBsc {br, bc, blockPtr, blockIdx, blocks, canonical} =>
            RBsc {br = br, bc = bc, blockPtr = blockPtr, blockIdx = blockIdx, blocks = T.neg blocks, canonical = canonical}
        | RDia {offsets, diags, nnzCount} =>
            RDia {offsets = offsets, diags = T.neg diags, nnzCount = nnzCount}
    in
      {dtype = dt, nrows = #nrows a, ncols = #ncols a, repr = newRepr}
    end

  fun axpby {alpha : 'a, a : 'a t, beta : 'a, b : 'a t} : 'a t =
    let
      val dt = #dtype a
      val () = S.checkSameDtype (dt, #dtype b)
      val () =
        if #nrows a <> #nrows b orelse #ncols a <> #ncols b then
          E.fail (E.DimensionMismatch,
            ("axpby shape mismatch: (" ^ Int.toString (#nrows a) ^ ", " ^ Int.toString (#ncols a)
             ^ ") vs (" ^ Int.toString (#nrows b) ^ ", " ^ Int.toString (#ncols b) ^ ")"))
        else ()
      val nrows = #nrows a
      val ncols = #ncols a
      val aC = toCsr a
      val bC = toCsr b
      val (rpA, ciA, stA) =
        case #repr aC of RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
        | _ => E.fail (E.InvalidFormat, "internal CSR")
      val (rpB, ciB, stB) =
        case #repr bC of RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
        | _ => E.fail (E.InvalidFormat, "internal CSR")
      val outRp = Array.array (nrows + 1, 0)
      fun countRow (r, outPos) =
        if r >= nrows then Array.update (outRp, nrows, outPos)
        else
          let
            val () = Array.update (outRp, r, outPos)
            val sA = Vector.sub (rpA, r)
            val eA = Vector.sub (rpA, r + 1)
            val sB = Vector.sub (rpB, r)
            val eB = Vector.sub (rpB, r + 1)
            fun mergeCnt (ka, kb, cnt) =
              if ka >= eA then cnt + (eB - kb)
              else if kb >= eB then cnt + (eA - ka)
              else
                let
                  val ca = Vector.sub (ciA, ka)
                  val cb = Vector.sub (ciB, kb)
                in
                  if ca < cb then mergeCnt (ka + 1, kb, cnt + 1)
                  else if cb < ca then mergeCnt (ka, kb + 1, cnt + 1)
                  else mergeCnt (ka + 1, kb + 1, cnt + 1)
                end
          in
            countRow (r + 1, outPos + mergeCnt (sA, sB, 0))
          end
      val () = countRow (0, 0)
      val outNnz = Array.sub (outRp, nrows)
      val () = S.validateNnz L.default outNnz
      val outCi = Array.array (outNnz, 0)
      val outSt =
        case (D.id dt, stA, stB) of
          (D.F64, S.SReal64 rvA, S.SReal64 rvB) =>
            let
              val al = S.unwrapF64Val dt alpha
              val be = S.unwrapF64Val dt beta
              val outArr = RealArray.array (outNnz, 0.0)
              fun fillRow (r, dst) =
                if r >= nrows then ()
                else
                  let
                    val sA = Vector.sub (rpA, r)
                    val eA = Vector.sub (rpA, r + 1)
                    val sB = Vector.sub (rpB, r)
                    val eB = Vector.sub (rpB, r + 1)
                    fun merge (ka, kb, d) =
                      if ka >= eA andalso kb >= eB then d
                      else if ka >= eA then
                        (Array.update (outCi, d, Vector.sub (ciB, kb));
                         RealArray.update (outArr, d, be * RealVector.sub (rvB, kb));
                         merge (ka, kb + 1, d + 1))
                      else if kb >= eB then
                        (Array.update (outCi, d, Vector.sub (ciA, ka));
                         RealArray.update (outArr, d, al * RealVector.sub (rvA, ka));
                         merge (ka + 1, kb, d + 1))
                      else
                        let
                          val ca = Vector.sub (ciA, ka)
                          val cb = Vector.sub (ciB, kb)
                        in
                          if ca < cb then
                            (Array.update (outCi, d, ca);
                             RealArray.update (outArr, d, al * RealVector.sub (rvA, ka));
                             merge (ka + 1, kb, d + 1))
                          else if cb < ca then
                            (Array.update (outCi, d, cb);
                             RealArray.update (outArr, d, be * RealVector.sub (rvB, kb));
                             merge (ka, kb + 1, d + 1))
                          else
                            (Array.update (outCi, d, ca);
                             RealArray.update (outArr, d, al * RealVector.sub (rvA, ka) + be * RealVector.sub (rvB, kb));
                             merge (ka + 1, kb + 1, d + 1))
                        end
                  in
                    fillRow (r + 1, merge (sA, sB, dst))
                  end
              val () = fillRow (0, 0)
            in
              S.SReal64 (RealArray.vector outArr)
            end
        | (D.C128, S.SC128 rvA, S.SC128 rvB) =>
            let
              val {re = alR, im = alI} = S.unwrapC128Val dt alpha
              val {re = beR, im = beI} = S.unwrapC128Val dt beta
              val outArr = RealArray.array (2 * outNnz, 0.0)
              fun fillRow (r, dst) =
                if r >= nrows then ()
                else
                  let
                    val sA = Vector.sub (rpA, r)
                    val eA = Vector.sub (rpA, r + 1)
                    val sB = Vector.sub (rpB, r)
                    val eB = Vector.sub (rpB, r + 1)
                    fun merge (ka, kb, d) =
                      if ka >= eA andalso kb >= eB then d
                      else if ka >= eA then
                        let
                          val br = RealVector.sub (rvB, 2 * kb)
                          val bi = RealVector.sub (rvB, 2 * kb + 1)
                        in
                          Array.update (outCi, d, Vector.sub (ciB, kb));
                          RealArray.update (outArr, 2 * d, beR * br - beI * bi);
                          RealArray.update (outArr, 2 * d + 1, beR * bi + beI * br);
                          merge (ka, kb + 1, d + 1)
                        end
                      else if kb >= eB then
                        let
                          val ar = RealVector.sub (rvA, 2 * ka)
                          val ai = RealVector.sub (rvA, 2 * ka + 1)
                        in
                          Array.update (outCi, d, Vector.sub (ciA, ka));
                          RealArray.update (outArr, 2 * d, alR * ar - alI * ai);
                          RealArray.update (outArr, 2 * d + 1, alR * ai + alI * ar);
                          merge (ka + 1, kb, d + 1)
                        end
                      else
                        let
                          val ca = Vector.sub (ciA, ka)
                          val cb = Vector.sub (ciB, kb)
                        in
                          if ca < cb then
                            let
                              val ar = RealVector.sub (rvA, 2 * ka)
                              val ai = RealVector.sub (rvA, 2 * ka + 1)
                            in
                              Array.update (outCi, d, ca);
                              RealArray.update (outArr, 2 * d, alR * ar - alI * ai);
                              RealArray.update (outArr, 2 * d + 1, alR * ai + alI * ar);
                              merge (ka + 1, kb, d + 1)
                            end
                          else if cb < ca then
                            let
                              val br = RealVector.sub (rvB, 2 * kb)
                              val bi = RealVector.sub (rvB, 2 * kb + 1)
                            in
                              Array.update (outCi, d, cb);
                              RealArray.update (outArr, 2 * d, beR * br - beI * bi);
                              RealArray.update (outArr, 2 * d + 1, beR * bi + beI * br);
                              merge (ka, kb + 1, d + 1)
                            end
                          else
                            let
                              val ar = RealVector.sub (rvA, 2 * ka)
                              val ai = RealVector.sub (rvA, 2 * ka + 1)
                              val br = RealVector.sub (rvB, 2 * kb)
                              val bi = RealVector.sub (rvB, 2 * kb + 1)
                            in
                              Array.update (outCi, d, ca);
                              RealArray.update (outArr, 2 * d, (alR * ar - alI * ai) + (beR * br - beI * bi));
                              RealArray.update (outArr, 2 * d + 1, (alR * ai + alI * ar) + (beR * bi + beI * br));
                              merge (ka + 1, kb + 1, d + 1)
                            end
                        end
                  in
                    fillRow (r + 1, merge (sA, sB, dst))
                  end
              val () = fillRow (0, 0)
            in
              S.SC128 (RealArray.vector outArr)
            end
        | _ =>
            let
              val ops = S.algOps dt
              val addOp = #add ops
              val mulOp = #mul ops
              val vA = S.toVector dt stA
              val vB = S.toVector dt stB
              val outArr = Array.array (outNnz, #zero ops)
              fun fillRow (r, dst) =
                if r >= nrows then ()
                else
                  let
                    val sA = Vector.sub (rpA, r)
                    val eA = Vector.sub (rpA, r + 1)
                    val sB = Vector.sub (rpB, r)
                    val eB = Vector.sub (rpB, r + 1)
                    fun merge (ka, kb, d) =
                      if ka >= eA andalso kb >= eB then d
                      else if ka >= eA then
                        (Array.update (outCi, d, Vector.sub (ciB, kb));
                         Array.update (outArr, d, mulOp (beta, Vector.sub (vB, kb)));
                         merge (ka, kb + 1, d + 1))
                      else if kb >= eB then
                        (Array.update (outCi, d, Vector.sub (ciA, ka));
                         Array.update (outArr, d, mulOp (alpha, Vector.sub (vA, ka)));
                         merge (ka + 1, kb, d + 1))
                      else
                        let
                          val ca = Vector.sub (ciA, ka)
                          val cb = Vector.sub (ciB, kb)
                        in
                          if ca < cb then
                            (Array.update (outCi, d, ca);
                             Array.update (outArr, d, mulOp (alpha, Vector.sub (vA, ka)));
                             merge (ka + 1, kb, d + 1))
                          else if cb < ca then
                            (Array.update (outCi, d, cb);
                             Array.update (outArr, d, mulOp (beta, Vector.sub (vB, kb)));
                             merge (ka, kb + 1, d + 1))
                          else
                            (Array.update (outCi, d, ca);
                             Array.update (outArr, d, addOp (mulOp (alpha, Vector.sub (vA, ka)),
                                                             mulOp (beta, Vector.sub (vB, kb))));
                             merge (ka + 1, kb + 1, d + 1))
                        end
                  in
                    fillRow (r + 1, merge (sA, sB, dst))
                  end
              val () = fillRow (0, 0)
            in
              S.fromVector dt (Array.vector outArr)
            end
    in
      {
        dtype = dt,
        nrows = nrows,
        ncols = ncols,
        repr = RCsr {
          rowPtr = Array.vector outRp,
          colIdx = Array.vector outCi,
          values = outSt,
          canonical = true
        }
      }
    end

  fun add (a : 'a t, b : 'a t) : 'a t =
    let
      val ops = S.algOps (#dtype a)
    in
      axpby {alpha = #one ops, a = a, beta = #one ops, b = b}
    end

  fun subMat (a : 'a t, b : 'a t) : 'a t =
    let
      val dt = #dtype a
      val () =
        if not (Option.isSome (D.ringOps dt)) then
          E.fail (E.InvalidDtype, ("subMat: dtype " ^ D.name dt ^ " has no additive inverse"))
        else ()
      val ops = S.algOps dt
    in
      axpby {alpha = #one ops, a = a, beta = #neg ops (#one ops), b = b}
    end

  fun hadamard (a : 'a t, b : 'a t) : 'a t =
    let
      val dt = #dtype a
      val () = S.checkSameDtype (dt, #dtype b)
      val () =
        if #nrows a <> #nrows b orelse #ncols a <> #ncols b then
          E.fail (E.DimensionMismatch, "hadamard: matrix shapes must match")
        else ()
      val nrows = #nrows a
      val ncols = #ncols a
      val aC = toCsr a
      val bC = toCsr b
      val (rpA, ciA, stA) =
        case #repr aC of RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
        | _ => E.fail (E.InvalidFormat, "internal CSR")
      val (rpB, ciB, stB) =
        case #repr bC of RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
        | _ => E.fail (E.InvalidFormat, "internal CSR")
      val outRp = Array.array (nrows + 1, 0)
      val pairs = ref ([] : (int * int * int) list)
      fun scan (r, outPos) =
        if r >= nrows then Array.update (outRp, nrows, outPos)
        else
          let
            val () = Array.update (outRp, r, outPos)
            val sA = Vector.sub (rpA, r)
            val eA = Vector.sub (rpA, r + 1)
            val sB = Vector.sub (rpB, r)
            val eB = Vector.sub (rpB, r + 1)
            fun merge (ka, kb, cnt) =
              if ka >= eA orelse kb >= eB then cnt
              else
                let
                  val ca = Vector.sub (ciA, ka)
                  val cb = Vector.sub (ciB, kb)
                in
                  if ca < cb then merge (ka + 1, kb, cnt)
                  else if cb < ca then merge (ka, kb + 1, cnt)
                  else (pairs := (ca, ka, kb) :: !pairs; merge (ka + 1, kb + 1, cnt + 1))
                end
          in
            scan (r + 1, outPos + merge (sA, sB, 0))
          end
      val () = scan (0, 0)
      val outNnz = Array.sub (outRp, nrows)
      val plist = List.rev (!pairs)
      val outCi = Vector.fromList (List.map #1 plist)
      val outSt =
        case (D.id dt, stA, stB) of
          (D.F64, S.SReal64 rvA, S.SReal64 rvB) =>
            let
              val arr = RealArray.array (outNnz, 0.0)
              fun fill (_, []) = ()
                | fill (i, (_, ka, kb) :: rest) =
                    (RealArray.update (arr, i, RealVector.sub (rvA, ka) * RealVector.sub (rvB, kb));
                     fill (i + 1, rest))
              val () = fill (0, plist)
            in
              S.SReal64 (RealArray.vector arr)
            end
        | (D.C128, S.SC128 rvA, S.SC128 rvB) =>
            let
              val arr = RealArray.array (2 * outNnz, 0.0)
              fun fill (_, []) = ()
                | fill (i, (_, ka, kb) :: rest) =
                    let
                      val ar = RealVector.sub (rvA, 2 * ka)
                      val ai = RealVector.sub (rvA, 2 * ka + 1)
                      val br = RealVector.sub (rvB, 2 * kb)
                      val bi = RealVector.sub (rvB, 2 * kb + 1)
                    in
                      RealArray.update (arr, 2 * i, ar * br - ai * bi);
                      RealArray.update (arr, 2 * i + 1, ar * bi + ai * br);
                      fill (i + 1, rest)
                    end
              val () = fill (0, plist)
            in
              S.SC128 (RealArray.vector arr)
            end
        | _ =>
            let
              val ops = S.algOps dt
              val mulOp = #mul ops
              val vA = S.toVector dt stA
              val vB = S.toVector dt stB
              val arr = Array.array (outNnz, #zero ops)
              fun fill (_, []) = ()
                | fill (i, (_, ka, kb) :: rest) =
                    (Array.update (arr, i, mulOp (Vector.sub (vA, ka), Vector.sub (vB, kb)));
                     fill (i + 1, rest))
              val () = fill (0, plist)
            in
              S.fromVector dt (Array.vector arr)
            end
    in
      {
        dtype = dt,
        nrows = nrows,
        ncols = ncols,
        repr = RCsr {
          rowPtr = Array.vector outRp,
          colIdx = outCi,
          values = outSt,
          canonical = true
        }
      }
    end

  (* ---- Gustavson O(flops) SpGEMM ---- *)

  fun estimateSpgemmFlops (rpA : int vector, ciA : int vector, rpB : int vector) : IntInf.int =
    let
      val m = Vector.length rpA - 1
      fun loopR (r, acc) =
        if r >= m then acc
        else
          let
            val s = Vector.sub (rpA, r)
            val e = Vector.sub (rpA, r + 1)
            fun loopK (k, a2) =
              if k >= e then a2
              else
                let
                  val bCol = Vector.sub (ciA, k)
                  val bLen = Vector.sub (rpB, bCol + 1) - Vector.sub (rpB, bCol)
                in
                  loopK (k + 1, IntInf.+ (a2, IntInf.fromInt bLen))
                end
          in
            loopR (r + 1, loopK (s, acc))
          end
    in
      loopR (0, IntInf.fromInt 0)
    end

  fun matMulWithLimits (lim : L.t) (a : 'a t, b : 'a t) : 'a t =
    let
      val dt = #dtype a
      val () = S.checkSameDtype (dt, #dtype b)
      val () =
        if #ncols a <> #nrows b then
          E.fail (E.DimensionMismatch,
            ("matMul dimension mismatch: (" ^ Int.toString (#nrows a) ^ ", " ^ Int.toString (#ncols a)
             ^ ") * (" ^ Int.toString (#nrows b) ^ ", " ^ Int.toString (#ncols b) ^ ")"))
        else ()
      val nrows = #nrows a
      val inner = #ncols a
      val ncols = #ncols b
      val () = S.validateShape lim (nrows, ncols)
      val aC = toCsr a
      val bC = toCsr b
    in
      if nrows = 0 orelse ncols = 0 orelse inner = 0 orelse nnz aC = 0 orelse nnz bC = 0 then
        {
          dtype = dt,
          nrows = nrows,
          ncols = ncols,
          repr = RCsr {
            rowPtr = Vector.tabulate (nrows + 1, fn _ => 0),
            colIdx = Vector.fromList [],
            values = S.empty dt,
            canonical = true
          }
        }
      else
        let
          val (rpA, ciA, stA) =
            case #repr aC of RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
            | _ => E.fail (E.InvalidFormat, "internal CSR")
          val (rpB, ciB, stB) =
            case #repr bC of RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
            | _ => E.fail (E.InvalidFormat, "internal CSR")
          val bk = B.currentBackend ()
          val hookRes =
            case (D.id dt, stA, stB) of
              (D.F64, S.SReal64 rvA, S.SReal64 rvB) =>
                if Vector.length ciA >= #minNnz bk andalso Vector.length ciB >= #minNnz bk then
                  let
                    val flops = IntInf.* (IntInf.fromInt 2, estimateSpgemmFlops (rpA, ciA, rpB))
                  in
                    if IntInf.>= (flops, #minFlops bk) then
                      #spgemmF64 bk ({nrows = nrows, ncols = inner, rowPtr = rpA, colIdx = ciA, values = rvA},
                                     {nrows = inner, ncols = ncols, rowPtr = rpB, colIdx = ciB, values = rvB})
                    else NONE
                  end
                else NONE
            | _ => NONE
        in
          case hookRes of
            SOME desc =>
              let
                val () = S.validateNnz lim (Vector.length (#colIdx desc))
              in
                {
                  dtype = dt,
                  nrows = #nrows desc,
                  ncols = #ncols desc,
                  repr = RCsr {
                    rowPtr = #rowPtr desc,
                    colIdx = #colIdx desc,
                    values = S.SReal64 (#values desc),
                    canonical = true
                  }
                }
              end
          | NONE =>
              let
                (* When ncols >> nnz(B), compress active B columns to avoid O(ncols) workspace OOM *)
                val nnzB = Vector.length ciB
                val (workCols, ciBWork, activeColsOpt) =
                  if ncols > 65536 andalso ncols div 4 > nnzB then
                    let
                      val tmp = Array.tabulate (nnzB, fn k => Vector.sub (ciB, k))
                      val () = sortIntsAsc (tmp, 0, nnzB)
                      fun countUniq (k, prev, u) =
                        if k >= nnzB then u
                        else
                          let val v = Array.sub (tmp, k)
                          in
                            if v = prev then countUniq (k + 1, prev, u)
                            else countUniq (k + 1, v, u + 1)
                          end
                      val uniq = countUniq (1, Array.sub (tmp, 0), 1)
                      val uArr = Array.array (uniq, 0)
                      val () = Array.update (uArr, 0, Array.sub (tmp, 0))
                      fun fillUniq (k, prev, dst) =
                        if k >= nnzB then ()
                        else
                          let val v = Array.sub (tmp, k)
                          in
                            if v = prev then fillUniq (k + 1, prev, dst)
                            else (Array.update (uArr, dst, v); fillUniq (k + 1, v, dst + 1))
                          end
                      val () = fillUniq (1, Array.sub (tmp, 0), 1)
                      val actVec = Array.vector uArr
                      val mappedCiB = Vector.tabulate (nnzB, fn k =>
                        case bsearch (actVec, 0, uniq, Vector.sub (ciB, k)) of
                          SOME p => p
                        | NONE => 0)
                    in
                      (uniq, mappedCiB, SOME actVec)
                    end
                  else
                    (ncols, ciB, NONE)
                fun unmapCol (j : int) : int =
                  case activeColsOpt of
                    NONE => j
                  | SOME actVec => Vector.sub (actVec, j)
                (* Pass 1: Symbolic row lengths *)
                val marker = Array.array (workCols, ~1)
                val outRp = Array.array (nrows + 1, 0)
                val maxNnzInf = IntInf.fromInt (#maxNnz lim)
                fun symRow (i, accInf, maxRowLen) =
                  if i >= nrows then (accInf, maxRowLen)
                  else
                    let
                      val sA = Vector.sub (rpA, i)
                      val eA = Vector.sub (rpA, i + 1)
                      fun symK (ka, rLen) =
                        if ka >= eA then rLen
                        else
                          let
                            val k = Vector.sub (ciA, ka)
                            val sB = Vector.sub (rpB, k)
                            val eB = Vector.sub (rpB, k + 1)
                            fun symJ (kb, cCnt) =
                              if kb >= eB then cCnt
                              else
                                let val j = Vector.sub (ciBWork, kb)
                                in
                                  if Array.sub (marker, j) <> i then
                                    (Array.update (marker, j, i); symJ (kb + 1, cCnt + 1))
                                  else symJ (kb + 1, cCnt)
                                end
                          in
                            symK (ka + 1, symJ (sB, rLen))
                          end
                      val rowLen = symK (sA, 0)
                      val nextAcc = IntInf.+ (accInf, IntInf.fromInt rowLen)
                      val () =
                        if IntInf.> (nextAcc, maxNnzInf) orelse IntInf.> (nextAcc, S.maxIntInf) then
                          E.fail (E.LimitExceeded,
                            ("SpGEMM nnz " ^ IntInf.toString nextAcc
                             ^ " exceeds maxNnz " ^ Int.toString (#maxNnz lim)))
                        else ()
                      val () = Array.update (outRp, i, IntInf.toInt accInf)
                    in
                      symRow (i + 1, nextAcc, Int.max (maxRowLen, rowLen))
                    end
                val (outNnzInf, maxRowLen) = symRow (0, IntInf.fromInt 0, 0)
                val outNnz = IntInf.toInt outNnzInf
                val () = Array.update (outRp, nrows, outNnz)
                (* Pass 2: Numeric accumulation using negative epochs (~2 - i) to avoid resetting marker *)
                val outCi = Array.array (outNnz, 0)
                val rowCols = Array.array (maxRowLen, 0)
                val outSt =
                  case (D.id dt, stA, stB) of
                    (D.F64, S.SReal64 rvA, S.SReal64 rvB) =>
                      let
                        val acc = RealArray.array (workCols, 0.0)
                        val outVals = RealArray.array (outNnz, 0.0)
                        fun numRow i =
                          if i >= nrows then ()
                          else
                            let
                              val epoch = ~2 - i
                              val sA = Vector.sub (rpA, i)
                              val eA = Vector.sub (rpA, i + 1)
                              val base = Array.sub (outRp, i)
                              fun numK (ka, cnt) =
                                if ka >= eA then cnt
                                else
                                  let
                                    val k = Vector.sub (ciA, ka)
                                    val aik = RealVector.sub (rvA, ka)
                                    val sB = Vector.sub (rpB, k)
                                    val eB = Vector.sub (rpB, k + 1)
                                    fun numJ (kb, cCnt) =
                                      if kb >= eB then cCnt
                                      else
                                        let
                                          val j = Vector.sub (ciBWork, kb)
                                          val prod = aik * RealVector.sub (rvB, kb)
                                        in
                                          if Array.sub (marker, j) <> epoch then
                                            (Array.update (marker, j, epoch);
                                             RealArray.update (acc, j, prod);
                                             Array.update (rowCols, cCnt, j);
                                             numJ (kb + 1, cCnt + 1))
                                          else
                                            (RealArray.update (acc, j, RealArray.sub (acc, j) + prod);
                                             numJ (kb + 1, cCnt))
                                        end
                                  in
                                    numK (ka + 1, numJ (sB, cnt))
                                  end
                              val cnt = numK (sA, 0)
                              val () = sortIntsAsc (rowCols, 0, cnt)
                              fun emit p =
                                if p >= cnt then ()
                                else
                                  let val j = Array.sub (rowCols, p)
                                  in
                                    Array.update (outCi, base + p, unmapCol j);
                                    RealArray.update (outVals, base + p, RealArray.sub (acc, j));
                                    emit (p + 1)
                                  end
                            in
                              emit 0;
                              numRow (i + 1)
                            end
                        val () = numRow 0
                      in
                        S.SReal64 (RealArray.vector outVals)
                      end
                  | (D.C128, S.SC128 rvA, S.SC128 rvB) =>
                      let
                        val accRe = RealArray.array (workCols, 0.0)
                        val accIm = RealArray.array (workCols, 0.0)
                        val outVals = RealArray.array (2 * outNnz, 0.0)
                        fun numRow i =
                          if i >= nrows then ()
                          else
                            let
                              val epoch = ~2 - i
                              val sA = Vector.sub (rpA, i)
                              val eA = Vector.sub (rpA, i + 1)
                              val base = Array.sub (outRp, i)
                              fun numK (ka, cnt) =
                                if ka >= eA then cnt
                                else
                                  let
                                    val k = Vector.sub (ciA, ka)
                                    val ar = RealVector.sub (rvA, 2 * ka)
                                    val ai = RealVector.sub (rvA, 2 * ka + 1)
                                    val sB = Vector.sub (rpB, k)
                                    val eB = Vector.sub (rpB, k + 1)
                                    fun numJ (kb, cCnt) =
                                      if kb >= eB then cCnt
                                      else
                                        let
                                          val j = Vector.sub (ciBWork, kb)
                                          val br = RealVector.sub (rvB, 2 * kb)
                                          val bi = RealVector.sub (rvB, 2 * kb + 1)
                                          val pr = ar * br - ai * bi
                                          val pi = ar * bi + ai * br
                                        in
                                          if Array.sub (marker, j) <> epoch then
                                            (Array.update (marker, j, epoch);
                                             RealArray.update (accRe, j, pr);
                                             RealArray.update (accIm, j, pi);
                                             Array.update (rowCols, cCnt, j);
                                             numJ (kb + 1, cCnt + 1))
                                          else
                                            (RealArray.update (accRe, j, RealArray.sub (accRe, j) + pr);
                                             RealArray.update (accIm, j, RealArray.sub (accIm, j) + pi);
                                             numJ (kb + 1, cCnt))
                                        end
                                  in
                                    numK (ka + 1, numJ (sB, cnt))
                                  end
                              val cnt = numK (sA, 0)
                              val () = sortIntsAsc (rowCols, 0, cnt)
                              fun emit p =
                                if p >= cnt then ()
                                else
                                  let val j = Array.sub (rowCols, p)
                                  in
                                    Array.update (outCi, base + p, unmapCol j);
                                    RealArray.update (outVals, 2 * (base + p), RealArray.sub (accRe, j));
                                    RealArray.update (outVals, 2 * (base + p) + 1, RealArray.sub (accIm, j));
                                    emit (p + 1)
                                  end
                            in
                              emit 0;
                              numRow (i + 1)
                            end
                        val () = numRow 0
                      in
                        S.SC128 (RealArray.vector outVals)
                      end
                  | _ =>
                      let
                        val ops = S.algOps dt
                        val addOp = #add ops
                        val mulOp = #mul ops
                        val vA = S.toVector dt stA
                        val vB = S.toVector dt stB
                        val acc = Array.array (workCols, #zero ops)
                        val outVals = Array.array (outNnz, #zero ops)
                        fun numRow i =
                          if i >= nrows then ()
                          else
                            let
                              val epoch = ~2 - i
                              val sA = Vector.sub (rpA, i)
                              val eA = Vector.sub (rpA, i + 1)
                              val base = Array.sub (outRp, i)
                              fun numK (ka, cnt) =
                                if ka >= eA then cnt
                                else
                                  let
                                    val k = Vector.sub (ciA, ka)
                                    val aik = Vector.sub (vA, ka)
                                    val sB = Vector.sub (rpB, k)
                                    val eB = Vector.sub (rpB, k + 1)
                                    fun numJ (kb, cCnt) =
                                      if kb >= eB then cCnt
                                      else
                                        let
                                          val j = Vector.sub (ciBWork, kb)
                                          val prod = mulOp (aik, Vector.sub (vB, kb))
                                        in
                                          if Array.sub (marker, j) <> epoch then
                                            (Array.update (marker, j, epoch);
                                             Array.update (acc, j, prod);
                                             Array.update (rowCols, cCnt, j);
                                             numJ (kb + 1, cCnt + 1))
                                          else
                                            (Array.update (acc, j, addOp (Array.sub (acc, j), prod));
                                             numJ (kb + 1, cCnt))
                                        end
                                  in
                                    numK (ka + 1, numJ (sB, cnt))
                                  end
                              val cnt = numK (sA, 0)
                              val () = sortIntsAsc (rowCols, 0, cnt)
                              fun emit p =
                                if p >= cnt then ()
                                else
                                  let val j = Array.sub (rowCols, p)
                                  in
                                    Array.update (outCi, base + p, unmapCol j);
                                    Array.update (outVals, base + p, Array.sub (acc, j));
                                    emit (p + 1)
                                  end
                            in
                              emit 0;
                              numRow (i + 1)
                            end
                        val () = numRow 0
                      in
                        S.fromVector dt (Array.vector outVals)
                      end
              in
                {
                  dtype = dt,
                  nrows = nrows,
                  ncols = ncols,
                  repr = RCsr {
                    rowPtr = Array.vector outRp,
                    colIdx = Array.vector outCi,
                    values = outSt,
                    canonical = true
                  }
                }
              end
        end
    end

  fun matMul (a : 'a t, b : 'a t) : 'a t = matMulWithLimits L.default (a, b)

  (* ---- Kronecker Product & Kronecker Sum ---- *)

  fun kron (a : 'a t, b : 'a t) : 'a t =
    let
      val dt = #dtype a
      val () = S.checkSameDtype (dt, #dtype b)
      val ma = #nrows a
      val na = #ncols a
      val mb = #nrows b
      val nb = #ncols b
      val outRowsInf = IntInf.* (IntInf.fromInt ma, IntInf.fromInt mb)
      val outColsInf = IntInf.* (IntInf.fromInt na, IntInf.fromInt nb)
      val maxDimInf = IntInf.fromInt (#maxDim L.default)
      val () =
        if IntInf.> (outRowsInf, maxDimInf) orelse IntInf.> (outColsInf, maxDimInf)
           orelse IntInf.> (outRowsInf, S.maxIntInf) orelse IntInf.> (outColsInf, S.maxIntInf) then
          E.fail (E.LimitExceeded, "kron output dimensions exceed maxDim")
        else ()
      val outRows = IntInf.toInt outRowsInf
      val outCols = IntInf.toInt outColsInf
      val aC = toCsr a
      val bC = toCsr b
      val nnzInf = IntInf.* (IntInf.fromInt (nnz aC), IntInf.fromInt (nnz bC))
      val outNnz = S.validateNnzInf L.default nnzInf
    in
      if outNnz = 0 then empty dt (outRows, outCols)
      else
        let
          val (rpA, ciA, stA) =
            case #repr aC of RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
            | _ => E.fail (E.InvalidFormat, "internal CSR")
          val (rpB, ciB, stB) =
            case #repr bC of RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
            | _ => E.fail (E.InvalidFormat, "internal CSR")
          val outRp = Array.array (outRows + 1, 0)
          val outCi = Array.array (outNnz, 0)
          fun buildIdx (ra, rb, outPos) =
            if ra >= ma then Array.update (outRp, outRows, outPos)
            else if rb >= mb then buildIdx (ra + 1, 0, outPos)
            else
              let
                val rOut = ra * mb + rb
                val () = Array.update (outRp, rOut, outPos)
                val sA = Vector.sub (rpA, ra)
                val eA = Vector.sub (rpA, ra + 1)
                val sB = Vector.sub (rpB, rb)
                val eB = Vector.sub (rpB, rb + 1)
                fun loopA (ka, d) =
                  if ka >= eA then d
                  else
                    let
                      val cBase = Vector.sub (ciA, ka) * nb
                      fun loopB (kb, dd) =
                        if kb >= eB then dd
                        else (Array.update (outCi, dd, cBase + Vector.sub (ciB, kb)); loopB (kb + 1, dd + 1))
                    in
                      loopA (ka + 1, loopB (sB, d))
                    end
              in
                buildIdx (ra, rb + 1, loopA (sA, outPos))
              end
          val () = buildIdx (0, 0, 0)
          val outSt =
            case (D.id dt, stA, stB) of
              (D.F64, S.SReal64 rvA, S.SReal64 rvB) =>
                let
                  val outArr = RealArray.array (outNnz, 0.0)
                  fun fill (ra, rb, dst) =
                    if ra >= ma then ()
                    else if rb >= mb then fill (ra + 1, 0, dst)
                    else
                      let
                        val sA = Vector.sub (rpA, ra)
                        val eA = Vector.sub (rpA, ra + 1)
                        val sB = Vector.sub (rpB, rb)
                        val eB = Vector.sub (rpB, rb + 1)
                        fun loopA (ka, d) =
                          if ka >= eA then d
                          else
                            let
                              val va = RealVector.sub (rvA, ka)
                              fun loopB (kb, dd) =
                                if kb >= eB then dd
                                else (RealArray.update (outArr, dd, va * RealVector.sub (rvB, kb));
                                      loopB (kb + 1, dd + 1))
                            in
                              loopA (ka + 1, loopB (sB, d))
                            end
                      in
                        fill (ra, rb + 1, loopA (sA, dst))
                      end
                  val () = fill (0, 0, 0)
                in
                  S.SReal64 (RealArray.vector outArr)
                end
            | (D.C128, S.SC128 rvA, S.SC128 rvB) =>
                let
                  val outArr = RealArray.array (2 * outNnz, 0.0)
                  fun fill (ra, rb, dst) =
                    if ra >= ma then ()
                    else if rb >= mb then fill (ra + 1, 0, dst)
                    else
                      let
                        val sA = Vector.sub (rpA, ra)
                        val eA = Vector.sub (rpA, ra + 1)
                        val sB = Vector.sub (rpB, rb)
                        val eB = Vector.sub (rpB, rb + 1)
                        fun loopA (ka, d) =
                          if ka >= eA then d
                          else
                            let
                              val ar = RealVector.sub (rvA, 2 * ka)
                              val ai = RealVector.sub (rvA, 2 * ka + 1)
                              fun loopB (kb, dd) =
                                if kb >= eB then dd
                                else
                                  let
                                    val br = RealVector.sub (rvB, 2 * kb)
                                    val bi = RealVector.sub (rvB, 2 * kb + 1)
                                  in
                                    RealArray.update (outArr, 2 * dd, ar * br - ai * bi);
                                    RealArray.update (outArr, 2 * dd + 1, ar * bi + ai * br);
                                    loopB (kb + 1, dd + 1)
                                  end
                            in
                              loopA (ka + 1, loopB (sB, d))
                            end
                      in
                        fill (ra, rb + 1, loopA (sA, dst))
                      end
                  val () = fill (0, 0, 0)
                in
                  S.SC128 (RealArray.vector outArr)
                end
            | _ =>
                let
                  val ops = S.algOps dt
                  val mulOp = #mul ops
                  val vA = S.toVector dt stA
                  val vB = S.toVector dt stB
                  val outArr = Array.array (outNnz, #zero ops)
                  fun fill (ra, rb, dst) =
                    if ra >= ma then ()
                    else if rb >= mb then fill (ra + 1, 0, dst)
                    else
                      let
                        val sA = Vector.sub (rpA, ra)
                        val eA = Vector.sub (rpA, ra + 1)
                        val sB = Vector.sub (rpB, rb)
                        val eB = Vector.sub (rpB, rb + 1)
                        fun loopA (ka, d) =
                          if ka >= eA then d
                          else
                            let
                              val va = Vector.sub (vA, ka)
                              fun loopB (kb, dd) =
                                if kb >= eB then dd
                                else (Array.update (outArr, dd, mulOp (va, Vector.sub (vB, kb)));
                                      loopB (kb + 1, dd + 1))
                            in
                              loopA (ka + 1, loopB (sB, d))
                            end
                      in
                        fill (ra, rb + 1, loopA (sA, dst))
                      end
                  val () = fill (0, 0, 0)
                in
                  S.fromVector dt (Array.vector outArr)
                end
        in
          {
            dtype = dt,
            nrows = outRows,
            ncols = outCols,
            repr = RCsr {
              rowPtr = Array.vector outRp,
              colIdx = Array.vector outCi,
              values = outSt,
              canonical = true
            }
          }
        end
    end

  fun kronsum (a : 'a t, b : 'a t) : 'a t =
    let
      val dt = #dtype a
      val () = S.checkSameDtype (dt, #dtype b)
      val () =
        if #nrows a <> #ncols a orelse #nrows b <> #ncols b then
          E.fail (E.NotSquare, "kronsum requires two square matrices")
        else ()
    in
      add (kron (a, eye dt (#nrows b)), kron (eye dt (#nrows a), b))
    end

  (* ---- SpMV & SpMM ---- *)

  fun matVecReal (a : f64, x : RealVector.vector) : RealVector.vector =
    let
      val nrows = #nrows a
      val ncols = #ncols a
      val () =
        if RealVector.length x <> ncols then
          E.fail (E.DimensionMismatch,
            ("matVecReal: vector length " ^ Int.toString (RealVector.length x)
             ^ " <> cols " ^ Int.toString ncols))
        else ()
      val bk = B.currentBackend ()
      val hookRes =
        case #repr a of
          RCsr {rowPtr, colIdx, values = S.SReal64 rv, ...} =>
            if Vector.length colIdx >= #minNnz bk then
              #spmvF64 bk ({nrows = nrows, ncols = ncols, rowPtr = rowPtr, colIdx = colIdx, values = rv}, x)
            else NONE
        | _ =>
            if #name bk <> "pure-sml" andalso nnz a >= #minNnz bk then
              let
                val c = toCsr a
              in
                case #repr c of
                  RCsr {rowPtr, colIdx, values = S.SReal64 rv, ...} =>
                    #spmvF64 bk ({nrows = nrows, ncols = ncols, rowPtr = rowPtr, colIdx = colIdx, values = rv}, x)
                | _ => NONE
              end
            else NONE
    in
      case hookRes of
        SOME y => y
      | NONE =>
          let
            val y = RealArray.array (nrows, 0.0)
          in
            case #repr a of
              RCsr {rowPtr, colIdx, values = S.SReal64 rv, ...} =>
                let
                  fun loopR r =
                    if r >= nrows then ()
                    else
                      let
                        val s = Vector.sub (rowPtr, r)
                        val e = Vector.sub (rowPtr, r + 1)
                        fun dot (k, acc) =
                          if k >= e then acc
                          else dot (k + 1, acc + RealVector.sub (rv, k) * RealVector.sub (x, Vector.sub (colIdx, k)))
                      in
                        RealArray.update (y, r, dot (s, 0.0));
                        loopR (r + 1)
                      end
                  val () = loopR 0
                in
                  RealArray.vector y
                end
            | RCsc {colPtr, rowIdx, values = S.SReal64 rv, ...} =>
                let
                  fun loopC c =
                    if c >= ncols then ()
                    else
                      let
                        val xc = RealVector.sub (x, c)
                        val s = Vector.sub (colPtr, c)
                        val e = Vector.sub (colPtr, c + 1)
                        fun axpy k =
                          if k >= e then ()
                          else
                            let val r = Vector.sub (rowIdx, k)
                            in RealArray.update (y, r, RealArray.sub (y, r) + RealVector.sub (rv, k) * xc);
                               axpy (k + 1)
                            end
                      in
                        axpy s;
                        loopC (c + 1)
                      end
                  val () = loopC 0
                in
                  RealArray.vector y
                end
            | RCoo {rowIdx, colIdx, values = S.SReal64 rv, ...} =>
                let
                  val n = Vector.length rowIdx
                  fun loop k =
                    if k >= n then ()
                    else
                      let
                        val r = Vector.sub (rowIdx, k)
                        val c = Vector.sub (colIdx, k)
                      in
                        RealArray.update (y, r, RealArray.sub (y, r) + RealVector.sub (rv, k) * RealVector.sub (x, c));
                        loop (k + 1)
                      end
                  val () = loop 0
                in
                  RealArray.vector y
                end
            | RBsr {br, bc, blockPtr, blockIdx, blocks, ...} =>
                let
                  val mb = nrows div br
                  val rv = T.toRealVector (T.contiguous blocks)
                  val bSize = br * bc
                  fun loopBi bi =
                    if bi >= mb then ()
                    else
                      let
                        val rBase = bi * br
                        val s = Vector.sub (blockPtr, bi)
                        val e = Vector.sub (blockPtr, bi + 1)
                        fun loopK k =
                          if k >= e then ()
                          else
                            let
                              val cBase = Vector.sub (blockIdx, k) * bc
                              val bOff = k * bSize
                              fun loopDr dr =
                                if dr >= br then ()
                                else
                                  let
                                    val r = rBase + dr
                                    val rowOff = bOff + dr * bc
                                    fun dotDc (dc, acc) =
                                      if dc >= bc then acc
                                      else dotDc (dc + 1, acc + RealVector.sub (rv, rowOff + dc) * RealVector.sub (x, cBase + dc))
                                  in
                                    RealArray.update (y, r, RealArray.sub (y, r) + dotDc (0, 0.0));
                                    loopDr (dr + 1)
                                  end
                            in
                              loopDr 0;
                              loopK (k + 1)
                            end
                      in
                        loopK s;
                        loopBi (bi + 1)
                      end
                  val () = loopBi 0
                in
                  RealArray.vector y
                end
            | RBsc {br, bc, blockPtr, blockIdx, blocks, ...} =>
                let
                  val nb = ncols div bc
                  val rv = T.toRealVector (T.contiguous blocks)
                  val bSize = br * bc
                  fun loopBj bj =
                    if bj >= nb then ()
                    else
                      let
                        val cBase = bj * bc
                        val s = Vector.sub (blockPtr, bj)
                        val e = Vector.sub (blockPtr, bj + 1)
                        fun loopK k =
                          if k >= e then ()
                          else
                            let
                              val rBase = Vector.sub (blockIdx, k) * br
                              val bOff = k * bSize
                              fun loopDr dr =
                                if dr >= br then ()
                                else
                                  let
                                    val r = rBase + dr
                                    val rowOff = bOff + dr * bc
                                    fun dotDc (dc, acc) =
                                      if dc >= bc then acc
                                      else dotDc (dc + 1, acc + RealVector.sub (rv, rowOff + dc) * RealVector.sub (x, cBase + dc))
                                  in
                                    RealArray.update (y, r, RealArray.sub (y, r) + dotDc (0, 0.0));
                                    loopDr (dr + 1)
                                  end
                            in
                              loopDr 0;
                              loopK (k + 1)
                            end
                      in
                        loopK s;
                        loopBj (bj + 1)
                      end
                  val () = loopBj 0
                in
                  RealArray.vector y
                end
            | RDia {offsets, diags, ...} =>
                let
                  val l = case T.shape diags of [_, ll] => ll | _ => 0
                  val nd = Vector.length offsets
                  val rv = T.toRealVector (T.contiguous diags)
                  fun loopD d =
                    if d >= nd then ()
                    else
                      let
                        val k = Vector.sub (offsets, d)
                        val (cLo, cHi) = diaBounds (nrows, ncols, l, k)
                        val rowOff = d * l
                        fun loopC c =
                          if c >= cHi then ()
                          else
                            let val r = c - k
                            in RealArray.update (y, r, RealArray.sub (y, r) + RealVector.sub (rv, rowOff + c) * RealVector.sub (x, c));
                               loopC (c + 1)
                            end
                      in
                        loopC cLo;
                        loopD (d + 1)
                      end
                  val () = loopD 0
                in
                  RealArray.vector y
                end
            | _ => RealArray.vector y
          end
    end

  fun matVecTReal (a : f64, y : RealVector.vector) : RealVector.vector =
    matVecReal (transpose a, y)

  fun matVecGeneric (a : 'a t, x : 'a T.t) : 'a T.t =
    let
      val dt = #dtype a
      val () = S.checkSameDtype (dt, T.dtype x)
      val () =
        if T.rank x <> 1 orelse T.size x <> #ncols a then
          E.fail (E.DimensionMismatch,
            ("matVec: expected 1-D tensor of length " ^ Int.toString (#ncols a)))
        else ()
      val nrows = #nrows a
    in
      if nrows = 0 then T.zeros dt [0]
      else
        case D.id dt of
          D.F64 =>
            let
              val xRv = T.toRealVector (DT.unpackExn D.f64 (DT.pack x))
              val f64Repr : real repr =
                case #repr a of
                  RCsr {rowPtr, colIdx, values, canonical} =>
                    RCsr {rowPtr = rowPtr, colIdx = colIdx, values = S.SReal64 (S.unwrapF64Store dt values), canonical = canonical}
                | RCsc {colPtr, rowIdx, values, canonical} =>
                    RCsc {colPtr = colPtr, rowIdx = rowIdx, values = S.SReal64 (S.unwrapF64Store dt values), canonical = canonical}
                | RCoo {rowIdx, colIdx, values, canonical} =>
                    RCoo {rowIdx = rowIdx, colIdx = colIdx, values = S.SReal64 (S.unwrapF64Store dt values), canonical = canonical}
                | RBsr {br, bc, blockPtr, blockIdx, blocks, canonical} =>
                    RBsr {br = br, bc = bc, blockPtr = blockPtr, blockIdx = blockIdx,
                          blocks = DT.unpackExn D.f64 (DT.pack blocks), canonical = canonical}
                | RBsc {br, bc, blockPtr, blockIdx, blocks, canonical} =>
                    RBsc {br = br, bc = bc, blockPtr = blockPtr, blockIdx = blockIdx,
                          blocks = DT.unpackExn D.f64 (DT.pack blocks), canonical = canonical}
                | RDia {offsets, diags, nnzCount} =>
                    RDia {offsets = offsets, diags = DT.unpackExn D.f64 (DT.pack diags), nnzCount = nnzCount}
              val f64Mat : f64 = {dtype = D.f64, nrows = #nrows a, ncols = #ncols a, repr = f64Repr}
              val yRv = matVecReal (f64Mat, xRv)
            in
              DT.unpackExn dt (DT.F64 (T.fromRealVector ([nrows], yRv)))
            end
        | D.C128 =>
            let
              val csr = toCsr a
              val (rp, ci, rv) =
                case #repr csr of
                  RCsr {rowPtr, colIdx, values = S.SC128 rv, ...} => (rowPtr, colIdx, rv)
                | _ => E.fail (E.InvalidDtype, "expected C128")
              val xVec = T.toVector (DT.unpackExn D.c128 (DT.pack (T.contiguous x)))
              val yArr = Array.array (nrows, {re = 0.0, im = 0.0})
              fun loopR r =
                if r >= nrows then ()
                else
                  let
                    val s = Vector.sub (rp, r)
                    val e = Vector.sub (rp, r + 1)
                    fun dot (k, ar, ai) =
                      if k >= e then (ar, ai)
                      else
                        let
                          val c = Vector.sub (ci, k)
                          val vr = RealVector.sub (rv, 2 * k)
                          val vi = RealVector.sub (rv, 2 * k + 1)
                          val {re = xr, im = xi} = Vector.sub (xVec, c)
                        in
                          dot (k + 1, ar + (vr * xr - vi * xi), ai + (vr * xi + vi * xr))
                        end
                    val (sr, si) = dot (s, 0.0, 0.0)
                  in
                    Array.update (yArr, r, {re = sr, im = si});
                    loopR (r + 1)
                  end
              val () = loopR 0
            in
              DT.unpackExn dt (DT.C128 (T.fromVector D.c128 ([nrows], Array.vector yArr)))
            end
        | _ =>
            let
              val csr = toCsr a
              val (rp, ci, st) =
                case #repr csr of
                  RCsr {rowPtr, colIdx, values, ...} => (rowPtr, colIdx, values)
                | _ => E.fail (E.InvalidFormat, "internal CSR")
              val ops = S.algOps dt
              val addOp = #add ops
              val mulOp = #mul ops
              val z0 = #zero ops
              val vVec = S.toVector dt st
              val xVec = T.toVector (T.contiguous x)
              val yArr = Array.array (nrows, z0)
              fun loopR r =
                if r >= nrows then ()
                else
                  let
                    val s = Vector.sub (rp, r)
                    val e = Vector.sub (rp, r + 1)
                    fun dot (k, acc) =
                      if k >= e then acc
                      else
                        let val c = Vector.sub (ci, k)
                        in dot (k + 1, addOp (acc, mulOp (Vector.sub (vVec, k), Vector.sub (xVec, c)))) end
                  in
                    Array.update (yArr, r, dot (s, z0));
                    loopR (r + 1)
                  end
              val () = loopR 0
            in
              T.fromVector dt ([nrows], Array.vector yArr)
            end
    end

  fun matVec (a : 'a t, x : 'a T.t) : 'a T.t = matVecGeneric (a, x)
  fun matVecT (a : 'a t, y : 'a T.t) : 'a T.t = matVecGeneric (transpose a, y)
  fun matVecH (a : 'a t, y : 'a T.t) : 'a T.t = matVecGeneric (adjoint a, y)

  fun matMulDenseF64 (nrows : int, ncols : int, rp : int vector, ci : int vector, rv : RealVector.vector,
                      x : Tensor.f64, kCols : int) : Tensor.f64 =
    let
      val bk = B.currentBackend ()
      val hookRes =
        if Vector.length ci >= #minNnz bk then
          let
            val flops = IntInf.* (IntInf.fromInt 2, IntInf.* (IntInf.fromInt (Vector.length ci), IntInf.fromInt kCols))
          in
            if IntInf.>= (flops, #minFlops bk) then
              #spmmF64 bk ({nrows = nrows, ncols = ncols, rowPtr = rp, colIdx = ci, values = rv}, x)
            else NONE
          end
        else NONE
    in
      case hookRes of
        SOME y => y
      | NONE =>
          let
            val xRv = T.toRealVector (T.contiguous x)
            val yArr = RealArray.array (nrows * kCols, 0.0)
            fun doRow r =
              if r >= nrows then ()
              else
                let
                  val s = Vector.sub (rp, r)
                  val e = Vector.sub (rp, r + 1)
                  val yBase = r * kCols
                  fun doPanel j0 =
                    if j0 >= kCols then ()
                    else if j0 + 8 <= kCols then
                      let
                        fun acc8 (k, a0, a1, a2, a3, a4, a5, a6, a7) =
                          if k >= e then (a0, a1, a2, a3, a4, a5, a6, a7)
                          else
                            let
                              val v = RealVector.sub (rv, k)
                              val xBase = Vector.sub (ci, k) * kCols + j0
                            in
                              acc8 (k + 1,
                                a0 + v * RealVector.sub (xRv, xBase),
                                a1 + v * RealVector.sub (xRv, xBase + 1),
                                a2 + v * RealVector.sub (xRv, xBase + 2),
                                a3 + v * RealVector.sub (xRv, xBase + 3),
                                a4 + v * RealVector.sub (xRv, xBase + 4),
                                a5 + v * RealVector.sub (xRv, xBase + 5),
                                a6 + v * RealVector.sub (xRv, xBase + 6),
                                a7 + v * RealVector.sub (xRv, xBase + 7))
                            end
                        val (s0, s1, s2, s3, s4, s5, s6, s7) = acc8 (s, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
                      in
                        RealArray.update (yArr, yBase + j0, s0);
                        RealArray.update (yArr, yBase + j0 + 1, s1);
                        RealArray.update (yArr, yBase + j0 + 2, s2);
                        RealArray.update (yArr, yBase + j0 + 3, s3);
                        RealArray.update (yArr, yBase + j0 + 4, s4);
                        RealArray.update (yArr, yBase + j0 + 5, s5);
                        RealArray.update (yArr, yBase + j0 + 6, s6);
                        RealArray.update (yArr, yBase + j0 + 7, s7);
                        doPanel (j0 + 8)
                      end
                    else
                      let
                        fun accRem (k) =
                          if k >= e then ()
                          else
                            let
                              val v = RealVector.sub (rv, k)
                              val xBase = Vector.sub (ci, k) * kCols
                              fun loopJ j =
                                if j >= kCols then ()
                                else (RealArray.update (yArr, yBase + j,
                                        RealArray.sub (yArr, yBase + j) + v * RealVector.sub (xRv, xBase + j));
                                      loopJ (j + 1))
                            in
                              loopJ j0;
                              accRem (k + 1)
                            end
                      in
                        accRem s
                      end
                in
                  doPanel 0;
                  doRow (r + 1)
                end
            val () = doRow 0
          in
            T.fromRealVector ([nrows, kCols], RealArray.vector yArr)
          end
    end

  fun matMulDenseGeneric (a : 'a t, x : 'a T.t) : 'a T.t =
    let
      val dt = #dtype a
      val () = S.checkSameDtype (dt, T.dtype x)
      val () =
        if T.rank x <> 2 then
          E.fail (E.DimensionMismatch, ("matMulDense: x must be rank-2, got rank " ^ Int.toString (T.rank x)))
        else ()
      val (xRows, kCols) = case T.shape x of [r, k] => (r, k) | _ => (0, 0)
      val () =
        if xRows <> #ncols a then
          E.fail (E.DimensionMismatch,
            ("matMulDense: x rows " ^ Int.toString xRows ^ " <> cols " ^ Int.toString (#ncols a)))
        else ()
      val nrows = #nrows a
    in
      if nrows = 0 orelse kCols = 0 then T.zeros dt [nrows, kCols]
      else
        let
          val _ = S.validateDenseBytes L.default dt (nrows, kCols)
          val csr = toCsr a
        in
          case (D.id dt, #repr csr) of
            (D.F64, RCsr {rowPtr, colIdx, values = S.SReal64 rv, ...}) =>
              let
                val xf = DT.unpackExn D.f64 (DT.pack x)
                val yf = matMulDenseF64 (nrows, #ncols a, rowPtr, colIdx, rv, xf, kCols)
              in
                DT.unpackExn dt (DT.F64 yf)
              end
          | (D.C128, RCsr {rowPtr, colIdx, values = S.SC128 rv, ...}) =>
              let
                val xc = T.toVector (DT.unpackExn D.c128 (DT.pack (T.contiguous x)))
                val yArr = Array.array (nrows * kCols, {re = 0.0, im = 0.0})
                fun doRow r =
                  if r >= nrows then ()
                  else
                    let
                      val s = Vector.sub (rowPtr, r)
                      val e = Vector.sub (rowPtr, r + 1)
                      val yBase = r * kCols
                      fun doK k =
                        if k >= e then ()
                        else
                          let
                            val vr = RealVector.sub (rv, 2 * k)
                            val vi = RealVector.sub (rv, 2 * k + 1)
                            val xBase = Vector.sub (colIdx, k) * kCols
                            fun doJ j =
                              if j >= kCols then ()
                              else
                                let
                                  val {re = xr, im = xi} = Vector.sub (xc, xBase + j)
                                  val {re = yr, im = yi} = Array.sub (yArr, yBase + j)
                                in
                                  Array.update (yArr, yBase + j,
                                    {re = yr + (vr * xr - vi * xi),
                                     im = yi + (vr * xi + vi * xr)});
                                  doJ (j + 1)
                                end
                          in
                            doJ 0;
                            doK (k + 1)
                          end
                    in
                      doK s;
                      doRow (r + 1)
                    end
                val () = doRow 0
              in
                DT.unpackExn dt (DT.C128 (T.fromVector D.c128 ([nrows, kCols], Array.vector yArr)))
              end
          | (_, RCsr {rowPtr, colIdx, values, ...}) =>
              let
                val ops = S.algOps dt
                val addOp = #add ops
                val mulOp = #mul ops
                val vVec = S.toVector dt values
                val xVec = T.toVector (T.contiguous x)
                val yArr = Array.array (nrows * kCols, #zero ops)
                fun doRow r =
                  if r >= nrows then ()
                  else
                    let
                      val s = Vector.sub (rowPtr, r)
                      val e = Vector.sub (rowPtr, r + 1)
                      val yBase = r * kCols
                      fun doK k =
                        if k >= e then ()
                        else
                          let
                            val v = Vector.sub (vVec, k)
                            val xBase = Vector.sub (colIdx, k) * kCols
                            fun doJ j =
                              if j >= kCols then ()
                              else
                                (Array.update (yArr, yBase + j,
                                   addOp (Array.sub (yArr, yBase + j), mulOp (v, Vector.sub (xVec, xBase + j))));
                                 doJ (j + 1))
                          in
                            doJ 0;
                            doK (k + 1)
                          end
                    in
                      doK s;
                      doRow (r + 1)
                    end
                val () = doRow 0
              in
                T.fromVector dt ([nrows, kCols], Array.vector yArr)
              end
          | _ => T.zeros dt [nrows, kCols]
        end
    end

  fun matMulDense (a : 'a t, x : 'a T.t) : 'a T.t = matMulDenseGeneric (a, x)
  fun matMulDenseT (a : 'a t, x : 'a T.t) : 'a T.t = matMulDenseGeneric (transpose a, x)
  fun matMulDenseH (a : 'a t, x : 'a T.t) : 'a T.t = matMulDenseGeneric (adjoint a, x)

  (* ---- Norms & Trace ---- *)

  fun normFro (a : 'a t) : real =
    let
      val csr = toCsr a
      val dt = #dtype csr
      val st = rawStorage csr
      val () = S.checkFiniteStorage dt st
      val n = S.length dt st
      val absAt = S.makeAbsRealAt dt
      (* Two-pass scaled sum-of-squares for overflow safety *)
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

  fun normInf (a : 'a t) : real =
    let
      val csr = toCsr a
      val dt = #dtype csr
      val nrows = #nrows csr
      val (rp, st) =
        case #repr csr of RCsr {rowPtr, values, ...} => (rowPtr, values)
        | _ => (Vector.fromList [0], S.empty dt)
      val () = S.checkFiniteStorage dt st
      val absAt = S.makeAbsRealAt dt
      fun loopR (r, mx) =
        if r >= nrows then mx
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun sumK (k, acc) =
              if k >= e then acc
              else sumK (k + 1, acc + absAt (st, k))
            val rSum = sumK (s, 0.0)
          in
            loopR (r + 1, if Real.isNan rSum orelse Real.isNan mx then rSum + mx else Real.max (mx, rSum))
          end
    in
      loopR (0, 0.0)
    end

  fun norm1 (a : 'a t) : real = normInf (transpose a)

  fun normMax (a : 'a t) : real =
    let
      val csr = toCsr a
      val dt = #dtype csr
      val st = rawStorage csr
      val () = S.checkFiniteStorage dt st
      val n = S.length dt st
      val absAt = S.makeAbsRealAt dt
      fun loop (i, mx) =
        if i >= n then mx
        else
          let val v = absAt (st, i)
          in loop (i + 1, if Real.isNan v orelse Real.isNan mx then v + mx else Real.max (mx, v)) end
    in
      loop (0, 0.0)
    end

  fun trace (a : 'a t) : 'a =
    let
      val dt = #dtype a
      val ops = S.algOps dt
      val addOp = #add ops
      val d = diag 0 a
      val v = T.toVector d
      val n = Vector.length v
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, addOp (acc, Vector.sub (v, i)))
    in
      loop (0, #zero ops)
    end
end
