(* Matrix-free algebraic linear operators (`'a LinearOp.t`) unifying sparse
   matrices, dense matrices, diagonal operators, function callbacks, and
   Higham-Tisseur block 1-norm estimation (`onenormest`).

   Implements: LINEAR_OP *)
structure LinearOp :> LINEAR_OP =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure M = SparseMat
  structure S = SparseStorage

  type 'a t = {
    dtype : 'a D.dtype,
    nrows : int,
    ncols : int,
    mv : 'a T.t -> 'a T.t,
    rmv : ('a T.t -> 'a T.t) option,
    mm : ('a T.t -> 'a T.t) option,
    rmm : ('a T.t -> 'a T.t) option
  }

  fun shape (op1 : 'a t) = (#nrows op1, #ncols op1)
  fun rows (op1 : 'a t) = #nrows op1
  fun cols (op1 : 'a t) = #ncols op1
  fun dtype (op1 : 'a t) = #dtype op1

  fun checkVec (dt : 'a D.dtype, expected : int, x : 'a T.t, who : string) : unit =
    (S.checkSameDtype (dt, T.dtype x);
     if T.rank x <> 1 orelse T.size x <> expected then
       E.fail (E.DimensionMismatch,
         (who ^ ": expected 1-D tensor of length " ^ Int.toString expected
          ^ ", got shape [" ^ String.concatWith ", " (List.map Int.toString (T.shape x)) ^ "]"))
     else ())

  fun checkMat (dt : 'a D.dtype, expectedRows : int, x : 'a T.t, who : string) : int =
    (S.checkSameDtype (dt, T.dtype x);
     if T.rank x <> 2 then
       E.fail (E.DimensionMismatch, (who ^ ": expected rank-2 tensor, got rank " ^ Int.toString (T.rank x)))
     else
       case T.shape x of
         [r, k] =>
           if r <> expectedRows then
             E.fail (E.DimensionMismatch,
               (who ^ ": expected " ^ Int.toString expectedRows ^ " rows, got " ^ Int.toString r))
           else k
       | _ => E.fail (E.DimensionMismatch, (who ^ ": invalid matrix shape")))

  fun applyCols (dt : 'a D.dtype, outRows : int, kCols : int, mvFn : 'a T.t -> 'a T.t, x : 'a T.t) : 'a T.t =
    if kCols = 0 orelse outRows = 0 then T.zeros dt [outRows, kCols]
    else
      let
        val colsList = List.tabulate (kCols, fn j =>
          mvFn (T.slice (x, [T.All, T.Idx j])))
      in
        T.stack {axis = 1} colsList
      end

  fun matvec (op1 : 'a t, x : 'a T.t) : 'a T.t =
    let
      val () = checkVec (#dtype op1, #ncols op1, x, "LinearOp.matvec")
      val y = (#mv op1) x
      val () = checkVec (#dtype op1, #nrows op1, y, "LinearOp.matvec output")
    in
      y
    end

  fun rmatvec (op1 : 'a t, y : 'a T.t) : 'a T.t =
    let
      val () = checkVec (#dtype op1, #nrows op1, y, "LinearOp.rmatvec")
    in
      case #rmv op1 of
        SOME f =>
          let
            val x = f y
            val () = checkVec (#dtype op1, #ncols op1, x, "LinearOp.rmatvec output")
          in
            x
          end
      | NONE => E.fail (E.UnsupportedOperation, "LinearOp has no adjoint (rmatvec) implementation")
    end

  fun matmat (op1 : 'a t, x : 'a T.t) : 'a T.t =
    let
      val k = checkMat (#dtype op1, #ncols op1, x, "LinearOp.matmat")
    in
      if k = 0 orelse #nrows op1 = 0 then T.zeros (#dtype op1) [#nrows op1, k]
      else
        let
          val y =
            case #mm op1 of
              SOME f => f x
            | NONE => applyCols (#dtype op1, #nrows op1, k, #mv op1, x)
          val ky = checkMat (#dtype op1, #nrows op1, y, "LinearOp.matmat output")
          val () =
            if ky <> k then E.fail (E.DimensionMismatch, "LinearOp.matmat output column count mismatch")
            else ()
        in
          y
        end
    end

  fun rmatmat (op1 : 'a t, y : 'a T.t) : 'a T.t =
    let
      val k = checkMat (#dtype op1, #nrows op1, y, "LinearOp.rmatmat")
      val () =
        case (#rmm op1, #rmv op1) of
          (NONE, NONE) =>
            E.fail (E.UnsupportedOperation, "LinearOp has no adjoint (rmatmat) implementation")
        | _ => ()
    in
      if k = 0 orelse #ncols op1 = 0 then T.zeros (#dtype op1) [#ncols op1, k]
      else
        let
          val x =
            case #rmm op1 of
              SOME f => f y
            | NONE =>
                (case #rmv op1 of
                   SOME f => applyCols (#dtype op1, #ncols op1, k, f, y)
                 | NONE => E.fail (E.UnsupportedOperation, "LinearOp has no adjoint (rmatmat) implementation"))
          val kx = checkMat (#dtype op1, #ncols op1, x, "LinearOp.rmatmat output")
          val () =
            if kx <> k then E.fail (E.DimensionMismatch, "LinearOp.rmatmat output column count mismatch")
            else ()
        in
          x
        end
    end

  fun fromFn (dt : 'a D.dtype)
      {shape = (nrows, ncols), matvec = mv, rmatvec = rmv, matmat = mm, rmatmat = rmm} : 'a t =
    let
      val () = S.validateShape L.default (nrows, ncols)
    in
      {
        dtype = dt,
        nrows = nrows,
        ncols = ncols,
        mv = mv,
        rmv = rmv,
        mm = mm,
        rmm = rmm
      }
    end

  fun fromSparse (a : 'a M.t) : 'a t =
    {
      dtype = M.dtype a,
      nrows = M.rows a,
      ncols = M.cols a,
      mv = fn x => M.matVec (a, x),
      rmv = SOME (fn y => M.matVecH (a, y)),
      mm = SOME (fn x => M.matMulDense (a, x)),
      rmm = SOME (fn y => M.matMulDenseH (a, y))
    }

  fun fromDense (a : 'a T.t) : 'a t =
    let
      val () =
        if T.rank a <> 2 then
          E.fail (E.DimensionMismatch, ("LinearOp.fromDense requires rank-2 tensor, got rank " ^ Int.toString (T.rank a)))
        else ()
      val (nrows, ncols) = case T.shape a of [r, c] => (r, c) | _ => (0, 0)
      val () = S.validateShape L.default (nrows, ncols)
      val dt = T.dtype a
      val id = D.id dt
      val useBlas = D.isFloat id orelse D.isComplex id
      val ops = S.algOps dt
      val zeroV = #zero ops
      val oneV = #one ops
      fun mvFn x =
        if nrows = 0 orelse ncols = 0 then T.zeros dt [nrows]
        else if useBlas then
          Blas.gemv {trans = Blas.NoTrans, alpha = oneV, a = a, x = x, beta = zeroV, y = NONE}
        else
          T.squeeze (DT.unpackExn dt (DT.matmul (DT.pack a, DT.pack (T.unsqueeze (x, 1)))), SOME [1])
      fun rmvFn y =
        if nrows = 0 orelse ncols = 0 then T.zeros dt [ncols]
        else if useBlas then
          Blas.gemv {trans = Blas.ConjTrans, alpha = oneV, a = a, x = y, beta = zeroV, y = NONE}
        else
          let
            val aH = T.conj (T.transpose2d a)
          in
            T.squeeze (DT.unpackExn dt (DT.matmul (DT.pack aH, DT.pack (T.unsqueeze (y, 1)))), SOME [1])
          end
      fun mmFn x =
        let
          val k = T.dim (x, 1)
        in
          if nrows = 0 orelse ncols = 0 orelse k = 0 then T.zeros dt [nrows, k]
          else if useBlas then
            Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = oneV, a = a, b = x, beta = zeroV, c = NONE}
          else
            DT.unpackExn dt (DT.matmul (DT.pack a, DT.pack x))
        end
      fun rmmFn y =
        let
          val k = T.dim (y, 1)
        in
          if nrows = 0 orelse ncols = 0 orelse k = 0 then T.zeros dt [ncols, k]
          else if useBlas then
            Blas.gemm {transA = Blas.ConjTrans, transB = Blas.NoTrans, alpha = oneV, a = a, b = y, beta = zeroV, c = NONE}
          else
            let
              val aH = T.conj (T.transpose2d a)
            in
              DT.unpackExn dt (DT.matmul (DT.pack aH, DT.pack y))
            end
        end
    in
      {
        dtype = dt,
        nrows = nrows,
        ncols = ncols,
        mv = mvFn,
        rmv = SOME rmvFn,
        mm = SOME mmFn,
        rmm = SOME rmmFn
      }
    end

  fun fromDiag (d : 'a T.t) : 'a t =
    let
      val () =
        if T.rank d <> 1 then
          E.fail (E.DimensionMismatch, ("LinearOp.fromDiag requires 1-D tensor, got rank " ^ Int.toString (T.rank d)))
        else ()
      val n = T.size d
      val () = S.validateDim L.default "n" n
      val dt = T.dtype d
      val dConj = T.conj d
      val d2 = T.unsqueeze (d, 1)
      val dConj2 = T.unsqueeze (dConj, 1)
    in
      {
        dtype = dt,
        nrows = n,
        ncols = n,
        mv = fn x => T.mul (d, x),
        rmv = SOME (fn y => T.mul (dConj, y)),
        mm = SOME (fn x => T.mul (d2, x)),
        rmm = SOME (fn y => T.mul (dConj2, y))
      }
    end

  fun identity (dt : 'a D.dtype) (n : int) : 'a t =
    let
      val () = S.validateDim L.default "n" n
      val () =
        if D.id dt <> D.Bool andalso not (Option.isSome (D.ringOps dt)) then
          E.fail (E.InvalidDtype, ("LinearOp.identity: dtype " ^ D.name dt ^ " has no identity"))
        else ()
    in
      {
        dtype = dt,
        nrows = n,
        ncols = n,
        mv = fn x => T.copy x,
        rmv = SOME (fn y => T.copy y),
        mm = SOME (fn x => T.copy x),
        rmm = SOME (fn y => T.copy y)
      }
    end

  fun zero (dt : 'a D.dtype) (nrows : int, ncols : int) : 'a t =
    let
      val () = S.validateShape L.default (nrows, ncols)
    in
      {
        dtype = dt,
        nrows = nrows,
        ncols = ncols,
        mv = fn _ => T.zeros dt [nrows],
        rmv = SOME (fn _ => T.zeros dt [ncols]),
        mm = SOME (fn x => T.zeros dt [nrows, T.dim (x, 1)]),
        rmm = SOME (fn y => T.zeros dt [ncols, T.dim (y, 1)])
      }
    end

  (* ---- Algebraic Combinators ---- *)

  fun add (a : 'a t, b : 'a t) : 'a t =
    let
      val () = S.checkSameDtype (#dtype a, #dtype b)
      val () =
        if #nrows a <> #nrows b orelse #ncols a <> #ncols b then
          E.fail (E.DimensionMismatch, "LinearOp.add shape mismatch")
        else ()
      val rmvOpt =
        case (#rmv a, #rmv b) of
          (SOME _, SOME _) => SOME (fn y => T.add (rmatvec (a, y), rmatvec (b, y)))
        | _ => NONE
      val hasRmm =
        (Option.isSome (#rmm a) orelse Option.isSome (#rmv a))
        andalso (Option.isSome (#rmm b) orelse Option.isSome (#rmv b))
      val rmmOpt =
        if hasRmm then SOME (fn y => T.add (rmatmat (a, y), rmatmat (b, y)))
        else NONE
    in
      {
        dtype = #dtype a,
        nrows = #nrows a,
        ncols = #ncols a,
        mv = fn x => T.add (matvec (a, x), matvec (b, x)),
        rmv = rmvOpt,
        mm = SOME (fn x => T.add (matmat (a, x), matmat (b, x))),
        rmm = rmmOpt
      }
    end

  fun sub (a : 'a t, b : 'a t) : 'a t =
    let
      val dt = #dtype a
      val () = S.checkSameDtype (dt, #dtype b)
      val () =
        if not (Option.isSome (D.ringOps dt)) then
          E.fail (E.InvalidDtype, ("LinearOp.sub: dtype " ^ D.name dt ^ " has no subtraction"))
        else if #nrows a <> #nrows b orelse #ncols a <> #ncols b then
          E.fail (E.DimensionMismatch, "LinearOp.sub shape mismatch")
        else ()
      val rmvOpt =
        case (#rmv a, #rmv b) of
          (SOME _, SOME _) => SOME (fn y => T.sub (rmatvec (a, y), rmatvec (b, y)))
        | _ => NONE
      val hasRmm =
        (Option.isSome (#rmm a) orelse Option.isSome (#rmv a))
        andalso (Option.isSome (#rmm b) orelse Option.isSome (#rmv b))
      val rmmOpt =
        if hasRmm then SOME (fn y => T.sub (rmatmat (a, y), rmatmat (b, y)))
        else NONE
    in
      {
        dtype = dt,
        nrows = #nrows a,
        ncols = #ncols a,
        mv = fn x => T.sub (matvec (a, x), matvec (b, x)),
        rmv = rmvOpt,
        mm = SOME (fn x => T.sub (matmat (a, x), matmat (b, x))),
        rmm = rmmOpt
      }
    end

  fun scale (alpha : 'a, op1 : 'a t) : 'a t =
    let
      val dt = #dtype op1
      val ops = S.algOps dt
      val () =
        if not (#isFinite ops alpha) then
          E.fail (E.NonFiniteInput, "LinearOp.scale: non-finite scalar")
        else ()
      val s = T.scalar dt alpha
      val sConj = T.conj s
      val rmvOpt = Option.map (fn _ => fn y => T.mul (sConj, rmatvec (op1, y))) (#rmv op1)
      val rmmOpt =
        if Option.isSome (#rmm op1) orelse Option.isSome (#rmv op1) then
          SOME (fn y => T.mul (sConj, rmatmat (op1, y)))
        else NONE
    in
      {
        dtype = dt,
        nrows = #nrows op1,
        ncols = #ncols op1,
        mv = fn x => T.mul (s, matvec (op1, x)),
        rmv = rmvOpt,
        mm = SOME (fn x => T.mul (s, matmat (op1, x))),
        rmm = rmmOpt
      }
    end

  fun neg (op1 : 'a t) : 'a t =
    let
      val dt = #dtype op1
      val () =
        if not (Option.isSome (D.ringOps dt)) then
          E.fail (E.InvalidDtype, ("LinearOp.neg: dtype " ^ D.name dt ^ " has no negation"))
        else ()
      val rmvOpt = Option.map (fn _ => fn y => T.neg (rmatvec (op1, y))) (#rmv op1)
      val rmmOpt =
        if Option.isSome (#rmm op1) orelse Option.isSome (#rmv op1) then
          SOME (fn y => T.neg (rmatmat (op1, y)))
        else NONE
    in
      {
        dtype = dt,
        nrows = #nrows op1,
        ncols = #ncols op1,
        mv = fn x => T.neg (matvec (op1, x)),
        rmv = rmvOpt,
        mm = SOME (fn x => T.neg (matmat (op1, x))),
        rmm = rmmOpt
      }
    end

  fun compose (a : 'a t, b : 'a t) : 'a t =
    let
      val () = S.checkSameDtype (#dtype a, #dtype b)
      val () =
        if #ncols a <> #nrows b then
          E.fail (E.DimensionMismatch,
            ("LinearOp.compose dimension mismatch: (" ^ Int.toString (#nrows a) ^ ", " ^ Int.toString (#ncols a)
             ^ ") o (" ^ Int.toString (#nrows b) ^ ", " ^ Int.toString (#ncols b) ^ ")"))
        else ()
      val rmvOpt =
        case (#rmv a, #rmv b) of
          (SOME _, SOME _) => SOME (fn y => rmatvec (b, rmatvec (a, y)))
        | _ => NONE
      val hasRmm =
        (Option.isSome (#rmm a) orelse Option.isSome (#rmv a))
        andalso (Option.isSome (#rmm b) orelse Option.isSome (#rmv b))
      val rmmOpt =
        if hasRmm then SOME (fn y => rmatmat (b, rmatmat (a, y)))
        else NONE
    in
      {
        dtype = #dtype a,
        nrows = #nrows a,
        ncols = #ncols b,
        mv = fn x => matvec (a, matvec (b, x)),
        rmv = rmvOpt,
        mm = SOME (fn x => matmat (a, matmat (b, x))),
        rmm = rmmOpt
      }
    end

  fun adjoint (op1 : 'a t) : 'a t =
    let
      val () =
        if not (Option.isSome (#rmv op1)) andalso not (Option.isSome (#rmm op1)) then
          E.fail (E.UnsupportedOperation, "LinearOp.adjoint: underlying operator has no adjoint")
        else ()
      val mvFn =
        case #rmv op1 of
          SOME _ => (fn x => rmatvec (op1, x))
        | NONE => (fn _ => E.fail (E.UnsupportedOperation, "LinearOp.adjoint: underlying operator has no rmatvec"))
      val mmOpt = SOME (fn y => rmatmat (op1, y))
    in
      {
        dtype = #dtype op1,
        nrows = #ncols op1,
        ncols = #nrows op1,
        mv = mvFn,
        rmv = SOME (fn y => matvec (op1, y)),
        mm = mmOpt,
        rmm = SOME (fn x => matmat (op1, x))
      }
    end

  fun transpose (op1 : 'a t) : 'a t =
    let
      val dt = #dtype op1
    in
      if D.isComplex (D.id dt) then
        let
          val () =
            if not (Option.isSome (#rmv op1)) andalso not (Option.isSome (#rmm op1)) then
              E.fail (E.UnsupportedOperation, "LinearOp.transpose: underlying operator has no adjoint")
            else ()
          val mvFn =
            case #rmv op1 of
              SOME _ => (fn x => T.conj (rmatvec (op1, T.conj x)))
            | NONE => (fn _ => E.fail (E.UnsupportedOperation, "LinearOp.transpose: underlying operator has no rmatvec"))
          val mmOpt = SOME (fn x => T.conj (rmatmat (op1, T.conj x)))
        in
          {
            dtype = dt,
            nrows = #ncols op1,
            ncols = #nrows op1,
            mv = mvFn,
            rmv = SOME (fn y => T.conj (matvec (op1, T.conj y))),
            mm = mmOpt,
            rmm = SOME (fn y => T.conj (matmat (op1, T.conj y)))
          }
        end
      else adjoint op1
    end

  fun pow (op1 : 'a t, k : int) : 'a t =
    let
      val () =
        if #nrows op1 <> #ncols op1 then
          E.fail (E.NotSquare, "LinearOp.pow requires a square operator")
        else if k < 0 then
          E.fail (E.InvalidOption, ("LinearOp.pow exponent must be non-negative, got " ^ Int.toString k))
        else ()
      val dt = #dtype op1
      val n = #nrows op1
    in
      if k = 0 then identity dt n
      else if k = 1 then op1
      else
        let
          fun iter (f, rem, v) =
            if rem <= 0 then v else iter (f, rem - 1, f v)
          val rmvOpt = Option.map (fn _ => fn y => iter (fn z => rmatvec (op1, z), k, y)) (#rmv op1)
          val rmmOpt =
            if Option.isSome (#rmm op1) orelse Option.isSome (#rmv op1) then
              SOME (fn y => iter (fn z => rmatmat (op1, z), k, y))
            else NONE
        in
          {
            dtype = dt,
            nrows = n,
            ncols = n,
            mv = fn x => iter (fn z => matvec (op1, z), k, x),
            rmv = rmvOpt,
            mm = SOME (fn x => iter (fn z => matmat (op1, z), k, x)),
            rmm = rmmOpt
          }
        end
    end

  fun shift (op1 : 'a t, sigma : 'a) : 'a t =
    let
      val dt = #dtype op1
      val ops = S.algOps dt
      val () =
        if #nrows op1 <> #ncols op1 then
          E.fail (E.NotSquare, "LinearOp.shift requires a square operator")
        else if not (Option.isSome (D.ringOps dt)) then
          E.fail (E.InvalidDtype, ("LinearOp.shift: dtype " ^ D.name dt ^ " has no subtraction"))
        else if not (#isFinite ops sigma) then
          E.fail (E.NonFiniteInput, "LinearOp.shift: non-finite shift scalar")
        else ()
      val s = T.scalar dt sigma
      val sConj = T.conj s
      val rmvOpt = Option.map (fn _ => fn y => T.sub (rmatvec (op1, y), T.mul (sConj, y))) (#rmv op1)
      val rmmOpt =
        if Option.isSome (#rmm op1) orelse Option.isSome (#rmv op1) then
          SOME (fn y => T.sub (rmatmat (op1, y), T.mul (sConj, y)))
        else NONE
    in
      {
        dtype = dt,
        nrows = #nrows op1,
        ncols = #ncols op1,
        mv = fn x => T.sub (matvec (op1, x), T.mul (s, x)),
        rmv = rmvOpt,
        mm = SOME (fn x => T.sub (matmat (op1, x), T.mul (s, x))),
        rmm = rmmOpt
      }
    end

  fun normalEq (op1 : 'a t) : 'a t =
    let
      val () =
        if not (Option.isSome (#rmv op1)) then
          E.fail (E.UnsupportedOperation, "LinearOp.normalEq requires an operator with rmatvec")
        else ()
      val n = #ncols op1
      fun mvFn x = rmatvec (op1, matvec (op1, x))
      fun mmFn x = rmatmat (op1, matmat (op1, x))
    in
      {
        dtype = #dtype op1,
        nrows = n,
        ncols = n,
        mv = mvFn,
        rmv = SOME mvFn,
        mm = SOME mmFn,
        rmm = SOME mmFn
      }
    end

  (* ---- Higham-Tisseur (2000) Block 1-Norm Estimator ---- *)

  fun onenormest {t : int, maxIter : int, seed : Word64.word} (op1 : 'a t) : real =
    let
      val () =
        if t < 1 orelse maxIter < 1 then
          E.fail (E.InvalidOption, "onenormest requires t >= 1 and maxIter >= 1")
        else ()
      val dt = #dtype op1
      val id = D.id dt
      val () =
        if not (D.isFloat id orelse D.isComplex id) then
          E.fail (E.InvalidDtype, ("onenormest requires float or complex dtype, got " ^ D.name dt))
        else ()
      val m = #nrows op1
      val n = #ncols op1
    in
      if m = 0 orelse n = 0 then 0.0
      else
        let
          val isCpx = D.isComplex id
          val tEff = Int.min (t, n)
          val _ = S.validateDenseBytes L.default dt (Int.max (m, n), tEff)

          fun toF64 (ten : 'a T.t) : T.f64 =
            let
              val tf = DT.unpackExn D.f64 (DT.pack (T.cast D.f64 ten))
            in
              S.checkFiniteTensor tf;
              tf
            end

          fun toC128 (ten : 'a T.t) : T.c128 =
            let
              val tc = DT.unpackExn D.c128 (DT.pack (T.cast D.c128 ten))
            in
              S.checkFiniteTensor tc;
              tc
            end

          fun fromF64 (tf : T.f64) : 'a T.t =
            if id = D.F64 then DT.unpackExn dt (DT.F64 tf)
            else T.cast dt tf

          fun fromC128 (tc : T.c128) : 'a T.t =
            if id = D.C128 then DT.unpackExn dt (DT.C128 tc)
            else T.cast dt tc

          fun mkUnitCols (indices : int list) : 'a T.t =
            let
              val k = List.length indices
            in
              if not isCpx then
                let
                  val arr = RealArray.array (n * k, 0.0)
                  fun fill (_, []) = ()
                    | fill (j, idx :: rest) =
                        (RealArray.update (arr, idx * k + j, 1.0); fill (j + 1, rest))
                  val () = fill (0, indices)
                in
                  fromF64 (T.fromRealVector ([n, k], RealArray.vector arr))
                end
              else
                let
                  val arr = Array.array (n * k, {re = 0.0, im = 0.0})
                  fun fill (_, []) = ()
                    | fill (j, idx :: rest) =
                        (Array.update (arr, idx * k + j, {re = 1.0, im = 0.0}); fill (j + 1, rest))
                  val () = fill (0, indices)
                in
                  fromC128 (T.fromVector D.c128 ([n, k], Array.vector arr))
                end
            end

          fun col1NormsReal (yF : T.f64, k : int) : RealVector.vector =
            let
              val rv = T.toRealVector (T.contiguous yF)
              val norms = RealArray.array (k, 0.0)
              fun loopI i =
                if i >= m then ()
                else
                  let
                    val base = i * k
                    fun loopJ j =
                      if j >= k then ()
                      else
                        (RealArray.update (norms, j,
                           RealArray.sub (norms, j) + Real.abs (RealVector.sub (rv, base + j)));
                         loopJ (j + 1))
                  in
                    loopJ 0;
                    loopI (i + 1)
                  end
              val () = loopI 0
            in
              RealArray.vector norms
            end

          fun col1NormsCpx (yC : T.c128, k : int) : RealVector.vector =
            let
              val cv = T.toVector (T.contiguous yC)
              val norms = RealArray.array (k, 0.0)
              fun loopI i =
                if i >= m then ()
                else
                  let
                    val base = i * k
                    fun loopJ j =
                      if j >= k then ()
                      else
                        let val {re, im} = Vector.sub (cv, base + j)
                        in RealArray.update (norms, j,
                             RealArray.sub (norms, j) + S.hypot (re, im));
                           loopJ (j + 1)
                        end
                  in
                    loopJ 0;
                    loopI (i + 1)
                  end
              val () = loopI 0
            in
              RealArray.vector norms
            end
        in
          if n <= tEff then
            let
              val xId = mkUnitCols (List.tabulate (n, fn i => i))
              val y = matmat (op1, xId)
              val norms =
                if isCpx then col1NormsCpx (toC128 y, n)
                else col1NormsReal (toF64 y, n)
              fun maxN (j, mx) =
                if j >= n then mx
                else maxN (j + 1, Real.max (mx, RealVector.sub (norms, j)))
            in
              maxN (0, 0.0)
            end
          else
            let
              val rngState = ref (Random.fromSeed (Random.hash (if seed = 0w0 then (0wx9E3779B97F4A7C15 : Word64.word) else seed)))
              fun nextSign () =
                let val (s, st') = S.rademacher (!rngState)
                in rngState := st'; s end

              val invN = 1.0 / Real.fromInt n
              fun buildInitX () : 'a T.t =
                let
                  val mat = RealArray.array (n * tEff, invN)
                  fun fillCol j =
                    if j >= tEff then ()
                    else
                      let
                        fun drawCol tries =
                          let
                            fun fillR i =
                              if i >= n then ()
                              else (RealArray.update (mat, i * tEff + j, nextSign () * invN); fillR (i + 1))
                            val () = fillR 0
                            fun isPar k =
                              if k >= j then false
                              else
                                let
                                  fun dot (i, acc) =
                                    if i >= n then acc
                                    else dot (i + 1, acc + RealArray.sub (mat, i * tEff + j)
                                                          * RealArray.sub (mat, i * tEff + k))
                                  val d = Real.abs (dot (0, 0.0))
                                in
                                  d >= Real.fromInt n * invN * invN * (1.0 - 1.0e~12) orelse isPar (k + 1)
                                end
                          in
                            if n > 1 andalso tries < 16 andalso isPar 0 then drawCol (tries + 1) else ()
                          end
                      in
                        drawCol 0;
                        fillCol (j + 1)
                      end
                  val () = fillCol 1
                  val rv = RealArray.vector mat
                in
                  if not isCpx then fromF64 (T.fromRealVector ([n, tEff], rv))
                  else
                    let
                      val cv = Vector.tabulate (n * tEff, fn idx => {re = RealVector.sub (rv, idx), im = 0.0})
                    in
                      fromC128 (T.fromVector D.c128 ([n, tEff], cv))
                    end
                end

              val visited = Array.array (n, false)
              val sOldRe = RealArray.array (m * tEff, 0.0)
              val sOldIm = RealArray.array (m * tEff, 0.0)
              val hasSOld = ref false

              fun buildSignSReal (yF : T.f64) : 'a T.t * bool =
                let
                  val rv = T.toRealVector (T.contiguous yF)
                  val sArr = RealArray.array (m * tEff, 0.0)
                  fun initS i =
                    if i >= m * tEff then ()
                    else (RealArray.update (sArr, i, if RealVector.sub (rv, i) >= 0.0 then 1.0 else ~1.0);
                          initS (i + 1))
                  val () = initS 0
                  fun colParallelToOld j =
                    let
                      fun chk k =
                        if k >= tEff then false
                        else
                          let
                            fun dot (i, acc) =
                              if i >= m then acc
                              else dot (i + 1, acc + RealArray.sub (sArr, i * tEff + j)
                                                    * RealArray.sub (sOldRe, i * tEff + k))
                          in
                            Real.abs (dot (0, 0.0)) >= Real.fromInt m - 0.5 orelse chk (k + 1)
                          end
                    in
                      chk 0
                    end
                  fun colParallelToPrev j =
                    let
                      fun chk k =
                        if k >= j then false
                        else
                          let
                            fun dot (i, acc) =
                              if i >= m then acc
                              else dot (i + 1, acc + RealArray.sub (sArr, i * tEff + j)
                                                    * RealArray.sub (sArr, i * tEff + k))
                          in
                            Real.abs (dot (0, 0.0)) >= Real.fromInt m - 0.5 orelse chk (k + 1)
                          end
                    in
                      chk 0
                    end
                  fun allParallel () =
                    if not (!hasSOld) then false
                    else
                      let
                        fun chk j = j >= tEff orelse (colParallelToOld j andalso chk (j + 1))
                      in
                        chk 0
                      end
                  val stopNow = allParallel ()
                in
                  if not stopNow then
                    let
                      fun resampleCol j =
                        if j >= tEff then ()
                        else if m > 1 andalso ((!hasSOld andalso colParallelToOld j) orelse colParallelToPrev j) then
                          let
                            fun tryResample tries =
                              if tries >= 16 then ()
                              else
                                let
                                  fun fillR i =
                                    if i >= m then ()
                                    else (RealArray.update (sArr, i * tEff + j, nextSign ()); fillR (i + 1))
                                  val () = fillR 0
                                in
                                  if ((!hasSOld andalso colParallelToOld j) orelse colParallelToPrev j) then
                                    tryResample (tries + 1)
                                  else ()
                                end
                          in
                            tryResample 0;
                            resampleCol (j + 1)
                          end
                        else resampleCol (j + 1)
                      val () = if tEff > 1 then resampleCol 0 else ()
                      fun saveS i =
                        if i >= m * tEff then ()
                        else (RealArray.update (sOldRe, i, RealArray.sub (sArr, i)); saveS (i + 1))
                    in
                      saveS 0;
                      hasSOld := true;
                      (fromF64 (T.fromRealVector ([m, tEff], RealArray.vector sArr)), false)
                    end
                  else
                    (fromF64 (T.fromRealVector ([m, tEff], RealArray.vector sArr)), true)
                end

              fun buildSignSCpx (yC : T.c128) : 'a T.t * bool =
                let
                  val cv = T.toVector (T.contiguous yC)
                  val sArr = Array.array (m * tEff, {re = 1.0, im = 0.0})
                  fun initS i =
                    if i >= m * tEff then ()
                    else
                      let
                        val {re, im} = Vector.sub (cv, i)
                        val mag = S.hypot (re, im)
                        val unit = if Real.== (mag, 0.0) then {re = 1.0, im = 0.0} else {re = re / mag, im = im / mag}
                      in
                        Array.update (sArr, i, unit);
                        initS (i + 1)
                      end
                  val () = initS 0
                  fun colParallelToOld j =
                    let
                      fun chk k =
                        if k >= tEff then false
                        else
                          let
                            fun dot (i, dr, di) =
                              if i >= m then S.hypot (dr, di)
                              else
                                let
                                  val {re = ar, im = ai} = Array.sub (sArr, i * tEff + j)
                                  val br = RealArray.sub (sOldRe, i * tEff + k)
                                  val bi = RealArray.sub (sOldIm, i * tEff + k)
                                in
                                  dot (i + 1, dr + (ar * br + ai * bi), di + (ai * br - ar * bi))
                                end
                          in
                            dot (0, 0.0, 0.0) >= Real.fromInt m - 1.0e~6 orelse chk (k + 1)
                          end
                    in
                      chk 0
                    end
                  fun colParallelToPrev j =
                    let
                      fun chk k =
                        if k >= j then false
                        else
                          let
                            fun dot (i, dr, di) =
                              if i >= m then S.hypot (dr, di)
                              else
                                let
                                  val {re = ar, im = ai} = Array.sub (sArr, i * tEff + j)
                                  val {re = br, im = bi} = Array.sub (sArr, i * tEff + k)
                                in
                                  dot (i + 1, dr + (ar * br + ai * bi), di + (ai * br - ar * bi))
                                end
                          in
                            dot (0, 0.0, 0.0) >= Real.fromInt m - 1.0e~6 orelse chk (k + 1)
                          end
                    in
                      chk 0
                    end
                  fun allParallel () =
                    if not (!hasSOld) then false
                    else
                      let
                        fun chk j = j >= tEff orelse (colParallelToOld j andalso chk (j + 1))
                      in
                        chk 0
                      end
                  val stopNow = allParallel ()
                in
                  if not stopNow then
                    let
                      fun resampleCol j =
                        if j >= tEff then ()
                        else if m > 1 andalso ((!hasSOld andalso colParallelToOld j) orelse colParallelToPrev j) then
                          let
                            fun tryResample tries =
                              if tries >= 16 then ()
                              else
                                let
                                  fun fillR i =
                                    if i >= m then ()
                                    else (Array.update (sArr, i * tEff + j, {re = nextSign (), im = 0.0});
                                          fillR (i + 1))
                                  val () = fillR 0
                                in
                                  if ((!hasSOld andalso colParallelToOld j) orelse colParallelToPrev j) then
                                    tryResample (tries + 1)
                                  else ()
                                end
                          in
                            tryResample 0;
                            resampleCol (j + 1)
                          end
                        else resampleCol (j + 1)
                      val () = if tEff > 1 then resampleCol 0 else ()
                      fun saveS i =
                        if i >= m * tEff then ()
                        else
                          let val {re, im} = Array.sub (sArr, i)
                          in RealArray.update (sOldRe, i, re);
                             RealArray.update (sOldIm, i, im);
                             saveS (i + 1)
                          end
                    in
                      saveS 0;
                      hasSOld := true;
                      (fromC128 (T.fromVector D.c128 ([m, tEff], Array.vector sArr)), false)
                    end
                  else
                    (fromC128 (T.fromVector D.c128 ([m, tEff], Array.vector sArr)), true)
                end

              fun rowMaxAbsZ (zTen : 'a T.t) : real vector =
                if not isCpx then
                  let
                    val rv = T.toRealVector (T.contiguous (toF64 zTen))
                  in
                    Vector.tabulate (n, fn i =>
                      let
                        val base = i * tEff
                        fun loopJ (j, mx) =
                          if j >= tEff then mx
                          else loopJ (j + 1, Real.max (mx, Real.abs (RealVector.sub (rv, base + j))))
                      in
                        loopJ (0, 0.0)
                      end)
                  end
                else
                  let
                    val cv = T.toVector (T.contiguous (toC128 zTen))
                  in
                    Vector.tabulate (n, fn i =>
                      let
                        val base = i * tEff
                        fun loopJ (j, mx) =
                          if j >= tEff then mx
                          else
                            let val {re, im} = Vector.sub (cv, base + j)
                            in loopJ (j + 1, Real.max (mx, S.hypot (re, im))) end
                      in
                        loopJ (0, 0.0)
                      end)
                  end

              fun topUnvisited (h : real vector) : int list =
                let
                  val pairs = List.tabulate (n, fn i => (i, Vector.sub (h, i)))
                  val sorted =
                    ListSort.sort
                      (fn ((_, a), (_, b)) =>
                         if a > b then LESS else if a < b then GREATER else EQUAL)
                      pairs
                  fun pick ([], _, acc) = List.rev acc
                    | pick ((idx, _) :: rest, rem, acc) =
                        if rem <= 0 then List.rev acc
                        else if Array.sub (visited, idx) then pick (rest, rem, acc)
                        else (Array.update (visited, idx, true); pick (rest, rem - 1, idx :: acc))
                in
                  pick (sorted, tEff, [])
                end

              fun loop (iter : int, xCur : 'a T.t, estOld : real, indBest : int, bestColIdxs : int list) : real =
                let
                  val y = matmat (op1, xCur)
                  val (norms, sAndStop) =
                    if isCpx then
                      let val yc = toC128 y
                      in (col1NormsCpx (yc, tEff), fn () => buildSignSCpx yc) end
                    else
                      let val yf = toF64 y
                      in (col1NormsReal (yf, tEff), fn () => buildSignSReal yf) end
                  fun bestJ (j, bj, bNorm) =
                    if j >= tEff then (bj, bNorm)
                    else
                      let val nv = RealVector.sub (norms, j)
                      in if nv > bNorm then bestJ (j + 1, j, nv) else bestJ (j + 1, bj, bNorm) end
                  val (jBest, est) = bestJ (0, 0, ~1.0)
                  val indBest' =
                    if null bestColIdxs then indBest
                    else List.nth (bestColIdxs, jBest)
                in
                  if iter > 1 andalso est <= estOld then estOld
                  else if iter >= maxIter then est
                  else
                    let
                      val (sMat, parallelStop) = sAndStop ()
                    in
                      if parallelStop then est
                      else
                        let
                          val z = rmatmat (op1, sMat)
                          val h = rowMaxAbsZ z
                          fun maxH (i, mx) =
                            if i >= n then mx
                            else maxH (i + 1, Real.max (mx, Vector.sub (h, i)))
                          val hMax = maxH (0, 0.0)
                        in
                          if iter >= 2 andalso indBest' >= 0 andalso hMax <= Vector.sub (h, indBest') then
                            est
                          else
                            let
                              val nextCols = topUnvisited h
                            in
                              if null nextCols then est
                              else
                                let
                                  (* Pad to tEff columns if fewer than tEff unvisited remain *)
                                  val padded =
                                    if List.length nextCols = tEff then nextCols
                                    else
                                      let
                                        val first = hd nextCols
                                        val need = tEff - List.length nextCols
                                      in
                                        nextCols @ List.tabulate (need, fn _ => first)
                                      end
                                in
                                  loop (iter + 1, mkUnitCols padded, est, indBest', padded)
                                end
                            end
                        end
                    end
                end
            in
              loop (1, buildInitX (), 0.0, ~1, [])
            end
        end
    end
end
