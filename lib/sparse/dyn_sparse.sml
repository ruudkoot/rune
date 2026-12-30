(* Dynamically-typed existential 2-D sparse matrix wrapper with NEP-50 dtype
   promotion for heterogeneous scientific I/O and pipelines.

   Implements: DYN_SPARSE *)
structure DynSparse :> DYN_SPARSE =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure M = SparseMat
  structure S = SparseStorage

  datatype boxed_payload =
      BPCsr of int vector * int vector * DT.t
    | BPCsc of int vector * int vector * DT.t
    | BPCoo of int vector * int vector * DT.t
    | BPBsr of (int * int) * int vector * int vector * DT.t
    | BPBsc of (int * int) * int vector * int vector * DT.t
    | BPDia of int vector * DT.t

  datatype boxed_dyn = BoxedDyn of {
    dtypeId : D.dtype_id,
    nrows : int,
    ncols : int,
    nnz : int,
    fmt : M.format,
    payload : boxed_payload,
    toCsrFn : unit -> boxed_dyn,
    toCscFn : unit -> boxed_dyn,
    toCooFn : unit -> boxed_dyn,
    toBsrFn : int * int -> boxed_dyn,
    toBscFn : int * int -> boxed_dyn,
    toDiaFn : unit -> boxed_dyn,
    elimZerosFn : unit -> boxed_dyn,
    addFn : boxed_dyn -> boxed_dyn,
    matMulFn : boxed_dyn -> boxed_dyn,
    matVecFn : DT.t -> DT.t
  }

  datatype t =
      F64 of M.f64
    | F32 of M.f32
    | F16 of D.Float16.t M.t
    | BF16 of D.BFloat16.t M.t
    | C128 of M.c128
    | C64 of M.c64
    | I64 of M.i64
    | I32 of Int32.int M.t
    | I16 of Int16.int M.t
    | I8 of Int8.int M.t
    | U64 of Word64.word M.t
    | U32 of Word32.word M.t
    | U16 of Word16.word M.t
    | U8 of Word8.word M.t
    | Bool of M.bool_t
    | IntInf of M.z_t
    | Rational of M.q_t
    | Boxed of boxed_dyn

  fun extractPayload (a : 'a M.t) : boxed_payload =
    let
      val dt = M.dtype a
    in
      case M.format a of
        M.Csr => BPCsr (M.rowPtr a, M.colIdx a, DT.pack (T.fromVector dt ([M.nnz a], M.values a)))
      | M.Csc => BPCsc (M.colPtr a, M.rowIdx a, DT.pack (T.fromVector dt ([M.nnz a], M.values a)))
      | M.Coo => BPCoo (M.cooRows a, M.cooCols a, DT.pack (T.fromVector dt ([M.nnz a], M.values a)))
      | M.Bsr shp => BPBsr (shp, M.blockPtr a, M.blockIdx a, DT.pack (M.blocks a))
      | M.Bsc shp => BPBsc (shp, M.blockPtr a, M.blockIdx a, DT.pack (M.blocks a))
      | M.Dia => BPDia (M.diaOffsets a, DT.pack (M.diaData a))
    end

  fun reconstruct (dt : 'a D.dtype) (nrows : int, ncols : int, payload : boxed_payload) : 'a M.t option =
    case payload of
      BPCsr (rp, ci, dv) =>
        Option.map (fn t => M.fromCsr dt {rows = nrows, cols = ncols, rowPtr = rp, colIdx = ci, values = T.toVector t})
          (DT.unpack dt dv)
    | BPCsc (cp, ri, dv) =>
        Option.map (fn t => M.fromCsc dt {rows = nrows, cols = ncols, colPtr = cp, rowIdx = ri, values = T.toVector t})
          (DT.unpack dt dv)
    | BPCoo (ri, ci, dv) =>
        Option.map (fn t => M.fromCoo dt {rows = nrows, cols = ncols, rowIdx = ri, colIdx = ci, values = T.toVector t})
          (DT.unpack dt dv)
    | BPBsr (shp, bp, bi, dv) =>
        Option.map (fn t => M.fromBsr dt {rows = nrows, cols = ncols, blockShape = shp, blockPtr = bp, blockIdx = bi, blocks = t})
          (DT.unpack dt dv)
    | BPBsc (shp, bp, bi, dv) =>
        Option.map (fn t => M.fromBsc dt {rows = nrows, cols = ncols, blockShape = shp, blockPtr = bp, blockIdx = bi, blocks = t})
          (DT.unpack dt dv)
    | BPDia (offs, dv) =>
        Option.map (fn t => M.fromDia dt {rows = nrows, cols = ncols, offsets = offs, diags = t})
          (DT.unpack dt dv)

  fun mkBoxed (a : 'a M.t) : boxed_dyn =
    let
      val dt = M.dtype a
      fun unwrapSibling (BoxedDyn b) : 'a M.t =
        case reconstruct dt (#nrows b, #ncols b, #payload b) of
          SOME m => m
        | NONE => E.fail (E.InvalidDtype, ("boxed sparse dtype mismatch for " ^ D.name dt))
    in
      BoxedDyn {
        dtypeId = D.id dt,
        nrows = M.rows a,
        ncols = M.cols a,
        nnz = M.nnz a,
        fmt = M.format a,
        payload = extractPayload a,
        toCsrFn = fn () => mkBoxed (M.toCsr a),
        toCscFn = fn () => mkBoxed (M.toCsc a),
        toCooFn = fn () => mkBoxed (M.toCoo a),
        toBsrFn = fn shp => mkBoxed (M.toBsr shp a),
        toBscFn = fn shp => mkBoxed (M.toBsc shp a),
        toDiaFn = fn () => mkBoxed (M.toDia a),
        elimZerosFn = fn () => mkBoxed (M.eliminateZeros a),
        addFn = fn b => mkBoxed (M.add (a, unwrapSibling b)),
        matMulFn = fn b => mkBoxed (M.matMul (a, unwrapSibling b)),
        matVecFn = fn x =>
          let
            val xt = DT.unpackExn dt x handle TensorError.TensorError {message, ...} =>
              E.fail (E.InvalidDtype, message)
          in
            DT.pack (M.matVec (a, xt))
          end
      }
    end

  fun pack (a : 'a M.t) : t =
    case D.id (M.dtype a) of
      D.F64 => F64 (M.cast D.f64 a)
    | D.F32 => F32 (M.cast D.f32 a)
    | D.F16 => F16 (M.cast D.f16 a)
    | D.BF16 => BF16 (M.cast D.bf16 a)
    | D.C128 => C128 (M.cast D.c128 a)
    | D.C64 => C64 (M.cast D.c64 a)
    | D.I64 => I64 (M.cast D.i64 a)
    | D.I32 => I32 (M.cast D.i32 a)
    | D.I16 => I16 (M.cast D.i16 a)
    | D.I8 => I8 (M.cast D.i8 a)
    | D.U64 => U64 (M.cast D.u64 a)
    | D.U32 => U32 (M.cast D.u32 a)
    | D.U16 => U16 (M.cast D.u16 a)
    | D.U8 => U8 (M.cast D.u8 a)
    | D.Bool => Bool (M.cast D.bool a)
    | D.IntInf => IntInf (M.cast D.intInf a)
    | D.Rational => Rational (M.cast D.rational a)
    | D.Boxed _ => Boxed (mkBoxed a)

  fun unpack (dt : 'a D.dtype) (d : t) : 'a M.t option =
    case (D.id dt, d) of
      (D.F64, F64 a) => SOME (M.cast dt a)
    | (D.F32, F32 a) => SOME (M.cast dt a)
    | (D.F16, F16 a) => SOME (M.cast dt a)
    | (D.BF16, BF16 a) => SOME (M.cast dt a)
    | (D.C128, C128 a) => SOME (M.cast dt a)
    | (D.C64, C64 a) => SOME (M.cast dt a)
    | (D.I64, I64 a) => SOME (M.cast dt a)
    | (D.I32, I32 a) => SOME (M.cast dt a)
    | (D.I16, I16 a) => SOME (M.cast dt a)
    | (D.I8, I8 a) => SOME (M.cast dt a)
    | (D.U64, U64 a) => SOME (M.cast dt a)
    | (D.U32, U32 a) => SOME (M.cast dt a)
    | (D.U16, U16 a) => SOME (M.cast dt a)
    | (D.U8, U8 a) => SOME (M.cast dt a)
    | (D.Bool, Bool a) => SOME (M.cast dt a)
    | (D.IntInf, IntInf a) => SOME (M.cast dt a)
    | (D.Rational, Rational a) => SOME (M.cast dt a)
    | (D.Boxed {id = id1, ...}, Boxed (BoxedDyn b)) =>
        (case #dtypeId b of
           D.Boxed {id = id2, ...} =>
             if id1 <> id2 then NONE
             else reconstruct dt (#nrows b, #ncols b, #payload b)
         | _ => NONE)
    | _ => NONE

  fun dtypeId (d : t) : D.dtype_id =
    case d of
      F64 _ => D.F64
    | F32 _ => D.F32
    | F16 _ => D.F16
    | BF16 _ => D.BF16
    | C128 _ => D.C128
    | C64 _ => D.C64
    | I64 _ => D.I64
    | I32 _ => D.I32
    | I16 _ => D.I16
    | I8 _ => D.I8
    | U64 _ => D.U64
    | U32 _ => D.U32
    | U16 _ => D.U16
    | U8 _ => D.U8
    | Bool _ => D.Bool
    | IntInf _ => D.IntInf
    | Rational _ => D.Rational
    | Boxed (BoxedDyn b) => #dtypeId b

  fun unpackExn (dt : 'a D.dtype) (d : t) : 'a M.t =
    case unpack dt d of
      SOME a => a
    | NONE => E.fail (E.InvalidDtype,
        ("DynSparse.unpackExn: expected " ^ D.name dt ^ ", got " ^ D.idName (dtypeId d)))

  fun shape (d : t) : int * int =
    case d of
      F64 a => M.shape a | F32 a => M.shape a | F16 a => M.shape a | BF16 a => M.shape a
    | C128 a => M.shape a | C64 a => M.shape a
    | I64 a => M.shape a | I32 a => M.shape a | I16 a => M.shape a | I8 a => M.shape a
    | U64 a => M.shape a | U32 a => M.shape a | U16 a => M.shape a | U8 a => M.shape a
    | Bool a => M.shape a | IntInf a => M.shape a | Rational a => M.shape a
    | Boxed (BoxedDyn b) => (#nrows b, #ncols b)

  fun rows d = #1 (shape d)
  fun cols d = #2 (shape d)

  fun nnz (d : t) : int =
    case d of
      F64 a => M.nnz a | F32 a => M.nnz a | F16 a => M.nnz a | BF16 a => M.nnz a
    | C128 a => M.nnz a | C64 a => M.nnz a
    | I64 a => M.nnz a | I32 a => M.nnz a | I16 a => M.nnz a | I8 a => M.nnz a
    | U64 a => M.nnz a | U32 a => M.nnz a | U16 a => M.nnz a | U8 a => M.nnz a
    | Bool a => M.nnz a | IntInf a => M.nnz a | Rational a => M.nnz a
    | Boxed (BoxedDyn b) => #nnz b

  fun format (d : t) : M.format =
    case d of
      F64 a => M.format a | F32 a => M.format a | F16 a => M.format a | BF16 a => M.format a
    | C128 a => M.format a | C64 a => M.format a
    | I64 a => M.format a | I32 a => M.format a | I16 a => M.format a | I8 a => M.format a
    | U64 a => M.format a | U32 a => M.format a | U16 a => M.format a | U8 a => M.format a
    | Bool a => M.format a | IntInf a => M.format a | Rational a => M.format a
    | Boxed (BoxedDyn b) => #fmt b

  fun castTo (dstDt : 'b D.dtype) (d : t) : 'b M.t =
    case d of
      F64 a => M.cast dstDt a
    | F32 a => M.cast dstDt a
    | F16 a => M.cast dstDt a
    | BF16 a => M.cast dstDt a
    | C128 a => M.cast dstDt a
    | C64 a => M.cast dstDt a
    | I64 a => M.cast dstDt a
    | I32 a => M.cast dstDt a
    | I16 a => M.cast dstDt a
    | I8 a => M.cast dstDt a
    | U64 a => M.cast dstDt a
    | U32 a => M.cast dstDt a
    | U16 a => M.cast dstDt a
    | U8 a => M.cast dstDt a
    | Bool a => M.cast dstDt a
    | IntInf a => M.cast dstDt a
    | Rational a => M.cast dstDt a
    | Boxed (BoxedDyn b) =>
        E.fail (E.InvalidDtype, ("cannot cast from boxed dtype " ^ D.idName (#dtypeId b)))

  fun cast (dstId : D.dtype_id) (d : t) : t =
    if S.sameId (dtypeId d, dstId) then d
    else
      case dstId of
        D.F64 => F64 (castTo D.f64 d)
      | D.F32 => F32 (castTo D.f32 d)
      | D.F16 => F16 (castTo D.f16 d)
      | D.BF16 => BF16 (castTo D.bf16 d)
      | D.C128 => C128 (castTo D.c128 d)
      | D.C64 => C64 (castTo D.c64 d)
      | D.I64 => I64 (castTo D.i64 d)
      | D.I32 => I32 (castTo D.i32 d)
      | D.I16 => I16 (castTo D.i16 d)
      | D.I8 => I8 (castTo D.i8 d)
      | D.U64 => U64 (castTo D.u64 d)
      | D.U32 => U32 (castTo D.u32 d)
      | D.U16 => U16 (castTo D.u16 d)
      | D.U8 => U8 (castTo D.u8 d)
      | D.Bool => Bool (castTo D.bool d)
      | D.IntInf => IntInf (castTo D.intInf d)
      | D.Rational => Rational (castTo D.rational d)
      | D.Boxed {name, ...} =>
          E.fail (E.InvalidDtype, ("cannot cast dynamically to boxed dtype " ^ name))

  fun promotePair (a : t, b : t) : t * t =
    let
      val idA = dtypeId a
      val idB = dtypeId b
    in
      if S.sameId (idA, idB) then (a, b)
      else
        case D.promoteId (idA, idB) of
          SOME cid => (cast cid a, cast cid b)
        | NONE => E.fail (E.InvalidDtype,
            ("no common dtype for " ^ D.idName idA ^ " and " ^ D.idName idB))
    end

  fun toCsr (d : t) : t =
    case d of
      F64 a => F64 (M.toCsr a) | F32 a => F32 (M.toCsr a) | F16 a => F16 (M.toCsr a) | BF16 a => BF16 (M.toCsr a)
    | C128 a => C128 (M.toCsr a) | C64 a => C64 (M.toCsr a)
    | I64 a => I64 (M.toCsr a) | I32 a => I32 (M.toCsr a) | I16 a => I16 (M.toCsr a) | I8 a => I8 (M.toCsr a)
    | U64 a => U64 (M.toCsr a) | U32 a => U32 (M.toCsr a) | U16 a => U16 (M.toCsr a) | U8 a => U8 (M.toCsr a)
    | Bool a => Bool (M.toCsr a) | IntInf a => IntInf (M.toCsr a) | Rational a => Rational (M.toCsr a)
    | Boxed (BoxedDyn b) => Boxed (#toCsrFn b ())

  fun toCsc (d : t) : t =
    case d of
      F64 a => F64 (M.toCsc a) | F32 a => F32 (M.toCsc a) | F16 a => F16 (M.toCsc a) | BF16 a => BF16 (M.toCsc a)
    | C128 a => C128 (M.toCsc a) | C64 a => C64 (M.toCsc a)
    | I64 a => I64 (M.toCsc a) | I32 a => I32 (M.toCsc a) | I16 a => I16 (M.toCsc a) | I8 a => I8 (M.toCsc a)
    | U64 a => U64 (M.toCsc a) | U32 a => U32 (M.toCsc a) | U16 a => U16 (M.toCsc a) | U8 a => U8 (M.toCsc a)
    | Bool a => Bool (M.toCsc a) | IntInf a => IntInf (M.toCsc a) | Rational a => Rational (M.toCsc a)
    | Boxed (BoxedDyn b) => Boxed (#toCscFn b ())

  fun toCoo (d : t) : t =
    case d of
      F64 a => F64 (M.toCoo a) | F32 a => F32 (M.toCoo a) | F16 a => F16 (M.toCoo a) | BF16 a => BF16 (M.toCoo a)
    | C128 a => C128 (M.toCoo a) | C64 a => C64 (M.toCoo a)
    | I64 a => I64 (M.toCoo a) | I32 a => I32 (M.toCoo a) | I16 a => I16 (M.toCoo a) | I8 a => I8 (M.toCoo a)
    | U64 a => U64 (M.toCoo a) | U32 a => U32 (M.toCoo a) | U16 a => U16 (M.toCoo a) | U8 a => U8 (M.toCoo a)
    | Bool a => Bool (M.toCoo a) | IntInf a => IntInf (M.toCoo a) | Rational a => Rational (M.toCoo a)
    | Boxed (BoxedDyn b) => Boxed (#toCooFn b ())

  fun toBsr (shp : int * int) (d : t) : t =
    case d of
      F64 a => F64 (M.toBsr shp a) | F32 a => F32 (M.toBsr shp a) | F16 a => F16 (M.toBsr shp a) | BF16 a => BF16 (M.toBsr shp a)
    | C128 a => C128 (M.toBsr shp a) | C64 a => C64 (M.toBsr shp a)
    | I64 a => I64 (M.toBsr shp a) | I32 a => I32 (M.toBsr shp a) | I16 a => I16 (M.toBsr shp a) | I8 a => I8 (M.toBsr shp a)
    | U64 a => U64 (M.toBsr shp a) | U32 a => U32 (M.toBsr shp a) | U16 a => U16 (M.toBsr shp a) | U8 a => U8 (M.toBsr shp a)
    | Bool a => Bool (M.toBsr shp a) | IntInf a => IntInf (M.toBsr shp a) | Rational a => Rational (M.toBsr shp a)
    | Boxed (BoxedDyn b) => Boxed (#toBsrFn b shp)

  fun toBsc (shp : int * int) (d : t) : t =
    case d of
      F64 a => F64 (M.toBsc shp a) | F32 a => F32 (M.toBsc shp a) | F16 a => F16 (M.toBsc shp a) | BF16 a => BF16 (M.toBsc shp a)
    | C128 a => C128 (M.toBsc shp a) | C64 a => C64 (M.toBsc shp a)
    | I64 a => I64 (M.toBsc shp a) | I32 a => I32 (M.toBsc shp a) | I16 a => I16 (M.toBsc shp a) | I8 a => I8 (M.toBsc shp a)
    | U64 a => U64 (M.toBsc shp a) | U32 a => U32 (M.toBsc shp a) | U16 a => U16 (M.toBsc shp a) | U8 a => U8 (M.toBsc shp a)
    | Bool a => Bool (M.toBsc shp a) | IntInf a => IntInf (M.toBsc shp a) | Rational a => Rational (M.toBsc shp a)
    | Boxed (BoxedDyn b) => Boxed (#toBscFn b shp)

  fun toDia (d : t) : t =
    case d of
      F64 a => F64 (M.toDia a) | F32 a => F32 (M.toDia a) | F16 a => F16 (M.toDia a) | BF16 a => BF16 (M.toDia a)
    | C128 a => C128 (M.toDia a) | C64 a => C64 (M.toDia a)
    | I64 a => I64 (M.toDia a) | I32 a => I32 (M.toDia a) | I16 a => I16 (M.toDia a) | I8 a => I8 (M.toDia a)
    | U64 a => U64 (M.toDia a) | U32 a => U32 (M.toDia a) | U16 a => U16 (M.toDia a) | U8 a => U8 (M.toDia a)
    | Bool a => Bool (M.toDia a) | IntInf a => IntInf (M.toDia a) | Rational a => Rational (M.toDia a)
    | Boxed (BoxedDyn b) => Boxed (#toDiaFn b ())

  fun eliminateZeros (d : t) : t =
    case d of
      F64 a => F64 (M.eliminateZeros a) | F32 a => F32 (M.eliminateZeros a)
    | F16 a => F16 (M.eliminateZeros a) | BF16 a => BF16 (M.eliminateZeros a)
    | C128 a => C128 (M.eliminateZeros a) | C64 a => C64 (M.eliminateZeros a)
    | I64 a => I64 (M.eliminateZeros a) | I32 a => I32 (M.eliminateZeros a)
    | I16 a => I16 (M.eliminateZeros a) | I8 a => I8 (M.eliminateZeros a)
    | U64 a => U64 (M.eliminateZeros a) | U32 a => U32 (M.eliminateZeros a)
    | U16 a => U16 (M.eliminateZeros a) | U8 a => U8 (M.eliminateZeros a)
    | Bool a => Bool (M.eliminateZeros a) | IntInf a => IntInf (M.eliminateZeros a)
    | Rational a => Rational (M.eliminateZeros a)
    | Boxed (BoxedDyn b) => Boxed (#elimZerosFn b ())

  fun add (a : t, b : t) : t =
    case promotePair (a, b) of
      (F64 x, F64 y) => F64 (M.add (x, y))
    | (F32 x, F32 y) => F32 (M.add (x, y))
    | (F16 x, F16 y) => F16 (M.add (x, y))
    | (BF16 x, BF16 y) => BF16 (M.add (x, y))
    | (C128 x, C128 y) => C128 (M.add (x, y))
    | (C64 x, C64 y) => C64 (M.add (x, y))
    | (I64 x, I64 y) => I64 (M.add (x, y))
    | (I32 x, I32 y) => I32 (M.add (x, y))
    | (I16 x, I16 y) => I16 (M.add (x, y))
    | (I8 x, I8 y) => I8 (M.add (x, y))
    | (U64 x, U64 y) => U64 (M.add (x, y))
    | (U32 x, U32 y) => U32 (M.add (x, y))
    | (U16 x, U16 y) => U16 (M.add (x, y))
    | (U8 x, U8 y) => U8 (M.add (x, y))
    | (Bool x, Bool y) => Bool (M.add (x, y))
    | (IntInf x, IntInf y) => IntInf (M.add (x, y))
    | (Rational x, Rational y) => Rational (M.add (x, y))
    | (Boxed (BoxedDyn x), Boxed y) => Boxed (#addFn x y)
    | _ => E.fail (E.InvalidDtype, "incompatible dtypes in DynSparse.add")

  fun matMul (a : t, b : t) : t =
    case promotePair (a, b) of
      (F64 x, F64 y) => F64 (M.matMul (x, y))
    | (F32 x, F32 y) => F32 (M.matMul (x, y))
    | (F16 x, F16 y) => F16 (M.matMul (x, y))
    | (BF16 x, BF16 y) => BF16 (M.matMul (x, y))
    | (C128 x, C128 y) => C128 (M.matMul (x, y))
    | (C64 x, C64 y) => C64 (M.matMul (x, y))
    | (I64 x, I64 y) => I64 (M.matMul (x, y))
    | (I32 x, I32 y) => I32 (M.matMul (x, y))
    | (I16 x, I16 y) => I16 (M.matMul (x, y))
    | (I8 x, I8 y) => I8 (M.matMul (x, y))
    | (U64 x, U64 y) => U64 (M.matMul (x, y))
    | (U32 x, U32 y) => U32 (M.matMul (x, y))
    | (U16 x, U16 y) => U16 (M.matMul (x, y))
    | (U8 x, U8 y) => U8 (M.matMul (x, y))
    | (Bool x, Bool y) => Bool (M.matMul (x, y))
    | (IntInf x, IntInf y) => IntInf (M.matMul (x, y))
    | (Rational x, Rational y) => Rational (M.matMul (x, y))
    | (Boxed (BoxedDyn x), Boxed y) => Boxed (#matMulFn x y)
    | _ => E.fail (E.InvalidDtype, "incompatible dtypes in DynSparse.matMul")

  fun matVec (a : t, x : DT.t) : DT.t =
    let
      val idA = dtypeId a
      val idX = DT.dtypeId x
      val (a', x') =
        if S.sameId (idA, idX) then (a, x)
        else
          let
            val cid =
              case D.promoteId (idA, idX) of
                SOME c => c
              | NONE => E.fail (E.InvalidDtype,
                  ("no common dtype for " ^ D.idName idA ^ " and " ^ D.idName idX))
            val ax = cast cid a
            val xx = DT.cast cid x handle TensorError.TensorError {message, ...} =>
              E.fail (E.InvalidDtype, message)
          in
            (ax, xx)
          end
    in
      case (a', x') of
        (F64 m, DT.F64 v) => DT.pack (M.matVec (m, v))
      | (F32 m, DT.F32 v) => DT.pack (M.matVec (m, v))
      | (F16 m, DT.F16 v) => DT.pack (M.matVec (m, v))
      | (BF16 m, DT.BF16 v) => DT.pack (M.matVec (m, v))
      | (C128 m, DT.C128 v) => DT.pack (M.matVec (m, v))
      | (C64 m, DT.C64 v) => DT.pack (M.matVec (m, v))
      | (I64 m, DT.I64 v) => DT.pack (M.matVec (m, v))
      | (I32 m, DT.I32 v) => DT.pack (M.matVec (m, v))
      | (I16 m, DT.I16 v) => DT.pack (M.matVec (m, v))
      | (I8 m, DT.I8 v) => DT.pack (M.matVec (m, v))
      | (U64 m, DT.U64 v) => DT.pack (M.matVec (m, v))
      | (U32 m, DT.U32 v) => DT.pack (M.matVec (m, v))
      | (U16 m, DT.U16 v) => DT.pack (M.matVec (m, v))
      | (U8 m, DT.U8 v) => DT.pack (M.matVec (m, v))
      | (Bool m, DT.Bool v) => DT.pack (M.matVec (m, v))
      | (IntInf m, DT.IntInf v) => DT.pack (M.matVec (m, v))
      | (Rational m, DT.Rational v) => DT.pack (M.matVec (m, v))
      | (Boxed (BoxedDyn b), _) => #matVecFn b x'
      | _ => E.fail (E.InvalidDtype, "incompatible dtypes in DynSparse.matVec")
    end
end
