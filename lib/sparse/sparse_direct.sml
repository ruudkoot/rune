(* Unified direct sparse solver dispatcher selecting among SparseChol,
   SparseLdlt, SparseLu, and SparseQr with SparseBackend F64 solve hooks.

   Implements: SPARSE_DIRECT *)
structure SparseDirect :> SPARSE_DIRECT =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure B = SparseBackend
  structure M = SparseMat
  structure DS = DynSparse
  structure O = SparseOrder

  datatype method = Auto | Chol | Ldlt | Lu | Qr

  datatype 'a inner_factor =
      FChol of 'a SparseChol.factor
    | FLdlt of 'a SparseLdlt.factor
    | FLu of 'a SparseLu.factor
    | FQr of 'a SparseQr.factor

  type 'a factor = {
    dtype : 'a D.dtype,
    m : int,
    n : int,
    inner : 'a inner_factor
  }

  type options = {
    method : method,
    ordering : O.ordering,
    btf : bool,
    equilibrate : bool,
    pivTol : real,
    refineSteps : int,
    limits : L.t
  }

  val defaultOptions : options = {
    method = Auto,
    ordering = O.Amd,
    btf = true,
    equilibrate = true,
    pivTol = 0.1,
    refineSteps = 1,
    limits = L.default
  }

  (* ---- Dtype, Option & Input Validation ---- *)

  fun sameDtypeId (a : D.dtype_id, b : D.dtype_id) : bool =
    case (a, b) of
      (D.Boxed x, D.Boxed y) => #id x = #id y
    | (D.Boxed _, _) => false
    | (_, D.Boxed _) => false
    | _ => a = b

  fun isComplexDtype (dt : 'a D.dtype) : bool =
    case D.id dt of
      D.F64 => false
    | D.F32 => false
    | D.C128 => true
    | D.C64 => true
    | _ => E.fail (E.InvalidDtype,
        ("SparseDirect supports F64, F32, C128, C64; got " ^ D.name dt))

  fun checkSameDtype (dt1 : 'a D.dtype, dt2 : 'b D.dtype, who : string) : unit =
    if sameDtypeId (D.id dt1, D.id dt2) then ()
    else E.fail (E.InvalidDtype,
      (who ^ ": dtype mismatch (" ^ D.name dt1 ^ " vs " ^ D.name dt2 ^ ")"))

  fun validateOptions (opts : options) : unit =
    let
      val tol = #pivTol opts
      val refSteps = #refineSteps opts
      val lim = #limits opts
    in
      if not (Real.isFinite tol) orelse tol < 0.0 orelse tol > 1.0 then
        E.fail (E.InvalidOption,
          ("SparseDirect: pivTol must be finite and in [0.0, 1.0], got " ^ Real.toString tol))
      else if refSteps < 0 then
        E.fail (E.InvalidOption,
          ("SparseDirect: refineSteps must be >= 0, got " ^ Int.toString refSteps))
      else L.validate lim
    end

  fun checkFiniteValues (mat : 'a M.t, who : string) : unit =
    let
      val nnz = M.nnz mat
    in
      case DS.pack mat of
        DS.F64 mf =>
          let
            val rv = M.valuesReal mf
            fun loop i =
              if i >= nnz then ()
              else if Real.isFinite (RealVector.sub (rv, i)) then loop (i + 1)
              else E.fail (E.NonFiniteInput, (who ^ ": non-finite entry in matrix"))
          in
            loop 0
          end
      | DS.F32 _ =>
          let
            val v = M.values mat
            val t = T.fromVector (M.dtype mat) ([nnz], v)
            val tf = DT.unpackExn D.f64 (DT.pack (T.cast D.f64 t))
            val rv = T.toRealVector tf
            fun loop i =
              if i >= nnz then ()
              else if Real.isFinite (RealVector.sub (rv, i)) then loop (i + 1)
              else E.fail (E.NonFiniteInput, (who ^ ": non-finite entry in matrix"))
          in
            loop 0
          end
      | DS.C128 _ =>
          let
            val v = M.values mat
            val t = T.fromVector (M.dtype mat) ([nnz], v)
            val tc = DT.unpackExn D.c128 (DT.pack t)
            val cv = T.toVector tc
            fun loop i =
              if i >= nnz then ()
              else
                let val {re, im} = Vector.sub (cv, i)
                in
                  if Real.isFinite re andalso Real.isFinite im then loop (i + 1)
                  else E.fail (E.NonFiniteInput, (who ^ ": non-finite entry in matrix"))
                end
          in
            loop 0
          end
      | DS.C64 _ =>
          let
            val v = M.values mat
            val t = T.fromVector (M.dtype mat) ([nnz], v)
            val tc = DT.unpackExn D.c128 (DT.pack (T.cast D.c128 t))
            val cv = T.toVector tc
            fun loop i =
              if i >= nnz then ()
              else
                let val {re, im} = Vector.sub (cv, i)
                in
                  if Real.isFinite re andalso Real.isFinite im then loop (i + 1)
                  else E.fail (E.NonFiniteInput, (who ^ ": non-finite entry in matrix"))
                end
          in
            loop 0
          end
      | _ => E.fail (E.InvalidDtype, (who ^ ": unsupported dtype " ^ D.name (M.dtype mat)))
    end

  fun checkFiniteTensor (t : 'a T.t, who : string) : unit =
    let
      val fin = T.all {axes = NONE, keepdims = false} (T.isFinite t)
    in
      if T.item fin then ()
      else E.fail (E.NonFiniteInput, (who ^ ": non-finite value in right-hand side"))
    end

  fun checkMatrixLimits (lim : L.t, a : 'a M.t, who : string) : unit =
    let
      val m = M.rows a
      val n = M.cols a
      val nnz = M.nnz a
    in
      if m > #maxDim lim orelse n > #maxDim lim then
        E.fail (E.LimitExceeded,
          (who ^ ": matrix dimension (" ^ Int.toString m ^ " x "
           ^ Int.toString n ^ ") exceeds maxDim " ^ Int.toString (#maxDim lim)))
      else if nnz > #maxNnz lim then
        E.fail (E.LimitExceeded,
          (who ^ ": nnz " ^ Int.toString nnz ^ " exceeds maxNnz " ^ Int.toString (#maxNnz lim)))
      else ()
    end

  fun hasPositiveDiagonal (csr : 'a M.t, isCpx : bool) : bool =
    let
      val n = M.rows csr
    in
      if n = 0 then true
      else
        let
          val dTen = M.diag 0 csr
        in
          if not isCpx then
            let
              val dF64 =
                case DT.pack (T.contiguous dTen) of
                  DT.F64 tf => tf
                | _ => DT.unpackExn D.f64 (DT.pack (T.cast D.f64 (T.contiguous dTen)))
              val rv = T.toRealVector dF64
              fun loop i =
                if i >= n then true
                else RealVector.sub (rv, i) > 0.0 andalso loop (i + 1)
            in
              loop 0
            end
          else
            let
              val dC128 =
                case DT.pack (T.contiguous dTen) of
                  DT.C128 tc => tc
                | _ => DT.unpackExn D.c128 (DT.pack (T.cast D.c128 (T.contiguous dTen)))
              val cv = T.toVector dC128
              fun loop i =
                if i >= n then true
                else
                  let val {re, im} = Vector.sub (cv, i)
                  in
                    re > 0.0 andalso Real.== (im, 0.0) andalso loop (i + 1)
                  end
            in
              loop 0
            end
        end
    end

  fun resolveAutoMethod (csr : 'a M.t, isCpx : bool) : method =
    let
      val m = M.rows csr
      val n = M.cols csr
    in
      if m <> n then Qr
      else
        let
          val isSymHerm =
            if isCpx then M.isHermitian {tol = 0.0} csr
            else M.isSymmetric {tol = 0.0} csr
        in
          if isSymHerm andalso hasPositiveDiagonal (csr, isCpx) then Chol
          else Lu
        end
    end

  (* ---- Factorize & Solve ---- *)

  fun mkCholOpts (opts : options) : SparseChol.options = {
    ordering = #ordering opts,
    supernodal = true,
    relaxMerge = 4,
    refineSteps = #refineSteps opts,
    limits = #limits opts
  }

  fun mkLdltOpts (opts : options) : SparseLdlt.options = {
    mode = SparseLdlt.LdltIndefinite,
    ordering = #ordering opts,
    pivTol = #pivTol opts,
    refineSteps = #refineSteps opts,
    limits = #limits opts
  }

  fun mkLuOpts (opts : options) : SparseLu.options = {
    ordering = #ordering opts,
    btf = #btf opts,
    equilibrate = #equilibrate opts,
    pivTol = #pivTol opts,
    refineSteps = #refineSteps opts,
    limits = #limits opts
  }

  fun mkQrOpts (opts : options) : SparseQr.options = {
    ordering = #ordering opts,
    rankTol = NONE,
    limits = #limits opts
  }

  fun factorizeCsr (opts : options, csr : 'a M.t, isCpx : bool) : 'a factor =
    let
      val dt = M.dtype csr
      val m = M.rows csr
      val n = M.cols csr
      fun runChol () =
        let
          val cOpts = mkCholOpts opts
          val sym = SparseChol.analyze cOpts csr
        in
          FChol (SparseChol.factorize (sym, csr))
        end
      fun runLdlt () =
        let
          val lOpts = mkLdltOpts opts
          val sym = SparseLdlt.analyze lOpts csr
        in
          FLdlt (SparseLdlt.factorize (sym, csr))
        end
      fun runLu () =
        let
          val uOpts = mkLuOpts opts
          val sym = SparseLu.analyze uOpts csr
        in
          FLu (SparseLu.factorize (sym, csr))
        end
      fun runQr () =
        let
          val qOpts = mkQrOpts opts
          val sym = SparseQr.analyze qOpts csr
        in
          FQr (SparseQr.factorize (sym, csr))
        end
      val inner =
        case #method opts of
          Chol => runChol ()
        | Ldlt => runLdlt ()
        | Lu => runLu ()
        | Qr => runQr ()
        | Auto =>
            (case resolveAutoMethod (csr, isCpx) of
               Qr => runQr ()
             | Chol =>
                 (runChol ()
                  handle E.Error {code = E.NotPositiveDefinite, ...} => runLdlt ())
             | _ => runLu ())
    in
      {dtype = dt, m = m, n = n, inner = inner}
    end

  fun factorize (opts : options) (a : 'a M.t) : 'a factor =
    let
      val () = validateOptions opts
      val dt = M.dtype a
      val isCpx = isComplexDtype dt
      val () = checkMatrixLimits (#limits opts, a, "SparseDirect.factorize")
      val csr = M.toCsr a
      val () = checkFiniteValues (csr, "SparseDirect.factorize")
    in
      factorizeCsr (opts, csr, isCpx)
    end

  fun validateRhs (dt : 'a D.dtype, m : int, b : 'a T.t, who : string) : int =
    let
      val () = checkSameDtype (dt, T.dtype b, who)
      val r = T.rank b
      val () =
        if r = 1 then
          if T.size b <> m then
            E.fail (E.DimensionMismatch,
              (who ^ ": expected 1-D vector of length " ^ Int.toString m
               ^ ", got " ^ Int.toString (T.size b)))
          else ()
        else if r = 2 then
          case T.shape b of
            [rows, _] =>
              if rows <> m then
                E.fail (E.DimensionMismatch,
                  (who ^ ": expected " ^ Int.toString m ^ " rows, got " ^ Int.toString rows))
              else ()
          | _ => E.fail (E.DimensionMismatch, (who ^ ": invalid 2-D rhs shape"))
        else
          E.fail (E.DimensionMismatch,
            (who ^ ": expected rank-1 or rank-2 rhs tensor, got rank " ^ Int.toString r))
      val () = checkFiniteTensor (b, who)
    in
      r
    end

  fun solveWith (fac : 'a factor, b : 'a T.t) : 'a T.t =
    let
      val r = validateRhs (#dtype fac, #m fac, b, "SparseDirect.solveWith")
    in
      case #inner fac of
        FChol f =>
          if r = 1 then SparseChol.solveVec (f, b)
          else SparseChol.solveDense (f, b)
      | FLdlt f =>
          if r = 1 then SparseLdlt.solveVec (f, b)
          else SparseLdlt.solveDense (f, b)
      | FLu f =>
          if r = 1 then SparseLu.solveVec (f, b)
          else SparseLu.solveDense (f, b)
      | FQr f => SparseQr.solve (f, b)
    end

  fun solve (opts : options) (a : 'a M.t, b : 'a T.t) : 'a T.t =
    let
      val () = validateOptions opts
      val dt = M.dtype a
      val isCpx = isComplexDtype dt
      val () = checkMatrixLimits (#limits opts, a, "SparseDirect.solve")
      val csr = M.toCsr a
      val () = checkFiniteValues (csr, "SparseDirect.solve")
      val m = M.rows csr
      val n = M.cols csr
      val r = validateRhs (dt, m, b, "SparseDirect.solve")
      val nnz = M.nnz csr
      val bk = B.currentBackend ()
      val hookRes =
        if not isCpx andalso sameDtypeId (D.id dt, D.F64) andalso r = 1 then
          let
            val flops = IntInf.* (IntInf.fromInt 2, IntInf.fromInt nnz)
          in
            if nnz >= #minNnz bk andalso IntInf.>= (flops, #minFlops bk) then
              let
                val effMethod =
                  case #method opts of
                    Auto => resolveAutoMethod (csr, isCpx)
                  | mtd => mtd
                val hook =
                  case effMethod of
                    Chol => #cholSolveF64 bk
                  | Lu => #luSolveF64 bk
                  | Qr => #qrSolveF64 bk
                  | _ => fn _ => NONE
              in
                if #name bk = "pure-sml" then NONE
                else
                  let
                    val csr64 =
                      case DS.pack csr of
                        DS.F64 mf => mf
                      | _ => E.fail (E.InvalidDtype, "internal F64 mismatch")
                    val desc : B.csr_f64_desc = {
                      nrows = m,
                      ncols = n,
                      rowPtr = M.rowPtr csr64,
                      colIdx = M.colIdx csr64,
                      values = M.valuesReal csr64
                    }
                    val bRv =
                      case DT.pack (T.contiguous b) of
                        DT.F64 tf => T.toRealVector tf
                      | _ => E.fail (E.InvalidDtype, "internal F64 mismatch")
                  in
                    case (#method opts, effMethod) of
                      (Auto, Chol) =>
                        (hook (desc, bRv)
                         handle E.Error {code = E.NotPositiveDefinite, ...} => NONE)
                    | _ => hook (desc, bRv)
                  end
              end
            else NONE
          end
        else NONE
    in
      case hookRes of
        SOME xRv =>
          if RealVector.length xRv <> n then
            E.fail (E.DimensionMismatch,
              ("SparseDirect.solve: backend hook returned vector length "
               ^ Int.toString (RealVector.length xRv) ^ " <> cols " ^ Int.toString n))
          else
            DT.unpackExn dt (DT.F64 (T.fromRealVector ([n], xRv)))
      | NONE => solveWith (factorizeCsr (opts, csr, isCpx), b)
    end

  fun condest (a : 'a M.t) : real =
    let
      val dt = M.dtype a
      val _ = isComplexDtype dt
      val m = M.rows a
      val n = M.cols a
      val () =
        if m <> n then
          E.fail (E.NotSquare,
            ("SparseDirect.condest: expected square matrix, got "
             ^ Int.toString m ^ " x " ^ Int.toString n))
        else ()
      val csr = M.toCsr a
      val () = checkFiniteValues (csr, "SparseDirect.condest")
    in
      if n = 0 then 0.0
      else if Real.== (M.norm1 csr, 0.0) then Real.posInf
      else
        (let
           val sym = SparseLu.analyze SparseLu.defaultOptions csr
           val fac = SparseLu.factorize (sym, csr)
         in
           SparseLu.condest (fac, csr)
         end
         handle E.Error {code = E.SingularMatrix, ...} => Real.posInf)
    end
end
