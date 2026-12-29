(* Pure Standard ML ONNX inference runtime session supporting ~140 standard,
   quantized INT8, recurrent, attention, and control-flow operators across
   opsets 11-21 with pluggable `NnBackend` and custom-op dispatch.

   Implements: ONNX_RUNTIME *)
structure OnnxRuntime :> ONNX_RUNTIME =
struct
  structure E = NnError
  structure L = NnLimits
  structure D = TensorDtype

  type custom_op = (string * Onnx.attribute) list -> DynTensor.t list -> DynTensor.t list

  type custom_key = string * string

  fun cmpCustom ((d1, o1) : custom_key, (d2, o2) : custom_key) : order =
    case String.compare (d1, d2) of
      EQUAL => String.compare (o1, o2)
    | ord => ord

  structure CustomMap = OrdMapFn(struct type ord_key = custom_key val compare = cmpCustom end)

  type session = {
    limits : L.limits,
    model : Onnx.model,
    graph : Onnx.graph,
    initializers : DynTensor.t StringMap.map,
    opset : IntInf.int,
    customOps : custom_op CustomMap.map
  }

  (* ---- Attribute & Serialization Helpers ---- *)

  fun findAttr (attrs : Onnx.attribute list, name : string) : Onnx.attr_value option =
    case List.find (fn a => #name a = name) attrs of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun getAttrInt (attrs : Onnx.attribute list, name : string, default : int) : int =
    case findAttr (attrs, name) of
      SOME (Onnx.AttrInt v) => (IntInf.toInt v handle Overflow => default)
    | _ => default

  fun getAttrIntInf (attrs : Onnx.attribute list, name : string, default : IntInf.int) : IntInf.int =
    case findAttr (attrs, name) of
      SOME (Onnx.AttrInt v) => v
    | _ => default

  fun getAttrFloat (attrs : Onnx.attribute list, name : string, default : real) : real =
    case findAttr (attrs, name) of
      SOME (Onnx.AttrFloat r) => r
    | _ => default

  fun getAttrString (attrs : Onnx.attribute list, name : string, default : string) : string =
    case findAttr (attrs, name) of
      SOME (Onnx.AttrString s) => s
    | _ => default

  fun getAttrInts (attrs : Onnx.attribute list, name : string) : int list option =
    case findAttr (attrs, name) of
      SOME (Onnx.AttrInts vs) =>
        SOME (List.map (fn v =>
          IntInf.toInt v
          handle Overflow => E.limitError ("OnnxRuntime", "integer attribute '" ^ name ^ "' exceeds platform int")) vs)
    | _ => NONE

  fun getAttrIntInfs (attrs : Onnx.attribute list, name : string) : IntInf.int list option =
    case findAttr (attrs, name) of
      SOME (Onnx.AttrInts vs) => SOME vs
    | _ => NONE

  fun getAttrFloats (attrs : Onnx.attribute list, name : string) : real list option =
    case findAttr (attrs, name) of
      SOME (Onnx.AttrFloats rs) => SOME rs
    | _ => NONE

  fun getAttrStrings (attrs : Onnx.attribute list, name : string) : string list option =
    case findAttr (attrs, name) of
      SOME (Onnx.AttrStrings ss) => SOME ss
    | _ => NONE

  fun serializeAttrs (attrs : Onnx.attribute list) : (string * string) list =
    List.map (fn a =>
      let
        val v =
          case #value a of
            Onnx.AttrFloat r => Real.toString r
          | Onnx.AttrInt i => IntInf.toString i
          | Onnx.AttrString s => s
          | Onnx.AttrFloats rs => String.concatWith "," (List.map Real.toString rs)
          | Onnx.AttrInts is => String.concatWith "," (List.map IntInf.toString is)
          | Onnx.AttrStrings ss => String.concatWith "," ss
          | Onnx.AttrTensor tp => "<tensor:" ^ #name tp ^ ">"
          | Onnx.AttrGraph g => "<graph:" ^ #name g ^ ">"
          | Onnx.AttrTensors ts => "<tensors:" ^ Int.toString (List.length ts) ^ ">"
          | Onnx.AttrGraphs gs => "<graphs:" ^ Int.toString (List.length gs) ^ ">"
          | Onnx.AttrTypeProto _ => "<type_proto>"
          | Onnx.AttrTypeProtos tps => "<type_protos:" ^ Int.toString (List.length tps) ^ ">"
      in
        (#name a, v)
      end) attrs

  (* ---- Small Generic Helpers ---- *)

  fun normAxis (opName : string, rk : int, ax : int) : int =
    let val a = if ax < 0 then ax + rk else ax
    in
      if a < 0 orelse a >= rk then
        E.argError (opName, "axis " ^ Int.toString ax ^ " out of bounds for rank " ^ Int.toString rk)
      else a
    end

  fun prodShape (shp : int list) : int =
    List.foldl (fn (d, a) => d * a) 1 shp

  fun dtypeByteSize (did : D.dtype_id) : int =
    case did of
      D.F64 => 8
    | D.I64 => 8
    | D.U64 => 8
    | D.C64 => 8
    | D.C128 => 16
    | D.F32 => 4
    | D.I32 => 4
    | D.U32 => 4
    | D.F16 => 2
    | D.BF16 => 2
    | D.I16 => 2
    | D.U16 => 2
    | D.I8 => 1
    | D.U8 => 1
    | D.Bool => 1
    | D.IntInf => 8
    | D.Rational => 16
    | D.Boxed _ => 8

  fun validateShapeInf (opName : string, lim : L.limits, dimsInf : IntInf.int list, elemBytes : int) : int list =
    let
      val () =
        if List.length dimsInf > #maxRank lim then
          E.limitError (opName, "output tensor rank exceeds maxRank")
        else ()
      val shp =
        List.map (fn d =>
          if IntInf.< (d, IntInf.fromInt 0) then
            E.shapeError (opName, "negative output dimension " ^ IntInf.toString d)
          else
            IntInf.toInt d
            handle Overflow => E.limitError (opName, "output dimension exceeds platform int")) dimsInf
      val () = L.validateTensorSize lim shp elemBytes
    in
      shp
    end

  fun broadcastShapesInf (opName : string, s1 : IntInf.int list, s2 : IntInf.int list) : IntInf.int list =
    let
      val n1 = List.length s1
      val n2 = List.length s2
      val n = Int.max (n1, n2)
      val one = IntInf.fromInt 1
      val p1 = List.tabulate (n - n1, fn _ => one) @ s1
      val p2 = List.tabulate (n - n2, fn _ => one) @ s2
    in
      ListPair.map (fn (a, b) =>
        if a = b then a
        else if a = one then b
        else if b = one then a
        else E.shapeError (opName, "incompatible shapes for broadcasting")) (p1, p2)
    end

  fun dynToReals (opName : string, dyn : DynTensor.t) : real list * int list * D.dtype_id =
    let
      val shp = DynTensor.shape dyn
      val did = DynTensor.dtypeId dyn
      val rs =
        case dyn of
          DynTensor.F64 t => Tensor.toList t
        | DynTensor.F32 t => List.map Real32.toLarge (Tensor.toList t)
        | DynTensor.F16 t => List.map D.Float16.toReal (Tensor.toList t)
        | DynTensor.BF16 t => List.map D.BFloat16.toReal (Tensor.toList t)
        | DynTensor.I64 t => List.map (Real.fromLargeInt o Int64.toLarge) (Tensor.toList t)
        | DynTensor.I32 t => List.map (Real.fromLargeInt o Int32.toLarge) (Tensor.toList t)
        | DynTensor.I16 t => List.map (Real.fromInt o Int16.toInt) (Tensor.toList t)
        | DynTensor.I8 t => List.map (Real.fromInt o Int8.toInt) (Tensor.toList t)
        | DynTensor.U64 t => List.map (Real.fromLargeInt o Word64.toLargeInt) (Tensor.toList t)
        | DynTensor.U32 t => List.map (Real.fromLargeInt o Word32.toLargeInt) (Tensor.toList t)
        | DynTensor.U16 t => List.map (Real.fromInt o Word16.toInt) (Tensor.toList t)
        | DynTensor.U8 t => List.map (Real.fromInt o Word8.toInt) (Tensor.toList t)
        | DynTensor.Bool t => List.map (fn b => if b then 1.0 else 0.0) (Tensor.toList t)
        | _ => E.dtypeError (opName, "unsupported dtype " ^ D.idName did)
    in
      (rs, shp, did)
    end

  fun dynToInts (opName : string, dyn : DynTensor.t) : int list =
    let
      fun wrap f xs =
        List.map (fn x => f x handle Overflow => E.limitError (opName, "integer tensor element exceeds platform int")) xs
    in
      case dyn of
        DynTensor.I64 t => wrap Int64.toInt (Tensor.toList t)
      | DynTensor.I32 t => wrap Int32.toInt (Tensor.toList t)
      | DynTensor.I16 t => List.map Int16.toInt (Tensor.toList t)
      | DynTensor.I8 t => List.map Int8.toInt (Tensor.toList t)
      | DynTensor.U64 t => wrap Word64.toInt (Tensor.toList t)
      | DynTensor.U32 t => wrap Word32.toInt (Tensor.toList t)
      | DynTensor.U16 t => List.map Word16.toInt (Tensor.toList t)
      | DynTensor.U8 t => List.map Word8.toInt (Tensor.toList t)
      | _ => E.dtypeError (opName, "expected integer tensor, got " ^ D.idName (DynTensor.dtypeId dyn))
    end

  fun dynToIntInfs (opName : string, dyn : DynTensor.t) : IntInf.int list =
    case dyn of
      DynTensor.I64 t => List.map Int64.toLarge (Tensor.toList t)
    | DynTensor.I32 t => List.map Int32.toLarge (Tensor.toList t)
    | DynTensor.I16 t => List.map (IntInf.fromInt o Int16.toInt) (Tensor.toList t)
    | DynTensor.I8 t => List.map (IntInf.fromInt o Int8.toInt) (Tensor.toList t)
    | DynTensor.U64 t => List.map Word64.toLargeInt (Tensor.toList t)
    | DynTensor.U32 t => List.map Word32.toLargeInt (Tensor.toList t)
    | DynTensor.U16 t => List.map (IntInf.fromInt o Word16.toInt) (Tensor.toList t)
    | DynTensor.U8 t => List.map (IntInf.fromInt o Word8.toInt) (Tensor.toList t)
    | _ => E.dtypeError (opName, "expected integer tensor, got " ^ D.idName (DynTensor.dtypeId dyn))

  fun dynToBools (opName : string, dyn : DynTensor.t) : bool list =
    case dyn of
      DynTensor.Bool t => Tensor.toList t
    | DynTensor.U8 t => List.map (fn w => w <> 0w0) (Tensor.toList t)
    | DynTensor.I8 t => List.map (fn w => w <> Int8.fromInt 0) (Tensor.toList t)
    | DynTensor.I32 t => List.map (fn w => w <> Int32.fromInt 0) (Tensor.toList t)
    | DynTensor.I64 t => List.map (fn w => w <> Int64.fromInt 0) (Tensor.toList t)
    | _ => E.dtypeError (opName, "expected boolean tensor")

  fun dynToF64 (opName : string, dyn : DynTensor.t) : Tensor.f64 =
    case dyn of
      DynTensor.F64 t => t
    | DynTensor.F32 t => Tensor.cast D.f64 t
    | DynTensor.F16 t => Tensor.cast D.f64 t
    | DynTensor.BF16 t => Tensor.cast D.f64 t
    | _ => DynTensor.unpackExn D.f64 (DynTensor.cast D.F64 dyn)
             handle TensorError.TensorError _ =>
               E.dtypeError (opName, "cannot cast " ^ D.idName (DynTensor.dtypeId dyn) ^ " to float")

  fun dynToI64 (opName : string, dyn : DynTensor.t) : Tensor.i64 =
    case dyn of
      DynTensor.I64 t => t
    | _ => DynTensor.unpackExn D.i64 (DynTensor.cast D.I64 dyn)
             handle TensorError.TensorError _ =>
               E.dtypeError (opName, "expected integer tensor")

  fun fromF64ToId (did : D.dtype_id, t : Tensor.f64) : DynTensor.t =
    DynTensor.cast did (DynTensor.F64 t)

  fun onnxDtToDtypeId (dt : Onnx.data_type) : D.dtype_id =
    case dt of
      Onnx.DT_FLOAT => D.F32
    | Onnx.DT_DOUBLE => D.F64
    | Onnx.DT_FLOAT16 => D.F16
    | Onnx.DT_BFLOAT16 => D.BF16
    | Onnx.DT_INT64 => D.I64
    | Onnx.DT_INT32 => D.I32
    | Onnx.DT_INT16 => D.I16
    | Onnx.DT_INT8 => D.I8
    | Onnx.DT_UINT64 => D.U64
    | Onnx.DT_UINT32 => D.U32
    | Onnx.DT_UINT16 => D.U16
    | Onnx.DT_UINT8 => D.U8
    | Onnx.DT_BOOL => D.Bool
    | Onnx.DT_COMPLEX64 => D.C64
    | Onnx.DT_COMPLEX128 => D.C128
    | _ => E.unsupportedError ("OnnxRuntime", "unsupported ONNX dtype " ^ Onnx.dataTypeToString dt)

  fun runF64Unary (opName : string, f : Tensor.f64 -> Tensor.f64, x : DynTensor.t) : DynTensor.t =
    let
      val did = DynTensor.dtypeId x
    in
      case x of
        DynTensor.F64 t => DynTensor.F64 (f t)
      | DynTensor.F32 t => DynTensor.F32 (Tensor.cast D.f32 (f (Tensor.cast D.f64 t)))
      | DynTensor.F16 t => DynTensor.F16 (Tensor.cast D.f16 (f (Tensor.cast D.f64 t)))
      | DynTensor.BF16 t => DynTensor.BF16 (Tensor.cast D.bf16 (f (Tensor.cast D.f64 t)))
      | _ => E.dtypeError (opName, "expected float tensor, got " ^ D.idName did)
    end

  fun runF64Binary (opName : string, f : Tensor.f64 * Tensor.f64 -> Tensor.f64,
                    a : DynTensor.t, b : DynTensor.t) : DynTensor.t =
    let
      val (pa, pb) = DynTensor.promotePair (a, b)
      val did = DynTensor.dtypeId pa
    in
      case (pa, pb) of
        (DynTensor.F64 ta, DynTensor.F64 tb) => DynTensor.F64 (f (ta, tb))
      | (DynTensor.F32 ta, DynTensor.F32 tb) =>
          DynTensor.F32 (Tensor.cast D.f32 (f (Tensor.cast D.f64 ta, Tensor.cast D.f64 tb)))
      | (DynTensor.F16 ta, DynTensor.F16 tb) =>
          DynTensor.F16 (Tensor.cast D.f16 (f (Tensor.cast D.f64 ta, Tensor.cast D.f64 tb)))
      | (DynTensor.BF16 ta, DynTensor.BF16 tb) =>
          DynTensor.BF16 (Tensor.cast D.bf16 (f (Tensor.cast D.f64 ta, Tensor.cast D.f64 tb)))
      | _ => E.dtypeError (opName, "expected float tensors, got " ^ D.idName did)
    end

  fun wrapTensorErr (opName : string) (f : unit -> 'a) : 'a =
    f ()
    handle TensorError.TensorError {code, message} =>
      let
        val nnCode =
          case code of
            TensorError.ShapeMismatch => E.ShapeMismatch
          | TensorError.InvalidShape => E.ShapeMismatch
          | TensorError.BroadcastError => E.ShapeMismatch
          | TensorError.DtypeMismatch => E.DtypeMismatch
          | TensorError.UnsupportedDtype => E.UnsupportedOp
          | TensorError.InvalidAxis => E.InvalidArgument
          | TensorError.InvalidStride => E.InvalidArgument
          | TensorError.OutOfBounds => E.InvalidArgument
          | TensorError.InvalidEinsum => E.InvalidArgument
          | TensorError.LimitExceeded => E.LimitExceeded
          | TensorError.NonFiniteInput => E.NumericalError
          | TensorError.SingularMatrix => E.NumericalError
          | TensorError.ConvergenceFailure => E.NumericalError
          | TensorError.InvalidFormat => E.FormatError
          | _ => E.InvalidArgument
      in
        E.fail (nnCode, opName, message)
      end

  (* ---- Polymorphic Dispatch over All 15 Unboxed Tensor Types ---- *)

  fun cmpMask (opName : string, pred : real * real -> bool,
               intPred : IntInf.int * IntInf.int -> bool,
               boolPred : bool * bool -> bool,
               a : DynTensor.t, b : DynTensor.t) : DynTensor.t =
    let
      val (pa, pb) = DynTensor.promotePair (a, b)
      fun doCmp (ta, tb, p) =
        DynTensor.Bool (Tensor.map2 D.bool p (ta, tb))
    in
      case (pa, pb) of
        (DynTensor.F64 ta, DynTensor.F64 tb) => doCmp (ta, tb, pred)
      | (DynTensor.F32 ta, DynTensor.F32 tb) =>
          doCmp (ta, tb, fn (x, y) => pred (Real32.toLarge x, Real32.toLarge y))
      | (DynTensor.F16 ta, DynTensor.F16 tb) =>
          doCmp (ta, tb, fn (x, y) => pred (D.Float16.toReal x, D.Float16.toReal y))
      | (DynTensor.BF16 ta, DynTensor.BF16 tb) =>
          doCmp (ta, tb, fn (x, y) => pred (D.BFloat16.toReal x, D.BFloat16.toReal y))
      | (DynTensor.I64 ta, DynTensor.I64 tb) =>
          doCmp (ta, tb, fn (x, y) => intPred (Int64.toLarge x, Int64.toLarge y))
      | (DynTensor.I32 ta, DynTensor.I32 tb) =>
          doCmp (ta, tb, fn (x, y) => intPred (Int32.toLarge x, Int32.toLarge y))
      | (DynTensor.I16 ta, DynTensor.I16 tb) =>
          doCmp (ta, tb, fn (x, y) => intPred (IntInf.fromInt (Int16.toInt x), IntInf.fromInt (Int16.toInt y)))
      | (DynTensor.I8 ta, DynTensor.I8 tb) =>
          doCmp (ta, tb, fn (x, y) => intPred (IntInf.fromInt (Int8.toInt x), IntInf.fromInt (Int8.toInt y)))
      | (DynTensor.U64 ta, DynTensor.U64 tb) =>
          doCmp (ta, tb, fn (x, y) => intPred (Word64.toLargeInt x, Word64.toLargeInt y))
      | (DynTensor.U32 ta, DynTensor.U32 tb) =>
          doCmp (ta, tb, fn (x, y) => intPred (Word32.toLargeInt x, Word32.toLargeInt y))
      | (DynTensor.U16 ta, DynTensor.U16 tb) =>
          doCmp (ta, tb, fn (x, y) => intPred (IntInf.fromInt (Word16.toInt x), IntInf.fromInt (Word16.toInt y)))
      | (DynTensor.U8 ta, DynTensor.U8 tb) =>
          doCmp (ta, tb, fn (x, y) => intPred (IntInf.fromInt (Word8.toInt x), IntInf.fromInt (Word8.toInt y)))
      | (DynTensor.Bool ta, DynTensor.Bool tb) => doCmp (ta, tb, boolPred)
      | _ => E.dtypeError (opName, "unsupported dtype for comparison")
    end

  fun dynNeg (opName : string, x : DynTensor.t) : DynTensor.t =
    case x of
      DynTensor.F64 t => DynTensor.F64 (Tensor.neg t)
    | DynTensor.F32 t => DynTensor.F32 (Tensor.neg t)
    | DynTensor.F16 t => DynTensor.F16 (Tensor.neg t)
    | DynTensor.BF16 t => DynTensor.BF16 (Tensor.neg t)
    | DynTensor.I64 t => DynTensor.I64 (Tensor.neg t)
    | DynTensor.I32 t => DynTensor.I32 (Tensor.neg t)
    | DynTensor.I16 t => DynTensor.I16 (Tensor.neg t)
    | DynTensor.I8 t => DynTensor.I8 (Tensor.neg t)
    | _ => E.dtypeError (opName, "neg requires signed numeric tensor")

  fun dynAbs (opName : string, x : DynTensor.t) : DynTensor.t =
    case x of
      DynTensor.F64 t => DynTensor.F64 (Tensor.abs t)
    | DynTensor.F32 t => DynTensor.F32 (Tensor.abs t)
    | DynTensor.F16 t => DynTensor.F16 (Tensor.abs t)
    | DynTensor.BF16 t => DynTensor.BF16 (Tensor.abs t)
    | DynTensor.I64 t => DynTensor.I64 (Tensor.abs t)
    | DynTensor.I32 t => DynTensor.I32 (Tensor.abs t)
    | DynTensor.I16 t => DynTensor.I16 (Tensor.abs t)
    | DynTensor.I8 t => DynTensor.I8 (Tensor.abs t)
    | DynTensor.U64 _ => x | DynTensor.U32 _ => x | DynTensor.U16 _ => x | DynTensor.U8 _ => x
    | _ => E.dtypeError (opName, "abs requires numeric tensor")

  fun dynSign (opName : string, x : DynTensor.t) : DynTensor.t =
    case x of
      DynTensor.F64 t => DynTensor.F64 (Tensor.sign t)
    | DynTensor.F32 t => DynTensor.F32 (Tensor.sign t)
    | DynTensor.F16 t => DynTensor.F16 (Tensor.sign t)
    | DynTensor.BF16 t => DynTensor.BF16 (Tensor.sign t)
    | DynTensor.I64 t => DynTensor.I64 (Tensor.sign t)
    | DynTensor.I32 t => DynTensor.I32 (Tensor.sign t)
    | DynTensor.I16 t => DynTensor.I16 (Tensor.sign t)
    | DynTensor.I8 t => DynTensor.I8 (Tensor.sign t)
    | DynTensor.U64 t => DynTensor.U64 (Tensor.sign t)
    | DynTensor.U32 t => DynTensor.U32 (Tensor.sign t)
    | DynTensor.U16 t => DynTensor.U16 (Tensor.sign t)
    | DynTensor.U8 t => DynTensor.U8 (Tensor.sign t)
    | _ => E.dtypeError (opName, "sign requires numeric tensor")

  fun dynMaximum (opName : string, a : DynTensor.t, b : DynTensor.t) : DynTensor.t =
    let val (pa, pb) = DynTensor.promotePair (a, b)
    in
      case (pa, pb) of
        (DynTensor.F64 ta, DynTensor.F64 tb) => DynTensor.F64 (Tensor.maximum (ta, tb))
      | (DynTensor.F32 ta, DynTensor.F32 tb) => DynTensor.F32 (Tensor.maximum (ta, tb))
      | (DynTensor.F16 ta, DynTensor.F16 tb) => DynTensor.F16 (Tensor.maximum (ta, tb))
      | (DynTensor.BF16 ta, DynTensor.BF16 tb) => DynTensor.BF16 (Tensor.maximum (ta, tb))
      | (DynTensor.I64 ta, DynTensor.I64 tb) => DynTensor.I64 (Tensor.maximum (ta, tb))
      | (DynTensor.I32 ta, DynTensor.I32 tb) => DynTensor.I32 (Tensor.maximum (ta, tb))
      | (DynTensor.I16 ta, DynTensor.I16 tb) => DynTensor.I16 (Tensor.maximum (ta, tb))
      | (DynTensor.I8 ta, DynTensor.I8 tb) => DynTensor.I8 (Tensor.maximum (ta, tb))
      | (DynTensor.U64 ta, DynTensor.U64 tb) => DynTensor.U64 (Tensor.maximum (ta, tb))
      | (DynTensor.U32 ta, DynTensor.U32 tb) => DynTensor.U32 (Tensor.maximum (ta, tb))
      | (DynTensor.U16 ta, DynTensor.U16 tb) => DynTensor.U16 (Tensor.maximum (ta, tb))
      | (DynTensor.U8 ta, DynTensor.U8 tb) => DynTensor.U8 (Tensor.maximum (ta, tb))
      | _ => E.dtypeError (opName, "maximum requires numeric tensors")
    end

  fun dynMinimum (opName : string, a : DynTensor.t, b : DynTensor.t) : DynTensor.t =
    let val (pa, pb) = DynTensor.promotePair (a, b)
    in
      case (pa, pb) of
        (DynTensor.F64 ta, DynTensor.F64 tb) => DynTensor.F64 (Tensor.minimum (ta, tb))
      | (DynTensor.F32 ta, DynTensor.F32 tb) => DynTensor.F32 (Tensor.minimum (ta, tb))
      | (DynTensor.F16 ta, DynTensor.F16 tb) => DynTensor.F16 (Tensor.minimum (ta, tb))
      | (DynTensor.BF16 ta, DynTensor.BF16 tb) => DynTensor.BF16 (Tensor.minimum (ta, tb))
      | (DynTensor.I64 ta, DynTensor.I64 tb) => DynTensor.I64 (Tensor.minimum (ta, tb))
      | (DynTensor.I32 ta, DynTensor.I32 tb) => DynTensor.I32 (Tensor.minimum (ta, tb))
      | (DynTensor.I16 ta, DynTensor.I16 tb) => DynTensor.I16 (Tensor.minimum (ta, tb))
      | (DynTensor.I8 ta, DynTensor.I8 tb) => DynTensor.I8 (Tensor.minimum (ta, tb))
      | (DynTensor.U64 ta, DynTensor.U64 tb) => DynTensor.U64 (Tensor.minimum (ta, tb))
      | (DynTensor.U32 ta, DynTensor.U32 tb) => DynTensor.U32 (Tensor.minimum (ta, tb))
      | (DynTensor.U16 ta, DynTensor.U16 tb) => DynTensor.U16 (Tensor.minimum (ta, tb))
      | (DynTensor.U8 ta, DynTensor.U8 tb) => DynTensor.U8 (Tensor.minimum (ta, tb))
      | _ => E.dtypeError (opName, "minimum requires numeric tensors")
    end

  fun dynSingleReal (opName : string, dyn : DynTensor.t) : real =
    case #1 (dynToReals (opName, dyn)) of
      [v] => v
    | _ => E.shapeError (opName, "expected scalar (1-element) numeric tensor")

  fun dynSingleIntInf (opName : string, dyn : DynTensor.t) : IntInf.int =
    case dyn of
      DynTensor.F64 _ =>
        let val r = dynSingleReal (opName, dyn)
        in if Real.isFinite r then Real.toLargeInt IEEEReal.TO_NEAREST r
           else E.argError (opName, "expected finite scalar bound") end
    | DynTensor.F32 _ =>
        let val r = dynSingleReal (opName, dyn)
        in if Real.isFinite r then Real.toLargeInt IEEEReal.TO_NEAREST r
           else E.argError (opName, "expected finite scalar bound") end
    | DynTensor.F16 _ =>
        let val r = dynSingleReal (opName, dyn)
        in if Real.isFinite r then Real.toLargeInt IEEEReal.TO_NEAREST r
           else E.argError (opName, "expected finite scalar bound") end
    | DynTensor.BF16 _ =>
        let val r = dynSingleReal (opName, dyn)
        in if Real.isFinite r then Real.toLargeInt IEEEReal.TO_NEAREST r
           else E.argError (opName, "expected finite scalar bound") end
    | _ =>
        (case dynToIntInfs (opName, dyn) of
           [v] => v
         | _ => E.shapeError (opName, "expected scalar (1-element) integer tensor"))

  fun dynClip (opName : string, x : DynTensor.t, minOpt : DynTensor.t option, maxOpt : DynTensor.t option) : DynTensor.t =
    let
      fun clampReal (loOpt : real option, hiOpt : real option) (r : real) : real =
        let
          val r1 = case loOpt of SOME lo => if r < lo then lo else r | NONE => r
          val r2 = case hiOpt of SOME hi => if r1 > hi then hi else r1 | NONE => r1
        in r2 end
      fun clampInf (loOpt : IntInf.int option, hiOpt : IntInf.int option) (v : IntInf.int) : IntInf.int =
        let
          val v1 = case loOpt of SOME lo => if IntInf.< (v, lo) then lo else v | NONE => v
          val v2 = case hiOpt of SOME hi => if IntInf.> (v1, hi) then hi else v1 | NONE => v1
        in v2 end
      fun clipInt (toZ : 'a -> IntInf.int, fromZ : IntInf.int -> 'a, dt : 'a D.dtype, t : 'a Tensor.t) : 'a Tensor.t =
        let
          val loZ = Option.map (fn d => dynSingleIntInf (opName, d)) minOpt
          val hiZ = Option.map (fn d => dynSingleIntInf (opName, d)) maxOpt
          val cl = clampInf (loZ, hiZ)
        in
          Tensor.map dt (fn v =>
            fromZ (cl (toZ v))
            handle Overflow => E.argError (opName, "Clip bound out of target integer range")) t
        end
      val maxU64 = IntInf.- (IntInf.pow (IntInf.fromInt 2, 64), IntInf.fromInt 1)
      val maxU32 = IntInf.- (IntInf.pow (IntInf.fromInt 2, 32), IntInf.fromInt 1)
      val maxU16 = IntInf.fromInt 65535
      val maxU8 = IntInf.fromInt 255
      fun clampU (maxV : IntInf.int, fromZ : IntInf.int -> 'a) (z : IntInf.int) : 'a =
        if IntInf.< (z, IntInf.fromInt 0) then fromZ (IntInf.fromInt 0)
        else if IntInf.> (z, maxV) then fromZ maxV
        else fromZ z
    in
      case x of
        DynTensor.F64 t =>
          let
            val loOpt = Option.map (fn d => dynSingleReal (opName, d)) minOpt
            val hiOpt = Option.map (fn d => dynSingleReal (opName, d)) maxOpt
          in DynTensor.F64 (Tensor.map D.f64 (clampReal (loOpt, hiOpt)) t) end
      | DynTensor.F32 t =>
          let
            val loOpt = Option.map (fn d => dynSingleReal (opName, d)) minOpt
            val hiOpt = Option.map (fn d => dynSingleReal (opName, d)) maxOpt
            val cl = clampReal (loOpt, hiOpt)
          in
            DynTensor.F32 (Tensor.map D.f32
              (fn v => Real32.fromLarge IEEEReal.TO_NEAREST (cl (Real32.toLarge v))) t)
          end
      | DynTensor.F16 t =>
          let
            val loOpt = Option.map (fn d => dynSingleReal (opName, d)) minOpt
            val hiOpt = Option.map (fn d => dynSingleReal (opName, d)) maxOpt
            val cl = clampReal (loOpt, hiOpt)
          in
            DynTensor.F16 (Tensor.map D.f16
              (fn v => D.Float16.fromReal (cl (D.Float16.toReal v))) t)
          end
      | DynTensor.BF16 t =>
          let
            val loOpt = Option.map (fn d => dynSingleReal (opName, d)) minOpt
            val hiOpt = Option.map (fn d => dynSingleReal (opName, d)) maxOpt
            val cl = clampReal (loOpt, hiOpt)
          in
            DynTensor.BF16 (Tensor.map D.bf16
              (fn v => D.BFloat16.fromReal (cl (D.BFloat16.toReal v))) t)
          end
      | DynTensor.I64 t => DynTensor.I64 (clipInt (Int64.toLarge, Int64.fromLarge, D.i64, t))
      | DynTensor.I32 t => DynTensor.I32 (clipInt (Int32.toLarge, Int32.fromLarge, D.i32, t))
      | DynTensor.I16 t => DynTensor.I16 (clipInt (IntInf.fromInt o Int16.toInt, Int16.fromLarge, D.i16, t))
      | DynTensor.I8 t => DynTensor.I8 (clipInt (IntInf.fromInt o Int8.toInt, Int8.fromLarge, D.i8, t))
      | DynTensor.U64 t => DynTensor.U64 (clipInt (Word64.toLargeInt, clampU (maxU64, Word64.fromLargeInt), D.u64, t))
      | DynTensor.U32 t => DynTensor.U32 (clipInt (Word32.toLargeInt, clampU (maxU32, Word32.fromLargeInt), D.u32, t))
      | DynTensor.U16 t => DynTensor.U16 (clipInt (IntInf.fromInt o Word16.toInt, clampU (maxU16, Word16.fromLargeInt), D.u16, t))
      | DynTensor.U8 t => DynTensor.U8 (clipInt (IntInf.fromInt o Word8.toInt, clampU (maxU8, Word8.fromLargeInt), D.u8, t))
      | _ => E.dtypeError (opName, "unsupported dtype for Clip")
    end

  fun dynMod (opName : string, fmod : bool, a : DynTensor.t, b : DynTensor.t) : DynTensor.t =
    let
      val (pa, pb) = DynTensor.promotePair (a, b)
      fun intModOp (x : IntInf.int, y : IntInf.int) : IntInf.int =
        if y = IntInf.fromInt 0 then E.numericalError (opName, "Mod divisor is zero")
        else if fmod then IntInf.rem (x, y)
        else IntInf.mod (x, y)
      fun doInt (toZ : 'a -> IntInf.int, fromZ : IntInf.int -> 'a, dt : 'a D.dtype,
                 ta : 'a Tensor.t, tb : 'a Tensor.t) : 'a Tensor.t =
        Tensor.map2 dt (fn (x, y) =>
          fromZ (intModOp (toZ x, toZ y))
          handle Overflow => E.numericalError (opName, "Mod result overflow")) (ta, tb)
    in
      case (pa, pb) of
        (DynTensor.F64 _, DynTensor.F64 _) =>
          if fmod then runF64Binary (opName, fn (x, y) => Tensor.map2 D.f64 Real.rem (x, y), pa, pb)
          else runF64Binary (opName, Tensor.rem, pa, pb)
      | (DynTensor.F32 _, DynTensor.F32 _) =>
          if fmod then runF64Binary (opName, fn (x, y) => Tensor.map2 D.f64 Real.rem (x, y), pa, pb)
          else runF64Binary (opName, Tensor.rem, pa, pb)
      | (DynTensor.F16 _, DynTensor.F16 _) =>
          if fmod then runF64Binary (opName, fn (x, y) => Tensor.map2 D.f64 Real.rem (x, y), pa, pb)
          else runF64Binary (opName, Tensor.rem, pa, pb)
      | (DynTensor.BF16 _, DynTensor.BF16 _) =>
          if fmod then runF64Binary (opName, fn (x, y) => Tensor.map2 D.f64 Real.rem (x, y), pa, pb)
          else runF64Binary (opName, Tensor.rem, pa, pb)
      | (DynTensor.I64 ta, DynTensor.I64 tb) => DynTensor.I64 (doInt (Int64.toLarge, Int64.fromLarge, D.i64, ta, tb))
      | (DynTensor.I32 ta, DynTensor.I32 tb) => DynTensor.I32 (doInt (Int32.toLarge, Int32.fromLarge, D.i32, ta, tb))
      | (DynTensor.I16 ta, DynTensor.I16 tb) => DynTensor.I16 (doInt (IntInf.fromInt o Int16.toInt, Int16.fromLarge, D.i16, ta, tb))
      | (DynTensor.I8 ta, DynTensor.I8 tb) => DynTensor.I8 (doInt (IntInf.fromInt o Int8.toInt, Int8.fromLarge, D.i8, ta, tb))
      | (DynTensor.U64 ta, DynTensor.U64 tb) => DynTensor.U64 (doInt (Word64.toLargeInt, Word64.fromLargeInt, D.u64, ta, tb))
      | (DynTensor.U32 ta, DynTensor.U32 tb) => DynTensor.U32 (doInt (Word32.toLargeInt, Word32.fromLargeInt, D.u32, ta, tb))
      | (DynTensor.U16 ta, DynTensor.U16 tb) => DynTensor.U16 (doInt (IntInf.fromInt o Word16.toInt, Word16.fromLargeInt, D.u16, ta, tb))
      | (DynTensor.U8 ta, DynTensor.U8 tb) => DynTensor.U8 (doInt (IntInf.fromInt o Word8.toInt, Word8.fromLargeInt, D.u8, ta, tb))
      | _ => E.dtypeError (opName, "unsupported dtype for Mod")
    end

  fun dynWhere (opName : string, cond : DynTensor.t, x : DynTensor.t, y : DynTensor.t) : DynTensor.t =
    let
      val cMask =
        case cond of
          DynTensor.Bool m => m
        | _ => DynTensor.unpackExn D.bool (DynTensor.cast D.Bool cond)
      val (px, py) = DynTensor.promotePair (x, y)
    in
      case (px, py) of
        (DynTensor.F64 a, DynTensor.F64 b) => DynTensor.F64 (Tensor.where' (cMask, a, b))
      | (DynTensor.F32 a, DynTensor.F32 b) => DynTensor.F32 (Tensor.where' (cMask, a, b))
      | (DynTensor.F16 a, DynTensor.F16 b) => DynTensor.F16 (Tensor.where' (cMask, a, b))
      | (DynTensor.BF16 a, DynTensor.BF16 b) => DynTensor.BF16 (Tensor.where' (cMask, a, b))
      | (DynTensor.I64 a, DynTensor.I64 b) => DynTensor.I64 (Tensor.where' (cMask, a, b))
      | (DynTensor.I32 a, DynTensor.I32 b) => DynTensor.I32 (Tensor.where' (cMask, a, b))
      | (DynTensor.I16 a, DynTensor.I16 b) => DynTensor.I16 (Tensor.where' (cMask, a, b))
      | (DynTensor.I8 a, DynTensor.I8 b) => DynTensor.I8 (Tensor.where' (cMask, a, b))
      | (DynTensor.U64 a, DynTensor.U64 b) => DynTensor.U64 (Tensor.where' (cMask, a, b))
      | (DynTensor.U32 a, DynTensor.U32 b) => DynTensor.U32 (Tensor.where' (cMask, a, b))
      | (DynTensor.U16 a, DynTensor.U16 b) => DynTensor.U16 (Tensor.where' (cMask, a, b))
      | (DynTensor.U8 a, DynTensor.U8 b) => DynTensor.U8 (Tensor.where' (cMask, a, b))
      | (DynTensor.Bool a, DynTensor.Bool b) => DynTensor.Bool (Tensor.where' (cMask, a, b))
      | _ => E.dtypeError (opName, "unsupported dtype for Where")
    end

  fun dynPermute (x : DynTensor.t, axes : int list) : DynTensor.t =
    case x of
      DynTensor.F64 t => DynTensor.F64 (Tensor.permute (t, axes))
    | DynTensor.F32 t => DynTensor.F32 (Tensor.permute (t, axes))
    | DynTensor.F16 t => DynTensor.F16 (Tensor.permute (t, axes))
    | DynTensor.BF16 t => DynTensor.BF16 (Tensor.permute (t, axes))
    | DynTensor.I64 t => DynTensor.I64 (Tensor.permute (t, axes))
    | DynTensor.I32 t => DynTensor.I32 (Tensor.permute (t, axes))
    | DynTensor.I16 t => DynTensor.I16 (Tensor.permute (t, axes))
    | DynTensor.I8 t => DynTensor.I8 (Tensor.permute (t, axes))
    | DynTensor.U64 t => DynTensor.U64 (Tensor.permute (t, axes))
    | DynTensor.U32 t => DynTensor.U32 (Tensor.permute (t, axes))
    | DynTensor.U16 t => DynTensor.U16 (Tensor.permute (t, axes))
    | DynTensor.U8 t => DynTensor.U8 (Tensor.permute (t, axes))
    | DynTensor.Bool t => DynTensor.Bool (Tensor.permute (t, axes))
    | DynTensor.C64 t => DynTensor.C64 (Tensor.permute (t, axes))
    | DynTensor.C128 t => DynTensor.C128 (Tensor.permute (t, axes))
    | _ => E.dtypeError ("OnnxRuntime.Transpose", "unsupported dtype")

  fun dynConcat (ax : int, ds : DynTensor.t list) : DynTensor.t =
    let
      val targetId =
        case ds of
          [] => E.argError ("OnnxRuntime.Concat", "Concat requires at least 1 input")
        | d :: rest =>
            List.foldl (fn (x, acc) =>
              case D.promoteId (acc, DynTensor.dtypeId x) of
                SOME p => p
              | NONE => E.dtypeError ("OnnxRuntime.Concat", "incompatible input dtypes"))
              (DynTensor.dtypeId d) rest
      val castDs = List.map (DynTensor.cast targetId) ds
    in
      case targetId of
        D.F64 => DynTensor.F64 (Tensor.concat {axis = ax} (List.map (DynTensor.unpackExn D.f64) castDs))
      | D.F32 => DynTensor.F32 (Tensor.concat {axis = ax} (List.map (DynTensor.unpackExn D.f32) castDs))
      | D.F16 => DynTensor.F16 (Tensor.concat {axis = ax} (List.map (DynTensor.unpackExn D.f16) castDs))
      | D.BF16 => DynTensor.BF16 (Tensor.concat {axis = ax} (List.map (DynTensor.unpackExn D.bf16) castDs))
      | D.I64 => DynTensor.I64 (Tensor.concat {axis = ax} (List.map (DynTensor.unpackExn D.i64) castDs))
      | D.I32 => DynTensor.I32 (Tensor.concat {axis = ax} (List.map (DynTensor.unpackExn D.i32) castDs))
      | D.I16 => DynTensor.I16 (Tensor.concat {axis = ax} (List.map (DynTensor.unpackExn D.i16) castDs))
      | D.I8 => DynTensor.I8 (Tensor.concat {axis = ax} (List.map (DynTensor.unpackExn D.i8) castDs))
      | D.U64 => DynTensor.U64 (Tensor.concat {axis = ax} (List.map (DynTensor.unpackExn D.u64) castDs))
      | D.U32 => DynTensor.U32 (Tensor.concat {axis = ax} (List.map (DynTensor.unpackExn D.u32) castDs))
      | D.U16 => DynTensor.U16 (Tensor.concat {axis = ax} (List.map (DynTensor.unpackExn D.u16) castDs))
      | D.U8 => DynTensor.U8 (Tensor.concat {axis = ax} (List.map (DynTensor.unpackExn D.u8) castDs))
      | D.Bool => DynTensor.Bool (Tensor.concat {axis = ax} (List.map (DynTensor.unpackExn D.bool) castDs))
      | _ => E.dtypeError ("OnnxRuntime.Concat", "unsupported dtype")
    end

  fun dynSplit (ax : int, sizes : int list, x : DynTensor.t) : DynTensor.t list =
    case x of
      DynTensor.F64 t => List.map DynTensor.F64 (Tensor.split {axis = ax, sizes = sizes} t)
    | DynTensor.F32 t => List.map DynTensor.F32 (Tensor.split {axis = ax, sizes = sizes} t)
    | DynTensor.F16 t => List.map DynTensor.F16 (Tensor.split {axis = ax, sizes = sizes} t)
    | DynTensor.BF16 t => List.map DynTensor.BF16 (Tensor.split {axis = ax, sizes = sizes} t)
    | DynTensor.I64 t => List.map DynTensor.I64 (Tensor.split {axis = ax, sizes = sizes} t)
    | DynTensor.I32 t => List.map DynTensor.I32 (Tensor.split {axis = ax, sizes = sizes} t)
    | DynTensor.I16 t => List.map DynTensor.I16 (Tensor.split {axis = ax, sizes = sizes} t)
    | DynTensor.I8 t => List.map DynTensor.I8 (Tensor.split {axis = ax, sizes = sizes} t)
    | DynTensor.U64 t => List.map DynTensor.U64 (Tensor.split {axis = ax, sizes = sizes} t)
    | DynTensor.U32 t => List.map DynTensor.U32 (Tensor.split {axis = ax, sizes = sizes} t)
    | DynTensor.U16 t => List.map DynTensor.U16 (Tensor.split {axis = ax, sizes = sizes} t)
    | DynTensor.U8 t => List.map DynTensor.U8 (Tensor.split {axis = ax, sizes = sizes} t)
    | DynTensor.Bool t => List.map DynTensor.Bool (Tensor.split {axis = ax, sizes = sizes} t)
    | _ => E.dtypeError ("OnnxRuntime.Split", "unsupported dtype")

  fun dynTake (ax : int, x : DynTensor.t, idx : Tensor.i64) : DynTensor.t =
    let
      val xShp = DynTensor.shape x
      val iShp = Tensor.shape idx
      val outShp = List.take (xShp, ax) @ iShp @ List.drop (xShp, ax + 1)
      val flatIdx = Tensor.reshape (idx, [Tensor.size idx])
      fun doTake (t : 'a Tensor.t, packFn : 'a Tensor.t -> DynTensor.t) =
        let val taken = Tensor.take {axis = SOME ax} (t, flatIdx)
        in packFn (Tensor.reshape (taken, outShp)) end
    in
      case x of
        DynTensor.F64 t => doTake (t, DynTensor.F64)
      | DynTensor.F32 t => doTake (t, DynTensor.F32)
      | DynTensor.F16 t => doTake (t, DynTensor.F16)
      | DynTensor.BF16 t => doTake (t, DynTensor.BF16)
      | DynTensor.I64 t => doTake (t, DynTensor.I64)
      | DynTensor.I32 t => doTake (t, DynTensor.I32)
      | DynTensor.I16 t => doTake (t, DynTensor.I16)
      | DynTensor.I8 t => doTake (t, DynTensor.I8)
      | DynTensor.U64 t => doTake (t, DynTensor.U64)
      | DynTensor.U32 t => doTake (t, DynTensor.U32)
      | DynTensor.U16 t => doTake (t, DynTensor.U16)
      | DynTensor.U8 t => doTake (t, DynTensor.U8)
      | DynTensor.Bool t => doTake (t, DynTensor.Bool)
      | _ => E.dtypeError ("OnnxRuntime.Gather", "unsupported dtype")
    end

  fun dynGatherElements (ax : int, x : DynTensor.t, idx : Tensor.i64) : DynTensor.t =
    case x of
      DynTensor.F64 t => DynTensor.F64 (Tensor.gather {axis = ax} (t, idx))
    | DynTensor.F32 t => DynTensor.F32 (Tensor.gather {axis = ax} (t, idx))
    | DynTensor.F16 t => DynTensor.F16 (Tensor.gather {axis = ax} (t, idx))
    | DynTensor.BF16 t => DynTensor.BF16 (Tensor.gather {axis = ax} (t, idx))
    | DynTensor.I64 t => DynTensor.I64 (Tensor.gather {axis = ax} (t, idx))
    | DynTensor.I32 t => DynTensor.I32 (Tensor.gather {axis = ax} (t, idx))
    | DynTensor.I16 t => DynTensor.I16 (Tensor.gather {axis = ax} (t, idx))
    | DynTensor.I8 t => DynTensor.I8 (Tensor.gather {axis = ax} (t, idx))
    | DynTensor.U64 t => DynTensor.U64 (Tensor.gather {axis = ax} (t, idx))
    | DynTensor.U32 t => DynTensor.U32 (Tensor.gather {axis = ax} (t, idx))
    | DynTensor.U16 t => DynTensor.U16 (Tensor.gather {axis = ax} (t, idx))
    | DynTensor.U8 t => DynTensor.U8 (Tensor.gather {axis = ax} (t, idx))
    | DynTensor.Bool t => DynTensor.Bool (Tensor.gather {axis = ax} (t, idx))
    | _ => E.dtypeError ("OnnxRuntime.GatherElements", "unsupported dtype")

  fun dynScatterElements (ax : int, addMode : bool, dst : DynTensor.t, idx : Tensor.i64, src : DynTensor.t) : DynTensor.t =
    let
      val srcC = DynTensor.cast (DynTensor.dtypeId dst) src
      fun doScat (d, s, p) =
        p (if addMode then Tensor.scatterAdd {axis = ax} {dst = d, index = idx, src = s}
           else Tensor.scatter {axis = ax} {dst = d, index = idx, src = s})
    in
      case (dst, srcC) of
        (DynTensor.F64 d, DynTensor.F64 s) => doScat (d, s, DynTensor.F64)
      | (DynTensor.F32 d, DynTensor.F32 s) => doScat (d, s, DynTensor.F32)
      | (DynTensor.F16 d, DynTensor.F16 s) => doScat (d, s, DynTensor.F16)
      | (DynTensor.BF16 d, DynTensor.BF16 s) => doScat (d, s, DynTensor.BF16)
      | (DynTensor.I64 d, DynTensor.I64 s) => doScat (d, s, DynTensor.I64)
      | (DynTensor.I32 d, DynTensor.I32 s) => doScat (d, s, DynTensor.I32)
      | (DynTensor.I16 d, DynTensor.I16 s) => doScat (d, s, DynTensor.I16)
      | (DynTensor.I8 d, DynTensor.I8 s) => doScat (d, s, DynTensor.I8)
      | (DynTensor.U64 d, DynTensor.U64 s) => doScat (d, s, DynTensor.U64)
      | (DynTensor.U32 d, DynTensor.U32 s) => doScat (d, s, DynTensor.U32)
      | (DynTensor.U16 d, DynTensor.U16 s) => doScat (d, s, DynTensor.U16)
      | (DynTensor.U8 d, DynTensor.U8 s) => doScat (d, s, DynTensor.U8)
      | (DynTensor.Bool d, DynTensor.Bool s) => doScat (d, s, DynTensor.Bool)
      | _ => E.dtypeError ("OnnxRuntime.ScatterElements", "unsupported dtype")
    end

  fun dynTile (x : DynTensor.t, reps : int list) : DynTensor.t =
    case x of
      DynTensor.F64 t => DynTensor.F64 (Tensor.tile (t, reps))
    | DynTensor.F32 t => DynTensor.F32 (Tensor.tile (t, reps))
    | DynTensor.F16 t => DynTensor.F16 (Tensor.tile (t, reps))
    | DynTensor.BF16 t => DynTensor.BF16 (Tensor.tile (t, reps))
    | DynTensor.I64 t => DynTensor.I64 (Tensor.tile (t, reps))
    | DynTensor.I32 t => DynTensor.I32 (Tensor.tile (t, reps))
    | DynTensor.I16 t => DynTensor.I16 (Tensor.tile (t, reps))
    | DynTensor.I8 t => DynTensor.I8 (Tensor.tile (t, reps))
    | DynTensor.U64 t => DynTensor.U64 (Tensor.tile (t, reps))
    | DynTensor.U32 t => DynTensor.U32 (Tensor.tile (t, reps))
    | DynTensor.U16 t => DynTensor.U16 (Tensor.tile (t, reps))
    | DynTensor.U8 t => DynTensor.U8 (Tensor.tile (t, reps))
    | DynTensor.Bool t => DynTensor.Bool (Tensor.tile (t, reps))
    | _ => E.dtypeError ("OnnxRuntime.Tile", "unsupported dtype")

  fun dynBroadcastTo (x : DynTensor.t, shp : int list) : DynTensor.t =
    case x of
      DynTensor.F64 t => DynTensor.F64 (Tensor.broadcastTo (t, shp))
    | DynTensor.F32 t => DynTensor.F32 (Tensor.broadcastTo (t, shp))
    | DynTensor.F16 t => DynTensor.F16 (Tensor.broadcastTo (t, shp))
    | DynTensor.BF16 t => DynTensor.BF16 (Tensor.broadcastTo (t, shp))
    | DynTensor.I64 t => DynTensor.I64 (Tensor.broadcastTo (t, shp))
    | DynTensor.I32 t => DynTensor.I32 (Tensor.broadcastTo (t, shp))
    | DynTensor.I16 t => DynTensor.I16 (Tensor.broadcastTo (t, shp))
    | DynTensor.I8 t => DynTensor.I8 (Tensor.broadcastTo (t, shp))
    | DynTensor.U64 t => DynTensor.U64 (Tensor.broadcastTo (t, shp))
    | DynTensor.U32 t => DynTensor.U32 (Tensor.broadcastTo (t, shp))
    | DynTensor.U16 t => DynTensor.U16 (Tensor.broadcastTo (t, shp))
    | DynTensor.U8 t => DynTensor.U8 (Tensor.broadcastTo (t, shp))
    | DynTensor.Bool t => DynTensor.Bool (Tensor.broadcastTo (t, shp))
    | _ => E.dtypeError ("OnnxRuntime.Expand", "unsupported dtype")

  fun dynPad (mode : string, widths : (int * int) list, cvalOpt : DynTensor.t option, x : DynTensor.t) : DynTensor.t =
    let
      val opName = "OnnxRuntime.Pad"
      fun cReal () = case cvalOpt of SOME d => dynSingleReal (opName, d) | NONE => 0.0
      fun cInt () = case cvalOpt of SOME d => dynSingleIntInf (opName, d) | NONE => IntInf.fromInt 0
      fun padT (cVal : 'a, t : 'a Tensor.t, packFn) =
        packFn (case mode of
          "constant" => Tensor.padConstant {widths = widths, value = cVal} t
        | "reflect" => Tensor.padReflect {widths = widths} t
        | "edge" => Tensor.padEdge {widths = widths} t
        | "wrap" => Tensor.padWrap {widths = widths} t
        | _ => E.argError (opName, "unsupported Pad mode '" ^ mode ^ "'"))
      fun convInt (f : IntInf.int -> 'a) : 'a =
        f (cInt ()) handle Overflow => E.argError (opName, "Pad constant value out of target integer range")
      val maxU64 = IntInf.- (IntInf.pow (IntInf.fromInt 2, 64), IntInf.fromInt 1)
      val maxU32 = IntInf.- (IntInf.pow (IntInf.fromInt 2, 32), IntInf.fromInt 1)
      fun convUint (maxV : IntInf.int, f : IntInf.int -> 'a) : 'a =
        let val z = cInt ()
        in
          if IntInf.< (z, IntInf.fromInt 0) orelse IntInf.> (z, maxV) then
            E.argError (opName, "Pad constant value out of target unsigned integer range")
          else f z
        end
    in
      case x of
        DynTensor.F64 t => padT (cReal (), t, DynTensor.F64)
      | DynTensor.F32 t => padT (Real32.fromLarge IEEEReal.TO_NEAREST (cReal ()), t, DynTensor.F32)
      | DynTensor.F16 t => padT (D.Float16.fromReal (cReal ()), t, DynTensor.F16)
      | DynTensor.BF16 t => padT (D.BFloat16.fromReal (cReal ()), t, DynTensor.BF16)
      | DynTensor.I64 t => padT (convInt Int64.fromLarge, t, DynTensor.I64)
      | DynTensor.I32 t => padT (convInt Int32.fromLarge, t, DynTensor.I32)
      | DynTensor.I16 t => padT (convInt Int16.fromLarge, t, DynTensor.I16)
      | DynTensor.I8 t => padT (convInt Int8.fromLarge, t, DynTensor.I8)
      | DynTensor.U64 t => padT (convUint (maxU64, Word64.fromLargeInt), t, DynTensor.U64)
      | DynTensor.U32 t => padT (convUint (maxU32, Word32.fromLargeInt), t, DynTensor.U32)
      | DynTensor.U16 t => padT (convUint (IntInf.fromInt 65535, Word16.fromLargeInt), t, DynTensor.U16)
      | DynTensor.U8 t => padT (convUint (IntInf.fromInt 255, Word8.fromLargeInt), t, DynTensor.U8)
      | DynTensor.Bool t => padT (not (Real.== (cReal (), 0.0)), t, DynTensor.Bool)
      | _ => E.dtypeError (opName, "unsupported dtype")
    end

  fun dynTrilu (upper : bool, k : int, x : DynTensor.t) : DynTensor.t =
    let fun f t = if upper then Tensor.triu (t, k) else Tensor.tril (t, k)
    in
      case x of
        DynTensor.F64 t => DynTensor.F64 (f t)
      | DynTensor.F32 t => DynTensor.F32 (f t)
      | DynTensor.F16 t => DynTensor.F16 (f t)
      | DynTensor.BF16 t => DynTensor.BF16 (f t)
      | DynTensor.I64 t => DynTensor.I64 (f t)
      | DynTensor.I32 t => DynTensor.I32 (f t)
      | DynTensor.I16 t => DynTensor.I16 (f t)
      | DynTensor.I8 t => DynTensor.I8 (f t)
      | DynTensor.U64 t => DynTensor.U64 (f t)
      | DynTensor.U32 t => DynTensor.U32 (f t)
      | DynTensor.U16 t => DynTensor.U16 (f t)
      | DynTensor.U8 t => DynTensor.U8 (f t)
      | DynTensor.Bool t => DynTensor.Bool (f t)
      | _ => E.dtypeError ("OnnxRuntime.Trilu", "unsupported dtype")
    end

  fun dynFlip (ax : int, x : DynTensor.t) : DynTensor.t =
    case x of
      DynTensor.F64 t => DynTensor.F64 (Tensor.flip (t, [ax]))
    | DynTensor.F32 t => DynTensor.F32 (Tensor.flip (t, [ax]))
    | DynTensor.F16 t => DynTensor.F16 (Tensor.flip (t, [ax]))
    | DynTensor.BF16 t => DynTensor.BF16 (Tensor.flip (t, [ax]))
    | DynTensor.I64 t => DynTensor.I64 (Tensor.flip (t, [ax]))
    | DynTensor.I32 t => DynTensor.I32 (Tensor.flip (t, [ax]))
    | DynTensor.I16 t => DynTensor.I16 (Tensor.flip (t, [ax]))
    | DynTensor.I8 t => DynTensor.I8 (Tensor.flip (t, [ax]))
    | DynTensor.U64 t => DynTensor.U64 (Tensor.flip (t, [ax]))
    | DynTensor.U32 t => DynTensor.U32 (Tensor.flip (t, [ax]))
    | DynTensor.U16 t => DynTensor.U16 (Tensor.flip (t, [ax]))
    | DynTensor.U8 t => DynTensor.U8 (Tensor.flip (t, [ax]))
    | DynTensor.Bool t => DynTensor.Bool (Tensor.flip (t, [ax]))
    | _ => E.dtypeError ("OnnxRuntime.Flip", "unsupported dtype")

  (* ---- Conv / Pool Helpers ---- *)

  fun computeOnnxPads (inDims : int list, kernels : int list, strides : int list,
                       dilations : int list, explicitPads : int list option,
                       autoPad : string) : (int * int) list =
    let
      val opName = "OnnxRuntime.ConvPad"
      val rank = List.length inDims
      fun nthOr (xs, i, d) = if i < List.length xs then List.nth (xs, i) else d
    in
      if autoPad = "SAME_UPPER" orelse autoPad = "SAME_LOWER" then
        List.tabulate (rank, fn i =>
          let
            val n = List.nth (inDims, i)
            val s = nthOr (strides, i, 1)
            val k = nthOr (kernels, i, 1)
            val d = nthOr (dilations, i, 1)
            val () =
              if s <= 0 orelse k <= 0 orelse d <= 0 then
                E.argError (opName, "stride, kernel, and dilation must be positive")
              else ()
            val effK = d * (k - 1) + 1
            val outN = (n + s - 1) div s
            val totalPad = Int.max (0, (outN - 1) * s + effK - n)
            val p1 = totalPad div 2
            val p2 = totalPad - p1
          in
            if autoPad = "SAME_UPPER" then (p1, p2) else (p2, p1)
          end)
      else if autoPad = "VALID" then
        List.tabulate (rank, fn _ => (0, 0))
      else
        case explicitPads of
          NONE => List.tabulate (rank, fn _ => (0, 0))
        | SOME ps =>
            List.tabulate (rank, fn i =>
              let
                val pB = nthOr (ps, i, 0)
                val pE = nthOr (ps, rank + i, 0)
              in
                if pB < 0 orelse pE < 0 then
                  E.argError (opName, "negative padding is not supported")
                else (pB, pE)
              end)
    end

  fun evalConvTyped (lim : L.limits, dt : 'a D.dtype, attrs : Onnx.attribute list,
                     x : 'a Tensor.t, w : 'a Tensor.t, bOpt : 'a Tensor.t option)
    : 'a Tensor.t =
    let
      val opName = "OnnxRuntime.Conv"
      val xShp = Tensor.shape x
      val wShp = Tensor.shape w
      val groups = getAttrInt (attrs, "group", 1)
      val autoPad = getAttrString (attrs, "auto_pad", "NOTSET")
      val explicitPads = getAttrInts (attrs, "pads")
      val (nBatch, cIn, spIn) =
        case xShp of
          n :: c :: sp => (n, c, sp)
        | _ => E.shapeError (opName, "Conv expects rank >= 3 input [N, C, ...]")
      val (cOut, cInG, spK) =
        case wShp of
          co :: cig :: sk => (co, cig, sk)
        | _ => E.shapeError (opName, "Conv expects rank >= 3 weight")
      val spRank = List.length spIn
      val () =
        if groups <= 0 then E.argError (opName, "Conv group must be positive")
        else if List.length spK <> spRank orelse cIn mod groups <> 0
           orelse cOut mod groups <> 0 orelse cIn div groups <> cInG then
          E.shapeError (opName, "Conv channel/spatial shape mismatch")
        else if not (List.all (fn k => k > 0) spK) then
          E.shapeError (opName, "Conv kernel dimensions must be positive")
        else ()
      val strides =
        case getAttrInts (attrs, "strides") of
          SOME s => s
        | NONE => List.tabulate (spRank, fn _ => 1)
      val dilations =
        case getAttrInts (attrs, "dilations") of
          SOME d => d
        | NONE => List.tabulate (spRank, fn _ => 1)
      val () =
        if List.length strides <> spRank orelse not (List.all (fn s => s > 0) strides) then
          E.argError (opName, "Conv strides must match spatial rank and be positive")
        else if List.length dilations <> spRank orelse not (List.all (fn d => d > 0) dilations) then
          E.argError (opName, "Conv dilations must match spatial rank and be positive")
        else ()
      val padPairs = computeOnnxPads (spIn, spK, strides, dilations, explicitPads, autoPad)
      val elemBytes = dtypeByteSize (D.id dt)
      val paddedSpInf =
        List.tabulate (spRank, fn i =>
          let val (pB, pE) = List.nth (padPairs, i)
          in IntInf.+ (IntInf.fromInt (List.nth (spIn, i)), IntInf.+ (IntInf.fromInt pB, IntInf.fromInt pE)) end)
      val _ = validateShapeInf (opName, lim, IntInf.fromInt nBatch :: IntInf.fromInt cIn :: paddedSpInf, elemBytes)
      val outSpatialInf =
        List.tabulate (spRank, fn i =>
          let
            val n = IntInf.fromInt (List.nth (spIn, i))
            val (pB, pE) = List.nth (padPairs, i)
            val s = IntInf.fromInt (List.nth (strides, i))
            val d = IntInf.fromInt (List.nth (dilations, i))
            val k = IntInf.fromInt (List.nth (spK, i))
            val effK = IntInf.+ (IntInf.* (d, IntInf.- (k, IntInf.fromInt 1)), IntInf.fromInt 1)
            val num = IntInf.- (IntInf.+ (n, IntInf.+ (IntInf.fromInt pB, IntInf.fromInt pE)), effK)
          in
            if IntInf.< (num, IntInf.fromInt 0) then
              E.shapeError (opName, "Conv kernel exceeds padded input spatial size")
            else
              IntInf.+ (IntInf.div (num, s), IntInf.fromInt 1)
          end)
      val _ = validateShapeInf (opName, lim, IntInf.fromInt nBatch :: IntInf.fromInt cOut :: outSpatialInf, elemBytes)
      val symPads = List.all (fn (a, b) => a = b) padPairs
      val zeroVal = Tensor.item (Tensor.cast dt (Tensor.scalar D.f64 0.0))
      val xPadded =
        if symPads then x
        else
          let val widths = (0, 0) :: (0, 0) :: padPairs
          in Tensor.padConstant {widths = widths, value = zeroVal} x end
      val usePads =
        if symPads then List.map #1 padPairs
        else List.tabulate (spRank, fn _ => 0)
    in
      case (spRank, strides, usePads, dilations) of
        (1, [s0], [p0], [d0]) =>
          NnOps.conv1d {stride = s0, padding = p0, dilation = d0, groups = groups} (xPadded, w, bOpt)
      | (2, [s0, s1], [p0, p1], [d0, d1]) =>
          NnOps.conv2d {stride = (s0, s1), padding = (p0, p1), dilation = (d0, d1), groups = groups}
            (xPadded, w, bOpt)
      | (3, [s0, s1, s2], [p0, p1, p2], [d0, d1, d2]) =>
          let
            val mPerG = cOut div groups
            val kFlat = cInG * prodShape spK
            val outSpatial = List.map IntInf.toInt outSpatialInf
            val im2col3d =
              case spK of
                [k0, k1, k2] =>
                  Tensor.im2col3d {kernel = (k0, k1, k2), stride = (s0, s1, s2),
                                   padding = (p0, p1, p2), dilation = (d0, d1, d2)}
              | _ => E.unsupportedError (opName, "Conv3D attribute mismatch")
            val oneVal = Tensor.item (Tensor.cast dt (Tensor.scalar D.f64 1.0))
            val xGroups = Tensor.split {axis = 1, sizes = List.tabulate (groups, fn _ => cInG)} xPadded
            val wGroups = Tensor.split {axis = 0, sizes = List.tabulate (groups, fn _ => mPerG)} w
            val yGroups =
              ListPair.map (fn (xg, wg) =>
                let
                  val cols = im2col3d xg
                  val w2 = Tensor.reshape (wg, [mPerG, kFlat])
                  val batchOuts =
                    List.tabulate (nBatch, fn b =>
                      let
                        val cb = Tensor.slice (cols, [Tensor.Idx b, Tensor.All, Tensor.All])
                      in
                        Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans,
                                   alpha = oneVal, a = w2, b = cb, beta = zeroVal, c = NONE}
                      end)
                  val stacked = Tensor.stack {axis = 0} batchOuts
                in
                  Tensor.reshape (stacked, nBatch :: mPerG :: outSpatial)
                end) (xGroups, wGroups)
            val yOut = if groups = 1 then List.hd yGroups else Tensor.concat {axis = 1} yGroups
          in
            case bOpt of
              NONE => yOut
            | SOME b =>
                let val bShp = 1 :: cOut :: List.tabulate (spRank, fn _ => 1)
                in Tensor.add (yOut, Tensor.reshape (b, bShp)) end
          end
      | _ => E.unsupportedError (opName, "Conv supports 1D, 2D, and 3D spatial ranks")
    end

  fun evalConvF64 (lim : L.limits, attrs : Onnx.attribute list, x : Tensor.f64, w : Tensor.f64, bOpt : Tensor.f64 option)
    : Tensor.f64 =
    evalConvTyped (lim, D.f64, attrs, x, w, bOpt)

  fun evalConvTransposeF64 (lim : L.limits, attrs : Onnx.attribute list, x : Tensor.f64, w : Tensor.f64, bOpt : Tensor.f64 option)
    : Tensor.f64 =
    let
      val opName = "OnnxRuntime.ConvTranspose"
      val xShp = Tensor.shape x
      val wShp = Tensor.shape w
      val groups = getAttrInt (attrs, "group", 1)
      val autoPad = getAttrString (attrs, "auto_pad", "NOTSET")
      val explicitPads = getAttrInts (attrs, "pads")
      val outputShapeAttr = getAttrInts (attrs, "output_shape")
      val (nBatch, cIn, spIn) =
        case xShp of
          n :: c :: sp => (n, c, sp)
        | _ => E.shapeError (opName, "ConvTranspose expects rank >= 3 input")
      val (wCIn, mPerG, spK) =
        case wShp of
          ci :: mg :: sk => (ci, mg, sk)
        | _ => E.shapeError (opName, "ConvTranspose expects rank >= 3 weight")
      val spRank = List.length spIn
      val () =
        if groups <= 0 then E.argError (opName, "ConvTranspose group must be positive")
        else if List.length spK <> spRank orelse wCIn <> cIn orelse cIn mod groups <> 0 then
          E.shapeError (opName, "ConvTranspose channel/spatial mismatch")
        else if not (List.all (fn k => k > 0) spK) then
          E.shapeError (opName, "ConvTranspose kernel dimensions must be positive")
        else ()
      val cInG = cIn div groups
      val cOut = mPerG * groups
      val strides = Option.getOpt (getAttrInts (attrs, "strides"), List.tabulate (spRank, fn _ => 1))
      val dilations = Option.getOpt (getAttrInts (attrs, "dilations"), List.tabulate (spRank, fn _ => 1))
      val outPads = Option.getOpt (getAttrInts (attrs, "output_padding"), List.tabulate (spRank, fn _ => 0))
      val () =
        if List.length strides <> spRank orelse not (List.all (fn s => s > 0) strides) then
          E.argError (opName, "ConvTranspose strides must match spatial rank and be positive")
        else if List.length dilations <> spRank orelse not (List.all (fn d => d > 0) dilations) then
          E.argError (opName, "ConvTranspose dilations must match spatial rank and be positive")
        else if List.length outPads <> spRank orelse not (List.all (fn opd => opd >= 0) outPads) then
          E.argError (opName, "ConvTranspose output_padding must match spatial rank and be non-negative")
        else ()
      val kFlat = mPerG * prodShape spK

      val outSpatialUnpaddedInf =
        List.tabulate (spRank, fn i =>
          let
            val n = IntInf.fromInt (List.nth (spIn, i))
            val s = IntInf.fromInt (List.nth (strides, i))
            val k = IntInf.fromInt (List.nth (spK, i))
            val d = IntInf.fromInt (List.nth (dilations, i))
            val opad = IntInf.fromInt (List.nth (outPads, i))
          in
            if IntInf.<= (n, IntInf.fromInt 0) then IntInf.fromInt 0
            else IntInf.+ (IntInf.+ (IntInf.* (IntInf.- (n, IntInf.fromInt 1), s),
                                     IntInf.+ (IntInf.* (d, IntInf.- (k, IntInf.fromInt 1)), IntInf.fromInt 1)),
                           opad)
          end)
      val outSpatialUnpaddedFull =
        validateShapeInf (opName, lim, IntInf.fromInt nBatch :: IntInf.fromInt cOut :: outSpatialUnpaddedInf, 8)
      val outSpatialUnpadded = List.drop (outSpatialUnpaddedFull, 2)

      val targetOutSpOpt =
        case outputShapeAttr of
          NONE => NONE
        | SOME os =>
            if List.length os = spRank then SOME os
            else if List.length os = spRank + 2 then SOME (List.drop (os, 2))
            else E.shapeError (opName, "ConvTranspose output_shape rank mismatch")

      val padPairs =
        case targetOutSpOpt of
          SOME targetSp =>
            List.tabulate (spRank, fn i =>
              let
                val u = List.nth (outSpatialUnpadded, i)
                val outT = List.nth (targetSp, i)
                val tp = u - outT
                val () = if tp < 0 then E.shapeError (opName, "ConvTranspose output_shape exceeds unpadded extent") else ()
                val p1 = tp div 2
                val p2 = tp - p1
              in
                if autoPad = "SAME_UPPER" then (p1, p2) else (p2, p1)
              end)
        | NONE =>
            if autoPad = "SAME_UPPER" orelse autoPad = "SAME_LOWER" then
              List.tabulate (spRank, fn i =>
                let
                  val n = List.nth (spIn, i)
                  val s = List.nth (strides, i)
                  val u = List.nth (outSpatialUnpadded, i)
                  val targetOut = n * s
                  val tp = Int.max (0, u - targetOut)
                  val p1 = tp div 2
                  val p2 = tp - p1
                in
                  if autoPad = "SAME_UPPER" then (p1, p2) else (p2, p1)
                end)
            else if autoPad = "VALID" then
              List.tabulate (spRank, fn _ => (0, 0))
            else
              case explicitPads of
                NONE => List.tabulate (spRank, fn _ => (0, 0))
              | SOME ps =>
                  if List.length ps <> 2 * spRank then
                    E.argError (opName, "ConvTranspose pads length must equal 2 * spatial rank")
                  else
                    List.tabulate (spRank, fn i =>
                      let
                        val pB = List.nth (ps, i)
                        val pE = List.nth (ps, spRank + i)
                      in
                        if pB < 0 orelse pE < 0 then
                          E.argError (opName, "ConvTranspose pads must be non-negative")
                        else (pB, pE)
                      end)

      val () =
        ListPair.app (fn ((pB, pE), u) =>
          if pB + pE > u then
            E.shapeError (opName, "ConvTranspose pads exceed unpadded output extent")
          else ()) (padPairs, outSpatialUnpadded)

      fun col2imND (cols : Tensor.f64) : Tensor.f64 =
        case (spRank, outSpatialUnpadded, spK, strides, dilations) of
          (1, [u0], [k0], [s0], [d0]) =>
            Tensor.col2im1d {outputLen = u0, kernel = k0, stride = s0, padding = 0, dilation = d0} cols
        | (2, [u0, u1], [k0, k1], [s0, s1], [d0, d1]) =>
            Tensor.col2im {outputSize = (u0, u1), kernel = (k0, k1), stride = (s0, s1), padding = (0, 0), dilation = (d0, d1)} cols
        | (3, [u0, u1, u2], [k0, k1, k2], [s0, s1, s2], [d0, d1, d2]) =>
            Tensor.col2im3d {outputSize = (u0, u1, u2), kernel = (k0, k1, k2), stride = (s0, s1, s2), padding = (0, 0, 0), dilation = (d0, d1, d2)} cols
        | _ => E.unsupportedError (opName, "ConvTranspose supports 1D, 2D, and 3D spatial ranks")

      val lIn = prodShape spIn
      val xGroups = Tensor.split {axis = 1, sizes = List.tabulate (groups, fn _ => cInG)} x
      val wGroups = Tensor.split {axis = 0, sizes = List.tabulate (groups, fn _ => cInG)} w
      val yGroups =
        ListPair.map (fn (xg, wg) =>
          let
            val w2 = Tensor.reshape (wg, [cInG, kFlat])
            val batchCols =
              List.tabulate (nBatch, fn b =>
                let
                  val xb = Tensor.reshape (Tensor.slice (xg, [Tensor.Idx b, Tensor.Ellipsis]), [cInG, lIn])
                in
                  Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans,
                             alpha = 1.0, a = w2, b = xb, beta = 0.0, c = NONE}
                end)
            val cols = Tensor.stack {axis = 0} batchCols (* [N, kFlat, lIn] *)
            val fullOut = col2imND cols
            val sliceItems =
              Tensor.All :: Tensor.All ::
              ListPair.map (fn ((pB, pE), u) =>
                Tensor.Range {start = SOME pB, stop = SOME (u - pE), step = SOME 1})
                (padPairs, outSpatialUnpadded)
          in
            Tensor.contiguous (Tensor.slice (fullOut, sliceItems))
          end) (xGroups, wGroups)
      val yOut = if groups = 1 then List.hd yGroups else Tensor.concat {axis = 1} yGroups
    in
      case bOpt of
        NONE => yOut
      | SOME b =>
          let val bShp = 1 :: cOut :: List.tabulate (spRank, fn _ => 1)
          in Tensor.add (yOut, Tensor.reshape (b, bShp)) end
    end

  fun evalPool (lim : L.limits, opName : string, mode : string, attrs : Onnx.attribute list, xDyn : DynTensor.t)
    : DynTensor.t list =
    let
      val (xVals, xShp, did) = dynToReals (opName, xDyn)
      val xVec = Vector.fromList xVals
      val (nBatch, cIn, spIn) =
        case xShp of
          n :: c :: sp => (n, c, sp)
        | _ => E.shapeError (opName, "Pool expects rank >= 3 input [N, C, ...]")
      val spRank = List.length spIn
      val ks =
        case getAttrInts (attrs, "kernel_shape") of
          SOME k => k
        | NONE => E.argError (opName, "Pool requires kernel_shape attribute")
      val strides = Option.getOpt (getAttrInts (attrs, "strides"), List.tabulate (spRank, fn _ => 1))
      val dilations = Option.getOpt (getAttrInts (attrs, "dilations"), List.tabulate (spRank, fn _ => 1))
      val () =
        if List.length ks <> spRank orelse not (List.all (fn k => k > 0) ks) then
          E.argError (opName, "Pool kernel_shape must match spatial rank and be positive")
        else if List.length strides <> spRank orelse not (List.all (fn s => s > 0) strides) then
          E.argError (opName, "Pool strides must match spatial rank and be positive")
        else if List.length dilations <> spRank orelse not (List.all (fn d => d > 0) dilations) then
          E.argError (opName, "Pool dilations must match spatial rank and be positive")
        else ()
      val ceilMode = getAttrInt (attrs, "ceil_mode", 0) <> 0
      val countIncPad = getAttrInt (attrs, "count_include_pad", 0) <> 0
      val pInt = getAttrInt (attrs, "p", 2)
      val () =
        if mode = "lp" andalso pInt <= 0 then
          E.argError (opName, "LpPool p must be positive")
        else ()
      val pNorm = Real.fromInt pInt
      val autoPad = getAttrString (attrs, "auto_pad", "NOTSET")
      val explicitPads = getAttrInts (attrs, "pads")
      val padPairs = computeOnnxPads (spIn, ks, strides, dilations, explicitPads, autoPad)
      val outSpInf =
        List.tabulate (spRank, fn i =>
          let
            val n = IntInf.fromInt (List.nth (spIn, i))
            val (pB, pE) = List.nth (padPairs, i)
            val s = IntInf.fromInt (List.nth (strides, i))
            val d = IntInf.fromInt (List.nth (dilations, i))
            val k = IntInf.fromInt (List.nth (ks, i))
            val effK = IntInf.+ (IntInf.* (d, IntInf.- (k, IntInf.fromInt 1)), IntInf.fromInt 1)
            val num = IntInf.- (IntInf.+ (n, IntInf.+ (IntInf.fromInt pB, IntInf.fromInt pE)), effK)
          in
            if IntInf.< (num, IntInf.fromInt 0) then
              E.shapeError (opName, "Pool kernel exceeds padded input spatial size")
            else if ceilMode then
              let
                val o1 = IntInf.+ (IntInf.div (IntInf.+ (num, IntInf.- (s, IntInf.fromInt 1)), s), IntInf.fromInt 1)
              in
                if IntInf.>= (IntInf.* (IntInf.- (o1, IntInf.fromInt 1), s), IntInf.+ (n, IntInf.fromInt pB)) then
                  IntInf.- (o1, IntInf.fromInt 1)
                else o1
              end
            else IntInf.+ (IntInf.div (num, s), IntInf.fromInt 1)
          end)
      val outShp = validateShapeInf (opName, lim, IntInf.fromInt nBatch :: IntInf.fromInt cIn :: outSpInf, 8)
      val outSp = List.drop (outShp, 2)
      val inSpatialStride = prodShape spIn
      val outSpatialStride = prodShape outSp
      val totalOut = nBatch * cIn * outSpatialStride
      val outArr = RealArray.array (totalOut, 0.0)
      val idxArr = Array.array (totalOut, Int64.fromInt 0)

      fun spStrides [] = []
        | spStrides [_] = [1]
        | spStrides (_ :: rest) =
            let val rs = spStrides rest
            in (List.hd rest * List.hd rs) :: rs end
      val inSpStr = Vector.fromList (spStrides spIn)
      val outSpStr = Vector.fromList (spStrides outSp)
      val ksV = Vector.fromList ks
      val strV = Vector.fromList strides
      val dilV = Vector.fromList dilations
      val padV = Vector.fromList padPairs
      val inSpV = Vector.fromList spIn
      val outSpV = Vector.fromList outSp

      fun decodeCoords (lin : int, str : int vector) : int list =
        let
          fun loop (d, rem) =
            if d >= Vector.length str then []
            else
              let val s = Vector.sub (str, d)
              in (rem div s) :: loop (d + 1, rem mod s) end
        in
          loop (0, lin)
        end

      fun evalNC (b : int, c : int) =
        let
          val inBase = (b * cIn + c) * inSpatialStride
          val outBase = (b * cIn + c) * outSpatialStride
          fun evalPos outLin =
            if outLin >= outSpatialStride then ()
            else
              let
                val outCoords = decodeCoords (outLin, outSpStr)
                val bestVal = ref (if mode = "max" then Real.negInf else 0.0)
                val bestIdx = ref 0
                val count = ref 0
                fun walkKernel (d, inOff, inBounds) =
                  if d >= spRank then
                    if inBounds then
                      let
                        val flatIn = inBase + inOff
                        val v = Vector.sub (xVec, flatIn)
                      in
                        count := !count + 1;
                        if mode = "max" then
                          if !count = 1 orelse v > !bestVal then (bestVal := v; bestIdx := flatIn) else ()
                        else if mode = "avg" then
                          bestVal := !bestVal + v
                        else
                          bestVal := !bestVal + Math.pow (Real.abs v, pNorm)
                      end
                    else
                      if mode = "avg" andalso countIncPad then count := !count + 1 else ()
                  else
                    let
                      val oc = List.nth (outCoords, d)
                      val st = Vector.sub (strV, d)
                      val (pB, _) = Vector.sub (padV, d)
                      val dl = Vector.sub (dilV, d)
                      val kd = Vector.sub (ksV, d)
                      val dimLen = Vector.sub (inSpV, d)
                      val inStr = Vector.sub (inSpStr, d)
                      fun loopK ki =
                        if ki >= kd then ()
                        else
                          let
                            val ic = oc * st - pB + ki * dl
                            val ok = inBounds andalso ic >= 0 andalso ic < dimLen
                            val off' = if ok then inOff + ic * inStr else inOff
                          in
                            walkKernel (d + 1, off', ok);
                            loopK (ki + 1)
                          end
                    in
                      loopK 0
                    end
                val () = walkKernel (0, 0, true)
                val resVal =
                  if mode = "max" then (if !count = 0 then 0.0 else !bestVal)
                  else if mode = "avg" then
                    if !count = 0 then 0.0 else !bestVal / Real.fromInt (!count)
                  else
                    Math.pow (!bestVal, 1.0 / pNorm)
              in
                RealArray.update (outArr, outBase + outLin, resVal);
                Array.update (idxArr, outBase + outLin, Int64.fromInt (!bestIdx));
                evalPos (outLin + 1)
              end
        in
          evalPos 0
        end

      val () =
        let
          fun loopB b =
            if b >= nBatch then ()
            else
              let fun loopC c = if c >= cIn then () else (evalNC (b, c); loopC (c + 1))
              in loopC 0; loopB (b + 1) end
        in loopB 0 end
      val outF64 = Tensor.fromRealVector (outShp, RealArray.vector outArr)
      val outDyn = fromF64ToId (did, outF64)
      val idxT = DynTensor.I64 (Tensor.fromList D.i64 (outShp, Array.foldr op :: [] idxArr))
    in
      if mode = "max" then [outDyn, idxT] else [outDyn]
    end

  (* ---- Spatial Resize & GridSample ---- *)

  fun evalResize (lim : L.limits, attrs : Onnx.attribute list, ins : DynTensor.t option list) : DynTensor.t =
    let
      val opName = "OnnxRuntime.Resize"
      val xDyn =
        case ins of
          SOME d :: _ => d
        | _ => E.argError (opName, "Resize requires input X")
      val (xVals, xShp, did) = dynToReals (opName, xDyn)
      val rk = List.length xShp
      val mode = getAttrString (attrs, "mode", "nearest")
      val coordMode = getAttrString (attrs, "coordinate_transformation_mode", "half_pixel")
      val nearestMode = getAttrString (attrs, "nearest_mode", "round_prefer_floor")

      val scalesOpt =
        if List.length ins >= 3 then
          case List.nth (ins, 2) of
            SOME d =>
              if DynTensor.size d = rk then SOME (#1 (dynToReals (opName, d)))
              else NONE
          | NONE => NONE
        else NONE
      val sizesOpt =
        if List.length ins >= 4 then
          case List.nth (ins, 3) of
            SOME d =>
              if DynTensor.size d = rk then SOME (dynToIntInfs (opName, d))
              else NONE
          | NONE => NONE
        else NONE

      val maxDimReal = Real.fromLargeInt (IntInf.max (IntInf.fromInt 1, #maxElements lim))
      val outShpInf =
        case sizesOpt of
          SOME sz => sz
        | NONE =>
            (case scalesOpt of
               SOME scs =>
                 ListPair.map (fn (d, s) =>
                   if not (Real.isFinite s) orelse s < 0.0 then
                     E.argError (opName, "Resize scale must be finite and non-negative")
                   else
                     let val prod = Real.fromInt d * s
                     in
                       if not (Real.isFinite prod) orelse prod > maxDimReal then
                         E.limitError (opName, "Resize output dimension exceeds maxElements")
                       else
                         Real.toLargeInt IEEEReal.TO_NEGINF prod
                     end) (xShp, scs)
             | NONE => E.argError (opName, "Resize requires either scales or sizes input"))
      val outShp = validateShapeInf (opName, lim, outShpInf, 8)
      val effScales =
        case scalesOpt of
          SOME scs => scs
        | NONE =>
            ListPair.map (fn (d, oD) =>
              if d = 0 then
                if oD = 0 then 1.0
                else E.shapeError (opName, "cannot resize zero-length input dimension to non-zero")
              else Real.fromInt oD / Real.fromInt d) (xShp, outShp)
      val outTotal = prodShape outShp
    in
      if outTotal = 0 then
        fromF64ToId (did, Tensor.fromRealVector (outShp, RealVector.fromList []))
      else
        let
          val () =
            ListPair.app (fn (d, s) =>
              if d <= 0 then E.shapeError (opName, "cannot resize empty input tensor to non-empty output")
              else if not (Real.isFinite s) orelse s <= 0.0 then
                E.argError (opName, "Resize effective scale must be positive and finite")
              else ()) (xShp, effScales)

          fun mapCoord (outIdx : int, inLen : int, outLen : int, scale : real) : real =
            let val oi = Real.fromInt outIdx
            in
              if coordMode = "align_corners" then
                if outLen <= 1 then 0.0
                else oi * Real.fromInt (inLen - 1) / Real.fromInt (outLen - 1)
              else if coordMode = "asymmetric" then
                oi / scale
              else if coordMode = "pytorch_half_pixel" then
                if outLen <= 1 then 0.0 else (oi + 0.5) / scale - 0.5
              else
                (oi + 0.5) / scale - 0.5
            end

          fun clampIdx (i : int, len : int) : int =
            if i < 0 then 0 else if i >= len then len - 1 else i

          fun roundNearestClamped (c : real, len : int) : int =
            if not (Real.isFinite c) then 0
            else if c <= ~1.0 then 0
            else if c >= Real.fromInt len then len - 1
            else
              let
                val idx =
                  if nearestMode = "floor" then Real.floor c
                  else if nearestMode = "ceil" then Real.ceil c
                  else if nearestMode = "round_prefer_ceil" then Real.floor (c + 0.5)
                  else Real.ceil (c - 0.5)
              in clampIdx (idx, len) end

          val xVec = Vector.fromList xVals
          fun cStrides [] = []
            | cStrides [_] = [1]
            | cStrides (_ :: r) = let val rs = cStrides r in (List.hd r * List.hd rs) :: rs end
          val inStr = Vector.fromList (cStrides xShp)
          val outStr = Vector.fromList (cStrides outShp)
          val outArr = RealArray.array (outTotal, 0.0)

          fun cubicWeight (s : real) : real * real * real * real =
            let
              val a = ~0.75
              val w0 = ((a * (s + 1.0) - 5.0 * a) * (s + 1.0) + 8.0 * a) * (s + 1.0) - 4.0 * a
              val w1 = ((a + 2.0) * s - (a + 3.0)) * s * s + 1.0
              val s1 = 1.0 - s
              val w2 = ((a + 2.0) * s1 - (a + 3.0)) * s1 * s1 + 1.0
              val w3 = 1.0 - w0 - w1 - w2
            in (w0, w1, w2, w3) end

          fun interpLinear (coords : real list) : real =
            let
              fun evalAxis (d, offset) =
                if d >= rk then Vector.sub (xVec, offset)
                else
                  let
                    val c = List.nth (coords, d)
                    val len = List.nth (xShp, d)
                    val str = Vector.sub (inStr, d)
                    val cClamped =
                      if not (Real.isFinite c) orelse c < 0.0 then 0.0
                      else if c > Real.fromInt (len - 1) then Real.fromInt (len - 1)
                      else c
                    val i0 = Real.floor cClamped
                    val i1 = clampIdx (i0 + 1, len)
                    val frac = cClamped - Real.fromInt i0
                  in
                    if i0 = i1 orelse Real.== (frac, 0.0) then evalAxis (d + 1, offset + i0 * str)
                    else
                      (1.0 - frac) * evalAxis (d + 1, offset + i0 * str)
                      + frac * evalAxis (d + 1, offset + i1 * str)
                  end
            in evalAxis (0, 0) end

          fun interpCubic (coords : real list) : real =
            let
              fun evalAxis (d, offset) =
                if d >= rk then Vector.sub (xVec, offset)
                else
                  let
                    val c = List.nth (coords, d)
                    val len = List.nth (xShp, d)
                    val str = Vector.sub (inStr, d)
                    val cSafe =
                      if not (Real.isFinite c) then 0.0
                      else if c < ~2.0 then ~2.0
                      else if c > Real.fromInt (len + 1) then Real.fromInt (len + 1)
                      else c
                    val i1 = Real.floor cSafe
                    val frac = cSafe - Real.fromInt i1
                  in
                    if Real.== (frac, 0.0) then evalAxis (d + 1, offset + clampIdx (i1, len) * str)
                    else
                      let
                        val (w0, w1, w2, w3) = cubicWeight frac
                        val v0 = evalAxis (d + 1, offset + clampIdx (i1 - 1, len) * str)
                        val v1 = evalAxis (d + 1, offset + clampIdx (i1, len) * str)
                        val v2 = evalAxis (d + 1, offset + clampIdx (i1 + 1, len) * str)
                        val v3 = evalAxis (d + 1, offset + clampIdx (i1 + 2, len) * str)
                      in
                        w0 * v0 + w1 * v1 + w2 * v2 + w3 * v3
                      end
                  end
            in evalAxis (0, 0) end

          fun evalOut lin =
            if lin >= outTotal then ()
            else
              let
                fun decode (d, rem) =
                  if d >= rk then []
                  else let val s = Vector.sub (outStr, d) in (rem div s) :: decode (d + 1, rem mod s) end
                val outCoords = decode (0, lin)
                val realInCoords =
                  List.tabulate (rk, fn d =>
                    mapCoord (List.nth (outCoords, d), List.nth (xShp, d), List.nth (outShp, d), List.nth (effScales, d)))
                val v =
                  if mode = "nearest" then
                    let
                      val idx =
                        List.foldl (fn (d, off) =>
                          let
                            val c = List.nth (realInCoords, d)
                            val len = List.nth (xShp, d)
                            val ii = roundNearestClamped (c, len)
                          in off + ii * Vector.sub (inStr, d) end) 0 (List.tabulate (rk, fn i => i))
                    in Vector.sub (xVec, idx) end
                  else if mode = "linear" then interpLinear realInCoords
                  else if mode = "cubic" then interpCubic realInCoords
                  else E.argError (opName, "unsupported Resize mode '" ^ mode ^ "'")
              in
                RealArray.update (outArr, lin, v);
                evalOut (lin + 1)
              end
          val () = evalOut 0
        in
          fromF64ToId (did, Tensor.fromRealVector (outShp, RealArray.vector outArr))
        end
    end

  fun evalGridSample (lim : L.limits, attrs : Onnx.attribute list, xDyn : DynTensor.t, gridDyn : DynTensor.t) : DynTensor.t =
    let
      val opName = "OnnxRuntime.GridSample"
      val (xVals, xShp, did) = dynToReals (opName, xDyn)
      val (gVals, gShp, _) = dynToReals (opName, gridDyn)
      val (nB, cIn, hIn, wIn) =
        case xShp of [n, c, h, w] => (n, c, h, w) | _ => E.shapeError (opName, "GridSample expects 4-D X")
      val (gN, hOut, wOut, g2) =
        case gShp of [n, h, w, d] => (n, h, w, d) | _ => E.shapeError (opName, "GridSample expects 4-D grid")
      val () = if nB <> gN orelse g2 <> 2 then E.shapeError (opName, "GridSample shape mismatch") else ()
      val () = L.validateTensorSize lim [nB, cIn, hOut, wOut] 8
      val mode = getAttrString (attrs, "mode", "bilinear")
      val padMode = getAttrString (attrs, "padding_mode", "zeros")
      val alignCorners = getAttrInt (attrs, "align_corners", 0) <> 0
      val xVec = Vector.fromList xVals
      val gVec = Vector.fromList gVals
      val outArr = RealArray.array (nB * cIn * hOut * wOut, 0.0)

      fun unnorm (coord : real, size : int) : real =
        if alignCorners then ((coord + 1.0) / 2.0) * Real.fromInt (size - 1)
        else ((coord + 1.0) * Real.fromInt size - 1.0) / 2.0

      fun reflectCoord (i : int, size : int) : int =
        if size <= 1 then 0
        else
          let
            val m = 2 * (size - 1)
            val r = (i mod m + m) mod m
          in
            if r >= size then m - r else r
          end

      fun samplePix (b : int, c : int, iy : int, ix : int) : real =
        if hIn <= 0 orelse wIn <= 0 then 0.0
        else
          let
            val (inY, inX, valid) =
              if iy >= 0 andalso iy < hIn andalso ix >= 0 andalso ix < wIn then (iy, ix, true)
              else if padMode = "border" then
                (Int.max (0, Int.min (hIn - 1, iy)), Int.max (0, Int.min (wIn - 1, ix)), true)
              else if padMode = "reflection" then
                (reflectCoord (iy, hIn), reflectCoord (ix, wIn), true)
              else (0, 0, false)
          in
            if not valid then 0.0
            else Vector.sub (xVec, ((b * cIn + c) * hIn + inY) * wIn + inX)
          end

      fun runB b =
        if b >= nB then ()
        else
          let
            fun runHW (oh, ow) =
              let
                val gIdx = ((b * hOut + oh) * wOut + ow) * 2
                val gx = unnorm (Vector.sub (gVec, gIdx), wIn)
                val gy = unnorm (Vector.sub (gVec, gIdx + 1), hIn)
                val finiteCoords = Real.isFinite gx andalso Real.isFinite gy
                fun runC c =
                  if c >= cIn then ()
                  else
                    let
                      val v =
                        if not finiteCoords then 0.0
                        else if mode = "nearest" then
                          samplePix (b, c, Real.round gy, Real.round gx)
                        else
                          let
                            val x0 = Real.floor gx
                            val y0 = Real.floor gy
                            val dx = gx - Real.fromInt x0
                            val dy = gy - Real.fromInt y0
                            val v00 = samplePix (b, c, y0, x0)
                            val v01 = samplePix (b, c, y0, x0 + 1)
                            val v10 = samplePix (b, c, y0 + 1, x0)
                            val v11 = samplePix (b, c, y0 + 1, x0 + 1)
                          in
                            (1.0 - dy) * ((1.0 - dx) * v00 + dx * v01)
                            + dy * ((1.0 - dx) * v10 + dx * v11)
                          end
                    in
                      RealArray.update (outArr, ((b * cIn + c) * hOut + oh) * wOut + ow, v);
                      runC (c + 1)
                    end
              in runC 0 end
            fun loopH oh =
              if oh >= hOut then ()
              else (let fun loopW ow = if ow >= wOut then () else (runHW (oh, ow); loopW (ow + 1)) in loopW 0 end; loopH (oh + 1))
          in loopH 0; runB (b + 1) end
      val () = runB 0
    in
      fromF64ToId (did, Tensor.fromRealVector ([nB, cIn, hOut, wOut], RealArray.vector outArr))
    end

  (* ---- Quantization Helpers ---- *)

  fun quantScaleShift (x : DynTensor.t, scale : DynTensor.t, zpOpt : DynTensor.t option,
                       axis : int, outDtCodeOpt : int option)
    : DynTensor.t =
    let
      val opName = "OnnxRuntime.QuantizeLinear"
      val xShp = DynTensor.shape x
      val rk = List.length xShp
      val xf = dynToF64 (opName, x)
      val scf = dynToF64 (opName, scale)
      val scShp = Tensor.shape scf
      val scBcast =
        if List.null scShp then scf
        else if List.length scShp = 1 andalso rk >= 1 then
          let
            val ax = normAxis (opName, rk, axis)
            val s0 = List.nth (scShp, 0)
            val () =
              if s0 <> 1 andalso s0 <> List.nth (xShp, ax) then
                E.shapeError (opName, "QuantizeLinear 1-D scale length must match axis size")
              else ()
            val bShp = List.tabulate (rk, fn i => if i = ax then s0 else 1)
          in Tensor.reshape (scf, bShp) end
        else scf
      val scaled = Tensor.div (xf, scBcast)
      val rounded = Tensor.round scaled
      fun boundsForId zd =
        case zd of
          D.U8 => (0.0, 255.0)
        | D.I8 => (~128.0, 127.0)
        | D.U16 => (0.0, 65535.0)
        | D.I16 => (~32768.0, 32767.0)
        | D.I32 => (~2147483648.0, 2147483647.0)
        | _ => E.dtypeError (opName, "unsupported QuantizeLinear target dtype")
      val (targetId, lo, hi, zpF) =
        case zpOpt of
          NONE =>
            let
              val tid =
                case outDtCodeOpt of
                  NONE => D.U8
                | SOME c => onnxDtToDtypeId (Onnx.dataTypeFromInt c)
              val (l, h) = boundsForId tid
            in (tid, l, h, Tensor.scalar D.f64 0.0) end
        | SOME zp =>
            let
              val zd = DynTensor.dtypeId zp
              val (l, h) = boundsForId zd
              val zf0 = dynToF64 (opName, zp)
              val zShp = Tensor.shape zf0
              val zfBcast =
                if List.length zShp = 1 andalso rk >= 1 then
                  let
                    val ax = normAxis (opName, rk, axis)
                    val z0 = List.nth (zShp, 0)
                    val () =
                      if z0 <> 1 andalso z0 <> List.nth (xShp, ax) then
                        E.shapeError (opName, "QuantizeLinear 1-D zero_point length must match axis size")
                      else ()
                  in Tensor.reshape (zf0, List.tabulate (rk, fn i => if i = ax then z0 else 1)) end
                else zf0
            in (zd, l, h, zfBcast) end
      val shifted = Tensor.add (rounded, zpF)
      val clamped = Tensor.clip {min = SOME lo, max = SOME hi} shifted
    in
      DynTensor.cast targetId (DynTensor.F64 clamped)
    end

  fun dequantScaleShift (x : DynTensor.t, scale : DynTensor.t, zpOpt : DynTensor.t option, axis : int)
    : DynTensor.t =
    let
      val opName = "OnnxRuntime.DequantizeLinear"
      val xShp = DynTensor.shape x
      val rk = List.length xShp
      val xf = dynToF64 (opName, x)
      val outId = DynTensor.dtypeId scale
      val scf = dynToF64 (opName, scale)
      val scShp = Tensor.shape scf
      val scBcast =
        if List.null scShp then scf
        else if List.length scShp = 1 andalso rk >= 1 then
          let
            val ax = normAxis (opName, rk, axis)
            val s0 = List.nth (scShp, 0)
            val () =
              if s0 <> 1 andalso s0 <> List.nth (xShp, ax) then
                E.shapeError (opName, "DequantizeLinear 1-D scale length must match axis size")
              else ()
            val bShp = List.tabulate (rk, fn i => if i = ax then s0 else 1)
          in Tensor.reshape (scf, bShp) end
        else scf
      val diff =
        case zpOpt of
          NONE => xf
        | SOME zp =>
            let
              val zf0 = dynToF64 (opName, zp)
              val zShp = Tensor.shape zf0
              val zfBcast =
                if List.length zShp = 1 andalso rk >= 1 then
                  let
                    val ax = normAxis (opName, rk, axis)
                    val z0 = List.nth (zShp, 0)
                    val () =
                      if z0 <> 1 andalso z0 <> List.nth (xShp, ax) then
                        E.shapeError (opName, "DequantizeLinear 1-D zero_point length must match axis size")
                      else ()
                  in Tensor.reshape (zf0, List.tabulate (rk, fn i => if i = ax then z0 else 1)) end
                else zf0
            in Tensor.sub (xf, zfBcast) end
    in
      fromF64ToId (outId, Tensor.mul (diff, scBcast))
    end

  (* ---- Recurrent Operators (RNN / LSTM / GRU) ---- *)

  fun sigmoidR (x : real) : real =
    if x >= 0.0 then 1.0 / (1.0 + Math.exp (~x))
    else let val ex = Math.exp x in ex / (1.0 + ex) end

  fun evalRecurrent (kind : string, attrs : Onnx.attribute list, ins : DynTensor.t option list)
    : DynTensor.t list =
    let
      val opName = "OnnxRuntime." ^ kind
      fun reqAt idx =
        if idx < List.length ins then
          case List.nth (ins, idx) of
            SOME d => d
          | NONE => E.argError (opName, "missing required input #" ^ Int.toString idx)
        else E.argError (opName, "missing required input #" ^ Int.toString idx)
      fun optNonEmpty idx =
        if idx < List.length ins then
          case List.nth (ins, idx) of
            SOME d => if DynTensor.size d = 0 then NONE else SOME d
          | NONE => NONE
        else NONE
      fun optF64 idx = Option.map (fn d => dynToF64 (opName, d)) (optNonEmpty idx)

      val x0 = reqAt 0
      val w0 = reqAt 1
      val r0 = reqAt 2
      val did = DynTensor.dtypeId x0
      val layout = getAttrInt (attrs, "layout", 0)
      val direction = getAttrString (attrs, "direction", "forward")
      val linearBeforeReset = getAttrInt (attrs, "linear_before_reset", 0) <> 0
      val xf0 = dynToF64 (opName, x0)
      val xf = if layout = 1 then Tensor.permute (xf0, [1, 0, 2]) else xf0
      val (tLen, nB, dIn) =
        case Tensor.shape xf of [t, n, d] => (t, n, d) | _ => E.shapeError (opName, "expected 3-D X")
      val wf = dynToF64 (opName, w0)
      val rf = dynToF64 (opName, r0)
      val (numDirs, gateHidden, _) =
        case Tensor.shape wf of [nd, gh, _] => (nd, gh, 0) | _ => E.shapeError (opName, "expected 3-D W")
      val hSize = getAttrInt (attrs, "hidden_size", gateHidden div (if kind = "LSTM" then 4 else if kind = "GRU" then 3 else 1))

      val bOpt = optF64 3
      val seqLensOpt =
        case optNonEmpty 4 of
          NONE => NONE
        | SOME slDyn =>
            let
              val () =
                if Tensor.shape (dynToI64 (opName, slDyn)) = [nB] then ()
                else E.shapeError (opName, "sequence_lens must have shape [batch_size]")
              val sl = dynToInts (opName, slDyn)
              val () =
                if List.exists (fn l => l < 0 orelse l > tLen) sl then
                  E.argError (opName, "sequence_lens entries must be in [0, seq_length]")
                else ()
            in
              SOME sl
            end
      val hInitOpt = Option.map (fn h => if layout = 1 then Tensor.permute (h, [1, 0, 2]) else h) (optF64 5)
      val cInitOpt = Option.map (fn c => if layout = 1 then Tensor.permute (c, [1, 0, 2]) else c) (optF64 6)

      fun dirSlice3 (t : Tensor.f64, dirIdx : int) : Tensor.f64 =
        Tensor.slice (t, [Tensor.Idx dirIdx, Tensor.Ellipsis])

      fun runOneDir (dirIdx : int, reverse : bool) : Tensor.f64 * Tensor.f64 * Tensor.f64 option =
        let
          val wD = dirSlice3 (wf, dirIdx)
          val rD = dirSlice3 (rf, dirIdx)
          val (wbOpt, rbOpt) =
            case bOpt of
              NONE => (NONE, NONE)
            | SOME b =>
                let val bD = dirSlice3 (b, dirIdx)
                in
                  case Tensor.split {axis = 0, sizes = [gateHidden, gateHidden]} bD of
                    [wb, rb] => (SOME (Tensor.unsqueeze (wb, 0)), SOME (Tensor.unsqueeze (rb, 0)))
                  | _ => (NONE, NONE)
                end
          val h0 =
            case hInitOpt of
              SOME h => dirSlice3 (h, dirIdx)
            | NONE => Tensor.zeros D.f64 [nB, hSize]
          val c0 =
            case cInitOpt of
              SOME c => dirSlice3 (c, dirIdx)
            | NONE => Tensor.zeros D.f64 [nB, hSize]

          fun addBias (t : Tensor.f64, bo : Tensor.f64 option) =
            case bo of NONE => t | SOME b => Tensor.add (t, b)

          fun cellStep (xt : Tensor.f64, hCur : Tensor.f64, cCur : Tensor.f64) : Tensor.f64 * Tensor.f64 =
            let
              val xw = addBias (Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = xt, b = wD, beta = 0.0, c = NONE}, wbOpt)
              val hr = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = hCur, b = rD, beta = 0.0, c = NONE}
            in
              if kind = "RNN" then
                let
                  val pre = Tensor.add (xw, addBias (hr, rbOpt))
                  val hy = Tensor.tanh pre
                in
                  (hy, cCur)
                end
              else if kind = "LSTM" then
                let
                  (* ONNX LSTM gate order: i, o, f, c *)
                  val gates = Tensor.add (xw, addBias (hr, rbOpt))
                in
                  case Tensor.split {axis = 1, sizes = [hSize, hSize, hSize, hSize]} gates of
                    [iG, oG, fG, cG] =>
                      let
                        val i = Tensor.map D.f64 sigmoidR iG
                        val oGate = Tensor.map D.f64 sigmoidR oG
                        val f = Tensor.map D.f64 sigmoidR fG
                        val g = Tensor.tanh cG
                        val cy = Tensor.add (Tensor.mul (f, cCur), Tensor.mul (i, g))
                        val hy = Tensor.mul (oGate, Tensor.tanh cy)
                      in
                        (hy, cy)
                      end
                  | _ => E.shapeError (opName, "LSTM gate split mismatch")
                end
              else
                (* ONNX GRU gate order: z, r, h *)
                let
                  val (zi, ri, hi) =
                    case Tensor.split {axis = 1, sizes = [hSize, hSize, hSize]} xw of
                      [a, b, c] => (a, b, c) | _ => E.shapeError (opName, "GRU xw split")
                  val (zr, rr, hrPart) =
                    case Tensor.split {axis = 1, sizes = [hSize, hSize, hSize]} hr of
                      [a, b, c] => (a, b, c) | _ => E.shapeError (opName, "GRU hr split")
                  val (zb, rb, hb) =
                    case rbOpt of
                      NONE => (Tensor.zeros D.f64 [1, hSize], Tensor.zeros D.f64 [1, hSize], Tensor.zeros D.f64 [1, hSize])
                    | SOME rbAll =>
                        case Tensor.split {axis = 1, sizes = [hSize, hSize, hSize]} rbAll of
                          [a, b, c] => (a, b, c) | _ => E.shapeError (opName, "GRU rb split")
                  val z = Tensor.map D.f64 sigmoidR (Tensor.add (Tensor.add (zi, zr), zb))
                  val r = Tensor.map D.f64 sigmoidR (Tensor.add (Tensor.add (ri, rr), rb))
                  val hGate =
                    if linearBeforeReset then
                      Tensor.tanh (Tensor.add (hi, Tensor.mul (r, Tensor.add (hrPart, hb))))
                    else
                      let
                        val rW = Tensor.slice (rD, [Tensor.Range {start = SOME (2 * hSize), stop = SOME (3 * hSize), step = SOME 1}, Tensor.All])
                        val rh = Tensor.add (Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = Tensor.mul (r, hCur), b = rW, beta = 0.0, c = NONE}, hb)
                      in
                        Tensor.tanh (Tensor.add (hi, rh))
                      end
                  val hy = Tensor.add (Tensor.mul (Tensor.sub (Tensor.onesLike z, z), hGate), Tensor.mul (z, hCur))
                in
                  (hy, cCur)
                end
            end
        in
          case seqLensOpt of
            NONE =>
              let
                val stepIdxs =
                  if reverse then List.tabulate (tLen, fn t => tLen - 1 - t)
                  else List.tabulate (tLen, fn t => t)
                fun loop ([], hCur, cCur, accOut) =
                      let
                        val orderedOut = if reverse then accOut else List.rev accOut
                        val yDir =
                          if tLen = 0 then Tensor.zeros D.f64 [0, nB, hSize]
                          else Tensor.stack {axis = 0} orderedOut
                      in
                        (yDir, hCur, if kind = "LSTM" then SOME cCur else NONE)
                      end
                  | loop (t :: rest, hCur, cCur, accOut) =
                      let
                        val xt = Tensor.slice (xf, [Tensor.Idx t, Tensor.All, Tensor.All])
                        val (hy, cy) = cellStep (xt, hCur, cCur)
                      in
                        loop (rest, hy, cy, hy :: accOut)
                      end
              in
                loop (stepIdxs, h0, c0, [])
              end
          | SOME slList =>
              let
                val slVec = Vector.fromList slList
                val xfVec = Tensor.toVector (Tensor.contiguous xf)
                val yArr = RealArray.array (tLen * nB * hSize, 0.0)

                fun runSteps (s, hCur, cCur) =
                  if s >= tLen then (hCur, cCur)
                  else if not (Vector.exists (fn l => s < l) slVec) then (hCur, cCur)
                  else
                    let
                      val activeMask =
                        Tensor.fromList D.bool ([nB, 1],
                          List.tabulate (nB, fn b => s < Vector.sub (slVec, b)))
                      val xt =
                        if not reverse then
                          Tensor.slice (xf, [Tensor.Idx s, Tensor.All, Tensor.All])
                        else
                          let
                            val xStepArr = RealArray.array (nB * dIn, 0.0)
                            fun copyB b =
                              if b >= nB then ()
                              else
                                let
                                  val slB = Vector.sub (slVec, b)
                                in
                                  if s < slB then
                                    let
                                      val tSrc = slB - 1 - s
                                      val srcBase = (tSrc * nB + b) * dIn
                                      val dstBase = b * dIn
                                      fun copyD j =
                                        if j >= dIn then ()
                                        else (RealArray.update (xStepArr, dstBase + j, Vector.sub (xfVec, srcBase + j)); copyD (j + 1))
                                    in copyD 0 end
                                  else ();
                                  copyB (b + 1)
                                end
                            val () = copyB 0
                          in
                            Tensor.fromRealVector ([nB, dIn], RealArray.vector xStepArr)
                          end
                      val (hyCand, cyCand) = cellStep (xt, hCur, cCur)
                      val hyVec = Tensor.toVector (Tensor.contiguous hyCand)
                      val () =
                        let
                          fun writeB b =
                            if b >= nB then ()
                            else
                              let
                                val slB = Vector.sub (slVec, b)
                              in
                                if s < slB then
                                  let
                                    val tOut = if reverse then slB - 1 - s else s
                                    val srcBase = b * hSize
                                    val dstBase = (tOut * nB + b) * hSize
                                    fun copyH j =
                                      if j >= hSize then ()
                                      else (RealArray.update (yArr, dstBase + j, Vector.sub (hyVec, srcBase + j)); copyH (j + 1))
                                  in copyH 0 end
                                else ();
                                writeB (b + 1)
                              end
                        in writeB 0 end
                      val hNext = Tensor.where' (activeMask, hyCand, hCur)
                      val cNext =
                        if kind = "LSTM" then Tensor.where' (activeMask, cyCand, cCur)
                        else cCur
                    in
                      runSteps (s + 1, hNext, cNext)
                    end
                val (hFinal, cFinal) = runSteps (0, h0, c0)
                val yDir = Tensor.fromRealVector ([tLen, nB, hSize], RealArray.vector yArr)
              in
                (yDir, hFinal, if kind = "LSTM" then SOME cFinal else NONE)
              end
        end

      val dirs =
        if direction = "bidirectional" then [runOneDir (0, false), runOneDir (1, true)]
        else if direction = "reverse" then [runOneDir (0, true)]
        else [runOneDir (0, false)]
      val yStack0 = Tensor.stack {axis = 1} (List.map #1 dirs) (* [T, numDirs, N, H] *)
      val yhStack0 = Tensor.stack {axis = 0} (List.map #2 dirs) (* [numDirs, N, H] *)
      val yOut = if layout = 1 then Tensor.permute (yStack0, [2, 0, 1, 3]) else yStack0
      val yhOut = if layout = 1 then Tensor.permute (yhStack0, [1, 0, 2]) else yhStack0
      val baseOuts = [fromF64ToId (did, yOut), fromF64ToId (did, yhOut)]
    in
      if kind = "LSTM" then
        let
          val ycStack0 = Tensor.stack {axis = 0} (List.map (Option.valOf o #3) dirs)
          val ycOut = if layout = 1 then Tensor.permute (ycStack0, [1, 0, 2]) else ycStack0
        in
          baseOuts @ [fromF64ToId (did, ycOut)]
        end
      else baseOuts
    end

  (* ---- Graph Execution Core ---- *)

  fun decodeInitializers (lim : L.limits, g : Onnx.graph) : DynTensor.t StringMap.map =
    List.foldl (fn (tp, acc) =>
      if #name tp = "" then acc
      else StringMap.insert (acc, #name tp, Onnx.toDynTensor tp))
      StringMap.empty (#initializer g)

  fun evalGraph (lim : L.limits, depth : int, customOps : custom_op CustomMap.map,
                 g : Onnx.graph, initEnv : DynTensor.t StringMap.map,
                 desiredOuts : string list) : DynTensor.t list =
    let
      val () =
        if depth > #maxProtoDepth lim then
          E.limitError ("OnnxRuntime", "subgraph nesting depth exceeds maxProtoDepth")
        else ()
      val env = ref initEnv

      fun lookupVal (opName : string, nm : string) : DynTensor.t =
        case StringMap.find (!env, nm) of
          SOME d => d
        | NONE => E.paramError (opName, "missing tensor value '" ^ nm ^ "'")

      fun emptyScanOutputFromValueInfo (vi : Onnx.value_info, scanAxis : int) : DynTensor.t =
        let
          val (did, elemDims) =
            case #typeProto vi of
              SOME {kind = Onnx.TypeTensor {elemType, shape}, ...} =>
                let
                  val dtId =
                    if elemType = Onnx.DT_UNDEFINED then D.F32
                    else onnxDtToDtypeId elemType
                  val dims =
                    case shape of
                      NONE => []
                    | SOME ds =>
                        List.map (fn Onnx.DimValue v =>
                            let val i = IntInf.toInt v handle Overflow => 0
                            in if i < 0 then 0 else i end
                          | _ => 0) ds
                in
                  (dtId, dims)
                end
            | _ => (D.F32, [])
          val rkOut = List.length elemDims + 1
          val ax = if scanAxis < 0 then scanAxis + rkOut else scanAxis
          val axClamped = if ax < 0 orelse ax >= rkOut then 0 else ax
          val outShp = List.take (elemDims, axClamped) @ [0] @ List.drop (elemDims, axClamped)
        in
          DynTensor.cast did (DynTensor.F64 (Tensor.zeros D.f64 outShp))
        end

      fun evalNode (nd : Onnx.node) : unit =
        let
          val opT = #opType nd
          val dom = #domain nd
          val attrs = #attribute nd
          val opName = "OnnxRuntime." ^ opT

          fun inList () =
            List.mapPartial (fn nm =>
              if nm = "" then NONE else SOME (lookupVal (opName, nm))) (#input nd)

          fun optInputs () : DynTensor.t option list =
            List.map (fn nm =>
              if nm = "" then NONE else SOME (lookupVal (opName, nm))) (#input nd)

          fun reqIn i =
            if i < List.length (#input nd) then
              let val nm = List.nth (#input nd, i)
              in if nm = "" then E.argError (opName, "missing required input #" ^ Int.toString i)
                 else lookupVal (opName, nm) end
            else E.argError (opName, "missing required input #" ^ Int.toString i)

          fun optIn i =
            if i < List.length (#input nd) then
              let val nm = List.nth (#input nd, i)
              in if nm = "" then NONE else SOME (lookupVal (opName, nm)) end
            else NONE

          fun bindOutputs outs =
            let
              fun go ([], _) = ()
                | go (nm :: nms, d :: ds) =
                    (if nm <> "" then env := StringMap.insert (!env, nm, d) else ();
                     go (nms, ds))
                | go (_ :: _, []) = ()
            in
              go (#output nd, outs)
            end

          val outsOpt =
            case CustomMap.find (customOps, (dom, opT)) of
              SOME f =>
                let val namedAttrs = List.map (fn a => (#name a, a)) attrs
                in SOME (f namedAttrs (inList ())) end
            | NONE =>
                let
                  val be = NnBackend.currentBackend ()
                  val hookRes = #onnxEvalNode be {
                    opType = opT,
                    domain = dom,
                    attrs = serializeAttrs attrs,
                    inputs = inList ()
                  }
                in
                  hookRes
                end

          val outs =
            case outsOpt of
              SOME ys => ys
            | NONE => evalBuiltin (opName, opT, dom, attrs, nd, reqIn, optIn, inList, optInputs)
        in
          bindOutputs outs
        end

      and evalBuiltin (opName, opT, dom, attrs, nd, reqIn, optIn, inList, optInputs) : DynTensor.t list =
        wrapTensorErr opName (fn () =>
        case opT of
          (* ---- Linear / Contraction ---- *)
          "MatMul" => [DynTensor.matmul (reqIn 0, reqIn 1)]
        | "Gemm" =>
            let
              val a0 = reqIn 0
              val b0 = reqIn 1
              val cOpt = optIn 2
              val aShp = DynTensor.shape a0
              val bShp = DynTensor.shape b0
              val () =
                if List.length aShp <> 2 orelse List.length bShp <> 2 then
                  E.shapeError (opName, "Gemm expects 2-D A and B inputs")
                else ()
              val did = DynTensor.dtypeId a0
              val tA = getAttrInt (attrs, "transA", 0) <> 0
              val tB = getAttrInt (attrs, "transB", 0) <> 0
              val alpha = getAttrFloat (attrs, "alpha", 1.0)
              val beta = getAttrFloat (attrs, "beta", 1.0)
              val nOut = if tB then List.nth (bShp, 0) else List.nth (bShp, 1)
              val canUseNnLinear =
                not tA andalso tB
                andalso Real.== (alpha, 1.0)
                andalso DynTensor.dtypeId b0 = did
                andalso (case cOpt of
                           NONE => true
                         | SOME c => Real.== (beta, 1.0)
                                     andalso DynTensor.dtypeId c = did
                                     andalso DynTensor.shape c = [nOut])
            in
              if canUseNnLinear then
                case (a0, b0, cOpt) of
                  (DynTensor.F64 ta, DynTensor.F64 tb, NONE) =>
                    [DynTensor.F64 (NnOps.linear {weight = tb, bias = NONE} ta)]
                | (DynTensor.F64 ta, DynTensor.F64 tb, SOME (DynTensor.F64 tc)) =>
                    [DynTensor.F64 (NnOps.linear {weight = tb, bias = SOME tc} ta)]
                | (DynTensor.F32 ta, DynTensor.F32 tb, NONE) =>
                    [DynTensor.F32 (NnOps.linear {weight = tb, bias = NONE} ta)]
                | (DynTensor.F32 ta, DynTensor.F32 tb, SOME (DynTensor.F32 tc)) =>
                    [DynTensor.F32 (NnOps.linear {weight = tb, bias = SOME tc} ta)]
                | (DynTensor.F16 ta, DynTensor.F16 tb, NONE) =>
                    [DynTensor.F16 (NnOps.linear {weight = tb, bias = NONE} ta)]
                | (DynTensor.F16 ta, DynTensor.F16 tb, SOME (DynTensor.F16 tc)) =>
                    [DynTensor.F16 (NnOps.linear {weight = tb, bias = SOME tc} ta)]
                | (DynTensor.BF16 ta, DynTensor.BF16 tb, NONE) =>
                    [DynTensor.BF16 (NnOps.linear {weight = tb, bias = NONE} ta)]
                | (DynTensor.BF16 ta, DynTensor.BF16 tb, SOME (DynTensor.BF16 tc)) =>
                    [DynTensor.BF16 (NnOps.linear {weight = tb, bias = SOME tc} ta)]
                | _ =>
                    let
                      val af = dynToF64 (opName, a0)
                      val bf = dynToF64 (opName, b0)
                      val cfOpt = Option.map (fn c => dynToF64 (opName, c)) cOpt
                      val ab = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans,
                                          alpha = alpha, a = af, b = bf, beta = 0.0, c = NONE}
                      val res =
                        case cfOpt of
                          NONE => ab
                        | SOME cf =>
                            let val cBcast = Tensor.broadcastTo (cf, Tensor.shape ab)
                            in Tensor.add (ab, Tensor.mul (Tensor.scalar D.f64 beta, cBcast)) end
                    in [fromF64ToId (did, res)] end
              else
                let
                  val af = dynToF64 (opName, a0)
                  val bf = dynToF64 (opName, b0)
                  val cfOpt = Option.map (fn c => dynToF64 (opName, c)) cOpt
                  val ab = Blas.gemm {
                    transA = if tA then Blas.Trans else Blas.NoTrans,
                    transB = if tB then Blas.Trans else Blas.NoTrans,
                    alpha = alpha, a = af, b = bf, beta = 0.0, c = NONE
                  }
                  val res =
                    case cfOpt of
                      NONE => ab
                    | SOME cf =>
                        let
                          val cBcast = Tensor.broadcastTo (cf, Tensor.shape ab)
                        in
                          if Real.== (beta, 0.0) then ab
                          else Tensor.add (ab, Tensor.mul (Tensor.scalar D.f64 beta, cBcast))
                        end
                in
                  [fromF64ToId (did, res)]
                end
            end
        | "Einsum" =>
            let
              val eq = getAttrString (attrs, "equation", "")
              val ins = inList ()
              val () = if List.null ins then E.argError (opName, "Einsum requires at least 1 input") else ()
              val did = DynTensor.dtypeId (List.hd ins)
              val fIns = List.map (fn d => dynToF64 (opName, d)) ins
            in
              [fromF64ToId (did, Einsum.einsum (eq, fIns))]
            end
        | "MatMulInteger" =>
            let
              val af = dynToF64 (opName, reqIn 0)
              val bf = dynToF64 (opName, reqIn 1)
              val aAdj = case optIn 2 of SOME zp => Tensor.sub (af, dynToF64 (opName, zp)) | NONE => af
              val bAdj = case optIn 3 of SOME zp => Tensor.sub (bf, dynToF64 (opName, zp)) | NONE => bf
              val outF = Blas.matmul (aAdj, bAdj)
            in
              [DynTensor.I32 (Tensor.map D.i32 (fn r => Int32.fromInt (Real.round r)) outF)]
            end
        | "QLinearMatMul" =>
            let
              val a = dynToF64 (opName, reqIn 0)
              val aSc = dynToF64 (opName, reqIn 1)
              val aZp = dynToF64 (opName, reqIn 2)
              val b = dynToF64 (opName, reqIn 3)
              val bSc = dynToF64 (opName, reqIn 4)
              val bZp = dynToF64 (opName, reqIn 5)
              val ySc = dynToF64 (opName, reqIn 6)
              val yZpDyn = reqIn 7
              val yId = DynTensor.dtypeId yZpDyn
              val yZp = dynToF64 (opName, yZpDyn)
              val acc = Blas.matmul (Tensor.sub (a, aZp), Tensor.sub (b, bZp))
              val scale = Tensor.div (Tensor.mul (aSc, bSc), ySc)
              val yF = Tensor.add (Tensor.round (Tensor.mul (acc, scale)), yZp)
              val (lo, hi) = case yId of D.I8 => (~128.0, 127.0) | _ => (0.0, 255.0)
            in
              [DynTensor.cast yId (DynTensor.F64 (Tensor.clip {min = SOME lo, max = SOME hi} yF))]
            end

          (* ---- Conv / Pool / Spatial ---- *)
        | "Conv" =>
            let
              val x0 = reqIn 0
              val w0 = reqIn 1
              val b0Opt = optIn 2
              val did = DynTensor.dtypeId x0
            in
              case (x0, w0, b0Opt) of
                (DynTensor.F64 tx, DynTensor.F64 tw, NONE) =>
                  [DynTensor.F64 (evalConvTyped (lim, D.f64, attrs, tx, tw, NONE))]
              | (DynTensor.F64 tx, DynTensor.F64 tw, SOME (DynTensor.F64 tb)) =>
                  [DynTensor.F64 (evalConvTyped (lim, D.f64, attrs, tx, tw, SOME tb))]
              | (DynTensor.F32 tx, DynTensor.F32 tw, NONE) =>
                  [DynTensor.F32 (evalConvTyped (lim, D.f32, attrs, tx, tw, NONE))]
              | (DynTensor.F32 tx, DynTensor.F32 tw, SOME (DynTensor.F32 tb)) =>
                  [DynTensor.F32 (evalConvTyped (lim, D.f32, attrs, tx, tw, SOME tb))]
              | (DynTensor.F16 tx, DynTensor.F16 tw, NONE) =>
                  [DynTensor.F16 (evalConvTyped (lim, D.f16, attrs, tx, tw, NONE))]
              | (DynTensor.F16 tx, DynTensor.F16 tw, SOME (DynTensor.F16 tb)) =>
                  [DynTensor.F16 (evalConvTyped (lim, D.f16, attrs, tx, tw, SOME tb))]
              | (DynTensor.BF16 tx, DynTensor.BF16 tw, NONE) =>
                  [DynTensor.BF16 (evalConvTyped (lim, D.bf16, attrs, tx, tw, NONE))]
              | (DynTensor.BF16 tx, DynTensor.BF16 tw, SOME (DynTensor.BF16 tb)) =>
                  [DynTensor.BF16 (evalConvTyped (lim, D.bf16, attrs, tx, tw, SOME tb))]
              | _ =>
                  let
                    val res = evalConvF64 (lim, attrs, dynToF64 (opName, x0), dynToF64 (opName, w0),
                                           Option.map (fn d => dynToF64 (opName, d)) b0Opt)
                  in [fromF64ToId (did, res)] end
            end
        | "ConvTranspose" =>
            let
              val x0 = reqIn 0
              val did = DynTensor.dtypeId x0
              val res = evalConvTransposeF64 (lim, attrs, dynToF64 (opName, x0), dynToF64 (opName, reqIn 1),
                                              Option.map (fn d => dynToF64 (opName, d)) (optIn 2))
            in [fromF64ToId (did, res)] end
        | "MaxPool" => evalPool (lim, opName, "max", attrs, reqIn 0)
        | "AveragePool" => evalPool (lim, opName, "avg", attrs, reqIn 0)
        | "LpPool" => evalPool (lim, opName, "lp", attrs, reqIn 0)
        | "GlobalAveragePool" =>
            let
              val x0 = reqIn 0
              val did = DynTensor.dtypeId x0
              val xf = dynToF64 (opName, x0)
              val rk = Tensor.rank xf
              val axes = List.tabulate (Int.max (0, rk - 2), fn i => i + 2)
            in
              [fromF64ToId (did, Tensor.mean {axes = SOME axes, keepdims = true} xf)]
            end
        | "GlobalMaxPool" =>
            let
              val x0 = reqIn 0
              val did = DynTensor.dtypeId x0
              val xf = dynToF64 (opName, x0)
              val rk = Tensor.rank xf
              val axes = List.tabulate (Int.max (0, rk - 2), fn i => i + 2)
            in
              [fromF64ToId (did, Tensor.max {axes = SOME axes, keepdims = true} xf)]
            end
        | "Resize" => [evalResize (lim, attrs, optInputs ())]
        | "GridSample" => [evalGridSample (lim, attrs, reqIn 0, reqIn 1)]
        | "SpaceToDepth" =>
            let
              val x0 = reqIn 0
              val bs = getAttrInt (attrs, "blocksize", 1)
              val shp = DynTensor.shape x0
              val (n, c, h, w) = case shp of [n, c, h, w] => (n, c, h, w) | _ => E.shapeError (opName, "expected 4-D")
              val () =
                if bs <= 0 then E.argError (opName, "SpaceToDepth blocksize must be positive")
                else if h mod bs <> 0 orelse w mod bs <> 0 then
                  E.shapeError (opName, "SpaceToDepth H and W must be divisible by blocksize")
                else ()
              val r1 = DynTensor.reshape (x0, [n, c, h div bs, bs, w div bs, bs])
              val p1 = dynPermute (r1, [0, 3, 5, 1, 2, 4])
            in
              [DynTensor.reshape (p1, [n, c * bs * bs, h div bs, w div bs])]
            end
        | "DepthToSpace" =>
            let
              val x0 = reqIn 0
              val bs = getAttrInt (attrs, "blocksize", 1)
              val mode = getAttrString (attrs, "mode", "DCR")
              val shp = DynTensor.shape x0
              val (n, c, h, w) = case shp of [n, c, h, w] => (n, c, h, w) | _ => E.shapeError (opName, "expected 4-D")
              val bs2Inf = IntInf.* (IntInf.fromInt bs, IntInf.fromInt bs)
              val () =
                if bs <= 0 then E.argError (opName, "DepthToSpace blocksize must be positive")
                else if IntInf.mod (IntInf.fromInt c, bs2Inf) <> IntInf.fromInt 0 then
                  E.shapeError (opName, "DepthToSpace C must be divisible by blocksize^2")
                else ()
              val oc = IntInf.toInt (IntInf.div (IntInf.fromInt c, bs2Inf))
              val p1 =
                if mode = "CRD" then
                  dynPermute (DynTensor.reshape (x0, [n, oc, bs, bs, h, w]), [0, 1, 4, 2, 5, 3])
                else
                  dynPermute (DynTensor.reshape (x0, [n, bs, bs, oc, h, w]), [0, 3, 4, 1, 5, 2])
            in
              [DynTensor.reshape (p1, [n, oc, h * bs, w * bs])]
            end

          (* ---- Normalizations & Reg ---- *)
        | "BatchNormalization" =>
            let
              val () =
                if getAttrInt (attrs, "training_mode", 0) <> 0 then
                  E.unsupportedError (opName, "BatchNormalization training_mode != 0 is not supported")
                else ()
              val x0 = reqIn 0
              val did = DynTensor.dtypeId x0
              val xf = dynToF64 (opName, x0)
              val rk = Tensor.rank xf
              val c = if rk >= 2 then List.nth (Tensor.shape xf, 1) else 1
              val bShp = if rk <= 1 then [c] else 1 :: c :: List.tabulate (rk - 2, fn _ => 1)
              val eps = getAttrFloat (attrs, "epsilon", 1e~5)
              val sc = Tensor.reshape (dynToF64 (opName, reqIn 1), bShp)
              val bs = Tensor.reshape (dynToF64 (opName, reqIn 2), bShp)
              val mn = Tensor.reshape (dynToF64 (opName, reqIn 3), bShp)
              val vr = Tensor.reshape (dynToF64 (opName, reqIn 4), bShp)
              val invStd = Tensor.div (Tensor.scalar D.f64 1.0, Tensor.sqrt (Tensor.add (vr, Tensor.scalar D.f64 eps)))
              val y = Tensor.add (Tensor.mul (Tensor.mul (Tensor.sub (xf, mn), invStd), sc), bs)
            in
              [fromF64ToId (did, y)]
            end
        | "LayerNormalization" =>
            let
              val x0 = reqIn 0
              val sc0 = reqIn 1
              val b0Opt = optIn 2
              val did = DynTensor.dtypeId x0
              val xShp = DynTensor.shape x0
              val rk = List.length xShp
              val ax = normAxis (opName, rk, getAttrInt (attrs, "axis", ~1))
              val eps = getAttrFloat (attrs, "epsilon", 1e~5)
              val trailing = List.drop (xShp, ax)
              val canUseNnOps =
                List.length (#output nd) <= 1
                andalso DynTensor.dtypeId sc0 = did
                andalso DynTensor.shape sc0 = trailing
                andalso (case b0Opt of
                           NONE => true
                         | SOME b0 => DynTensor.dtypeId b0 = did andalso DynTensor.shape b0 = trailing)
            in
              if canUseNnOps then
                case (x0, sc0, b0Opt) of
                  (DynTensor.F64 tx, DynTensor.F64 ts, NONE) =>
                    [DynTensor.F64 (NnOps.layerNorm {eps = eps, weight = SOME ts, bias = NONE} tx)]
                | (DynTensor.F64 tx, DynTensor.F64 ts, SOME (DynTensor.F64 tb)) =>
                    [DynTensor.F64 (NnOps.layerNorm {eps = eps, weight = SOME ts, bias = SOME tb} tx)]
                | (DynTensor.F32 tx, DynTensor.F32 ts, NONE) =>
                    [DynTensor.F32 (NnOps.layerNorm {eps = eps, weight = SOME ts, bias = NONE} tx)]
                | (DynTensor.F32 tx, DynTensor.F32 ts, SOME (DynTensor.F32 tb)) =>
                    [DynTensor.F32 (NnOps.layerNorm {eps = eps, weight = SOME ts, bias = SOME tb} tx)]
                | (DynTensor.F16 tx, DynTensor.F16 ts, NONE) =>
                    [DynTensor.F16 (NnOps.layerNorm {eps = eps, weight = SOME ts, bias = NONE} tx)]
                | (DynTensor.F16 tx, DynTensor.F16 ts, SOME (DynTensor.F16 tb)) =>
                    [DynTensor.F16 (NnOps.layerNorm {eps = eps, weight = SOME ts, bias = SOME tb} tx)]
                | (DynTensor.BF16 tx, DynTensor.BF16 ts, NONE) =>
                    [DynTensor.BF16 (NnOps.layerNorm {eps = eps, weight = SOME ts, bias = NONE} tx)]
                | (DynTensor.BF16 tx, DynTensor.BF16 ts, SOME (DynTensor.BF16 tb)) =>
                    [DynTensor.BF16 (NnOps.layerNorm {eps = eps, weight = SOME ts, bias = SOME tb} tx)]
                | _ =>
                    let
                      val xf = dynToF64 (opName, x0)
                      val sc = dynToF64 (opName, sc0)
                      val bOpt = Option.map (fn b => dynToF64 (opName, b)) b0Opt
                    in [fromF64ToId (did, NnOps.layerNorm {eps = eps, weight = SOME sc, bias = bOpt} xf)] end
              else
                let
                  val xf = dynToF64 (opName, x0)
                  val axes = List.tabulate (rk - ax, fn i => ax + i)
                  val mn = Tensor.mean {axes = SOME axes, keepdims = true} xf
                  val diff = Tensor.sub (xf, mn)
                  val vr = Tensor.mean {axes = SOME axes, keepdims = true} (Tensor.mul (diff, diff))
                  val invStd = Tensor.div (Tensor.scalar D.f64 1.0, Tensor.sqrt (Tensor.add (vr, Tensor.scalar D.f64 eps)))
                  val norm = Tensor.mul (diff, invStd)
                  val sc = dynToF64 (opName, sc0)
                  val scaled = Tensor.mul (norm, sc)
                  val y = case b0Opt of SOME b => Tensor.add (scaled, dynToF64 (opName, b)) | NONE => scaled
                in
                  [fromF64ToId (did, y), fromF64ToId (did, mn), fromF64ToId (did, invStd)]
                end
            end
        | "RMSNormalization" =>
            let
              val x0 = reqIn 0
              val sc0Opt = optIn 1
              val did = DynTensor.dtypeId x0
              val xShp = DynTensor.shape x0
              val rk = List.length xShp
              val ax = normAxis (opName, rk, getAttrInt (attrs, "axis", ~1))
              val eps = getAttrFloat (attrs, "epsilon", 1e~5)
              val trailing = List.drop (xShp, ax)
              val canUseNnOps =
                case sc0Opt of
                  NONE => ax = rk - 1
                | SOME sc0 => DynTensor.dtypeId sc0 = did andalso DynTensor.shape sc0 = trailing
            in
              if canUseNnOps then
                case (x0, sc0Opt) of
                  (DynTensor.F64 tx, NONE) =>
                    [DynTensor.F64 (NnOps.rmsNorm {eps = eps, weight = NONE} tx)]
                | (DynTensor.F64 tx, SOME (DynTensor.F64 ts)) =>
                    [DynTensor.F64 (NnOps.rmsNorm {eps = eps, weight = SOME ts} tx)]
                | (DynTensor.F32 tx, NONE) =>
                    [DynTensor.F32 (NnOps.rmsNorm {eps = eps, weight = NONE} tx)]
                | (DynTensor.F32 tx, SOME (DynTensor.F32 ts)) =>
                    [DynTensor.F32 (NnOps.rmsNorm {eps = eps, weight = SOME ts} tx)]
                | (DynTensor.F16 tx, NONE) =>
                    [DynTensor.F16 (NnOps.rmsNorm {eps = eps, weight = NONE} tx)]
                | (DynTensor.F16 tx, SOME (DynTensor.F16 ts)) =>
                    [DynTensor.F16 (NnOps.rmsNorm {eps = eps, weight = SOME ts} tx)]
                | (DynTensor.BF16 tx, NONE) =>
                    [DynTensor.BF16 (NnOps.rmsNorm {eps = eps, weight = NONE} tx)]
                | (DynTensor.BF16 tx, SOME (DynTensor.BF16 ts)) =>
                    [DynTensor.BF16 (NnOps.rmsNorm {eps = eps, weight = SOME ts} tx)]
                | _ =>
                    let
                      val xf = dynToF64 (opName, x0)
                      val scOpt = Option.map (fn s => dynToF64 (opName, s)) sc0Opt
                    in [fromF64ToId (did, NnOps.rmsNorm {eps = eps, weight = scOpt} xf)] end
              else
                let
                  val xf = dynToF64 (opName, x0)
                  val axes = List.tabulate (rk - ax, fn i => ax + i)
                  val sqMean = Tensor.mean {axes = SOME axes, keepdims = true} (Tensor.mul (xf, xf))
                  val invRms = Tensor.div (Tensor.scalar D.f64 1.0, Tensor.sqrt (Tensor.add (sqMean, Tensor.scalar D.f64 eps)))
                  val norm = Tensor.mul (xf, invRms)
                  val y = case sc0Opt of SOME sc => Tensor.mul (norm, dynToF64 (opName, sc)) | NONE => norm
                in
                  [fromF64ToId (did, y)]
                end
            end
        | "SimplifiedLayerNormalization" =>
            let
              val x0 = reqIn 0
              val did = DynTensor.dtypeId x0
              val xf = dynToF64 (opName, x0)
              val rk = Tensor.rank xf
              val ax = normAxis (opName, rk, getAttrInt (attrs, "axis", ~1))
              val eps = getAttrFloat (attrs, "epsilon", 1e~5)
              val axes = List.tabulate (rk - ax, fn i => ax + i)
              val sqMean = Tensor.mean {axes = SOME axes, keepdims = true} (Tensor.mul (xf, xf))
              val invRms = Tensor.div (Tensor.scalar D.f64 1.0, Tensor.sqrt (Tensor.add (sqMean, Tensor.scalar D.f64 eps)))
              val y = Tensor.mul (Tensor.mul (xf, invRms), dynToF64 (opName, reqIn 1))
            in
              [fromF64ToId (did, y), fromF64ToId (did, invRms)]
            end
        | "SkipLayerNormalization" =>
            let
              val a = dynToF64 (opName, reqIn 0)
              val b = dynToF64 (opName, reqIn 1)
              val did = DynTensor.dtypeId (reqIn 0)
              val gamma = dynToF64 (opName, reqIn 2)
              val betaOpt = optIn 3
              val biasOpt = optIn 4
              val sum0 = Tensor.add (a, b)
              val sum1 = case biasOpt of SOME bs => Tensor.add (sum0, dynToF64 (opName, bs)) | NONE => sum0
              val rk = Tensor.rank sum1
              val eps = getAttrFloat (attrs, "epsilon", 1e~5)
              val mn = Tensor.mean {axes = SOME [rk - 1], keepdims = true} sum1
              val diff = Tensor.sub (sum1, mn)
              val vr = Tensor.mean {axes = SOME [rk - 1], keepdims = true} (Tensor.mul (diff, diff))
              val invStd = Tensor.div (Tensor.scalar D.f64 1.0, Tensor.sqrt (Tensor.add (vr, Tensor.scalar D.f64 eps)))
              val scaled = Tensor.mul (Tensor.mul (diff, invStd), gamma)
              val y = case betaOpt of SOME bt => Tensor.add (scaled, dynToF64 (opName, bt)) | NONE => scaled
            in
              [fromF64ToId (did, y), fromF64ToId (did, mn), fromF64ToId (did, invStd), fromF64ToId (did, sum1)]
            end
        | "GroupNormalization" =>
            let
              val x0 = reqIn 0
              val sc0 = reqIn 1
              val bs0 = reqIn 2
              val did = DynTensor.dtypeId x0
              val xShp = DynTensor.shape x0
              val numGroups = getAttrInt (attrs, "num_groups", 1)
              val eps = getAttrFloat (attrs, "epsilon", 1e~5)
              val (nB, cIn, sp) = case xShp of n :: c :: s => (n, c, s) | _ => E.shapeError (opName, "expected >=2D")
              val () =
                if numGroups <= 0 then E.argError (opName, "GroupNormalization num_groups must be positive")
                else if cIn mod numGroups <> 0 then E.shapeError (opName, "GroupNormalization C must be divisible by num_groups")
                else ()
              val scSz = DynTensor.size sc0
              val canUseNnOps =
                scSz = cIn
                andalso DynTensor.shape sc0 = [cIn]
                andalso DynTensor.shape bs0 = [cIn]
                andalso DynTensor.dtypeId sc0 = did
                andalso DynTensor.dtypeId bs0 = did
            in
              if canUseNnOps then
                case (x0, sc0, bs0) of
                  (DynTensor.F64 tx, DynTensor.F64 ts, DynTensor.F64 tb) =>
                    [DynTensor.F64 (NnOps.groupNorm {numGroups = numGroups, eps = eps, weight = SOME ts, bias = SOME tb} tx)]
                | (DynTensor.F32 tx, DynTensor.F32 ts, DynTensor.F32 tb) =>
                    [DynTensor.F32 (NnOps.groupNorm {numGroups = numGroups, eps = eps, weight = SOME ts, bias = SOME tb} tx)]
                | (DynTensor.F16 tx, DynTensor.F16 ts, DynTensor.F16 tb) =>
                    [DynTensor.F16 (NnOps.groupNorm {numGroups = numGroups, eps = eps, weight = SOME ts, bias = SOME tb} tx)]
                | (DynTensor.BF16 tx, DynTensor.BF16 ts, DynTensor.BF16 tb) =>
                    [DynTensor.BF16 (NnOps.groupNorm {numGroups = numGroups, eps = eps, weight = SOME ts, bias = SOME tb} tx)]
                | _ =>
                    let
                      val xf = dynToF64 (opName, x0)
                      val sc = dynToF64 (opName, sc0)
                      val bs = dynToF64 (opName, bs0)
                    in [fromF64ToId (did, NnOps.groupNorm {numGroups = numGroups, eps = eps, weight = SOME sc, bias = SOME bs} xf)] end
              else
                let
                  val xf = dynToF64 (opName, x0)
                  val gShp = nB :: numGroups :: (cIn div numGroups) :: sp
                  val xg = Tensor.reshape (xf, gShp)
                  val axes = List.tabulate (List.length gShp - 2, fn i => i + 2)
                  val mn = Tensor.mean {axes = SOME axes, keepdims = true} xg
                  val diff = Tensor.sub (xg, mn)
                  val vr = Tensor.mean {axes = SOME axes, keepdims = true} (Tensor.mul (diff, diff))
                  val norm = Tensor.reshape (Tensor.div (diff, Tensor.sqrt (Tensor.add (vr, Tensor.scalar D.f64 eps))), xShp)
                  val sc = dynToF64 (opName, sc0)
                  val bs = dynToF64 (opName, bs0)
                  val sp1 = List.tabulate (List.length sp, fn _ => 1)
                  val (scB, bsB) =
                    if scSz = numGroups then
                      (Tensor.reshape (sc, 1 :: numGroups :: 1 :: sp1), Tensor.reshape (bs, 1 :: numGroups :: 1 :: sp1))
                    else
                      (Tensor.reshape (sc, 1 :: cIn :: sp1), Tensor.reshape (bs, 1 :: cIn :: sp1))
                  val y =
                    if scSz = numGroups then
                      Tensor.reshape (Tensor.add (Tensor.mul (Tensor.reshape (norm, gShp), scB), bsB), xShp)
                    else
                      Tensor.add (Tensor.mul (norm, scB), bsB)
                in
                  [fromF64ToId (did, y)]
                end
            end
        | "InstanceNormalization" =>
            let
              val x0 = reqIn 0
              val did = DynTensor.dtypeId x0
              val xf = dynToF64 (opName, x0)
              val xShp = Tensor.shape xf
              val rk = List.length xShp
              val () = if rk < 2 then E.shapeError (opName, "InstanceNormalization expects rank >= 2") else ()
              val cIn = List.nth (xShp, 1)
              val eps = getAttrFloat (attrs, "epsilon", 1e~5)
              val axes = List.tabulate (Int.max (0, rk - 2), fn i => i + 2)
              val mn = Tensor.mean {axes = SOME axes, keepdims = true} xf
              val diff = Tensor.sub (xf, mn)
              val vr = Tensor.mean {axes = SOME axes, keepdims = true} (Tensor.mul (diff, diff))
              val norm = Tensor.div (diff, Tensor.sqrt (Tensor.add (vr, Tensor.scalar D.f64 eps)))
              val cShp = 1 :: cIn :: List.tabulate (Int.max (0, rk - 2), fn _ => 1)
              val sc = Tensor.reshape (dynToF64 (opName, reqIn 1), cShp)
              val bs = Tensor.reshape (dynToF64 (opName, reqIn 2), cShp)
            in
              [fromF64ToId (did, Tensor.add (Tensor.mul (norm, sc), bs))]
            end
        | "LRN" =>
            let
              val x0 = reqIn 0
              val (xVals, xShp, did) = dynToReals (opName, x0)
              val (nB, cIn, sp) = case xShp of n :: c :: s => (n, c, s) | _ => E.shapeError (opName, "expected >=3D")
              val sz = getAttrInt (attrs, "size", 5)
              val () = if sz <= 0 then E.argError (opName, "LRN size must be positive") else ()
              val alpha = getAttrFloat (attrs, "alpha", 0.0001)
              val beta = getAttrFloat (attrs, "beta", 0.75)
              val bias = getAttrFloat (attrs, "bias", 1.0)
              val half = sz div 2
              val spLen = prodShape sp
              val xVec = Vector.fromList xVals
              val outArr = RealArray.array (nB * cIn * spLen, 0.0)
              val () =
                let
                  fun doB b = if b >= nB then () else
                    let
                      fun doC c = if c >= cIn then () else
                        let
                          val cLo = Int.max (0, c - half)
                          val cHi = Int.min (cIn - 1, c + (sz - 1) div 2)
                          fun doS s = if s >= spLen then () else
                            let
                              val xVal = Vector.sub (xVec, (b * cIn + c) * spLen + s)
                              fun sumSq (ci, acc) =
                                if ci > cHi then acc
                                else
                                  let val v = Vector.sub (xVec, (b * cIn + ci) * spLen + s)
                                  in sumSq (ci + 1, acc + v * v) end
                              val denom = Math.pow (bias + (alpha / Real.fromInt sz) * sumSq (cLo, 0.0), beta)
                            in
                              RealArray.update (outArr, (b * cIn + c) * spLen + s, xVal / denom);
                              doS (s + 1)
                            end
                        in doS 0; doC (c + 1) end
                    in doC 0; doB (b + 1) end
                in doB 0 end
            in
              [fromF64ToId (did, Tensor.fromRealVector (xShp, RealArray.vector outArr))]
            end
        | "Dropout" =>
            let
              val x0 = reqIn 0
              val mask = DynTensor.Bool (Tensor.full D.bool (DynTensor.shape x0, true))
            in
              [x0, mask]
            end

          (* ---- Activations ---- *)
        | "Relu" =>
            (case reqIn 0 of
               DynTensor.F64 t => [DynTensor.F64 (NnOps.relu t)]
             | DynTensor.F32 t => [DynTensor.F32 (NnOps.relu t)]
             | DynTensor.F16 t => [DynTensor.F16 (NnOps.relu t)]
             | DynTensor.BF16 t => [DynTensor.BF16 (NnOps.relu t)]
             | d => E.dtypeError (opName, "expected float tensor, got " ^ D.idName (DynTensor.dtypeId d)))
        | "LeakyRelu" =>
            let val a = getAttrFloat (attrs, "alpha", 0.01)
            in [runF64Unary (opName, fn t => Tensor.map D.f64 (fn x => if x >= 0.0 then x else a * x) t, reqIn 0)] end
        | "PRelu" =>
            [runF64Binary (opName, fn (x, s) =>
              Tensor.where' (Tensor.ge (x, Tensor.scalar D.f64 0.0), x, Tensor.mul (s, x)), reqIn 0, reqIn 1)]
        | "Elu" =>
            let val a = getAttrFloat (attrs, "alpha", 1.0)
            in [runF64Unary (opName, fn t => Tensor.map D.f64 (fn x => if x >= 0.0 then x else a * (Math.exp x - 1.0)) t, reqIn 0)] end
        | "Selu" =>
            let
              val a = getAttrFloat (attrs, "alpha", 1.6732632423543772848170429916717)
              val g = getAttrFloat (attrs, "gamma", 1.0507009873554804934193349852946)
            in [runF64Unary (opName, fn t => Tensor.map D.f64 (fn x => if x > 0.0 then g * x else g * a * (Math.exp x - 1.0)) t, reqIn 0)] end
        | "Celu" =>
            let val a = getAttrFloat (attrs, "alpha", 1.0)
            in [runF64Unary (opName, fn t => Tensor.map D.f64 (fn x => Real.max (0.0, x) + Real.min (0.0, a * (Math.exp (x / a) - 1.0))) t, reqIn 0)] end
        | "Gelu" =>
            let
              val approx = getAttrString (attrs, "approximate", "none") = "tanh"
            in
              case reqIn 0 of
                DynTensor.F64 t => [DynTensor.F64 (NnOps.gelu {approximate = approx} t)]
              | DynTensor.F32 t => [DynTensor.F32 (NnOps.gelu {approximate = approx} t)]
              | DynTensor.F16 t => [DynTensor.F16 (NnOps.gelu {approximate = approx} t)]
              | DynTensor.BF16 t => [DynTensor.BF16 (NnOps.gelu {approximate = approx} t)]
              | d => E.dtypeError (opName, "expected float tensor, got " ^ D.idName (DynTensor.dtypeId d))
            end
        | "QuickGelu" =>
            let val a = getAttrFloat (attrs, "alpha", 1.702)
            in [runF64Unary (opName, Tensor.map D.f64 (fn x => x * sigmoidR (a * x)), reqIn 0)] end
        | "Sigmoid" =>
            (case reqIn 0 of
               DynTensor.F64 t => [DynTensor.F64 (NnOps.sigmoid t)]
             | DynTensor.F32 t => [DynTensor.F32 (NnOps.sigmoid t)]
             | DynTensor.F16 t => [DynTensor.F16 (NnOps.sigmoid t)]
             | DynTensor.BF16 t => [DynTensor.BF16 (NnOps.sigmoid t)]
             | d => E.dtypeError (opName, "expected float tensor, got " ^ D.idName (DynTensor.dtypeId d)))
        | "HardSigmoid" =>
            let
              val a = getAttrFloat (attrs, "alpha", 0.2)
              val b = getAttrFloat (attrs, "beta", 0.5)
            in [runF64Unary (opName, Tensor.map D.f64 (fn x => Real.max (0.0, Real.min (1.0, a * x + b))), reqIn 0)] end
        | "HardSwish" =>
            [runF64Unary (opName, Tensor.map D.f64 (fn x => x * Real.max (0.0, Real.min (1.0, x / 6.0 + 0.5))), reqIn 0)]
        | "Tanh" => [runF64Unary (opName, Tensor.tanh, reqIn 0)]
        | "Softplus" =>
            [runF64Unary (opName, Tensor.map D.f64 (fn x => if x > 30.0 then x else Math.ln (1.0 + Math.exp x)), reqIn 0)]
        | "Softsign" =>
            [runF64Unary (opName, Tensor.map D.f64 (fn x => x / (1.0 + Real.abs x)), reqIn 0)]
        | "Mish" =>
            [runF64Unary (opName, Tensor.map D.f64 (fn x =>
              let val sp = if x > 30.0 then x else Math.ln (1.0 + Math.exp x)
              in x * Math.tanh sp end), reqIn 0)]
        | "ThresholdedRelu" =>
            let val a = getAttrFloat (attrs, "alpha", 1.0)
            in [runF64Unary (opName, Tensor.map D.f64 (fn x => if x > a then x else 0.0), reqIn 0)] end
        | "Softmax" =>
            let val ax = getAttrInt (attrs, "axis", ~1)
            in
              case reqIn 0 of
                DynTensor.F64 t => [DynTensor.F64 (NnOps.softmax {axis = ax} t)]
              | DynTensor.F32 t => [DynTensor.F32 (NnOps.softmax {axis = ax} t)]
              | DynTensor.F16 t => [DynTensor.F16 (NnOps.softmax {axis = ax} t)]
              | DynTensor.BF16 t => [DynTensor.BF16 (NnOps.softmax {axis = ax} t)]
              | d => E.dtypeError (opName, "expected float tensor, got " ^ D.idName (DynTensor.dtypeId d))
            end
        | "LogSoftmax" =>
            let val ax = getAttrInt (attrs, "axis", ~1)
            in [runF64Unary (opName, Tensor.logSoftmax {axis = ax}, reqIn 0)] end

          (* ---- Elementwise Math & Logic ---- *)
        | "Add" => [DynTensor.add (reqIn 0, reqIn 1)]
        | "Sub" => [DynTensor.sub (reqIn 0, reqIn 1)]
        | "Mul" => [DynTensor.mul (reqIn 0, reqIn 1)]
        | "Div" => [DynTensor.div (reqIn 0, reqIn 1)]
        | "Pow" => [runF64Binary (opName, Tensor.pow, reqIn 0, reqIn 1)]
        | "Mod" =>
            let val fmod = getAttrInt (attrs, "fmod", 0) <> 0
            in [dynMod (opName, fmod, reqIn 0, reqIn 1)] end
        | "Neg" => [dynNeg (opName, reqIn 0)]
        | "Abs" => [dynAbs (opName, reqIn 0)]
        | "Sign" => [dynSign (opName, reqIn 0)]
        | "Reciprocal" => [runF64Unary (opName, fn t => Tensor.div (Tensor.scalar D.f64 1.0, t), reqIn 0)]
        | "Sqrt" => [runF64Unary (opName, Tensor.sqrt, reqIn 0)]
        | "Exp" => [runF64Unary (opName, Tensor.exp, reqIn 0)]
        | "Log" => [runF64Unary (opName, Tensor.ln, reqIn 0)]
        | "Erf" => [runF64Unary (opName, Tensor.map D.f64 Special.erf, reqIn 0)]
        | "Sin" => [runF64Unary (opName, Tensor.sin, reqIn 0)]
        | "Cos" => [runF64Unary (opName, Tensor.cos, reqIn 0)]
        | "Tan" => [runF64Unary (opName, Tensor.tan, reqIn 0)]
        | "Asin" => [runF64Unary (opName, Tensor.asin, reqIn 0)]
        | "Acos" => [runF64Unary (opName, Tensor.acos, reqIn 0)]
        | "Atan" => [runF64Unary (opName, Tensor.atan, reqIn 0)]
        | "Sinh" => [runF64Unary (opName, Tensor.sinh, reqIn 0)]
        | "Cosh" => [runF64Unary (opName, Tensor.cosh, reqIn 0)]
        | "Floor" => [runF64Unary (opName, Tensor.floor, reqIn 0)]
        | "Ceil" => [runF64Unary (opName, Tensor.ceil, reqIn 0)]
        | "Round" => [runF64Unary (opName, Tensor.round, reqIn 0)]
        | "Clip" =>
            let
              val minOpt =
                case optIn 1 of
                  SOME d => SOME d
                | NONE =>
                    (case findAttr (attrs, "min") of
                       SOME (Onnx.AttrFloat r) => SOME (DynTensor.F64 (Tensor.scalar D.f64 r))
                     | _ => NONE)
              val maxOpt =
                case optIn 2 of
                  SOME d => SOME d
                | NONE =>
                    (case findAttr (attrs, "max") of
                       SOME (Onnx.AttrFloat r) => SOME (DynTensor.F64 (Tensor.scalar D.f64 r))
                     | _ => NONE)
            in [dynClip (opName, reqIn 0, minOpt, maxOpt)] end
        | "Min" =>
            let
              val xs = inList ()
              val () = if List.null xs then E.argError (opName, "Min requires at least 1 input") else ()
            in [List.foldl (fn (d, acc) => dynMinimum (opName, acc, d)) (List.hd xs) (List.tl xs)] end
        | "Max" =>
            let
              val xs = inList ()
              val () = if List.null xs then E.argError (opName, "Max requires at least 1 input") else ()
            in [List.foldl (fn (d, acc) => dynMaximum (opName, acc, d)) (List.hd xs) (List.tl xs)] end
        | "Sum" =>
            let
              val xs = inList ()
              val () = if List.null xs then E.argError (opName, "Sum requires at least 1 input") else ()
            in [List.foldl (fn (d, acc) => DynTensor.add (acc, d)) (List.hd xs) (List.tl xs)] end
        | "Mean" =>
            let
              val xs = inList ()
              val () = if List.null xs then E.argError (opName, "Mean requires at least 1 input") else ()
              val s = List.foldl (fn (d, acc) => DynTensor.add (acc, d)) (List.hd xs) (List.tl xs)
              val n = Real.fromInt (List.length xs)
            in [runF64Unary (opName, fn t => Tensor.div (t, Tensor.scalar D.f64 n), s)] end
        | "Where" => [dynWhere (opName, reqIn 0, reqIn 1, reqIn 2)]
        | "Equal" => [cmpMask (opName, Real.==, op =, op =, reqIn 0, reqIn 1)]
        | "Less" => [cmpMask (opName, Real.<, IntInf.<, fn (a, b) => not a andalso b, reqIn 0, reqIn 1)]
        | "LessOrEqual" => [cmpMask (opName, Real.<=, IntInf.<=, fn (a, b) => not a orelse b, reqIn 0, reqIn 1)]
        | "Greater" => [cmpMask (opName, Real.>, IntInf.>, fn (a, b) => a andalso not b, reqIn 0, reqIn 1)]
        | "GreaterOrEqual" => [cmpMask (opName, Real.>=, IntInf.>=, fn (a, b) => a orelse not b, reqIn 0, reqIn 1)]
        | "And" => [DynTensor.Bool (Tensor.logicalAnd (DynTensor.unpackExn D.bool (reqIn 0), DynTensor.unpackExn D.bool (reqIn 1)))]
        | "Or" => [DynTensor.Bool (Tensor.logicalOr (DynTensor.unpackExn D.bool (reqIn 0), DynTensor.unpackExn D.bool (reqIn 1)))]
        | "Xor" => [DynTensor.Bool (Tensor.logicalXor (DynTensor.unpackExn D.bool (reqIn 0), DynTensor.unpackExn D.bool (reqIn 1)))]
        | "Not" => [DynTensor.Bool (Tensor.logicalNot (DynTensor.unpackExn D.bool (reqIn 0)))]
        | "IsNaN" => [DynTensor.Bool (Tensor.isNan (dynToF64 (opName, reqIn 0)))]
        | "IsInf" =>
            let
              val detNeg = getAttrInt (attrs, "detect_negative", 1) <> 0
              val detPos = getAttrInt (attrs, "detect_positive", 1) <> 0
              val tf = dynToF64 (opName, reqIn 0)
            in
              [DynTensor.Bool (Tensor.map D.bool (fn x =>
                not (Real.isFinite x) andalso not (Real.isNan x)
                andalso ((x > 0.0 andalso detPos) orelse (x < 0.0 andalso detNeg))) tf)]
            end
        | "BitwiseAnd" =>
            let val (pa, pb) = DynTensor.promotePair (reqIn 0, reqIn 1)
            in case (pa, pb) of
                 (DynTensor.I64 a, DynTensor.I64 b) => [DynTensor.I64 (Tensor.bitAnd (a, b))]
               | (DynTensor.I32 a, DynTensor.I32 b) => [DynTensor.I32 (Tensor.bitAnd (a, b))]
               | (DynTensor.U8 a, DynTensor.U8 b) => [DynTensor.U8 (Tensor.bitAnd (a, b))]
               | (DynTensor.I8 a, DynTensor.I8 b) => [DynTensor.I8 (Tensor.bitAnd (a, b))]
               | _ => E.dtypeError (opName, "expected integer tensor")
            end
        | "BitwiseOr" =>
            let val (pa, pb) = DynTensor.promotePair (reqIn 0, reqIn 1)
            in case (pa, pb) of
                 (DynTensor.I64 a, DynTensor.I64 b) => [DynTensor.I64 (Tensor.bitOr (a, b))]
               | (DynTensor.I32 a, DynTensor.I32 b) => [DynTensor.I32 (Tensor.bitOr (a, b))]
               | (DynTensor.U8 a, DynTensor.U8 b) => [DynTensor.U8 (Tensor.bitOr (a, b))]
               | (DynTensor.I8 a, DynTensor.I8 b) => [DynTensor.I8 (Tensor.bitOr (a, b))]
               | _ => E.dtypeError (opName, "expected integer tensor")
            end
        | "BitwiseXor" =>
            let val (pa, pb) = DynTensor.promotePair (reqIn 0, reqIn 1)
            in case (pa, pb) of
                 (DynTensor.I64 a, DynTensor.I64 b) => [DynTensor.I64 (Tensor.bitXor (a, b))]
               | (DynTensor.I32 a, DynTensor.I32 b) => [DynTensor.I32 (Tensor.bitXor (a, b))]
               | (DynTensor.U8 a, DynTensor.U8 b) => [DynTensor.U8 (Tensor.bitXor (a, b))]
               | (DynTensor.I8 a, DynTensor.I8 b) => [DynTensor.I8 (Tensor.bitXor (a, b))]
               | _ => E.dtypeError (opName, "expected integer tensor")
            end
        | "BitwiseNot" =>
            (case reqIn 0 of
               DynTensor.I64 a => [DynTensor.I64 (Tensor.bitNot a)]
             | DynTensor.I32 a => [DynTensor.I32 (Tensor.bitNot a)]
             | DynTensor.U8 a => [DynTensor.U8 (Tensor.bitNot a)]
             | DynTensor.I8 a => [DynTensor.I8 (Tensor.bitNot a)]
             | _ => E.dtypeError (opName, "expected integer tensor"))

          (* ---- Shape, Indexing & Manipulation ---- *)
        | "Reshape" =>
            let
              val x0 = reqIn 0
              val xShp = DynTensor.shape x0
              val allowZero = getAttrInt (attrs, "allowzero", 0) <> 0
              val rawShpInf = dynToIntInfs (opName, reqIn 1)
              val () =
                if List.length rawShpInf > #maxRank lim then
                  E.limitError (opName, "Reshape output rank exceeds maxRank")
                else ()
              val neg1 = IntInf.fromInt ~1
              val zero = IntInf.fromInt 0
              val hasZeroRaw = List.exists (fn d => d = zero) rawShpInf
              val negCount = List.length (List.filter (fn d => d = neg1) rawShpInf)
              val () =
                if negCount > 1 then
                  E.shapeError (opName, "Reshape target shape can contain at most one -1")
                else if allowZero andalso hasZeroRaw andalso negCount > 0 then
                  E.shapeError (opName, "Reshape with allowzero=1 cannot contain both 0 and -1")
                else ()
              fun resolveInf ([], _) = []
                | resolveInf (d :: ds, i) =
                    if IntInf.< (d, neg1) then
                      E.shapeError (opName, "Reshape invalid negative dimension " ^ IntInf.toString d)
                    else if d = zero andalso not allowZero then
                      if i < List.length xShp then IntInf.fromInt (List.nth (xShp, i)) :: resolveInf (ds, i + 1)
                      else E.shapeError (opName, "Reshape 0 dim exceeds input rank")
                    else d :: resolveInf (ds, i + 1)
              val resolvedInf = resolveInf (rawShpInf, 0)
              val inSizeInf = IntInf.fromInt (DynTensor.size x0)
              val knownProdInf =
                List.foldl (fn (d, acc) => if d = neg1 then acc else IntInf.* (acc, d))
                  (IntInf.fromInt 1) resolvedInf
              val finalInf =
                if negCount = 1 then
                  if knownProdInf = zero then
                    if inSizeInf = zero then
                      E.shapeError (opName, "Reshape cannot infer -1 dimension when another dimension is 0")
                    else E.shapeError (opName, "Reshape size mismatch")
                  else if IntInf.mod (inSizeInf, knownProdInf) <> zero then
                    E.shapeError (opName, "Reshape input size not divisible by target shape")
                  else
                    let val infD = IntInf.div (inSizeInf, knownProdInf)
                    in List.map (fn d => if d = neg1 then infD else d) resolvedInf end
                else
                  (if knownProdInf <> inSizeInf then
                     E.shapeError (opName, "Reshape element count mismatch")
                   else ();
                   resolvedInf)
              val finalShp = validateShapeInf (opName, lim, finalInf, dtypeByteSize (DynTensor.dtypeId x0))
            in
              [DynTensor.reshape (x0, finalShp)]
            end
        | "Transpose" =>
            let
              val x0 = reqIn 0
              val rk = DynTensor.rank x0
              val perm =
                case getAttrInts (attrs, "perm") of
                  SOME ps => ps
                | NONE => List.tabulate (rk, fn i => rk - 1 - i)
            in
              [dynPermute (x0, perm)]
            end
        | "Squeeze" =>
            let
              val x0 = reqIn 0
              val shp = DynTensor.shape x0
              val rk = List.length shp
              val axsOpt =
                case optIn 1 of
                  SOME d => SOME (List.map (fn a => normAxis (opName, rk, a)) (dynToInts (opName, d)))
                | NONE => Option.map (List.map (fn a => normAxis (opName, rk, a))) (getAttrInts (attrs, "axes"))
              val newShp =
                case axsOpt of
                  NONE => List.filter (fn d => d <> 1) shp
                | SOME axs =>
                    List.mapPartial (fn (i, d) =>
                      if List.exists (fn a => a = i) axs then
                        if d = 1 then NONE else E.shapeError (opName, "cannot squeeze non-1 axis")
                      else SOME d) (List.tabulate (rk, fn i => (i, List.nth (shp, i))))
            in
              [DynTensor.reshape (x0, newShp)]
            end
        | "Unsqueeze" =>
            let
              val x0 = reqIn 0
              val shp = DynTensor.shape x0
              val axsRaw =
                case optIn 1 of
                  SOME d => dynToInts (opName, d)
                | NONE => Option.getOpt (getAttrInts (attrs, "axes"), [])
              val newRk = List.length shp + List.length axsRaw
              val axs = List.map (fn a => normAxis (opName, newRk, a)) axsRaw
              fun build (i, rem) =
                if i >= newRk then []
                else if List.exists (fn a => a = i) axs then 1 :: build (i + 1, rem)
                else case rem of d :: ds => d :: build (i + 1, ds) | [] => []
            in
              [DynTensor.reshape (x0, build (0, shp))]
            end
        | "Flatten" =>
            let
              val x0 = reqIn 0
              val shp = DynTensor.shape x0
              val rk = List.length shp
              val ax = normAxis (opName, rk + 1, getAttrInt (attrs, "axis", 1))
              val d0 = prodShape (List.take (shp, ax))
              val d1 = prodShape (List.drop (shp, ax))
            in
              [DynTensor.reshape (x0, [d0, d1])]
            end
        | "Concat" =>
            let
              val ins = inList ()
              val () = if List.null ins then E.argError (opName, "Concat requires at least 1 input") else ()
              val rk = DynTensor.rank (List.hd ins)
              val ax = normAxis (opName, rk, getAttrInt (attrs, "axis", 0))
            in
              [dynConcat (ax, ins)]
            end
        | "Split" =>
            let
              val x0 = reqIn 0
              val shp = DynTensor.shape x0
              val rk = List.length shp
              val ax = normAxis (opName, rk, getAttrInt (attrs, "axis", 0))
              val dimLen = List.nth (shp, ax)
              val sizes =
                case optIn 1 of
                  SOME d => dynToInts (opName, d)
                | NONE =>
                    (case getAttrInts (attrs, "split") of
                       SOME s => s
                     | NONE =>
                         let
                           val numOut = getAttrInt (attrs, "num_outputs", List.length (#output nd))
                           val nOut = Int.max (1, numOut)
                           val chunk = (dimLen + nOut - 1) div nOut
                           fun mk (rem, k) =
                             if k <= 0 then []
                             else let val take = Int.min (rem, chunk) in take :: mk (rem - take, k - 1) end
                         in mk (dimLen, nOut) end)
            in
              dynSplit (ax, sizes, x0)
            end
        | "Slice" =>
            let
              val x0 = reqIn 0
              val shp = DynTensor.shape x0
              val rk = List.length shp
              val (starts, ends, axesOpt, stepsOpt) =
                if List.length (#input nd) >= 3 then
                  (dynToIntInfs (opName, reqIn 1),
                   dynToIntInfs (opName, reqIn 2),
                   Option.map (fn d => dynToInts (opName, d)) (optIn 3),
                   Option.map (fn d => dynToIntInfs (opName, d)) (optIn 4))
                else
                  (Option.getOpt (getAttrIntInfs (attrs, "starts"), []),
                   Option.getOpt (getAttrIntInfs (attrs, "ends"), []),
                   getAttrInts (attrs, "axes"),
                   NONE)
              val nSlice = List.length starts
              val () =
                if List.length ends <> nSlice then
                  E.shapeError (opName, "Slice starts and ends must have equal length")
                else ()
              val axes =
                case axesOpt of
                  SOME axs =>
                    if List.length axs <> nSlice then
                      E.shapeError (opName, "Slice axes length must match starts length")
                    else List.map (fn a => normAxis (opName, rk, a)) axs
                | NONE =>
                    if nSlice > rk then E.shapeError (opName, "Slice starts length exceeds tensor rank")
                    else List.tabulate (nSlice, fn i => i)
              val () =
                let
                  val seen = Array.array (rk, false)
                in
                  List.app (fn a =>
                    if Array.sub (seen, a) then E.argError (opName, "Slice duplicate axis " ^ Int.toString a)
                    else Array.update (seen, a, true)) axes
                end
              val steps =
                case stepsOpt of
                  SOME sps =>
                    if List.length sps <> nSlice then
                      E.shapeError (opName, "Slice steps length must match starts length")
                    else sps
                | NONE => List.tabulate (nSlice, fn _ => IntInf.fromInt 1)
              val items = Array.array (rk, Tensor.All)
              val zero = IntInf.fromInt 0
              val neg1 = IntInf.fromInt ~1
              val () =
                List.app (fn i =>
                  let
                    val ax = List.nth (axes, i)
                    val dInt = List.nth (shp, ax)
                    val dimLen = IntInf.fromInt dInt
                    val rawSt = List.nth (starts, i)
                    val rawEn = List.nth (ends, i)
                    val sp = List.nth (steps, i)
                    val () =
                      if sp = zero then E.argError (opName, "Slice step cannot be zero")
                      else ()
                    val stAdj = if IntInf.< (rawSt, zero) then IntInf.+ (rawSt, dimLen) else rawSt
                    val enAdj = if IntInf.< (rawEn, zero) then IntInf.+ (rawEn, dimLen) else rawEn
                    val item =
                      if IntInf.> (sp, zero) then
                        let
                          val st = IntInf.max (zero, IntInf.min (dimLen, stAdj))
                          val en = IntInf.max (zero, IntInf.min (dimLen, enAdj))
                        in
                          if IntInf.>= (st, en) then
                            Tensor.Range {start = SOME 0, stop = SOME 0, step = SOME 1}
                          else
                            let
                              val maxSp = IntInf.fromInt (dInt + 1)
                              val spClamped = IntInf.toInt (IntInf.min (sp, maxSp))
                            in
                              Tensor.Range {start = SOME (IntInf.toInt st), stop = SOME (IntInf.toInt en), step = SOME spClamped}
                            end
                        end
                      else
                        let
                          val hi = IntInf.- (dimLen, IntInf.fromInt 1)
                          val st = IntInf.max (neg1, IntInf.min (hi, stAdj))
                          val en = IntInf.max (neg1, IntInf.min (hi, enAdj))
                        in
                          if IntInf.<= (st, en) then
                            Tensor.Range {start = SOME 0, stop = SOME 0, step = SOME 1}
                          else
                            let
                              val minSp = IntInf.fromInt (~(dInt + 1))
                              val spClamped = IntInf.toInt (IntInf.max (sp, minSp))
                              val stopOpt = if IntInf.< (en, zero) then NONE else SOME (IntInf.toInt en)
                            in
                              Tensor.Range {start = SOME (IntInf.toInt st), stop = stopOpt, step = SOME spClamped}
                            end
                        end
                  in
                    Array.update (items, ax, item)
                  end) (List.tabulate (nSlice, fn i => i))
              val sliceList = Array.foldr op :: [] items
            in
              [DynTensor.contiguous (DynTensor.slice (x0, sliceList))]
            end
        | "Gather" =>
            let
              val x0 = reqIn 0
              val xShp = DynTensor.shape x0
              val rk = List.length xShp
              val ax = normAxis (opName, rk, getAttrInt (attrs, "axis", 0))
              val idx = dynToI64 (opName, reqIn 1)
              val outShp = List.take (xShp, ax) @ Tensor.shape idx @ List.drop (xShp, ax + 1)
              val () = L.validateTensorSize lim outShp (dtypeByteSize (DynTensor.dtypeId x0))
            in [dynTake (ax, x0, idx)] end
        | "GatherElements" =>
            let
              val x0 = reqIn 0
              val rk = DynTensor.rank x0
              val ax = normAxis (opName, rk, getAttrInt (attrs, "axis", 0))
              val idx = dynToI64 (opName, reqIn 1)
            in [dynGatherElements (ax, x0, idx)] end
        | "GatherND" =>
            let
              val x0 = reqIn 0
              val idx = dynToI64 (opName, reqIn 1)
              val bDims = getAttrInt (attrs, "batch_dims", 0)
              val xShp = DynTensor.shape x0
              val iShp = Tensor.shape idx
              val iRk = List.length iShp
              val () =
                if iRk < 1 then E.shapeError (opName, "GatherND indices must have rank >= 1")
                else if bDims < 0 orelse bDims >= iRk then E.argError (opName, "GatherND invalid batch_dims")
                else ()
              val k = List.nth (iShp, iRk - 1)
              val () =
                if k < 0 orelse bDims + k > List.length xShp then
                  E.shapeError (opName, "GatherND batch_dims + indices[-1] exceeds data rank")
                else if List.take (iShp, bDims) <> List.take (xShp, bDims) then
                  E.shapeError (opName, "GatherND batch dimensions mismatch")
                else ()
              val sliceShp = List.drop (xShp, bDims + k)
              val outShp = List.take (iShp, iRk - 1) @ sliceShp
              val () = L.validateTensorSize lim outShp 8
              val (xVals, _, did) = dynToReals (opName, x0)
              val xVec = Vector.fromList xVals
              val iVec = Tensor.toVector idx
              val numIdx = prodShape (List.take (iShp, iRk - 1))
              val sliceLen = prodShape sliceShp
              fun cStr [] = [] | cStr [_] = [1] | cStr (_ :: r) = let val rs = cStr r in (List.hd r * List.hd rs) :: rs end
              val xStr = Vector.fromList (cStr xShp)
              val outArr = RealArray.array (numIdx * sliceLen, 0.0)
              val batchRest = prodShape (List.drop (List.take (iShp, iRk - 1), bDims))
              val () =
                let
                  fun doEntry m =
                    if m >= numIdx then ()
                    else
                      let
                        val bCoords =
                          if bDims = 0 then []
                          else
                            let
                              val bLin = m div Int.max (1, batchRest)
                              fun dec (d, rem) =
                                if d >= bDims then []
                                else
                                  let val stride = prodShape (List.drop (List.take (xShp, bDims), d + 1))
                                  in (rem div stride) :: dec (d + 1, rem mod stride) end
                            in dec (0, bLin) end
                        val idxCoords =
                          List.tabulate (k, fn j =>
                            Int64.toInt (Vector.sub (iVec, m * k + j))
                            handle Overflow => E.argError (opName, "GatherND index out of bounds"))
                        val fullPrefix = bCoords @ idxCoords
                        val srcBase =
                          List.foldl (fn (d, off) =>
                            let
                              val dimLen = List.nth (xShp, d)
                              val c = List.nth (fullPrefix, d)
                              val cNorm = if c < 0 then c + dimLen else c
                              val () =
                                if cNorm < 0 orelse cNorm >= dimLen then
                                  E.argError (opName, "GatherND index " ^ Int.toString c ^ " out of bounds for dim " ^ Int.toString dimLen)
                                else ()
                            in off + cNorm * Vector.sub (xStr, d) end) 0 (List.tabulate (bDims + k, fn i => i))
                        val dstBase = m * sliceLen
                        fun copyS j =
                          if j >= sliceLen then ()
                          else (RealArray.update (outArr, dstBase + j, Vector.sub (xVec, srcBase + j)); copyS (j + 1))
                      in copyS 0; doEntry (m + 1) end
                in doEntry 0 end
            in
              [fromF64ToId (did, Tensor.fromRealVector (outShp, RealArray.vector outArr))]
            end
        | "Scatter" =>
            let
              val dst = reqIn 0
              val rk = DynTensor.rank dst
              val ax = normAxis (opName, rk, getAttrInt (attrs, "axis", 0))
            in [dynScatterElements (ax, false, dst, dynToI64 (opName, reqIn 1), reqIn 2)] end
        | "ScatterElements" =>
            let
              val dst = reqIn 0
              val rk = DynTensor.rank dst
              val ax = normAxis (opName, rk, getAttrInt (attrs, "axis", 0))
              val red = getAttrString (attrs, "reduction", "none")
            in [dynScatterElements (ax, red = "add", dst, dynToI64 (opName, reqIn 1), reqIn 2)] end
        | "ScatterND" =>
            let
              val dst = reqIn 0
              val idx = dynToI64 (opName, reqIn 1)
              val upd = reqIn 2
              val red = getAttrString (attrs, "reduction", "none")
              val (dVals, dShp, did) = dynToReals (opName, dst)
              val (uVals, uShp, _) = dynToReals (opName, upd)
              val iShp = Tensor.shape idx
              val iRk = List.length iShp
              val () = if iRk < 1 then E.shapeError (opName, "ScatterND indices must have rank >= 1") else ()
              val k = List.nth (iShp, iRk - 1)
              val () =
                if k < 0 orelse k > List.length dShp then
                  E.shapeError (opName, "ScatterND indices[-1] exceeds data rank")
                else if uShp <> (List.take (iShp, iRk - 1) @ List.drop (dShp, k)) then
                  E.shapeError (opName, "ScatterND updates shape mismatch")
                else ()
              val numIdx = prodShape (List.take (iShp, iRk - 1))
              val sliceLen = prodShape (List.drop (dShp, k))
              fun cStr [] = [] | cStr [_] = [1] | cStr (_ :: r) = let val rs = cStr r in (List.hd r * List.hd rs) :: rs end
              val dStr = Vector.fromList (cStr dShp)
              val outArr = RealArray.fromList dVals
              val iVec = Tensor.toVector idx
              val uVec = Vector.fromList uVals
              val () =
                let
                  fun doM m =
                    if m >= numIdx then ()
                    else
                      let
                        val dstBase =
                          List.foldl (fn (d, off) =>
                            let
                              val dimLen = List.nth (dShp, d)
                              val c =
                                Int64.toInt (Vector.sub (iVec, m * k + d))
                                handle Overflow => E.argError (opName, "ScatterND index out of bounds")
                              val cn = if c < 0 then c + dimLen else c
                              val () =
                                if cn < 0 orelse cn >= dimLen then
                                  E.argError (opName, "ScatterND index " ^ Int.toString c ^ " out of bounds for dim " ^ Int.toString dimLen)
                                else ()
                            in off + cn * Vector.sub (dStr, d) end) 0 (List.tabulate (k, fn i => i))
                        val srcBase = m * sliceLen
                        fun copyU j =
                          if j >= sliceLen then ()
                          else
                            let
                              val uv = Vector.sub (uVec, srcBase + j)
                              val cur = RealArray.sub (outArr, dstBase + j)
                              val nv = if red = "add" then cur + uv else if red = "mul" then cur * uv else uv
                            in RealArray.update (outArr, dstBase + j, nv); copyU (j + 1) end
                      in copyU 0; doM (m + 1) end
                in doM 0 end
            in
              [fromF64ToId (did, Tensor.fromRealVector (dShp, RealArray.vector outArr))]
            end
        | "Tile" =>
            let
              val x0 = reqIn 0
              val xShp = DynTensor.shape x0
              val repsInf = dynToIntInfs (opName, reqIn 1)
              val () =
                if List.length repsInf <> List.length xShp then
                  E.shapeError (opName, "Tile repeats length must match input rank")
                else ()
              val reps =
                List.map (fn r =>
                  if IntInf.< (r, IntInf.fromInt 0) then E.argError (opName, "Tile repeats must be non-negative")
                  else IntInf.toInt r handle Overflow => E.limitError (opName, "Tile repeat exceeds platform int")) repsInf
              val outShpInf = ListPair.map (fn (d, r) => IntInf.* (IntInf.fromInt d, r)) (xShp, repsInf)
              val _ = validateShapeInf (opName, lim, outShpInf, dtypeByteSize (DynTensor.dtypeId x0))
            in [dynTile (x0, reps)] end
        | "Expand" =>
            let
              val x0 = reqIn 0
              val xShpInf = List.map IntInf.fromInt (DynTensor.shape x0)
              val tgtInf = dynToIntInfs (opName, reqIn 1)
              val () =
                List.app (fn d =>
                  if IntInf.< (d, IntInf.fromInt 0) then E.shapeError (opName, "Expand negative target dim") else ())
                  tgtInf
              val outShpInf = broadcastShapesInf (opName, xShpInf, tgtInf)
              val outShp = validateShapeInf (opName, lim, outShpInf, dtypeByteSize (DynTensor.dtypeId x0))
            in [dynBroadcastTo (x0, outShp)] end
        | "Pad" =>
            let
              val x0 = reqIn 0
              val xShp = DynTensor.shape x0
              val rk = List.length xShp
              val mode = getAttrString (attrs, "mode", "constant")
              val rawPadsInf =
                case optIn 1 of
                  SOME d => dynToIntInfs (opName, d)
                | NONE => Option.getOpt (getAttrIntInfs (attrs, "pads"), List.tabulate (rk * 2, fn _ => IntInf.fromInt 0))
              val axesOpt = Option.map (fn d => dynToInts (opName, d)) (optIn 3)
              val widthsInf = Array.array (rk, (IntInf.fromInt 0, IntInf.fromInt 0))
              val () =
                case axesOpt of
                  NONE =>
                    if List.length rawPadsInf <> 2 * rk then
                      E.shapeError (opName, "Pad pads length must equal 2 * rank")
                    else
                      List.app (fn i =>
                        Array.update (widthsInf, i, (List.nth (rawPadsInf, i), List.nth (rawPadsInf, rk + i))))
                        (List.tabulate (rk, fn i => i))
                | SOME axs =>
                    let val m = List.length axs
                    in
                      if List.length rawPadsInf <> 2 * m then
                        E.shapeError (opName, "Pad pads length must equal 2 * axes length")
                      else
                        List.app (fn i =>
                          let val ax = normAxis (opName, rk, List.nth (axs, i))
                          in Array.update (widthsInf, ax, (List.nth (rawPadsInf, i), List.nth (rawPadsInf, m + i))) end)
                          (List.tabulate (m, fn i => i))
                    end
              val outShpInf =
                List.tabulate (rk, fn i =>
                  let
                    val (pB, pE) = Array.sub (widthsInf, i)
                    val () =
                      if IntInf.< (pB, IntInf.fromInt 0) orelse IntInf.< (pE, IntInf.fromInt 0) then
                        E.argError (opName, "Pad negative padding is not supported")
                      else ()
                  in
                    IntInf.+ (IntInf.fromInt (List.nth (xShp, i)), IntInf.+ (pB, pE))
                  end)
              val _ = validateShapeInf (opName, lim, outShpInf, dtypeByteSize (DynTensor.dtypeId x0))
              val widths =
                List.tabulate (rk, fn i =>
                  let val (pB, pE) = Array.sub (widthsInf, i)
                  in (IntInf.toInt pB, IntInf.toInt pE) end)
              val cOpt =
                case optIn 2 of
                  SOME d => SOME d
                | NONE =>
                    (case findAttr (attrs, "value") of
                       SOME (Onnx.AttrFloat r) => SOME (DynTensor.F64 (Tensor.scalar D.f64 r))
                     | _ => NONE)
            in
              [dynPad (mode, widths, cOpt, x0)]
            end
        | "Constant" =>
            (case findAttr (attrs, "value") of
               SOME (Onnx.AttrTensor tp) => [Onnx.toDynTensor tp]
             | _ =>
                 (case findAttr (attrs, "value_float") of
                    SOME (Onnx.AttrFloat r) => [DynTensor.F32 (Tensor.scalar D.f32 (Real32.fromLarge IEEEReal.TO_NEAREST r))]
                  | _ =>
                      (case findAttr (attrs, "value_floats") of
                         SOME (Onnx.AttrFloats rs) => [DynTensor.F32 (Tensor.fromList D.f32 ([List.length rs], List.map (fn r => Real32.fromLarge IEEEReal.TO_NEAREST r) rs))]
                       | _ =>
                           (case findAttr (attrs, "value_int") of
                              SOME (Onnx.AttrInt v) => [DynTensor.I64 (Tensor.scalar D.i64 (Int64.fromLarge v))]
                            | _ =>
                                (case findAttr (attrs, "value_ints") of
                                   SOME (Onnx.AttrInts vs) => [DynTensor.I64 (Tensor.fromList D.i64 ([List.length vs], List.map Int64.fromLarge vs))]
                                 | _ => E.argError (opName, "unsupported Constant attribute"))))))
        | "ConstantOfShape" =>
            let
              val shpInf = dynToIntInfs (opName, reqIn 0)
              val fillDyn =
                case findAttr (attrs, "value") of
                  SOME (Onnx.AttrTensor tp) => Onnx.toDynTensor tp
                | _ => DynTensor.F32 (Tensor.scalar D.f32 0.0)
              val did = DynTensor.dtypeId fillDyn
              val shp = validateShapeInf (opName, lim, shpInf, Int.max (dtypeByteSize did, 1))
            in
              case fillDyn of
                DynTensor.F64 t => [DynTensor.F64 (Tensor.full D.f64 (shp, Tensor.item t))]
              | DynTensor.F32 t => [DynTensor.F32 (Tensor.full D.f32 (shp, Tensor.item t))]
              | DynTensor.F16 t => [DynTensor.F16 (Tensor.full D.f16 (shp, Tensor.item t))]
              | DynTensor.BF16 t => [DynTensor.BF16 (Tensor.full D.bf16 (shp, Tensor.item t))]
              | DynTensor.I64 t => [DynTensor.I64 (Tensor.full D.i64 (shp, Tensor.item t))]
              | DynTensor.I32 t => [DynTensor.I32 (Tensor.full D.i32 (shp, Tensor.item t))]
              | DynTensor.I16 t => [DynTensor.I16 (Tensor.full D.i16 (shp, Tensor.item t))]
              | DynTensor.I8 t => [DynTensor.I8 (Tensor.full D.i8 (shp, Tensor.item t))]
              | DynTensor.U64 t => [DynTensor.U64 (Tensor.full D.u64 (shp, Tensor.item t))]
              | DynTensor.U32 t => [DynTensor.U32 (Tensor.full D.u32 (shp, Tensor.item t))]
              | DynTensor.U16 t => [DynTensor.U16 (Tensor.full D.u16 (shp, Tensor.item t))]
              | DynTensor.U8 t => [DynTensor.U8 (Tensor.full D.u8 (shp, Tensor.item t))]
              | DynTensor.Bool t => [DynTensor.Bool (Tensor.full D.bool (shp, Tensor.item t))]
              | _ =>
                  let
                    val _ = validateShapeInf (opName, lim, shpInf, 8)
                    val r = dynSingleReal (opName, fillDyn)
                  in [DynTensor.cast did (DynTensor.F64 (Tensor.full D.f64 (shp, r)))] end
            end
        | "Identity" => [reqIn 0]
        | "Shape" =>
            let
              val shp = DynTensor.shape (reqIn 0)
              val rk = List.length shp
              val st0 = getAttrInt (attrs, "start", 0)
              val st = if st0 < 0 then Int.max (0, st0 + rk) else Int.min (rk, st0)
              val en0 = getAttrInt (attrs, "end", rk)
              val en = if en0 < 0 then Int.max (0, en0 + rk) else Int.min (rk, en0)
              val sliced = if en <= st then [] else List.take (List.drop (shp, st), en - st)
            in
              [DynTensor.I64 (Tensor.fromList D.i64 ([List.length sliced], List.map Int64.fromInt sliced))]
            end
        | "Size" => [DynTensor.I64 (Tensor.scalar D.i64 (Int64.fromInt (DynTensor.size (reqIn 0))))]
        | "Cast" =>
            let
              val toCode = getAttrInt (attrs, "to", 1)
              val dt = Onnx.dataTypeFromInt toCode
            in [DynTensor.cast (onnxDtToDtypeId dt) (reqIn 0)] end
        | "CastLike" => [DynTensor.cast (DynTensor.dtypeId (reqIn 1)) (reqIn 0)]
        | "Range" =>
            let
              val sDyn = reqIn 0
              val did = DynTensor.dtypeId sDyn
              val s = dynSingleReal (opName, sDyn)
              val l = dynSingleReal (opName, reqIn 1)
              val d = dynSingleReal (opName, reqIn 2)
              val () =
                if not (Real.isFinite s) orelse not (Real.isFinite l) orelse not (Real.isFinite d) then
                  E.argError (opName, "Range start/limit/delta must be finite")
                else if Real.== (d, 0.0) then
                  E.argError (opName, "Range delta cannot be zero")
                else ()
              val rawCnt = (l - s) / d
              val cntInf =
                if not (Real.isFinite rawCnt) then
                  E.limitError (opName, "Range element count overflow")
                else if rawCnt <= 0.0 then IntInf.fromInt 0
                else if rawCnt > Real.fromLargeInt (#maxElements lim) then
                  E.limitError (opName, "Range element count exceeds maxElements")
                else Real.toLargeInt IEEEReal.TO_POSINF rawCnt
              val _ = validateShapeInf (opName, lim, [cntInf], 8)
              val t = Tensor.arange {start = s, stop = l, step = d}
            in [DynTensor.cast did (DynTensor.F64 t)] end
        | "OneHot" =>
            let
              val idxT = dynToI64 (opName, reqIn 0)
              val depthInf = dynSingleIntInf (opName, reqIn 1)
              val () =
                if IntInf.< (depthInf, IntInf.fromInt 0) then
                  E.argError (opName, "OneHot depth must be non-negative")
                else ()
              val vals = dynToF64 (opName, reqIn 2)
              val () =
                if Tensor.shape vals <> [2] then
                  E.shapeError (opName, "OneHot values must have shape [2]")
                else ()
              val offV = Tensor.get (vals, [0])
              val onV = Tensor.get (vals, [1])
              val did = DynTensor.dtypeId (reqIn 2)
              val iShp = Tensor.shape idxT
              val rk = List.length iShp
              val ax = normAxis (opName, rk + 1, getAttrInt (attrs, "axis", ~1))
              val outShpInf =
                List.map IntInf.fromInt (List.take (iShp, ax))
                @ [depthInf]
                @ List.map IntInf.fromInt (List.drop (iShp, ax))
              val outShp = validateShapeInf (opName, lim, outShpInf, 8)
              val depth = IntInf.toInt depthInf
              val nTotal = prodShape outShp
              val outArr = RealArray.array (nTotal, offV)
              val iVec = Tensor.toVector idxT
              val pre = prodShape (List.take (iShp, ax))
              val post = prodShape (List.drop (iShp, ax))
              val () =
                if depth = 0 then ()
                else
                  let
                    fun doPre p = if p >= pre then () else
                      let
                        fun doPost q = if q >= post then () else
                          let
                            val rawInf = Int64.toLarge (Vector.sub (iVec, p * post + q))
                            val ciInf = if IntInf.< (rawInf, IntInf.fromInt 0) then IntInf.+ (rawInf, depthInf) else rawInf
                          in
                            if IntInf.>= (ciInf, IntInf.fromInt 0) andalso IntInf.< (ciInf, depthInf) then
                              RealArray.update (outArr, (p * depth + IntInf.toInt ciInf) * post + q, onV)
                            else ();
                            doPost (q + 1)
                          end
                      in doPost 0; doPre (p + 1) end
                  in doPre 0 end
            in
              [fromF64ToId (did, Tensor.fromRealVector (outShp, RealArray.vector outArr))]
            end
        | "EyeLike" =>
            let
              val x0 = reqIn 0
              val (rows, cols) = case DynTensor.shape x0 of [r, c] => (r, c) | _ => E.shapeError (opName, "expected 2-D")
              val () = L.validateTensorSize lim [rows, cols] 8
              val k = getAttrInt (attrs, "k", 0)
              val did =
                case findAttr (attrs, "dtype") of
                  SOME (Onnx.AttrInt dtCode) => onnxDtToDtypeId (Onnx.dataTypeFromInt (IntInf.toInt dtCode handle Overflow => E.argError (opName, "invalid dtype")))
                | _ => DynTensor.dtypeId x0
            in
              [DynTensor.cast did (DynTensor.F64 (Tensor.eye D.f64 {rows = rows, cols = cols, k = k}))]
            end
        | "Trilu" =>
            let
              val upper = getAttrInt (attrs, "upper", 1) <> 0
              val k = case optIn 1 of SOME d => List.hd (dynToInts (opName, d)) | NONE => 0
            in [dynTrilu (upper, k, reqIn 0)] end
        | "TopK" =>
            let
              val x0 = reqIn 0
              val rk = DynTensor.rank x0
              val ax = normAxis (opName, rk, getAttrInt (attrs, "axis", ~1))
              val largest = getAttrInt (attrs, "largest", 1) <> 0
              val sorted = getAttrInt (attrs, "sorted", 1) <> 0
              val k = List.hd (dynToInts (opName, reqIn 1))
              fun doTop (t, p) =
                let val {values, indices} = Tensor.topk {axis = ax, k = k, largest = largest, sorted = sorted} t
                in [p values, DynTensor.I64 indices] end
            in
              case x0 of
                DynTensor.F64 t => doTop (t, DynTensor.F64)
              | DynTensor.F32 t => doTop (t, DynTensor.F32)
              | DynTensor.F16 t => doTop (t, DynTensor.F16)
              | DynTensor.BF16 t => doTop (t, DynTensor.BF16)
              | DynTensor.I64 t => doTop (t, DynTensor.I64)
              | DynTensor.I32 t => doTop (t, DynTensor.I32)
              | _ =>
                  let
                    val {values, indices} = Tensor.topk {axis = ax, k = k, largest = largest, sorted = sorted} (dynToF64 (opName, x0))
                  in [fromF64ToId (DynTensor.dtypeId x0, values), DynTensor.I64 indices] end
            end
        | "ArgMax" =>
            let
              val x0 = reqIn 0
              val rk = DynTensor.rank x0
              val ax = normAxis (opName, rk, getAttrInt (attrs, "axis", 0))
              val kd = getAttrInt (attrs, "keepdims", 1) <> 0
            in [DynTensor.I64 (Tensor.argmax {axis = SOME ax, keepdims = kd} (dynToF64 (opName, x0)))] end
        | "ArgMin" =>
            let
              val x0 = reqIn 0
              val rk = DynTensor.rank x0
              val ax = normAxis (opName, rk, getAttrInt (attrs, "axis", 0))
              val kd = getAttrInt (attrs, "keepdims", 1) <> 0
            in [DynTensor.I64 (Tensor.argmin {axis = SOME ax, keepdims = kd} (dynToF64 (opName, x0)))] end
        | "NonZero" =>
            let
              val aw = Tensor.argwhere (dynToF64 (opName, reqIn 0))
            in [DynTensor.I64 (Tensor.contiguous (Tensor.transpose aw))] end
        | "CumSum" =>
            let
              val x0 = reqIn 0
              val did = DynTensor.dtypeId x0
              val rk = DynTensor.rank x0
              val ax = normAxis (opName, rk, List.hd (dynToInts (opName, reqIn 1)))
              val excl = getAttrInt (attrs, "exclusive", 0) <> 0
              val rev = getAttrInt (attrs, "reverse", 0) <> 0
              val xf = dynToF64 (opName, x0)
              val x1 = if rev then Tensor.flip (xf, [ax]) else xf
              val cs0 = Tensor.cumsum {axis = ax} x1
              val cs1 =
                if excl then
                  let
                    val dimLen = List.nth (Tensor.shape xf, ax)
                    val zShp = List.tabulate (rk, fn i => if i = ax then 1 else List.nth (Tensor.shape xf, i))
                    val z = Tensor.zeros D.f64 zShp
                  in
                    if dimLen <= 1 then z
                    else
                      let
                        val items = List.tabulate (rk, fn i =>
                          if i = ax then Tensor.Range {start = SOME 0, stop = SOME (dimLen - 1), step = SOME 1}
                          else Tensor.All)
                      in Tensor.concat {axis = ax} [z, Tensor.slice (cs0, items)] end
                  end
                else cs0
              val cs2 = if rev then Tensor.flip (cs1, [ax]) else cs1
            in [fromF64ToId (did, cs2)] end
        | "ReverseSequence" =>
            let
              val x0 = reqIn 0
              val seqLens = dynToInts (opName, reqIn 1)
              val (xVals, xShp, did) = dynToReals (opName, x0)
              val rk = List.length xShp
              val bAx = normAxis (opName, rk, getAttrInt (attrs, "batch_axis", 1))
              val tAx = normAxis (opName, rk, getAttrInt (attrs, "time_axis", 0))
              val () =
                if bAx = tAx then E.argError (opName, "ReverseSequence batch_axis and time_axis must differ")
                else if List.length seqLens <> List.nth (xShp, bAx) then
                  E.shapeError (opName, "ReverseSequence sequence_lens length must match batch dimension")
                else
                  let val tDim = List.nth (xShp, tAx)
                  in
                    List.app (fn sl =>
                      if sl < 0 orelse sl > tDim then
                        E.argError (opName, "ReverseSequence sequence length out of bounds")
                      else ()) seqLens
                  end
              val seqVec = Vector.fromList seqLens
              val xVec = Vector.fromList xVals
              val outArr = RealArray.fromList xVals
              fun cStr [] = [] | cStr [_] = [1] | cStr (_ :: r) = let val rs = cStr r in (List.hd r * List.hd rs) :: rs end
              val str = Vector.fromList (cStr xShp)
              val total = prodShape xShp
              val () =
                let
                  fun walk lin =
                    if lin >= total then ()
                    else
                      let
                        fun dec (d, rem) =
                          if d >= rk then []
                          else let val s = Vector.sub (str, d) in (rem div s) :: dec (d + 1, rem mod s) end
                        val coords = dec (0, lin)
                        val b = List.nth (coords, bAx)
                        val t = List.nth (coords, tAx)
                        val sl = Vector.sub (seqVec, b)
                      in
                        if t < sl then
                          let
                            val tRev = sl - 1 - t
                            val srcLin = lin + (tRev - t) * Vector.sub (str, tAx)
                          in RealArray.update (outArr, lin, Vector.sub (xVec, srcLin)) end
                        else ();
                        walk (lin + 1)
                      end
                in walk 0 end
            in [fromF64ToId (did, Tensor.fromRealVector (xShp, RealArray.vector outArr))] end

          (* ---- Reductions ---- *)
        | "ReduceSum" => evalReduce ("sum", attrs, reqIn 0, optIn 1)
        | "ReduceMean" => evalReduce ("mean", attrs, reqIn 0, optIn 1)
        | "ReduceMax" => evalReduce ("max", attrs, reqIn 0, optIn 1)
        | "ReduceMin" => evalReduce ("min", attrs, reqIn 0, optIn 1)
        | "ReduceProd" => evalReduce ("prod", attrs, reqIn 0, optIn 1)
        | "ReduceL1" => evalReduce ("l1", attrs, reqIn 0, optIn 1)
        | "ReduceL2" => evalReduce ("l2", attrs, reqIn 0, optIn 1)
        | "ReduceLogSum" => evalReduce ("logsum", attrs, reqIn 0, optIn 1)
        | "ReduceLogSumExp" => evalReduce ("logsumexp", attrs, reqIn 0, optIn 1)
        | "ReduceSumSquare" => evalReduce ("sumsq", attrs, reqIn 0, optIn 1)

          (* ---- Sequence & Attention ---- *)
        | "RNN" => evalRecurrent ("RNN", attrs, optInputs ())
        | "LSTM" => evalRecurrent ("LSTM", attrs, optInputs ())
        | "GRU" => evalRecurrent ("GRU", attrs, optInputs ())
        | "Attention" =>
            let
              (* Multi-head self-attention: input [B, S, D], weight [D, 3*D], bias [3*D] *)
              val x0 = reqIn 0
              val did = DynTensor.dtypeId x0
              val xf = dynToF64 (opName, x0)
              val w = dynToF64 (opName, reqIn 1)
              val bOpt = optIn 2
              val (nB, sLen, dModel) = case Tensor.shape xf of [b, s, d] => (b, s, d) | _ => E.shapeError (opName, "expected 3-D input")
              val numHeads = getAttrInt (attrs, "num_heads", 1)
              val () =
                if numHeads <= 0 then E.argError (opName, "Attention num_heads must be positive")
                else if dModel <= 0 orelse dModel mod numHeads <> 0 then
                  E.shapeError (opName, "Attention d_model must be positive and divisible by num_heads")
                else ()
              val headDim = dModel div numHeads
              val x2 = Tensor.reshape (xf, [nB * sLen, dModel])
              val qkv0 = Blas.matmul (x2, w)
              val qkv1 = case bOpt of SOME b => Tensor.add (qkv0, dynToF64 (opName, b)) | NONE => qkv0
              val qkv = Tensor.reshape (qkv1, [nB, sLen, 3 * dModel])
              val (q0, k0, v0) =
                case Tensor.split {axis = 2, sizes = [dModel, dModel, dModel]} qkv of
                  [q, k, v] => (q, k, v) | _ => E.shapeError (opName, "QKV split mismatch")
              val qH = Tensor.permute (Tensor.reshape (q0, [nB, sLen, numHeads, headDim]), [0, 2, 1, 3])
              val kH = Tensor.permute (Tensor.reshape (k0, [nB, sLen, numHeads, headDim]), [0, 2, 1, 3])
              val vH = Tensor.permute (Tensor.reshape (v0, [nB, sLen, numHeads, headDim]), [0, 2, 1, 3])
              val sc = getAttrFloat (attrs, "scale", 1.0 / Math.sqrt (Real.fromInt headDim))
              val unidir = getAttrInt (attrs, "unidirectional", 0) <> 0
              val ctx = NnOps.scaledDotProductAttention {scale = SOME sc, mask = NONE, causal = unidir} (qH, kH, vH)
              val out = Tensor.reshape (Tensor.permute (ctx, [0, 2, 1, 3]), [nB, sLen, dModel])
            in
              [fromF64ToId (did, out)]
            end
        | "RotaryEmbedding" =>
            let
              (* Supports [B, S, num_heads*head_dim] or [B, num_heads, S, head_dim] with cos/sin caches *)
              val x0 = reqIn 0
              val did = DynTensor.dtypeId x0
              val xf = dynToF64 (opName, x0)
              val posIds = dynToI64 (opName, reqIn 1)
              val cosCache = dynToF64 (opName, reqIn 2)
              val sinCache = dynToF64 (opName, reqIn 3)
              val interleaved = getAttrInt (attrs, "interleaved", 0) <> 0
              val xShp = Tensor.shape xf
              val rk = List.length xShp
              val x4 =
                if rk = 4 then xf
                else if rk = 3 then
                  let
                    val (b, s, d) = case xShp of [b, s, d] => (b, s, d) | _ => (1, 1, 1)
                    val nh = getAttrInt (attrs, "num_heads", 1)
                    val () =
                      if nh <= 0 then E.argError (opName, "RotaryEmbedding num_heads must be positive")
                      else if d mod nh <> 0 then E.shapeError (opName, "RotaryEmbedding hidden dim must be divisible by num_heads")
                      else ()
                    val hd = d div nh
                  in Tensor.permute (Tensor.reshape (xf, [b, s, nh, hd]), [0, 2, 1, 3]) end
                else E.shapeError (opName, "expected 3-D or 4-D input")
              val (nB, nh, sLen, hd) = case Tensor.shape x4 of [a, b, c, d] => (a, b, c, d) | _ => (0, 0, 0, 0)
              val rotDim = case getAttrInt (attrs, "rotary_embedding_dim", 0) of 0 => hd | r => r
              val () =
                if rotDim <= 0 orelse rotDim > hd orelse rotDim mod 2 <> 0 then
                  E.argError (opName, "RotaryEmbedding rotary_embedding_dim must be positive, even, and <= head_dim")
                else ()
              val halfR = rotDim div 2
              val cosSel = Tensor.take {axis = SOME 0} (cosCache, Tensor.reshape (posIds, [Tensor.size posIds]))
              val sinSel = Tensor.take {axis = SOME 0} (sinCache, Tensor.reshape (posIds, [Tensor.size posIds]))
              val cos4 = Tensor.reshape (cosSel, [nB, 1, sLen, halfR])
              val sin4 = Tensor.reshape (sinSel, [nB, 1, sLen, halfR])
              val (xRot, xPassOpt) =
                if rotDim < hd then
                  case Tensor.split {axis = 3, sizes = [rotDim, hd - rotDim]} x4 of
                    [a, b] => (a, SOME b) | _ => (x4, NONE)
                else (x4, NONE)
              val rotOut =
                if interleaved then
                  let
                    val pairs = Tensor.reshape (xRot, [nB, nh, sLen, halfR, 2])
                    val xEven = Tensor.slice (pairs, [Tensor.All, Tensor.All, Tensor.All, Tensor.All, Tensor.Idx 0])
                    val xOdd = Tensor.slice (pairs, [Tensor.All, Tensor.All, Tensor.All, Tensor.All, Tensor.Idx 1])
                    val yEven = Tensor.sub (Tensor.mul (xEven, cos4), Tensor.mul (xOdd, sin4))
                    val yOdd = Tensor.add (Tensor.mul (xEven, sin4), Tensor.mul (xOdd, cos4))
                  in
                    Tensor.reshape (Tensor.stack {axis = 4} [yEven, yOdd], [nB, nh, sLen, rotDim])
                  end
                else
                  case Tensor.split {axis = 3, sizes = [halfR, halfR]} xRot of
                    [x1, x2] =>
                      let
                        val y1 = Tensor.sub (Tensor.mul (x1, cos4), Tensor.mul (x2, sin4))
                        val y2 = Tensor.add (Tensor.mul (x1, sin4), Tensor.mul (x2, cos4))
                      in Tensor.concat {axis = 3} [y1, y2] end
                  | _ => E.shapeError (opName, "split half mismatch")
              val out4 = case xPassOpt of NONE => rotOut | SOME xp => Tensor.concat {axis = 3} [rotOut, xp]
              val outFinal = if rk = 3 then Tensor.reshape (Tensor.permute (out4, [0, 2, 1, 3]), xShp) else out4
            in
              [fromF64ToId (did, outFinal)]
            end

          (* ---- Quantization & Control Flow ---- *)
        | "QuantizeLinear" =>
            let
              val outDtCodeOpt =
                case findAttr (attrs, "output_dtype") of
                  SOME (Onnx.AttrInt c) => SOME (IntInf.toInt c handle Overflow => E.argError (opName, "invalid output_dtype"))
                | _ => NONE
            in
              [quantScaleShift (reqIn 0, reqIn 1, optIn 2, getAttrInt (attrs, "axis", 1), outDtCodeOpt)]
            end
        | "DequantizeLinear" =>
            [dequantScaleShift (reqIn 0, reqIn 1, optIn 2, getAttrInt (attrs, "axis", 1))]
        | "DynamicQuantizeLinear" =>
            let
              val x0 = reqIn 0
              val xf = dynToF64 (opName, x0)
            in
              if Tensor.size xf = 0 then
                let
                  val scDyn = DynTensor.F32 (Tensor.scalar D.f32 (Real32.fromLarge IEEEReal.TO_NEAREST 1.0))
                  val zpDyn = DynTensor.U8 (Tensor.scalar D.u8 0w0)
                  val yDyn = DynTensor.U8 (Tensor.zeros D.u8 (Tensor.shape xf))
                in [yDyn, scDyn, zpDyn] end
              else
                let
                  val minV = Real.min (0.0, Tensor.item (Tensor.min {axes = NONE, keepdims = false} xf))
                  val maxV = Real.max (0.0, Tensor.item (Tensor.max {axes = NONE, keepdims = false} xf))
                  val rawSc = (maxV - minV) / 255.0
                  val sc = if not (Real.isFinite rawSc) orelse rawSc <= 0.0 then 1.0 else rawSc
                  val rawZp = ~minV / sc
                  val zpVal =
                    if not (Real.isFinite rawZp) then 0
                    else if rawZp <= 0.0 then 0
                    else if rawZp >= 255.0 then 255
                    else Real.round rawZp
                  val scDyn = DynTensor.F32 (Tensor.scalar D.f32 (Real32.fromLarge IEEEReal.TO_NEAREST sc))
                  val zpDyn = DynTensor.U8 (Tensor.scalar D.u8 (Word8.fromInt zpVal))
                  val yDyn = quantScaleShift (x0, scDyn, SOME zpDyn, 1, NONE)
                in [yDyn, scDyn, zpDyn] end
            end
        | "QLinearConv" =>
            let
              val xF0 = dynToF64 (opName, reqIn 0)
              val wF0 = dynToF64 (opName, reqIn 3)
              val wRk = Tensor.rank wF0
              val wZp0 = dynToF64 (opName, reqIn 5)
              val wZp =
                if Tensor.rank wZp0 = 1 andalso wRk >= 3 then
                  Tensor.reshape (wZp0, List.nth (Tensor.shape wZp0, 0) :: List.tabulate (wRk - 1, fn _ => 1))
                else wZp0
              val xf = Tensor.sub (xF0, dynToF64 (opName, reqIn 2))
              val wf = Tensor.sub (wF0, wZp)
              val convOut = evalConvF64 (lim, attrs, xf, wf, Option.map (fn b => dynToF64 (opName, b)) (optIn 8))
              val xSc = dynToF64 (opName, reqIn 1)
              val wSc0 = dynToF64 (opName, reqIn 4)
              val wSc =
                if Tensor.rank wSc0 = 1 andalso wRk >= 3 then
                  Tensor.reshape (wSc0, 1 :: List.nth (Tensor.shape wSc0, 0) :: List.tabulate (wRk - 2, fn _ => 1))
                else wSc0
              val ySc = dynToF64 (opName, reqIn 6)
              val yZpDyn = reqIn 7
              val yId = DynTensor.dtypeId yZpDyn
              val yZp = dynToF64 (opName, yZpDyn)
              val scale = Tensor.div (Tensor.mul (xSc, wSc), ySc)
              val yF = Tensor.add (Tensor.round (Tensor.mul (convOut, scale)), yZp)
              val (lo, hi) = case yId of D.I8 => (~128.0, 127.0) | _ => (0.0, 255.0)
            in
              [DynTensor.cast yId (DynTensor.F64 (Tensor.clip {min = SOME lo, max = SOME hi} yF))]
            end
        | "If" =>
            let
              val cond =
                case dynToBools (opName, reqIn 0) of
                  [b] => b
                | b :: _ => b
                | [] => E.shapeError (opName, "If condition must be non-empty")
              val branchName = if cond then "then_branch" else "else_branch"
              val sg =
                case findAttr (attrs, branchName) of
                  SOME (Onnx.AttrGraph g') => g'
                | _ => E.argError (opName, "missing '" ^ branchName ^ "' subgraph")
              val sgInit = StringMap.unionWith #2 (!env, decodeInitializers (lim, sg))
              val sgOuts = List.map #name (#output sg)
            in
              evalGraph (lim, depth + 1, customOps, sg, sgInit, sgOuts)
            end
        | "Loop" =>
            let
              val maxTripsInfOpt =
                case optIn 0 of
                  SOME d =>
                    (case dynToIntInfs (opName, d) of
                       [m] => SOME m
                     | m :: _ => SOME m
                     | [] => E.shapeError (opName, "Loop max trip count cannot be empty"))
                | NONE => NONE
              val cond0 =
                case optIn 1 of
                  SOME d =>
                    (case dynToBools (opName, d) of
                       [b] => b
                     | b :: _ => b
                     | [] => E.shapeError (opName, "Loop initial condition cannot be empty"))
                | NONE => true
              val optIns = optInputs ()
              val vInits =
                List.map (fn SOME d => d | NONE => E.argError (opName, "Loop state variable cannot be omitted"))
                  (List.drop (optIns, Int.min (2, List.length optIns)))
              val body =
                case findAttr (attrs, "body") of
                  SOME (Onnx.AttrGraph g') => g'
                | _ => E.argError (opName, "missing 'body' subgraph")
              val bodyInNames = List.map #name (#input body)
              val bodyOuts = #output body
              val bodyOutNames = List.map #name bodyOuts
              val baseInit = StringMap.unionWith #2 (!env, decodeInitializers (lim, body))
              val nCarried = List.length vInits
              fun doneTrips (iter : int) : bool =
                case maxTripsInfOpt of
                  NONE => false
                | SOME m => IntInf.>= (IntInf.fromInt iter, m)
              fun loopIter (iter : int, cond : bool, curVars : DynTensor.t list, scanAcc : DynTensor.t list list) =
                if doneTrips iter orelse not cond then
                  let
                    val numScanOut = Int.max (0, List.length bodyOutNames - 1 - nCarried)
                    val scanOuts =
                      if List.null scanAcc then
                        List.tabulate (numScanOut, fn k =>
                          let
                            val viIdx = 1 + nCarried + k
                            val vi =
                              if viIdx < List.length bodyOuts then List.nth (bodyOuts, viIdx)
                              else {name = "", typeProto = NONE, docString = ""}
                          in
                            emptyScanOutputFromValueInfo (vi, 0)
                          end)
                      else
                        let
                          val revRows = List.rev scanAcc
                          val numScan = List.length (List.hd revRows)
                        in
                          List.tabulate (numScan, fn k =>
                            let
                              val col = List.map (fn row => List.nth (row, k)) revRows
                              val colU = List.map (fn d => DynTensor.reshape (d, 1 :: DynTensor.shape d)) col
                            in dynConcat (0, colU) end)
                        end
                  in curVars @ scanOuts end
                else if iter >= #maxNodes lim then
                  E.limitError (opName, "Loop iterations exceeded maxNodes limit (" ^ Int.toString (#maxNodes lim) ^ ")")
                else
                  let
                    val iterDyn = DynTensor.I64 (Tensor.scalar D.i64 (Int64.fromInt iter))
                    val condDyn = DynTensor.Bool (Tensor.scalar D.bool cond)
                    val feedVals = iterDyn :: condDyn :: curVars
                    val iterEnv =
                      ListPair.foldl (fn (nm, d, m) => StringMap.insert (m, nm, d))
                        baseInit (bodyInNames, feedVals)
                    val outs = evalGraph (lim, depth + 1, customOps, body, iterEnv, bodyOutNames)
                    val () =
                      if List.length outs < 1 + nCarried then
                        E.shapeError (opName, "Loop body produced fewer outputs than required")
                      else ()
                    val nextCond =
                      case dynToBools (opName, List.hd outs) of
                        b :: _ => b
                      | [] => E.shapeError (opName, "Loop body condition output cannot be empty")
                    val restOuts = List.tl outs
                    val nextVars = List.take (restOuts, nCarried)
                    val iterScans = List.drop (restOuts, nCarried)
                    val nextAcc = if List.null iterScans then scanAcc else iterScans :: scanAcc
                  in
                    loopIter (iter + 1, nextCond, nextVars, nextAcc)
                  end
            in
              loopIter (0, cond0, vInits, [])
            end
        | "Scan" =>
            let
              val body =
                case findAttr (attrs, "body") of
                  SOME (Onnx.AttrGraph g') => g'
                | _ => E.argError (opName, "missing 'body' subgraph")
              val nScanIn = getAttrInt (attrs, "num_scan_inputs", 1)
              val allIns =
                List.map (fn SOME d => d | NONE => E.argError (opName, "Scan input cannot be omitted"))
                  (optInputs ())
              val () =
                if nScanIn < 0 orelse nScanIn > List.length allIns then
                  E.argError (opName, "Scan invalid num_scan_inputs")
                else ()
              val nState = List.length allIns - nScanIn
              val initStates = List.take (allIns, nState)
              val scanIns = List.drop (allIns, nState)
              val scanAxes = Option.getOpt (getAttrInts (attrs, "scan_input_axes"), List.tabulate (nScanIn, fn _ => 0))
              val () =
                if List.length scanAxes < nScanIn then
                  E.argError (opName, "Scan scan_input_axes length smaller than num_scan_inputs")
                else ()
              val scanOutAxes = Option.getOpt (getAttrInts (attrs, "scan_output_axes"), [])
              val bodyInNames = List.map #name (#input body)
              val bodyOuts = #output body
              val bodyOutNames = List.map #name bodyOuts
              val nScanOut = List.length bodyOutNames - nState
              val () =
                if nScanOut < 0 then E.shapeError (opName, "Scan body outputs fewer than state inputs") else ()
              val seqLen =
                if List.null scanIns then 0
                else
                  let
                    val s0 = List.hd scanIns
                    val ax0 = normAxis (opName, DynTensor.rank s0, List.hd scanAxes)
                  in List.nth (DynTensor.shape s0, ax0) end
              val () =
                if seqLen > #maxNodes lim then E.limitError (opName, "Scan sequence length exceeds maxNodes") else ()
              val baseInit = StringMap.unionWith #2 (!env, decodeInitializers (lim, body))
              val slicedIns =
                ListPair.map (fn (d, rawAx) =>
                  let
                    val rk = DynTensor.rank d
                    val ax = normAxis (opName, rk, rawAx)
                    val () =
                      if List.nth (DynTensor.shape d, ax) <> seqLen then
                        E.shapeError (opName, "Scan input sequence lengths must match")
                      else ()
                    val parts = dynSplit (ax, List.tabulate (seqLen, fn _ => 1), d)
                  in
                    List.map (fn p =>
                      let
                        val ps = DynTensor.shape p
                        val sqShp = List.take (ps, ax) @ List.drop (ps, ax + 1)
                      in DynTensor.reshape (p, sqShp) end) parts
                  end) (scanIns, scanAxes)

              fun loopS (t, curSt, scanAcc) =
                if t >= seqLen then
                  let
                    val revRows = List.rev scanAcc
                    val scanOuts =
                      if List.null revRows then
                        List.tabulate (nScanOut, fn k =>
                          let
                            val outAx = if k < List.length scanOutAxes then List.nth (scanOutAxes, k) else 0
                            val viIdx = nState + k
                            val vi =
                              if viIdx < List.length bodyOuts then List.nth (bodyOuts, viIdx)
                              else {name = "", typeProto = NONE, docString = ""}
                          in
                            emptyScanOutputFromValueInfo (vi, outAx)
                          end)
                      else
                        List.tabulate (nScanOut, fn k =>
                          let
                            val outAx = if k < List.length scanOutAxes then List.nth (scanOutAxes, k) else 0
                            val col = List.map (fn row => List.nth (row, k)) revRows
                            val colU = List.map (fn d =>
                              let
                                val s = DynTensor.shape d
                                val ax = normAxis (opName, List.length s + 1, outAx)
                              in DynTensor.reshape (d, List.take (s, ax) @ [1] @ List.drop (s, ax)) end) col
                            val ax0 = normAxis (opName, DynTensor.rank (List.hd colU), outAx)
                          in
                            dynConcat (ax0, colU)
                          end)
                  in curSt @ scanOuts end
                else
                  let
                    val stepInputs = List.map (fn ss => List.nth (ss, t)) slicedIns
                    val stepEnv =
                      ListPair.foldl (fn (nm, d, m) => StringMap.insert (m, nm, d))
                        baseInit (bodyInNames, curSt @ stepInputs)
                    val outs = evalGraph (lim, depth + 1, customOps, body, stepEnv, bodyOutNames)
                    val nextSt = List.take (outs, nState)
                    val stepScans = List.drop (outs, nState)
                  in loopS (t + 1, nextSt, stepScans :: scanAcc) end
            in
              loopS (0, initStates, [])
            end

        | _ => E.unsupportedError (opName, "unsupported ONNX operator '" ^ opT ^ "'"))

      and evalReduce (kind : string, attrs : Onnx.attribute list, x0 : DynTensor.t, axOpt : DynTensor.t option)
        : DynTensor.t list =
        let
          val opName = "OnnxRuntime.Reduce"
          val did = DynTensor.dtypeId x0
          val xf = dynToF64 (opName, x0)
          val rk = Tensor.rank xf
          val kd = getAttrInt (attrs, "keepdims", 1) <> 0
          val noop = getAttrInt (attrs, "noop_with_empty_axes", 0) <> 0
          val axesOpt =
            case axOpt of
              SOME d => SOME (dynToInts (opName, d))
            | NONE => getAttrInts (attrs, "axes")
          val normAxesOpt = Option.map (List.map (fn a => normAxis (opName, rk, a))) axesOpt
          val effAxesOpt =
            case normAxesOpt of
              NONE => NONE
            | SOME [] => NONE
            | SOME axs => SOME axs
          val res =
            if noop andalso not (Option.isSome effAxesOpt) then xf
            else
              case kind of
                "sum" => Tensor.sum {axes = effAxesOpt, keepdims = kd} xf
              | "mean" => Tensor.mean {axes = effAxesOpt, keepdims = kd} xf
              | "max" => Tensor.max {axes = effAxesOpt, keepdims = kd} xf
              | "min" => Tensor.min {axes = effAxesOpt, keepdims = kd} xf
              | "prod" => Tensor.prod {axes = effAxesOpt, keepdims = kd} xf
              | "l1" => Tensor.sum {axes = effAxesOpt, keepdims = kd} (Tensor.abs xf)
              | "l2" => Tensor.sqrt (Tensor.sum {axes = effAxesOpt, keepdims = kd} (Tensor.mul (xf, xf)))
              | "logsum" => Tensor.ln (Tensor.sum {axes = effAxesOpt, keepdims = kd} xf)
              | "logsumexp" => Tensor.logsumexp {axes = effAxesOpt, keepdims = kd} xf
              | "sumsq" => Tensor.sum {axes = effAxesOpt, keepdims = kd} (Tensor.mul (xf, xf))
              | _ => xf
        in
          [fromF64ToId (did, res)]
        end

      val () = List.app evalNode (#node g)
    in
      List.map (fn nm => lookupVal ("OnnxRuntime.run", nm)) desiredOuts
    end

  (* ---- Public Session API ---- *)

  fun createSession (lim : L.limits) (m : Onnx.model) : session =
    let
      val () = Onnx.validate lim m
      val g0 = Option.valOf (#graph m)
      val g = OnnxOpt.toposort g0
      val inits = decodeInitializers (lim, g)
      val opset =
        case List.find (fn os => #domain os = "" orelse #domain os = "ai.onnx") (#opsetImport m) of
          SOME os => #version os
        | NONE => IntInf.fromInt 17
    in
      {
        limits = lim,
        model = m,
        graph = g,
        initializers = inits,
        opset = opset,
        customOps = CustomMap.empty
      }
    end

  fun inputs (sess : session) : Onnx.value_info list = #input (#graph sess)
  fun outputs (sess : session) : Onnx.value_info list = #output (#graph sess)

  fun run (sess : session) (feeds : (string * DynTensor.t) list) : (string * DynTensor.t) list =
    let
      val initEnv =
        List.foldl (fn ((nm, d), acc) => StringMap.insert (acc, nm, d))
          (#initializers sess) feeds
      val outNames = List.map #name (#output (#graph sess))
      val outVals = evalGraph (#limits sess, 1, #customOps sess, #graph sess, initEnv, outNames)
    in
      ListPair.zip (outNames, outVals)
    end

  fun registerCustomOp {domain : string, opType : string} (f : custom_op) (sess : session) : session =
    {
      limits = #limits sess,
      model = #model sess,
      graph = #graph sess,
      initializers = #initializers sess,
      opset = #opset sess,
      customOps = CustomMap.insert (#customOps sess, (domain, opType), f)
    }

  val builtInOps : string list = ListSort.sort String.compare [
    "Abs", "Acos", "Add", "And", "ArgMax", "ArgMin", "Asin", "Atan", "Attention",
    "AveragePool", "BatchNormalization", "BitwiseAnd", "BitwiseNot", "BitwiseOr",
    "BitwiseXor", "Cast", "CastLike", "Ceil", "Celu", "Clip", "Concat", "Constant",
    "ConstantOfShape", "Conv", "ConvTranspose", "Cos", "Cosh", "CumSum",
    "DepthToSpace", "DequantizeLinear", "Div", "Dropout", "DynamicQuantizeLinear",
    "Einsum", "Elu", "Equal", "Erf", "Exp", "Expand", "EyeLike", "Flatten", "Floor",
    "GRU", "Gather", "GatherElements", "GatherND", "Gelu", "Gemm", "GlobalAveragePool",
    "GlobalMaxPool", "Greater", "GreaterOrEqual", "GridSample", "GroupNormalization",
    "HardSigmoid", "HardSwish", "Identity", "If", "InstanceNormalization", "IsInf",
    "IsNaN", "LRN", "LSTM", "LayerNormalization", "LeakyRelu", "Less", "LessOrEqual",
    "Log", "LogSoftmax", "Loop", "LpPool", "MatMul", "MatMulInteger", "Max", "MaxPool",
    "Mean", "Min", "Mish", "Mod", "Mul", "Neg", "NonZero", "Not", "OneHot", "Or",
    "PRelu", "Pad", "Pow", "QLinearConv", "QLinearMatMul", "QuantizeLinear",
    "QuickGelu", "RNN", "Range", "Reciprocal", "ReduceL1", "ReduceL2", "ReduceLogSum",
    "ReduceLogSumExp", "ReduceMax", "ReduceMean", "ReduceMin", "ReduceProd",
    "ReduceSum", "ReduceSumSquare", "Relu", "Reshape", "Resize", "ReverseSequence",
    "RMSNormalization", "RotaryEmbedding", "Round", "Scan", "Scatter",
    "ScatterElements", "ScatterND", "Selu", "Shape", "Sigmoid", "Sign",
    "SimplifiedLayerNormalization", "Sin", "Sinh", "Size", "SkipLayerNormalization",
    "Slice", "Softmax", "Softplus", "Softsign", "SpaceToDepth", "Split", "Sqrt",
    "Squeeze", "Sub", "Sum", "Tan", "Tanh", "ThresholdedRelu", "Tile", "TopK",
    "Transpose", "Trilu", "Unsqueeze", "Where", "Xor"
  ]

  fun supportedOps () : string list = builtInOps
end
