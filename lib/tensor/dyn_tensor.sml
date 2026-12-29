(* Dynamically-typed existential tensor wrapper with NEP-50 dtype promotion,
   for `.npy`/`.npz`/`.safetensors` codecs and heterogeneous pipelines.

   Implements: DYN_TENSOR *)
structure DynTensor :> DYN_TENSOR =
struct
  structure D = TensorDtypeInternal
  structure I = TensorInternal

  datatype boxed_dyn = BoxedDyn of {
    dtypeId : TensorDtype.dtype_id,
    shape : int list,
    strides : int list,
    offset : int,
    size : int,
    cap : int,
    store : D.vec_store,
    reshapeFn : int list -> boxed_dyn,
    transposeFn : unit -> boxed_dyn,
    sliceFn : Tensor.slice_item list -> boxed_dyn,
    contiguousFn : unit -> boxed_dyn,
    addFn : boxed_dyn -> boxed_dyn,
    subFn : boxed_dyn -> boxed_dyn,
    mulFn : boxed_dyn -> boxed_dyn,
    divFn : boxed_dyn -> boxed_dyn,
    matmulFn : boxed_dyn -> boxed_dyn
  }

  datatype t =
      F64 of Tensor.f64
    | F32 of Tensor.f32
    | F16 of Tensor.f16
    | BF16 of Tensor.bf16
    | C128 of Tensor.c128
    | C64 of Tensor.c64
    | I64 of Tensor.i64
    | I32 of Tensor.i32
    | I16 of Int16.int Tensor.t
    | I8 of Int8.int Tensor.t
    | U64 of Word64.word Tensor.t
    | U32 of Word32.word Tensor.t
    | U16 of Word16.word Tensor.t
    | U8 of Tensor.u8
    | Bool of Tensor.mask
    | IntInf of Tensor.z_t
    | Rational of Tensor.q_t
    | Boxed of boxed_dyn

  (* ---- Generic Matmul over Ring Tensor ---- *)

  fun matmulTyped (a0 : 'a Tensor.t, b0 : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a0
      val rops =
        case D.ringOps dt of
          SOME r => r
        | NONE =>
            TensorError.fail (TensorError.UnsupportedDtype,
              "matmul: dtype " ^ D.name dt ^ " does not support ring arithmetic")
      val ra = I.rank a0
      val rb = I.rank b0
      val () =
        if ra = 0 orelse rb = 0 then
          TensorError.fail (TensorError.ShapeMismatch, "matmul does not accept 0-D scalar tensors")
        else ()
      val prepA = ra = 1
      val appB = rb = 1
      val a1 = if prepA then I.unsqueeze (a0, 0) else a0
      val b1 = if appB then I.unsqueeze (b0, 1) else b0
      val sa = I.shape a1
      val sb = I.shape b1
      val r1 = List.length sa
      val r2 = List.length sb
      val m = List.nth (sa, r1 - 2)
      val ka = List.nth (sa, r1 - 1)
      val kb = List.nth (sb, r2 - 2)
      val n = List.nth (sb, r2 - 1)
      val () =
        if ka <> kb then
          TensorError.fail (TensorError.ShapeMismatch,
            "matmul inner dimension mismatch: " ^ Int.toString ka ^ " vs " ^ Int.toString kb)
        else ()
      val batchA = List.take (sa, r1 - 2)
      val batchB = List.take (sb, r2 - 2)
      val batchOut = I.broadcastShapes (batchA, batchB)
      val outShp = batchOut @ [m, n]
      val outSize = I.validateShapeForDtype (dt, outShp)
      val batchSize = I.validateShape batchOut
      val res =
        if outSize = 0 then I.zeros dt outShp
        else if ka = 0 then I.zeros dt outShp
        else
          let
            val ba = I.broadcastTo (a1, batchOut @ [m, ka])
            val bb = I.broadcastTo (b1, batchOut @ [ka, n])
            val ba3 = I.reshape (ba, [batchSize, m, ka])
            val bb3 = I.reshape (bb, [batchSize, ka, n])
            val stA = I.store ba3
            val stB = I.store bb3
            val (sAb, sAm, sAk) =
              case I.strides ba3 of [x0, x1, x2] => (x0, x1, x2) | _ => (0, 0, 0)
            val (sBb, sBk, sBn) =
              case I.strides bb3 of [x0, x1, x2] => (x0, x1, x2) | _ => (0, 0, 0)
            val offA = I.offset ba3
            val offB = I.offset bb3
            val id = D.id dt
          in
            if id = D.F64 then
              let
                val outArr = RealArray.array (outSize, 0.0)
                val va = case stA of D.SReal64 v => v | _ => RealVector.fromList []
                val vb = case stB of D.SReal64 v => v | _ => RealVector.fromList []
                val useHook =
                  sAk = 1 andalso sBn = 1 andalso sAm >= ka andalso sBk >= n
                fun doBatch bIdx =
                  if bIdx >= batchSize then ()
                  else
                    let
                      val aBase = offA + bIdx * sAb
                      val bBase = offB + bIdx * sBb
                      val cBase = bIdx * m * n
                    in
                      if useHook then
                        I.dgemm {
                          transA = I.gemmNoTrans, transB = I.gemmNoTrans,
                          m = m, n = n, k = ka,
                          alpha = 1.0, a = va, aOff = aBase, lda = sAm,
                          b = vb, bOff = bBase, ldb = sBk,
                          beta = 0.0, c = outArr, cOff = cBase, ldc = n
                        }
                      else
                        I.pureDgemm (I.gemmNoTrans, I.gemmNoTrans, m, n, ka,
                          1.0, va, aBase, sAm, sAk,
                          vb, bBase, sBk, sBn,
                          0.0, outArr, cBase, n, 1);
                      doBatch (bIdx + 1)
                    end
                val () = doBatch 0
              in
                I.makeRaw {
                  dtype = dt, shape = outShp, strides = I.cStrides outShp,
                  offset = 0, size = outSize, cap = outSize,
                  store = D.SReal64 (RealArray.vector outArr)
                }
              end
            else if id = D.F16 orelse id = D.BF16 then
              (case (D.toRealOpt dt, D.fromRealOpt dt) of
                 (SOME toR, SOME fromR) =>
                   let
                     val outArr = D.allocArr dt (outSize, #zero rops)
                     fun doBatch bIdx =
                       if bIdx >= batchSize then ()
                       else
                         let
                           val aBase = offA + bIdx * sAb
                           val bBase = offB + bIdx * sBb
                           val cBase = bIdx * m * n
                           fun doRow i =
                             if i >= m then ()
                             else
                               let
                                 val aRow = aBase + i * sAm
                                 val cRow = cBase + i * n
                                 fun doCol j =
                                   if j >= n then ()
                                   else
                                     let
                                       val bCol = bBase + j * sBn
                                       fun dot (k, acc) =
                                         if k >= ka then acc
                                         else
                                           let
                                             val av = toR (D.subVec dt (stA, aRow + k * sAk))
                                             val bv = toR (D.subVec dt (stB, bCol + k * sBk))
                                           in
                                             dot (k + 1, acc + av * bv)
                                           end
                                     in
                                       D.updateArr dt (outArr, cRow + j, fromR (dot (0, 0.0)));
                                       doCol (j + 1)
                                     end
                               in
                                 doCol 0;
                                 doRow (i + 1)
                               end
                         in
                           doRow 0;
                           doBatch (bIdx + 1)
                         end
                     val () = doBatch 0
                   in
                     I.makeRaw {
                       dtype = dt, shape = outShp, strides = I.cStrides outShp,
                       offset = 0, size = outSize, cap = outSize,
                       store = D.freezeArr dt outArr
                     }
                   end
               | _ => TensorError.fail (TensorError.UnsupportedDtype, "matmul: unsupported half dtype"))
            else
              let
                val z0 = #zero rops
                val addOp = #add rops
                val mulOp = #mul rops
                val outArr = D.allocArr dt (outSize, z0)
                fun doBatch bIdx =
                  if bIdx >= batchSize then ()
                  else
                    let
                      val aBase = offA + bIdx * sAb
                      val bBase = offB + bIdx * sBb
                      val cBase = bIdx * m * n
                      fun doRow i =
                        if i >= m then ()
                        else
                          let
                            val aRow = aBase + i * sAm
                            val cRow = cBase + i * n
                            fun doCol j =
                              if j >= n then ()
                              else
                                let
                                  val bCol = bBase + j * sBn
                                  fun dot (k, acc) =
                                    if k >= ka then acc
                                    else
                                      let
                                        val av = D.subVec dt (stA, aRow + k * sAk)
                                        val bv = D.subVec dt (stB, bCol + k * sBk)
                                      in
                                        dot (k + 1, addOp (acc, mulOp (av, bv)))
                                      end
                                in
                                  D.updateArr dt (outArr, cRow + j, dot (0, z0));
                                  doCol (j + 1)
                                end
                          in
                            doCol 0;
                            doRow (i + 1)
                          end
                    in
                      doRow 0;
                      doBatch (bIdx + 1)
                    end
                val () = doBatch 0
              in
                I.makeRaw {
                  dtype = dt, shape = outShp, strides = I.cStrides outShp,
                  offset = 0, size = outSize, cap = outSize,
                  store = D.freezeArr dt outArr
                }
              end
          end
      val res1 = if prepA then I.squeeze (res, SOME [List.length outShp - 2]) else res
      val res2 = if appB then I.squeeze (res1, SOME [I.rank res1 - 1]) else res1
    in
      res2
    end

  fun rewrap (dt : 'a TensorDtype.dtype) (x : 'b I.t) : 'a Tensor.t =
    I.makeRaw {
      dtype = dt,
      shape = I.shape x,
      strides = I.strides x,
      offset = I.offset x,
      size = I.size x,
      cap = I.cap x,
      store = I.store x
    }

  fun mkBoxed (x : 'a I.t) : boxed_dyn =
    let
      val dt = I.dtype x
      fun unwrapSibling (BoxedDyn b) : 'a I.t =
        case #store b of
          D.SBoxed ex =>
            if Option.isSome (D.unpackBoxed dt ex) then
              I.makeRaw {
                dtype = dt,
                shape = #shape b,
                strides = #strides b,
                offset = #offset b,
                size = #size b,
                cap = #cap b,
                store = #store b
              }
            else
              TensorError.fail (TensorError.DtypeMismatch,
                "boxed tensor dtype mismatch for " ^ D.name dt)
        | _ => TensorError.fail (TensorError.DtypeMismatch, "expected boxed store")
    in
      BoxedDyn {
        dtypeId = D.id dt,
        shape = I.shape x,
        strides = I.strides x,
        offset = I.offset x,
        size = I.size x,
        cap = I.cap x,
        store = I.store x,
        reshapeFn = fn shp => mkBoxed (I.reshape (x, shp)),
        transposeFn = fn () => mkBoxed (I.transpose x),
        sliceFn = fn items => mkBoxed (I.slice (x, items)),
        contiguousFn = fn () => mkBoxed (I.contiguous x),
        addFn = fn b => mkBoxed (I.add (x, unwrapSibling b)),
        subFn = fn b => mkBoxed (I.sub (x, unwrapSibling b)),
        mulFn = fn b => mkBoxed (I.mul (x, unwrapSibling b)),
        divFn = fn b => mkBoxed (I.div (x, unwrapSibling b)),
        matmulFn = fn b => mkBoxed (matmulTyped (x, unwrapSibling b))
      }
    end

  fun pack (x : 'a Tensor.t) : t =
    case I.dtypeId x of
      D.F64 => F64 (rewrap D.f64 x)
    | D.F32 => F32 (rewrap D.f32 x)
    | D.F16 => F16 (rewrap D.f16 x)
    | D.BF16 => BF16 (rewrap D.bf16 x)
    | D.C128 => C128 (rewrap D.c128 x)
    | D.C64 => C64 (rewrap D.c64 x)
    | D.I64 => I64 (rewrap D.i64 x)
    | D.I32 => I32 (rewrap D.i32 x)
    | D.I16 => I16 (rewrap D.i16 x)
    | D.I8 => I8 (rewrap D.i8 x)
    | D.U64 => U64 (rewrap D.u64 x)
    | D.U32 => U32 (rewrap D.u32 x)
    | D.U16 => U16 (rewrap D.u16 x)
    | D.U8 => U8 (rewrap D.u8 x)
    | D.Bool => Bool (rewrap D.bool x)
    | D.IntInf => IntInf (rewrap D.intInf x)
    | D.Rational => Rational (rewrap D.rational x)
    | D.Boxed _ => Boxed (mkBoxed x)

  fun dtypeId (d : t) : TensorDtype.dtype_id =
    case d of
      F64 _ => TensorDtype.F64
    | F32 _ => TensorDtype.F32
    | F16 _ => TensorDtype.F16
    | BF16 _ => TensorDtype.BF16
    | C128 _ => TensorDtype.C128
    | C64 _ => TensorDtype.C64
    | I64 _ => TensorDtype.I64
    | I32 _ => TensorDtype.I32
    | I16 _ => TensorDtype.I16
    | I8 _ => TensorDtype.I8
    | U64 _ => TensorDtype.U64
    | U32 _ => TensorDtype.U32
    | U16 _ => TensorDtype.U16
    | U8 _ => TensorDtype.U8
    | Bool _ => TensorDtype.Bool
    | IntInf _ => TensorDtype.IntInf
    | Rational _ => TensorDtype.Rational
    | Boxed (BoxedDyn b) => #dtypeId b

  fun unpack (dt : 'a TensorDtype.dtype) (d : t) : 'a Tensor.t option =
    case (D.id dt, d) of
      (D.F64, F64 x) => SOME (rewrap dt x)
    | (D.F32, F32 x) => SOME (rewrap dt x)
    | (D.F16, F16 x) => SOME (rewrap dt x)
    | (D.BF16, BF16 x) => SOME (rewrap dt x)
    | (D.C128, C128 x) => SOME (rewrap dt x)
    | (D.C64, C64 x) => SOME (rewrap dt x)
    | (D.I64, I64 x) => SOME (rewrap dt x)
    | (D.I32, I32 x) => SOME (rewrap dt x)
    | (D.I16, I16 x) => SOME (rewrap dt x)
    | (D.I8, I8 x) => SOME (rewrap dt x)
    | (D.U64, U64 x) => SOME (rewrap dt x)
    | (D.U32, U32 x) => SOME (rewrap dt x)
    | (D.U16, U16 x) => SOME (rewrap dt x)
    | (D.U8, U8 x) => SOME (rewrap dt x)
    | (D.Bool, Bool x) => SOME (rewrap dt x)
    | (D.IntInf, IntInf x) => SOME (rewrap dt x)
    | (D.Rational, Rational x) => SOME (rewrap dt x)
    | (D.Boxed {id = id1, ...}, Boxed (BoxedDyn b)) =>
        (case #dtypeId b of
           TensorDtype.Boxed {id = id2, ...} =>
             if id1 <> id2 then NONE
             else
               (case #store b of
                  D.SBoxed ex =>
                    if Option.isSome (D.unpackBoxed dt ex) then
                      SOME (I.makeRaw {
                        dtype = dt,
                        shape = #shape b,
                        strides = #strides b,
                        offset = #offset b,
                        size = #size b,
                        cap = #cap b,
                        store = #store b
                      })
                    else NONE
                | _ => NONE)
         | _ => NONE)
    | _ => NONE

  fun unpackExn (dt : 'a TensorDtype.dtype) (d : t) : 'a Tensor.t =
    case unpack dt d of
      SOME x => x
    | NONE =>
        TensorError.fail (TensorError.DtypeMismatch,
          "expected dtype " ^ TensorDtype.name dt ^ ", got " ^ TensorDtype.idName (dtypeId d))

  fun shape (d : t) : int list =
    case d of
      F64 x => Tensor.shape x | F32 x => Tensor.shape x | F16 x => Tensor.shape x
    | BF16 x => Tensor.shape x | C128 x => Tensor.shape x | C64 x => Tensor.shape x
    | I64 x => Tensor.shape x | I32 x => Tensor.shape x | I16 x => Tensor.shape x
    | I8 x => Tensor.shape x | U64 x => Tensor.shape x | U32 x => Tensor.shape x
    | U16 x => Tensor.shape x | U8 x => Tensor.shape x | Bool x => Tensor.shape x
    | IntInf x => Tensor.shape x | Rational x => Tensor.shape x | Boxed (BoxedDyn b) => #shape b

  fun rank (d : t) : int = List.length (shape d)

  fun size (d : t) : int =
    case d of
      F64 x => Tensor.size x | F32 x => Tensor.size x | F16 x => Tensor.size x
    | BF16 x => Tensor.size x | C128 x => Tensor.size x | C64 x => Tensor.size x
    | I64 x => Tensor.size x | I32 x => Tensor.size x | I16 x => Tensor.size x
    | I8 x => Tensor.size x | U64 x => Tensor.size x | U32 x => Tensor.size x
    | U16 x => Tensor.size x | U8 x => Tensor.size x | Bool x => Tensor.size x
    | IntInf x => Tensor.size x | Rational x => Tensor.size x | Boxed (BoxedDyn b) => #size b

  fun castToTyped (dst : 'b TensorDtype.dtype) (d : t) : 'b Tensor.t =
    case d of
      F64 x => Tensor.cast dst x | F32 x => Tensor.cast dst x | F16 x => Tensor.cast dst x
    | BF16 x => Tensor.cast dst x | C128 x => Tensor.cast dst x | C64 x => Tensor.cast dst x
    | I64 x => Tensor.cast dst x | I32 x => Tensor.cast dst x | I16 x => Tensor.cast dst x
    | I8 x => Tensor.cast dst x | U64 x => Tensor.cast dst x | U32 x => Tensor.cast dst x
    | U16 x => Tensor.cast dst x | U8 x => Tensor.cast dst x | Bool x => Tensor.cast dst x
    | IntInf x => Tensor.cast dst x | Rational x => Tensor.cast dst x
    | Boxed (BoxedDyn b) =>
        TensorError.fail (TensorError.UnsupportedDtype,
          "cannot cast custom boxed dtype " ^ TensorDtype.idName (#dtypeId b))

  fun cast (dstId : TensorDtype.dtype_id) (d : t) : t =
    if dtypeId d = dstId then d
    else
      case dstId of
        TensorDtype.F64 => F64 (castToTyped TensorDtype.f64 d)
      | TensorDtype.F32 => F32 (castToTyped TensorDtype.f32 d)
      | TensorDtype.F16 => F16 (castToTyped TensorDtype.f16 d)
      | TensorDtype.BF16 => BF16 (castToTyped TensorDtype.bf16 d)
      | TensorDtype.C128 => C128 (castToTyped TensorDtype.c128 d)
      | TensorDtype.C64 => C64 (castToTyped TensorDtype.c64 d)
      | TensorDtype.I64 => I64 (castToTyped TensorDtype.i64 d)
      | TensorDtype.I32 => I32 (castToTyped TensorDtype.i32 d)
      | TensorDtype.I16 => I16 (castToTyped TensorDtype.i16 d)
      | TensorDtype.I8 => I8 (castToTyped TensorDtype.i8 d)
      | TensorDtype.U64 => U64 (castToTyped TensorDtype.u64 d)
      | TensorDtype.U32 => U32 (castToTyped TensorDtype.u32 d)
      | TensorDtype.U16 => U16 (castToTyped TensorDtype.u16 d)
    | TensorDtype.U8 => U8 (castToTyped TensorDtype.u8 d)
      | TensorDtype.Bool => Bool (castToTyped TensorDtype.bool d)
      | TensorDtype.IntInf => IntInf (castToTyped TensorDtype.intInf d)
      | TensorDtype.Rational => Rational (castToTyped TensorDtype.rational d)
      | TensorDtype.Boxed {id = dstBoxId, name, ...} =>
          (case d of
             Boxed (BoxedDyn b) =>
               (case #dtypeId b of
                  TensorDtype.Boxed {id = srcBoxId, ...} =>
                    if srcBoxId = dstBoxId then d
                    else TensorError.fail (TensorError.DtypeMismatch, "cannot cast between distinct boxed dtypes")
                | _ => TensorError.fail (TensorError.UnsupportedDtype, "invalid boxed id"))
           | _ => TensorError.fail (TensorError.UnsupportedDtype, "cannot cast built-in dtype to boxed " ^ name))

  fun promotePair (a : t, b : t) : t * t =
    case TensorDtype.promoteId (dtypeId a, dtypeId b) of
      SOME target => (cast target a, cast target b)
    | NONE =>
        TensorError.fail (TensorError.DtypeMismatch,
          "no common promoted dtype for " ^ TensorDtype.idName (dtypeId a)
          ^ " and " ^ TensorDtype.idName (dtypeId b))

  fun binOp (fF64, fF32, fF16, fBF16, fC128, fC64, fI64, fI32, fI16, fI8,
             fU64, fU32, fU16, fU8, fBool, fZ, fQ, fBoxed)
            (a : t, b : t) : t =
    let
      val (pa, pb) = promotePair (a, b)
    in
      case (pa, pb) of
        (F64 x, F64 y) => F64 (fF64 (x, y))
      | (F32 x, F32 y) => F32 (fF32 (x, y))
      | (F16 x, F16 y) => F16 (fF16 (x, y))
      | (BF16 x, BF16 y) => BF16 (fBF16 (x, y))
      | (C128 x, C128 y) => C128 (fC128 (x, y))
      | (C64 x, C64 y) => C64 (fC64 (x, y))
      | (I64 x, I64 y) => I64 (fI64 (x, y))
      | (I32 x, I32 y) => I32 (fI32 (x, y))
      | (I16 x, I16 y) => I16 (fI16 (x, y))
      | (I8 x, I8 y) => I8 (fI8 (x, y))
      | (U64 x, U64 y) => U64 (fU64 (x, y))
      | (U32 x, U32 y) => U32 (fU32 (x, y))
      | (U16 x, U16 y) => U16 (fU16 (x, y))
      | (U8 x, U8 y) => U8 (fU8 (x, y))
      | (Bool x, Bool y) => Bool (fBool (x, y))
      | (IntInf x, IntInf y) => IntInf (fZ (x, y))
      | (Rational x, Rational y) => Rational (fQ (x, y))
      | (Boxed x, Boxed y) => Boxed (fBoxed (x, y))
      | _ => TensorError.fail (TensorError.DtypeMismatch, "internal promotion mismatch")
    end

  fun add (a, b) =
    binOp (Tensor.add, Tensor.add, Tensor.add, Tensor.add, Tensor.add, Tensor.add,
           Tensor.add, Tensor.add, Tensor.add, Tensor.add, Tensor.add, Tensor.add,
           Tensor.add, Tensor.add, Tensor.add, Tensor.add, Tensor.add,
           fn (x as BoxedDyn rx, y) => #addFn rx y) (a, b)

  fun sub (a, b) =
    binOp (Tensor.sub, Tensor.sub, Tensor.sub, Tensor.sub, Tensor.sub, Tensor.sub,
           Tensor.sub, Tensor.sub, Tensor.sub, Tensor.sub, Tensor.sub, Tensor.sub,
           Tensor.sub, Tensor.sub, Tensor.sub, Tensor.sub, Tensor.sub,
           fn (x as BoxedDyn rx, y) => #subFn rx y) (a, b)

  fun mul (a, b) =
    binOp (Tensor.mul, Tensor.mul, Tensor.mul, Tensor.mul, Tensor.mul, Tensor.mul,
           Tensor.mul, Tensor.mul, Tensor.mul, Tensor.mul, Tensor.mul, Tensor.mul,
           Tensor.mul, Tensor.mul, Tensor.mul, Tensor.mul, Tensor.mul,
           fn (x as BoxedDyn rx, y) => #mulFn rx y) (a, b)

  fun op div (a, b) =
    binOp (Tensor.div, Tensor.div, Tensor.div, Tensor.div, Tensor.div, Tensor.div,
           Tensor.div, Tensor.div, Tensor.div, Tensor.div, Tensor.div, Tensor.div,
           Tensor.div, Tensor.div, Tensor.div, Tensor.div, Tensor.div,
           fn (x as BoxedDyn rx, y) => #divFn rx y) (a, b)

  fun matmul (a, b) =
    binOp (matmulTyped, matmulTyped, matmulTyped, matmulTyped, matmulTyped, matmulTyped,
           matmulTyped, matmulTyped, matmulTyped, matmulTyped, matmulTyped, matmulTyped,
           matmulTyped, matmulTyped, matmulTyped, matmulTyped, matmulTyped,
           fn (x as BoxedDyn rx, y) => #matmulFn rx y) (a, b)

  fun reshape (d : t, shp : int list) : t =
    case d of
      F64 x => F64 (Tensor.reshape (x, shp))
    | F32 x => F32 (Tensor.reshape (x, shp))
    | F16 x => F16 (Tensor.reshape (x, shp))
    | BF16 x => BF16 (Tensor.reshape (x, shp))
    | C128 x => C128 (Tensor.reshape (x, shp))
    | C64 x => C64 (Tensor.reshape (x, shp))
    | I64 x => I64 (Tensor.reshape (x, shp))
    | I32 x => I32 (Tensor.reshape (x, shp))
    | I16 x => I16 (Tensor.reshape (x, shp))
    | I8 x => I8 (Tensor.reshape (x, shp))
    | U64 x => U64 (Tensor.reshape (x, shp))
    | U32 x => U32 (Tensor.reshape (x, shp))
    | U16 x => U16 (Tensor.reshape (x, shp))
    | U8 x => U8 (Tensor.reshape (x, shp))
    | Bool x => Bool (Tensor.reshape (x, shp))
    | IntInf x => IntInf (Tensor.reshape (x, shp))
    | Rational x => Rational (Tensor.reshape (x, shp))
    | Boxed (BoxedDyn b) => Boxed (#reshapeFn b shp)

  fun transpose (d : t) : t =
    case d of
      F64 x => F64 (Tensor.transpose x)
    | F32 x => F32 (Tensor.transpose x)
    | F16 x => F16 (Tensor.transpose x)
    | BF16 x => BF16 (Tensor.transpose x)
    | C128 x => C128 (Tensor.transpose x)
    | C64 x => C64 (Tensor.transpose x)
    | I64 x => I64 (Tensor.transpose x)
    | I32 x => I32 (Tensor.transpose x)
    | I16 x => I16 (Tensor.transpose x)
    | I8 x => I8 (Tensor.transpose x)
    | U64 x => U64 (Tensor.transpose x)
    | U32 x => U32 (Tensor.transpose x)
    | U16 x => U16 (Tensor.transpose x)
    | U8 x => U8 (Tensor.transpose x)
    | Bool x => Bool (Tensor.transpose x)
    | IntInf x => IntInf (Tensor.transpose x)
    | Rational x => Rational (Tensor.transpose x)
    | Boxed (BoxedDyn b) => Boxed (#transposeFn b ())

  fun slice (d : t, items : Tensor.slice_item list) : t =
    case d of
      F64 x => F64 (Tensor.slice (x, items))
    | F32 x => F32 (Tensor.slice (x, items))
    | F16 x => F16 (Tensor.slice (x, items))
    | BF16 x => BF16 (Tensor.slice (x, items))
    | C128 x => C128 (Tensor.slice (x, items))
    | C64 x => C64 (Tensor.slice (x, items))
    | I64 x => I64 (Tensor.slice (x, items))
    | I32 x => I32 (Tensor.slice (x, items))
    | I16 x => I16 (Tensor.slice (x, items))
    | I8 x => I8 (Tensor.slice (x, items))
    | U64 x => U64 (Tensor.slice (x, items))
    | U32 x => U32 (Tensor.slice (x, items))
    | U16 x => U16 (Tensor.slice (x, items))
    | U8 x => U8 (Tensor.slice (x, items))
    | Bool x => Bool (Tensor.slice (x, items))
    | IntInf x => IntInf (Tensor.slice (x, items))
    | Rational x => Rational (Tensor.slice (x, items))
    | Boxed (BoxedDyn b) => Boxed (#sliceFn b items)

  fun contiguous (d : t) : t =
    case d of
      F64 x => F64 (Tensor.contiguous x)
    | F32 x => F32 (Tensor.contiguous x)
    | F16 x => F16 (Tensor.contiguous x)
    | BF16 x => BF16 (Tensor.contiguous x)
    | C128 x => C128 (Tensor.contiguous x)
    | C64 x => C64 (Tensor.contiguous x)
    | I64 x => I64 (Tensor.contiguous x)
    | I32 x => I32 (Tensor.contiguous x)
    | I16 x => I16 (Tensor.contiguous x)
    | I8 x => I8 (Tensor.contiguous x)
    | U64 x => U64 (Tensor.contiguous x)
    | U32 x => U32 (Tensor.contiguous x)
    | U16 x => U16 (Tensor.contiguous x)
    | U8 x => U8 (Tensor.contiguous x)
    | Bool x => Bool (Tensor.contiguous x)
    | IntInf x => IntInf (Tensor.contiguous x)
    | Rational x => Rational (Tensor.contiguous x)
    | Boxed (BoxedDyn b) => Boxed (#contiguousFn b ())
end
