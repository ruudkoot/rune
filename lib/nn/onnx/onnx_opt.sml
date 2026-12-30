(* Static shape and type inference, constant folding, dead-node and
   common-subexpression elimination, and inference operator fusion for ONNX graphs.

   Implements: ONNX_OPT *)
structure OnnxOpt :> ONNX_OPT =
struct
  structure E = NnError

  datatype opt_level = O0 | O1 | O2

  fun listMapi (f : int * 'a -> 'b) (xs : 'a list) : 'b list =
    let
      fun loop (_, [], acc) = List.rev acc
        | loop (i, x :: rest, acc) = loop (i + 1, rest, f (i, x) :: acc)
    in
      loop (0, xs, [])
    end

  fun listAppi (f : int * 'a -> unit) (xs : 'a list) : unit =
    let
      fun loop (_, []) = ()
        | loop (i, x :: rest) = (f (i, x); loop (i + 1, rest))
    in
      loop (0, xs)
    end

  (* ---- Attribute Lookup Helpers ---- *)

  fun findAttr (attrs : Onnx.attribute list, name : string) : Onnx.attr_value option =
    case List.find (fn a => #name a = name) attrs of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun getAttrInt (attrs : Onnx.attribute list, name : string, default : IntInf.int) : IntInf.int =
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

  fun getAttrInts (attrs : Onnx.attribute list, name : string) : IntInf.int list option =
    case findAttr (attrs, name) of
      SOME (Onnx.AttrInts vs) => SOME vs
    | _ => NONE

  fun mapGraphOpt (f : Onnx.graph -> Onnx.graph) (m : Onnx.model) : Onnx.model =
    case #graph m of
      NONE => m
    | SOME g => {
        irVersion = #irVersion m,
        opsetImport = #opsetImport m,
        producerName = #producerName m,
        producerVersion = #producerVersion m,
        domain = #domain m,
        modelVersion = #modelVersion m,
        docString = #docString m,
        graph = SOME (f g),
        metadataProps = #metadataProps m
      }

  (* ---- Subgraph Reference Analysis & Topological Sort ---- *)

  fun collectGraphValueRefs (gr : Onnx.graph) : StringSet.set =
    let
      fun walkNode (nd : Onnx.node, acc : StringSet.set) : StringSet.set =
        let
          val acc1 = List.foldl (fn (s, a) => if s = "" then a else StringSet.add (a, s)) acc (#input nd)
        in
          List.foldl (fn (at, a) =>
            case #value at of
              Onnx.AttrGraph sg => StringSet.union (a, collectGraphValueRefs sg)
            | Onnx.AttrGraphs sgs =>
                List.foldl (fn (sg, sacc) => StringSet.union (sacc, collectGraphValueRefs sg)) a sgs
            | _ => a) acc1 (#attribute nd)
        end
    in
      List.foldl walkNode
        (List.foldl (fn (vi, a) => StringSet.add (a, #name vi)) StringSet.empty (#output gr))
        (#node gr)
    end

  fun collectGraphFreeRefs (gr : Onnx.graph) : StringSet.set =
    let
      val refs = collectGraphValueRefs gr
      val locals0 =
        List.foldl (fn (vi, a) => if #name vi = "" then a else StringSet.add (a, #name vi))
          StringSet.empty (#input gr)
      val locals1 =
        List.foldl (fn (tp, a) => if #name tp = "" then a else StringSet.add (a, #name tp))
          locals0 (#initializer gr)
      val locals =
        List.foldl (fn (nd, a) =>
          List.foldl (fn (oName, s) => if oName = "" then s else StringSet.add (s, oName)) a (#output nd))
          locals1 (#node gr)
    in
      StringSet.difference (refs, locals)
    end

  fun collectNodeSubgraphFreeRefs (nd : Onnx.node) : StringSet.set =
    List.foldl (fn (at, a) =>
      case #value at of
        Onnx.AttrGraph sg => StringSet.union (a, collectGraphFreeRefs sg)
      | Onnx.AttrGraphs sgs =>
          List.foldl (fn (sg, sacc) => StringSet.union (sacc, collectGraphFreeRefs sg)) a sgs
      | _ => a) StringSet.empty (#attribute nd)

  fun isStdDomain (nd : Onnx.node) : bool =
    #domain nd = "" orelse #domain nd = "ai.onnx"

  fun safeIntInfToInt (x : IntInf.int) : int option =
    SOME (IntInf.toInt x) handle Overflow => NONE

  fun sliceShapeRange (attrs : Onnx.attribute list, r : int) : int * int =
    let
      val rInf = IntInf.fromInt r
      val zero = IntInf.fromInt 0
      val stRaw = getAttrInt (attrs, "start", zero)
      val stAdj = if IntInf.< (stRaw, zero) then IntInf.+ (stRaw, rInf) else stRaw
      val stClamped = IntInf.toInt (IntInf.max (zero, IntInf.min (rInf, stAdj)))
      val enClamped =
        case findAttr (attrs, "end") of
          SOME (Onnx.AttrInt enRaw) =>
            let val enAdj = if IntInf.< (enRaw, zero) then IntInf.+ (enRaw, rInf) else enRaw
            in IntInf.toInt (IntInf.max (zero, IntInf.min (rInf, enAdj))) end
        | _ => r
    in
      (stClamped, Int.max (0, enClamped - stClamped))
    end

  fun toposort (g : Onnx.graph) : Onnx.graph =
    let
      val opName = "OnnxOpt.toposort"
      fun sortAttr (a : Onnx.attribute) : Onnx.attribute =
        case #value a of
          Onnx.AttrGraph sg => {name = #name a, value = Onnx.AttrGraph (toposort sg), docString = #docString a}
        | Onnx.AttrGraphs sgs => {name = #name a, value = Onnx.AttrGraphs (List.map toposort sgs), docString = #docString a}
        | _ => a

      val nodes =
        List.map (fn nd => {
          input = #input nd,
          output = #output nd,
          name = #name nd,
          opType = #opType nd,
          domain = #domain nd,
          attribute = List.map sortAttr (#attribute nd),
          docString = #docString nd
        }) (#node g)
      val nCount = List.length nodes
      val nodeVec = Vector.fromList nodes

      fun buildProd ([], _, pmap) = pmap
        | buildProd (nd :: rest, idx, pmap) =
            let
              val pmap' =
                List.foldl (fn (outName, acc) =>
                  if outName = "" then acc
                  else
                    case StringMap.find (acc, outName) of
                      SOME _ => E.formatError (opName, "duplicate output '" ^ outName ^ "'")
                    | NONE => StringMap.insert (acc, outName, idx)) pmap (#output nd)
            in
              buildProd (rest, idx + 1, pmap')
            end
      val prodMap = buildProd (nodes, 0, StringMap.empty)
      val adj = Array.array (nCount, ([] : int list))
      val () =
        listAppi (fn (dstIdx, nd) =>
          let
            fun addDep inName =
              if inName = "" then ()
              else
                case StringMap.find (prodMap, inName) of
                  NONE => ()
                | SOME srcIdx => Array.update (adj, srcIdx, dstIdx :: Array.sub (adj, srcIdx))
            val () = List.app addDep (#input nd)
            val subRefs = collectNodeSubgraphFreeRefs nd
          in
            StringSet.app addDep subRefs
          end) nodes
      val order =
        case DigraphOrder.topoSortInt (nCount, fn u => Array.sub (adj, u)) of
          DigraphOrder.TopoOrder ord => ord
        | DigraphOrder.TopoCycle _ =>
            E.formatError (opName, "cycle detected in ONNX graph '" ^ #name g ^ "'")
      val sortedNodes = List.map (fn idx => Vector.sub (nodeVec, idx)) order
    in
      {
        name = #name g,
        node = sortedNodes,
        initializer = #initializer g,
        input = #input g,
        output = #output g,
        valueInfo = #valueInfo g,
        docString = #docString g
      }
    end

  (* ---- Constant Tensor Extraction & Helpers ---- *)

  val maxFoldElements : IntInf.int = IntInf.fromInt 1048576

  fun dynToIntInfList (d : DynTensor.t) : IntInf.int list option =
    case d of
      DynTensor.I64 t => SOME (List.map Int64.toLarge (Tensor.toList t))
    | DynTensor.I32 t => SOME (List.map Int32.toLarge (Tensor.toList t))
    | DynTensor.I16 t => SOME (List.map (IntInf.fromInt o Int16.toInt) (Tensor.toList t))
    | DynTensor.I8 t => SOME (List.map (IntInf.fromInt o Int8.toInt) (Tensor.toList t))
    | DynTensor.U64 t => SOME (List.map Word64.toLargeInt (Tensor.toList t))
    | DynTensor.U32 t => SOME (List.map Word32.toLargeInt (Tensor.toList t))
    | DynTensor.U16 t => SOME (List.map (IntInf.fromInt o Word16.toInt) (Tensor.toList t))
    | DynTensor.U8 t => SOME (List.map (IntInf.fromInt o Word8.toInt) (Tensor.toList t))
    | _ => NONE

  fun dynToRealList (d : DynTensor.t) : real list option =
    case d of
      DynTensor.F64 t => SOME (Tensor.toList t)
    | DynTensor.F32 t => SOME (List.map Real32.toLarge (Tensor.toList t))
    | DynTensor.F16 t => SOME (List.map TensorDtype.Float16.toReal (Tensor.toList t))
    | DynTensor.BF16 t => SOME (List.map TensorDtype.BFloat16.toReal (Tensor.toList t))
    | _ => NONE

  fun realListToDyn (dt : Onnx.data_type, shp : int list, rs : real list) : DynTensor.t option =
    case dt of
      Onnx.DT_DOUBLE => SOME (DynTensor.F64 (Tensor.fromList TensorDtype.f64 (shp, rs)))
    | Onnx.DT_FLOAT =>
        SOME (DynTensor.F32 (Tensor.fromList TensorDtype.f32
          (shp, List.map (fn r => Real32.fromLarge IEEEReal.TO_NEAREST r) rs)))
    | Onnx.DT_FLOAT16 =>
        SOME (DynTensor.F16 (Tensor.fromList TensorDtype.f16
          (shp, List.map TensorDtype.Float16.fromReal rs)))
    | Onnx.DT_BFLOAT16 =>
        SOME (DynTensor.BF16 (Tensor.fromList TensorDtype.bf16
          (shp, List.map TensorDtype.BFloat16.fromReal rs)))
    | _ => NONE

  fun intInfListToDyn (dt : Onnx.data_type, shp : int list, xs : IntInf.int list) : DynTensor.t option =
    (case dt of
       Onnx.DT_INT64 => SOME (DynTensor.I64 (Tensor.fromList TensorDtype.i64 (shp, List.map Int64.fromLarge xs)))
     | Onnx.DT_INT32 => SOME (DynTensor.I32 (Tensor.fromList TensorDtype.i32 (shp, List.map Int32.fromLarge xs)))
     | Onnx.DT_UINT64 => SOME (DynTensor.U64 (Tensor.fromList TensorDtype.u64 (shp, List.map Word64.fromLargeInt xs)))
     | Onnx.DT_UINT32 => SOME (DynTensor.U32 (Tensor.fromList TensorDtype.u32 (shp, List.map Word32.fromLargeInt xs)))
     | _ => NONE)
    handle Overflow => NONE

  fun constantNodeToDyn (nd : Onnx.node) : DynTensor.t option =
    if #opType nd <> "Constant" then NONE
    else
      case findAttr (#attribute nd, "value") of
        SOME (Onnx.AttrTensor tp) =>
          (SOME (Onnx.toDynTensor tp) handle E.NnError _ => NONE)
      | _ =>
          (case findAttr (#attribute nd, "value_float") of
             SOME (Onnx.AttrFloat r) =>
               SOME (DynTensor.F32 (Tensor.scalar TensorDtype.f32 (Real32.fromLarge IEEEReal.TO_NEAREST r)))
           | _ =>
               (case findAttr (#attribute nd, "value_floats") of
                  SOME (Onnx.AttrFloats rs) =>
                    SOME (DynTensor.F32 (Tensor.fromList TensorDtype.f32
                      ([List.length rs], List.map (fn r => Real32.fromLarge IEEEReal.TO_NEAREST r) rs)))
                | _ =>
                    (case findAttr (#attribute nd, "value_int") of
                       SOME (Onnx.AttrInt v) =>
                         (SOME (DynTensor.I64 (Tensor.scalar TensorDtype.i64 (Int64.fromLarge v))) handle Overflow => NONE)
                     | _ =>
                         (case findAttr (#attribute nd, "value_ints") of
                            SOME (Onnx.AttrInts vs) =>
                              (SOME (DynTensor.I64 (Tensor.fromList TensorDtype.i64
                                ([List.length vs], List.map Int64.fromLarge vs))) handle Overflow => NONE)
                          | _ => NONE))))

  fun tensorSummaryType (tp : Onnx.tensor_proto) : Onnx.type_proto =
    {
      kind = Onnx.TypeTensor {
        elemType = #dataType tp,
        shape = SOME (List.map Onnx.DimValue (#dims tp))
      },
      denotation = ""
    }

  (* ---- Shape & Type Inference ---- *)

  fun inferGraphShapes (g0 : Onnx.graph) : Onnx.graph =
    let
      val g = toposort g0

      val typeMap = ref (StringMap.empty : Onnx.type_proto StringMap.map)
      val constIntMap = ref (StringMap.empty : IntInf.int list StringMap.map)

      fun seedValueInfo (vi : Onnx.value_info) =
        case #typeProto vi of
          NONE => ()
        | SOME tp => typeMap := StringMap.insert (!typeMap, #name vi, tp)

      val () = List.app seedValueInfo (#valueInfo g)
      val () = List.app seedValueInfo (#input g)
      val () =
        List.app (fn tp =>
          let
            val nm = #name tp
            val () = if nm <> "" then typeMap := StringMap.insert (!typeMap, nm, tensorSummaryType tp) else ()
            val elems = List.foldl (fn (d, a) => IntInf.* (d, a)) (IntInf.fromInt 1) (#dims tp)
          in
            if nm <> "" andalso List.length (#dims tp) <= 1
               andalso IntInf.<= (elems, IntInf.fromInt 64) then
              let
                val dynOpt = SOME (Onnx.toDynTensor tp) handle E.NnError _ => NONE
              in
                case Option.mapPartial dynToIntInfList dynOpt of
                  SOME xs => constIntMap := StringMap.insert (!constIntMap, nm, xs)
                | NONE => ()
              end
            else ()
          end) (#initializer g)

      fun getTensorType (nm : string) : (Onnx.data_type * Onnx.tensor_shape option) option =
        if nm = "" then NONE
        else
          case StringMap.find (!typeMap, nm) of
            SOME {kind = Onnx.TypeTensor {elemType, shape}, ...} => SOME (elemType, shape)
          | _ => NONE

      fun mkTensorType (dt : Onnx.data_type, shpOpt : Onnx.tensor_shape option) : Onnx.type_proto =
        {kind = Onnx.TypeTensor {elemType = dt, shape = shpOpt}, denotation = ""}

      fun broadcastDim (d1 : Onnx.dim, d2 : Onnx.dim) : Onnx.dim =
        case (d1, d2) of
          (Onnx.DimValue 1, _) => d2
        | (_, Onnx.DimValue 1) => d1
        | (Onnx.DimValue a, Onnx.DimValue b) => if a = b then d1 else Onnx.DimUnknown
        | (Onnx.DimValue _, _) => d1
        | (_, Onnx.DimValue _) => d2
        | (Onnx.DimParam a, Onnx.DimParam b) => if a = b then d1 else Onnx.DimUnknown
        | _ => Onnx.DimUnknown

      fun broadcastShape (s1 : Onnx.tensor_shape, s2 : Onnx.tensor_shape) : Onnx.tensor_shape =
        let
          val n1 = List.length s1
          val n2 = List.length s2
          val n = Int.max (n1, n2)
          fun pad (s, k) = List.tabulate (k, fn _ => Onnx.DimValue (IntInf.fromInt 1)) @ s
          val p1 = pad (s1, n - n1)
          val p2 = pad (s2, n - n2)
        in
          ListPair.map broadcastDim (p1, p2)
        end

      fun broadcastOptShapes [] = NONE
        | broadcastOptShapes [s] = s
        | broadcastOptShapes (NONE :: _) = NONE
        | broadcastOptShapes (SOME s1 :: rest) =
            (case broadcastOptShapes rest of
               NONE => NONE
             | SOME s2 => SOME (broadcastShape (s1, s2)))

      fun normalizeAxis (ax : int, rank : int) : int =
        if ax < 0 then ax + rank else ax

      fun dimMul (Onnx.DimValue a, Onnx.DimValue b) = Onnx.DimValue (IntInf.* (a, b))
        | dimMul (Onnx.DimValue 0, _) = Onnx.DimValue (IntInf.fromInt 0)
        | dimMul (_, Onnx.DimValue 0) = Onnx.DimValue (IntInf.fromInt 0)
        | dimMul _ = Onnx.DimUnknown

      fun dimAdd (Onnx.DimValue a, Onnx.DimValue b) = Onnx.DimValue (IntInf.+ (a, b))
        | dimAdd _ = Onnx.DimUnknown

      fun convOutDim (inDim : Onnx.dim, k : IntInf.int, stride : IntInf.int,
                      padBeg : IntInf.int, padEnd : IntInf.int, dil : IntInf.int,
                      autoPad : string, ceilMode : bool) : Onnx.dim =
        if IntInf.<= (stride, IntInf.fromInt 0) then Onnx.DimUnknown
        else
          case inDim of
            Onnx.DimValue n =>
              let
                val effK = IntInf.+ (IntInf.* (dil, IntInf.- (k, IntInf.fromInt 1)), IntInf.fromInt 1)
              in
                if autoPad = "SAME_UPPER" orelse autoPad = "SAME_LOWER" then
                  Onnx.DimValue (IntInf.div (IntInf.- (IntInf.+ (n, stride), IntInf.fromInt 1), stride))
                else
                  let
                    val num = IntInf.- (IntInf.+ (IntInf.+ (n, padBeg), padEnd), effK)
                    val q =
                      if ceilMode then
                        IntInf.div (IntInf.+ (num, IntInf.- (stride, IntInf.fromInt 1)), stride)
                      else
                        IntInf.div (num, stride)
                  in
                    Onnx.DimValue (IntInf.+ (q, IntInf.fromInt 1))
                  end
              end
          | _ => Onnx.DimUnknown

      fun nthOr (xs : 'a list, i : int, default : 'a) : 'a =
        if i >= 0 andalso i < List.length xs then List.nth (xs, i) else default

      fun inferNode (nd : Onnx.node) : Onnx.node =
        let
          val opT = #opType nd
          val attrs =
            List.map (fn a =>
              case #value a of
                Onnx.AttrGraph sg => {name = #name a, value = Onnx.AttrGraph (inferGraphShapes sg), docString = #docString a}
              | Onnx.AttrGraphs sgs => {name = #name a, value = Onnx.AttrGraphs (List.map inferGraphShapes sgs), docString = #docString a}
              | _ => a) (#attribute nd)
          val inTypes = List.map getTensorType (#input nd)
          val outNames = #output nd

          fun setOut (idx : int, tpOpt : Onnx.type_proto option) =
            if idx < List.length outNames then
              let val nm = List.nth (outNames, idx)
              in
                if nm <> "" then
                  case tpOpt of
                    SOME tp => typeMap := StringMap.insert (!typeMap, nm, tp)
                  | NONE => ()
                else ()
              end
            else ()

          fun firstType () =
            case inTypes of
              SOME (dt, shp) :: _ => SOME (dt, shp)
            | _ => NONE

          val () =
            case opT of
              "Constant" =>
                (case constantNodeToDyn nd of
                   SOME dyn =>
                     let
                       val nm = nthOr (outNames, 0, "")
                       val tp = Onnx.fromDynTensor nm dyn
                       val () = setOut (0, SOME (tensorSummaryType tp))
                     in
                       if nm <> "" andalso DynTensor.rank dyn <= 1 andalso DynTensor.size dyn <= 64 then
                         case dynToIntInfList dyn of
                           SOME xs => constIntMap := StringMap.insert (!constIntMap, nm, xs)
                         | NONE => ()
                       else ()
                     end
                 | NONE => ())
            | "Cast" =>
                (case firstType () of
                   SOME (_, shp) =>
                     let
                       val dt =
                         case safeIntInfToInt (getAttrInt (attrs, "to", IntInf.fromInt 0)) of
                           SOME toCode => (Onnx.dataTypeFromInt toCode handle E.NnError _ => Onnx.DT_UNDEFINED)
                         | NONE => Onnx.DT_UNDEFINED
                     in setOut (0, SOME (mkTensorType (dt, shp))) end
                 | NONE => ())
            | "Shape" =>
                (case firstType () of
                   SOME (_, SOME shp) =>
                     let val (_, sliceLen) = sliceShapeRange (attrs, List.length shp)
                     in setOut (0, SOME (mkTensorType (Onnx.DT_INT64, SOME [Onnx.DimValue (IntInf.fromInt sliceLen)]))) end
                 | SOME (_, NONE) =>
                     setOut (0, SOME (mkTensorType (Onnx.DT_INT64, SOME [Onnx.DimUnknown])))
                 | NONE => ())
            | "ConstantOfShape" =>
                let
                  val dt =
                    case findAttr (attrs, "value") of
                      SOME (Onnx.AttrTensor tp) => #dataType tp
                    | _ => Onnx.DT_FLOAT
                  val shpOpt =
                    case #input nd of
                      in0 :: _ =>
                        (case StringMap.find (!constIntMap, in0) of
                           SOME ds => SOME (List.map Onnx.DimValue ds)
                         | NONE => NONE)
                    | [] => NONE
                in
                  setOut (0, SOME (mkTensorType (dt, shpOpt)))
                end
            | "Range" =>
                (case firstType () of
                   SOME (dt, _) =>
                     let
                       val shpOpt =
                         case #input nd of
                           [sName, lName, dName] =>
                             (case (StringMap.find (!constIntMap, sName),
                                    StringMap.find (!constIntMap, lName),
                                    StringMap.find (!constIntMap, dName)) of
                                (SOME [s], SOME [l], SOME [d]) =>
                                  if d <> IntInf.fromInt 0 then
                                    let
                                      val diff = IntInf.- (l, s)
                                      val cnt =
                                        if (d > 0 andalso diff <= 0) orelse (d < 0 andalso diff >= 0) then
                                          IntInf.fromInt 0
                                        else if d > 0 then
                                          IntInf.div (IntInf.+ (diff, IntInf.- (d, IntInf.fromInt 1)), d)
                                        else
                                          let val nd = IntInf.~ d val ndiff = IntInf.~ diff
                                          in IntInf.div (IntInf.+ (ndiff, IntInf.- (nd, IntInf.fromInt 1)), nd) end
                                    in SOME [Onnx.DimValue cnt] end
                                  else NONE
                              | _ => SOME [Onnx.DimUnknown])
                         | _ => SOME [Onnx.DimUnknown]
                     in setOut (0, SOME (mkTensorType (dt, shpOpt))) end
                 | NONE => ())
            | "MatMul" =>
                (case inTypes of
                   [SOME (dt, SOME s1), SOME (_, SOME s2)] =>
                     let
                       val r1 = List.length s1
                       val r2 = List.length s2
                     in
                       if r1 = 1 andalso r2 = 1 then
                         setOut (0, SOME (mkTensorType (dt, SOME [])))
                       else if r1 >= 1 andalso r2 >= 1 then
                         let
                           val prepA = r1 = 1
                           val appB = r2 = 1
                           val s1' = if prepA then [Onnx.DimValue (IntInf.fromInt 1)] @ s1 else s1
                           val s2' = if appB then s2 @ [Onnx.DimValue (IntInf.fromInt 1)] else s2
                           val r1' = List.length s1'
                           val r2' = List.length s2'
                           val mDim = List.nth (s1', r1' - 2)
                           val nDim = List.nth (s2', r2' - 1)
                           val batch = broadcastShape (List.take (s1', r1' - 2), List.take (s2', r2' - 2))
                           val outShp0 = batch @ [mDim, nDim]
                           val outShp1 =
                             if prepA then List.take (outShp0, List.length outShp0 - 2) @ [nDim]
                             else outShp0
                           val outShp2 =
                             if appB then List.take (outShp1, List.length outShp1 - 1)
                             else outShp1
                         in
                           setOut (0, SOME (mkTensorType (dt, SOME outShp2)))
                         end
                       else ()
                     end
                 | [SOME (dt, _), _] => setOut (0, SOME (mkTensorType (dt, NONE)))
                 | _ => ())
            | "Gemm" =>
                (case inTypes of
                   SOME (dt, SOME [a0, a1]) :: SOME (_, SOME [b0, b1]) :: _ =>
                     let
                       val tA = getAttrInt (attrs, "transA", IntInf.fromInt 0) <> IntInf.fromInt 0
                       val tB = getAttrInt (attrs, "transB", IntInf.fromInt 0) <> IntInf.fromInt 0
                       val mDim = if tA then a1 else a0
                       val nDim = if tB then b0 else b1
                     in
                       setOut (0, SOME (mkTensorType (dt, SOME [mDim, nDim])))
                     end
                 | SOME (dt, _) :: _ => setOut (0, SOME (mkTensorType (dt, SOME [Onnx.DimUnknown, Onnx.DimUnknown])))
                 | _ => ())
            | "Conv" =>
                (case inTypes of
                   SOME (dt, SOME (nDim :: _ :: spIn)) :: SOME (_, SOME (mDim :: _ :: kW)) :: _ =>
                     let
                       val rank = List.length spIn
                       val ks =
                         case getAttrInts (attrs, "kernel_shape") of
                           SOME xs => xs
                         | NONE => List.map (fn Onnx.DimValue v => v | _ => IntInf.fromInt 1) kW
                       val strides =
                         case getAttrInts (attrs, "strides") of
                           SOME xs => xs
                         | NONE => List.tabulate (rank, fn _ => IntInf.fromInt 1)
                       val dilations =
                         case getAttrInts (attrs, "dilations") of
                           SOME xs => xs
                         | NONE => List.tabulate (rank, fn _ => IntInf.fromInt 1)
                       val pads =
                         case getAttrInts (attrs, "pads") of
                           SOME xs => xs
                         | NONE => List.tabulate (rank * 2, fn _ => IntInf.fromInt 0)
                       val autoPad = getAttrString (attrs, "auto_pad", "NOTSET")
                       val spOut =
                         List.tabulate (rank, fn i =>
                           convOutDim (
                             List.nth (spIn, i),
                             nthOr (ks, i, IntInf.fromInt 1),
                             nthOr (strides, i, IntInf.fromInt 1),
                             nthOr (pads, i, IntInf.fromInt 0),
                             nthOr (pads, rank + i, IntInf.fromInt 0),
                             nthOr (dilations, i, IntInf.fromInt 1),
                             autoPad, false))
                     in
                       setOut (0, SOME (mkTensorType (dt, SOME (nDim :: mDim :: spOut))))
                     end
                 | SOME (dt, _) :: _ => setOut (0, SOME (mkTensorType (dt, NONE)))
                 | _ => ())
            | "ConvTranspose" =>
                (case inTypes of
                   SOME (dt, SOME (nDim :: _ :: spIn)) :: SOME (_, SOME (_ :: mPerG :: kW)) :: _ =>
                     let
                       val rank = List.length spIn
                       val g = getAttrInt (attrs, "group", IntInf.fromInt 1)
                       val outC = dimMul (mPerG, Onnx.DimValue g)
                       val ks =
                         case getAttrInts (attrs, "kernel_shape") of
                           SOME xs => xs
                         | NONE => List.map (fn Onnx.DimValue v => v | _ => IntInf.fromInt 1) kW
                       val strides =
                         case getAttrInts (attrs, "strides") of
                           SOME xs => xs
                         | NONE => List.tabulate (rank, fn _ => IntInf.fromInt 1)
                       val dilations =
                         case getAttrInts (attrs, "dilations") of
                           SOME xs => xs
                         | NONE => List.tabulate (rank, fn _ => IntInf.fromInt 1)
                       val pads =
                         case getAttrInts (attrs, "pads") of
                           SOME xs => xs
                         | NONE => List.tabulate (rank * 2, fn _ => IntInf.fromInt 0)
                       val outPads =
                         case getAttrInts (attrs, "output_padding") of
                           SOME xs => xs
                         | NONE => List.tabulate (rank, fn _ => IntInf.fromInt 0)
                       val autoPad = getAttrString (attrs, "auto_pad", "NOTSET")
                       val spOut =
                         case getAttrInts (attrs, "output_shape") of
                           SOME os => List.map Onnx.DimValue os
                         | NONE =>
                             List.tabulate (rank, fn i =>
                               case List.nth (spIn, i) of
                                 Onnx.DimValue n =>
                                   let
                                     val s = nthOr (strides, i, IntInf.fromInt 1)
                                     val k = nthOr (ks, i, IntInf.fromInt 1)
                                     val d = nthOr (dilations, i, IntInf.fromInt 1)
                                     val pB = nthOr (pads, i, IntInf.fromInt 0)
                                     val pE = nthOr (pads, rank + i, IntInf.fromInt 0)
                                     val opad = nthOr (outPads, i, IntInf.fromInt 0)
                                     val v =
                                       if autoPad = "SAME_UPPER" orelse autoPad = "SAME_LOWER" then
                                         IntInf.* (n, s)
                                       else
                                         IntInf.- (IntInf.- (IntInf.+ (IntInf.+ (IntInf.* (s, IntInf.- (n, IntInf.fromInt 1)), opad),
                                           IntInf.+ (IntInf.* (IntInf.- (k, IntInf.fromInt 1), d), IntInf.fromInt 1)), pB), pE)
                                   in Onnx.DimValue v end
                               | _ => Onnx.DimUnknown)
                     in
                       setOut (0, SOME (mkTensorType (dt, SOME (nDim :: outC :: spOut))))
                     end
                 | SOME (dt, _) :: _ => setOut (0, SOME (mkTensorType (dt, NONE)))
                 | _ => ())
            | "MaxPool" =>
                (case firstType () of
                   SOME (dt, SOME (nDim :: cDim :: spIn)) =>
                     let
                       val rank = List.length spIn
                       val ks = Option.getOpt (getAttrInts (attrs, "kernel_shape"), List.tabulate (rank, fn _ => IntInf.fromInt 1))
                       val strides = Option.getOpt (getAttrInts (attrs, "strides"), List.tabulate (rank, fn _ => IntInf.fromInt 1))
                       val dilations = Option.getOpt (getAttrInts (attrs, "dilations"), List.tabulate (rank, fn _ => IntInf.fromInt 1))
                       val pads = Option.getOpt (getAttrInts (attrs, "pads"), List.tabulate (rank * 2, fn _ => IntInf.fromInt 0))
                       val autoPad = getAttrString (attrs, "auto_pad", "NOTSET")
                       val ceilMode = getAttrInt (attrs, "ceil_mode", IntInf.fromInt 0) <> IntInf.fromInt 0
                       val spOut =
                         List.tabulate (rank, fn i =>
                           convOutDim (
                             List.nth (spIn, i),
                             nthOr (ks, i, IntInf.fromInt 1),
                             nthOr (strides, i, IntInf.fromInt 1),
                             nthOr (pads, i, IntInf.fromInt 0),
                             nthOr (pads, rank + i, IntInf.fromInt 0),
                             nthOr (dilations, i, IntInf.fromInt 1),
                             autoPad, ceilMode))
                     in
                       setOut (0, SOME (mkTensorType (dt, SOME (nDim :: cDim :: spOut))))
                     end
                 | SOME (dt, _) => setOut (0, SOME (mkTensorType (dt, NONE)))
                 | NONE => ())
            | "AveragePool" =>
                (case firstType () of
                   SOME (dt, SOME (nDim :: cDim :: spIn)) =>
                     let
                       val rank = List.length spIn
                       val ks = Option.getOpt (getAttrInts (attrs, "kernel_shape"), List.tabulate (rank, fn _ => IntInf.fromInt 1))
                       val strides = Option.getOpt (getAttrInts (attrs, "strides"), List.tabulate (rank, fn _ => IntInf.fromInt 1))
                       val pads = Option.getOpt (getAttrInts (attrs, "pads"), List.tabulate (rank * 2, fn _ => IntInf.fromInt 0))
                       val autoPad = getAttrString (attrs, "auto_pad", "NOTSET")
                       val ceilMode = getAttrInt (attrs, "ceil_mode", IntInf.fromInt 0) <> IntInf.fromInt 0
                       val spOut =
                         List.tabulate (rank, fn i =>
                           convOutDim (
                             List.nth (spIn, i),
                             nthOr (ks, i, IntInf.fromInt 1),
                             nthOr (strides, i, IntInf.fromInt 1),
                             nthOr (pads, i, IntInf.fromInt 0),
                             nthOr (pads, rank + i, IntInf.fromInt 0),
                             IntInf.fromInt 1,
                             autoPad, ceilMode))
                     in
                       setOut (0, SOME (mkTensorType (dt, SOME (nDim :: cDim :: spOut))))
                     end
                 | SOME (dt, _) => setOut (0, SOME (mkTensorType (dt, NONE)))
                 | NONE => ())
            | "GlobalAveragePool" =>
                (case firstType () of
                   SOME (dt, SOME (nDim :: cDim :: spIn)) =>
                     setOut (0, SOME (mkTensorType (dt, SOME (nDim :: cDim :: List.map (fn _ => Onnx.DimValue (IntInf.fromInt 1)) spIn))))
                 | SOME (dt, _) => setOut (0, SOME (mkTensorType (dt, NONE)))
                 | NONE => ())
            | "GlobalMaxPool" =>
                (case firstType () of
                   SOME (dt, SOME (nDim :: cDim :: spIn)) =>
                     setOut (0, SOME (mkTensorType (dt, SOME (nDim :: cDim :: List.map (fn _ => Onnx.DimValue (IntInf.fromInt 1)) spIn))))
                 | SOME (dt, _) => setOut (0, SOME (mkTensorType (dt, NONE)))
                 | NONE => ())
            | "Reshape" =>
                (case (firstType (), #input nd) of
                   (SOME (dt, inShpOpt), _ :: shpName :: _) =>
                     (case StringMap.find (!constIntMap, shpName) of
                        SOME target =>
                          let
                            val allowZero = getAttrInt (attrs, "allowzero", IntInf.fromInt 0) <> IntInf.fromInt 0
                            val resolved0 =
                              listMapi (fn (i, td) =>
                                if td = IntInf.fromInt 0 andalso not allowZero then
                                  case inShpOpt of
                                    SOME inShp =>
                                      if i < List.length inShp then List.nth (inShp, i)
                                      else Onnx.DimUnknown
                                  | NONE => Onnx.DimUnknown
                                else if td = IntInf.fromInt ~1 then Onnx.DimUnknown
                                else Onnx.DimValue td) target
                            val negCount = List.length (List.filter (fn d => d = IntInf.fromInt ~1) target)
                            val resolved =
                              if negCount = 1 then
                                case inShpOpt of
                                  SOME inShp =>
                                    let
                                      fun prodStatic [] = SOME (IntInf.fromInt 1)
                                        | prodStatic (Onnx.DimValue v :: ds) =
                                            Option.map (fn p => IntInf.* (v, p)) (prodStatic ds)
                                        | prodStatic _ = NONE
                                      val knownTarget =
                                        List.foldl (fn (d, acc) =>
                                          case (d, acc) of
                                            (Onnx.DimValue v, SOME p) => SOME (IntInf.* (v, p))
                                          | (Onnx.DimUnknown, _) => acc
                                          | _ => NONE) (SOME (IntInf.fromInt 1)) resolved0
                                    in
                                      case (prodStatic inShp, knownTarget) of
                                        (SOME inProd, SOME kt) =>
                                          if kt > 0 andalso IntInf.mod (inProd, kt) = 0 then
                                            let val infDim = IntInf.div (inProd, kt)
                                            in
                                              ListPair.map (fn (td, rd) =>
                                                if td = IntInf.fromInt ~1 then Onnx.DimValue infDim else rd)
                                                (target, resolved0)
                                            end
                                          else resolved0
                                      | _ => resolved0
                                    end
                                | NONE => resolved0
                              else resolved0
                          in
                            setOut (0, SOME (mkTensorType (dt, SOME resolved)))
                          end
                      | NONE => setOut (0, SOME (mkTensorType (dt, NONE))))
                 | (SOME (dt, _), _) => setOut (0, SOME (mkTensorType (dt, NONE)))
                 | _ => ())
            | "Transpose" =>
                (case firstType () of
                   SOME (dt, SOME shp) =>
                     let
                       val r = List.length shp
                       val outShpOpt =
                         case getAttrInts (attrs, "perm") of
                           NONE => SOME (List.rev shp)
                         | SOME ps =>
                             let
                               val idxOpts = List.map safeIntInfToInt ps
                             in
                               if List.all Option.isSome idxOpts then
                                 SOME (List.map (fn opt => nthOr (shp, Option.valOf opt, Onnx.DimUnknown)) idxOpts)
                               else NONE
                             end
                     in
                       case outShpOpt of
                         SOME outShp =>
                           if List.length outShp = r then setOut (0, SOME (mkTensorType (dt, SOME outShp)))
                           else setOut (0, SOME (mkTensorType (dt, NONE)))
                       | NONE => setOut (0, SOME (mkTensorType (dt, NONE)))
                     end
                 | SOME (dt, NONE) => setOut (0, SOME (mkTensorType (dt, NONE)))
                 | NONE => ())
            | "Flatten" =>
                (case firstType () of
                   SOME (dt, SOME shp) =>
                     let
                       val r = List.length shp
                     in
                       case safeIntInfToInt (getAttrInt (attrs, "axis", IntInf.fromInt 1)) of
                         SOME rawAx =>
                           let
                             val ax = normalizeAxis (rawAx, r)
                             val k = Int.max (0, Int.min (r, ax))
                             val d0 = List.foldl dimMul (Onnx.DimValue (IntInf.fromInt 1)) (List.take (shp, k))
                             val d1 = List.foldl dimMul (Onnx.DimValue (IntInf.fromInt 1)) (List.drop (shp, k))
                           in
                             setOut (0, SOME (mkTensorType (dt, SOME [d0, d1])))
                           end
                       | NONE =>
                           setOut (0, SOME (mkTensorType (dt, SOME [Onnx.DimUnknown, Onnx.DimUnknown])))
                     end
                 | SOME (dt, NONE) => setOut (0, SOME (mkTensorType (dt, SOME [Onnx.DimUnknown, Onnx.DimUnknown])))
                 | NONE => ())
            | "Squeeze" =>
                (case firstType () of
                   SOME (dt, SOME shp) =>
                     let
                       val r = List.length shp
                       val axesOpt =
                         case #input nd of
                           _ :: axName :: _ => StringMap.find (!constIntMap, axName)
                         | _ => getAttrInts (attrs, "axes")
                       val outShpOpt =
                         case axesOpt of
                           SOME axs =>
                             let val axOpts = List.map safeIntInfToInt axs
                             in
                               if List.all Option.isSome axOpts then
                                 let val normAxs = List.map (fn a => normalizeAxis (Option.valOf a, r)) axOpts
                                 in
                                   SOME (List.mapPartial (fn (i, d) =>
                                     if List.exists (fn a => a = i) normAxs then NONE else SOME d)
                                     (List.tabulate (r, fn i => (i, List.nth (shp, i)))))
                                 end
                               else NONE
                             end
                         | NONE =>
                             SOME (List.filter (fn Onnx.DimValue 1 => false | _ => true) shp)
                     in
                       setOut (0, SOME (mkTensorType (dt, outShpOpt)))
                     end
                 | SOME (dt, NONE) => setOut (0, SOME (mkTensorType (dt, NONE)))
                 | NONE => ())
            | "Unsqueeze" =>
                (case firstType () of
                   SOME (dt, SOME shp) =>
                     let
                       val axesOpt =
                         case #input nd of
                           _ :: axName :: _ => StringMap.find (!constIntMap, axName)
                         | _ => getAttrInts (attrs, "axes")
                     in
                       case axesOpt of
                         SOME axs =>
                           let
                             val axOpts = List.map safeIntInfToInt axs
                           in
                             if List.all Option.isSome axOpts then
                               let
                                 val newRank = List.length shp + List.length axs
                                 val normAxs = List.map (fn a => normalizeAxis (Option.valOf a, newRank)) axOpts
                                 fun build (i, rem) =
                                   if i >= newRank then []
                                   else if List.exists (fn a => a = i) normAxs then
                                     Onnx.DimValue (IntInf.fromInt 1) :: build (i + 1, rem)
                                   else
                                     case rem of
                                       d :: ds => d :: build (i + 1, ds)
                                     | [] => Onnx.DimUnknown :: build (i + 1, [])
                               in
                                 setOut (0, SOME (mkTensorType (dt, SOME (build (0, shp)))))
                               end
                             else setOut (0, SOME (mkTensorType (dt, NONE)))
                           end
                       | NONE => setOut (0, SOME (mkTensorType (dt, NONE)))
                     end
                 | SOME (dt, NONE) => setOut (0, SOME (mkTensorType (dt, NONE)))
                 | NONE => ())
            | "Concat" =>
                (case inTypes of
                   SOME (dt, SOME shp0) :: _ =>
                     let
                       val r = List.length shp0
                       val axOpt = safeIntInfToInt (getAttrInt (attrs, "axis", IntInf.fromInt 0))
                       val allShps =
                         List.map (fn SOME (_, SOME s) => SOME s | _ => NONE) inTypes
                     in
                       case axOpt of
                         SOME rawAx =>
                           let val ax = normalizeAxis (rawAx, r)
                           in
                             if ax >= 0 andalso ax < r andalso List.all Option.isSome allShps then
                               let
                                 val shps = List.map Option.valOf allShps
                                 val sumAx =
                                   List.foldl (fn (s, acc) => dimAdd (acc, nthOr (s, ax, Onnx.DimUnknown)))
                                     (Onnx.DimValue (IntInf.fromInt 0)) shps
                                 val outShp =
                                   List.tabulate (r, fn i => if i = ax then sumAx else List.nth (shp0, i))
                               in
                                 setOut (0, SOME (mkTensorType (dt, SOME outShp)))
                               end
                             else setOut (0, SOME (mkTensorType (dt, NONE)))
                           end
                       | NONE => setOut (0, SOME (mkTensorType (dt, NONE)))
                     end
                 | SOME (dt, NONE) :: _ => setOut (0, SOME (mkTensorType (dt, NONE)))
                 | _ => ())
            | "Gather" =>
                (case inTypes of
                   [SOME (dt, SOME dataShp), SOME (_, SOME idxShp)] =>
                     let
                       val r = List.length dataShp
                     in
                       case safeIntInfToInt (getAttrInt (attrs, "axis", IntInf.fromInt 0)) of
                         SOME rawAx =>
                           let val ax = normalizeAxis (rawAx, r)
                           in
                             if ax >= 0 andalso ax < r then
                               let val outShp = List.take (dataShp, ax) @ idxShp @ List.drop (dataShp, ax + 1)
                               in setOut (0, SOME (mkTensorType (dt, SOME outShp))) end
                             else setOut (0, SOME (mkTensorType (dt, NONE)))
                           end
                       | NONE => setOut (0, SOME (mkTensorType (dt, NONE)))
                     end
                 | SOME (dt, _) :: _ => setOut (0, SOME (mkTensorType (dt, NONE)))
                 | _ => ())
            | "Expand" =>
                (case (firstType (), #input nd) of
                   (SOME (dt, SOME s1), _ :: shpName :: _) =>
                     (case StringMap.find (!constIntMap, shpName) of
                        SOME s2 => setOut (0, SOME (mkTensorType (dt, SOME (broadcastShape (s1, List.map Onnx.DimValue s2)))))
                      | NONE => setOut (0, SOME (mkTensorType (dt, NONE))))
                 | (SOME (dt, _), _) => setOut (0, SOME (mkTensorType (dt, NONE)))
                 | _ => ())
            | "QuantizeLinear" =>
                (case inTypes of
                   SOME (_, shp) :: _ :: zpOpt :: _ =>
                     let val outDt = case zpOpt of SOME (dt, _) => dt | NONE => Onnx.DT_UINT8
                     in setOut (0, SOME (mkTensorType (outDt, shp))) end
                 | [SOME (_, shp), _] => setOut (0, SOME (mkTensorType (Onnx.DT_UINT8, shp)))
                 | _ => ())
            | "DequantizeLinear" =>
                (case inTypes of
                   SOME (_, shp) :: SOME (scDt, _) :: _ => setOut (0, SOME (mkTensorType (scDt, shp)))
                 | SOME (_, shp) :: _ => setOut (0, SOME (mkTensorType (Onnx.DT_FLOAT, shp)))
                 | _ => ())
            | "Where" =>
                (case inTypes of
                   [SOME (_, s0), SOME (dt, s1), SOME (_, s2)] =>
                     setOut (0, SOME (mkTensorType (dt, broadcastOptShapes [s0, s1, s2])))
                 | _ => ())
            | _ =>
                let
                  fun isCmpOrBool s =
                    s = "Equal" orelse s = "Less" orelse s = "Greater"
                    orelse s = "LessOrEqual" orelse s = "GreaterOrEqual"
                    orelse s = "And" orelse s = "Or" orelse s = "Xor"
                  fun isBinaryBcast s =
                    s = "Add" orelse s = "Sub" orelse s = "Mul" orelse s = "Div"
                    orelse s = "Pow" orelse s = "Max" orelse s = "Min"
                    orelse s = "Sum" orelse s = "Mean"
                  fun isReduce s =
                    s = "ReduceSum" orelse s = "ReduceMean" orelse s = "ReduceMax"
                    orelse s = "ReduceMin" orelse s = "ReduceProd"
                    orelse s = "ArgMax" orelse s = "ArgMin"
                in
                  if isCmpOrBool opT then
                    let
                      val shps = List.map (fn SOME (_, s) => s | NONE => NONE) inTypes
                    in
                      setOut (0, SOME (mkTensorType (Onnx.DT_BOOL, broadcastOptShapes shps)))
                    end
                  else if isBinaryBcast opT then
                    (case firstType () of
                       SOME (dt, _) =>
                         let val shps = List.map (fn SOME (_, s) => s | NONE => NONE) inTypes
                         in setOut (0, SOME (mkTensorType (dt, broadcastOptShapes shps))) end
                     | NONE => ())
                  else if isReduce opT then
                    (case firstType () of
                       SOME (dt, SOME shp) =>
                         let
                           val outDt = if opT = "ArgMax" orelse opT = "ArgMin" then Onnx.DT_INT64 else dt
                           val r = List.length shp
                           val keepdims = getAttrInt (attrs, "keepdims", IntInf.fromInt 1) <> IntInf.fromInt 0
                           val axesOpt =
                             if opT = "ArgMax" orelse opT = "ArgMin" then
                               SOME [getAttrInt (attrs, "axis", IntInf.fromInt 0)]
                             else
                               case #input nd of
                                 _ :: axName :: _ => StringMap.find (!constIntMap, axName)
                               | _ => getAttrInts (attrs, "axes")
                           val outShpOpt =
                             case axesOpt of
                               NONE =>
                                 if getAttrInt (attrs, "noop_with_empty_axes", IntInf.fromInt 0) <> IntInf.fromInt 0 then
                                   SOME shp
                                 else if keepdims then
                                   SOME (List.map (fn _ => Onnx.DimValue (IntInf.fromInt 1)) shp)
                                 else SOME []
                             | SOME [] =>
                                 if getAttrInt (attrs, "noop_with_empty_axes", IntInf.fromInt 0) <> IntInf.fromInt 0 then
                                   SOME shp
                                 else if keepdims then
                                   SOME (List.map (fn _ => Onnx.DimValue (IntInf.fromInt 1)) shp)
                                 else SOME []
                             | SOME axs =>
                                 let val axOpts = List.map safeIntInfToInt axs
                                 in
                                   if List.all Option.isSome axOpts then
                                     let val norm = List.map (fn a => normalizeAxis (Option.valOf a, r)) axOpts
                                     in
                                       SOME (List.mapPartial (fn (i, d) =>
                                         if List.exists (fn a => a = i) norm then
                                           if keepdims then SOME (Onnx.DimValue (IntInf.fromInt 1)) else NONE
                                         else SOME d)
                                         (List.tabulate (r, fn i => (i, List.nth (shp, i)))))
                                     end
                                   else NONE
                                 end
                         in
                           setOut (0, SOME (mkTensorType (outDt, outShpOpt)))
                         end
                     | SOME (dt, NONE) =>
                         let val outDt = if opT = "ArgMax" orelse opT = "ArgMin" then Onnx.DT_INT64 else dt
                         in setOut (0, SOME (mkTensorType (outDt, NONE))) end
                     | NONE => ())
                  else
                    (* Unary / normalization / activation ops preserve input 0 type and shape *)
                    (case firstType () of
                       SOME (dt, shp) =>
                         if opT = "Dropout" then
                           (setOut (0, SOME (mkTensorType (dt, shp)));
                            setOut (1, SOME (mkTensorType (Onnx.DT_BOOL, shp))))
                         else if opT = "BatchNormalization" then
                           setOut (0, SOME (mkTensorType (dt, shp)))
                         else if opT = "Relu" orelse opT = "LeakyRelu" orelse opT = "Elu"
                              orelse opT = "Selu" orelse opT = "Sigmoid" orelse opT = "Tanh"
                              orelse opT = "Gelu" orelse opT = "Silu" orelse opT = "HardSigmoid"
                              orelse opT = "HardSwish" orelse opT = "Softplus" orelse opT = "Mish"
                              orelse opT = "Erf" orelse opT = "Exp" orelse opT = "Log"
                              orelse opT = "Sqrt" orelse opT = "Abs" orelse opT = "Neg"
                              orelse opT = "Floor" orelse opT = "Ceil" orelse opT = "Round"
                              orelse opT = "Sin" orelse opT = "Cos" orelse opT = "Not"
                              orelse opT = "Clip" orelse opT = "Identity" orelse opT = "Softmax"
                              orelse opT = "LogSoftmax" orelse opT = "LayerNormalization"
                              orelse opT = "RMSNormalization" orelse opT = "InstanceNormalization"
                              orelse opT = "GroupNormalization" orelse opT = "SkipLayerNormalization" then
                           setOut (0, SOME (mkTensorType (dt, shp)))
                         else ()
                     | NONE => ())
                end
        in
          {
            input = #input nd,
            output = #output nd,
            name = #name nd,
            opType = #opType nd,
            domain = #domain nd,
            attribute = attrs,
            docString = #docString nd
          }
        end

      val updatedNodes = List.map inferNode (#node g)
      val ioNames =
        List.foldl (fn (vi, s) => StringSet.add (s, #name vi))
          (List.foldl (fn (vi, s) => StringSet.add (s, #name vi)) StringSet.empty (#input g))
          (#output g)
      val updatedOutputs =
        List.map (fn vi =>
          case #typeProto vi of
            SOME _ => vi
          | NONE =>
              (case StringMap.find (!typeMap, #name vi) of
                 SOME tp => {name = #name vi, typeProto = SOME tp, docString = #docString vi}
               | NONE => vi)) (#output g)
      val valueInfos =
        List.foldr (fn ((nm, tp), acc) =>
          if StringSet.member (ioNames, nm) then acc
          else {name = nm, typeProto = SOME tp, docString = ""} :: acc)
          [] (StringMap.toList (!typeMap))
    in
      {
        name = #name g,
        node = updatedNodes,
        initializer = #initializer g,
        input = #input g,
        output = updatedOutputs,
        valueInfo = valueInfos,
        docString = #docString g
      }
    end

  fun inferShapes (m : Onnx.model) : Onnx.model =
    mapGraphOpt inferGraphShapes m

  (* ---- Constant Folding ---- *)

  fun foldUnaryReal (f : real -> real, dyn : DynTensor.t) : DynTensor.t option =
    case dyn of
      DynTensor.F64 t => SOME (DynTensor.F64 (Tensor.map TensorDtype.f64 f t))
    | DynTensor.F32 t =>
        SOME (DynTensor.F32 (Tensor.map TensorDtype.f32
          (fn x => Real32.fromLarge IEEEReal.TO_NEAREST (f (Real32.toLarge x))) t))
    | DynTensor.F16 t =>
        SOME (DynTensor.F16 (Tensor.map TensorDtype.f16
          (fn x => TensorDtype.Float16.fromReal (f (TensorDtype.Float16.toReal x))) t))
    | DynTensor.BF16 t =>
        SOME (DynTensor.BF16 (Tensor.map TensorDtype.bf16
          (fn x => TensorDtype.BFloat16.fromReal (f (TensorDtype.BFloat16.toReal x))) t))
    | _ => NONE

  fun foldGraphConstants (g0 : Onnx.graph) : Onnx.graph =
    let
      val g = inferGraphShapes g0

      val shapeMap = ref (StringMap.empty : int list StringMap.map)
      fun recordStaticShape (nm : string, tpOpt : Onnx.type_proto option) =
        case tpOpt of
          SOME {kind = Onnx.TypeTensor {shape = SOME dims, ...}, ...} =>
            let
              fun allConcrete [] = SOME []
                | allConcrete (Onnx.DimValue v :: ds) =
                    (let val iv = IntInf.toInt v
                     in if iv >= 0 then Option.map (fn r => iv :: r) (allConcrete ds) else NONE end
                     handle Overflow => NONE)
                | allConcrete _ = NONE
            in
              case allConcrete dims of
                SOME shp => shapeMap := StringMap.insert (!shapeMap, nm, shp)
              | NONE => ()
            end
        | _ => ()
      val () = List.app (fn vi => recordStaticShape (#name vi, #typeProto vi))
                 (#input g @ #valueInfo g @ #output g)

      fun onePass (nodes : Onnx.node list) : Onnx.node list * bool =
        let
          val constMap = ref (StringMap.empty : DynTensor.t StringMap.map)
          val () =
            List.app (fn tp =>
              let val dOpt = SOME (Onnx.toDynTensor tp) handle E.NnError _ => NONE
              in
                case dOpt of
                  SOME d => constMap := StringMap.insert (!constMap, #name tp, d)
                | NONE => ()
              end) (#initializer g)

          val changed = ref false

          fun mkConstNode (orig : Onnx.node, outName : string, dyn : DynTensor.t) : Onnx.node =
            (changed := true;
             constMap := StringMap.insert (!constMap, outName, dyn);
             {
               input = [],
               output = [outName],
               name = #name orig,
               opType = "Constant",
               domain = "",
               attribute = [{
                 name = "value",
                 value = Onnx.AttrTensor (Onnx.fromDynTensor outName dyn),
                 docString = ""
               }],
               docString = #docString orig
             })

          fun tryFold (nd : Onnx.node) : Onnx.node =
            let
              val attrs =
                List.map (fn a =>
                  case #value a of
                    Onnx.AttrGraph sg => {name = #name a, value = Onnx.AttrGraph (foldGraphConstants sg), docString = #docString a}
                  | Onnx.AttrGraphs sgs => {name = #name a, value = Onnx.AttrGraphs (List.map foldGraphConstants sgs), docString = #docString a}
                  | _ => a) (#attribute nd)
              val nd' = {
                input = #input nd, output = #output nd, name = #name nd,
                opType = #opType nd, domain = #domain nd, attribute = attrs, docString = #docString nd
              }
              val outName = case #output nd' of [outNm] => outNm | _ => ""
              fun getC nm = StringMap.find (!constMap, nm)
              fun smallEnough (d : DynTensor.t) : bool =
                IntInf.<= (IntInf.fromInt (DynTensor.size d), maxFoldElements)
              fun bcastFoldOk (da : DynTensor.t, db : DynTensor.t) : bool =
                let
                  val s1 = DynTensor.shape da
                  val s2 = DynTensor.shape db
                  val n1 = List.length s1
                  val n2 = List.length s2
                  val n = Int.max (n1, n2)
                  val p1 = List.tabulate (n - n1, fn _ => 1) @ s1
                  val p2 = List.tabulate (n - n2, fn _ => 1) @ s2
                  fun loop ([], [], acc) = IntInf.<= (acc, maxFoldElements)
                    | loop (a :: ra, b :: rb, acc) =
                        let
                          val dOpt =
                            if a = b then SOME a
                            else if a = 1 then SOME b
                            else if b = 1 then SOME a
                            else NONE
                        in
                          case dOpt of
                            NONE => false
                          | SOME d =>
                              if d = 0 then loop (ra, rb, IntInf.fromInt 0)
                              else
                                let val next = IntInf.* (acc, IntInf.fromInt d)
                                in
                                  if IntInf.> (next, maxFoldElements) then false
                                  else loop (ra, rb, next)
                                end
                        end
                    | loop _ = false
                in
                  loop (p1, p2, IntInf.fromInt 1)
                end
              fun allUnique (xs : int list) : bool =
                let
                  fun go [] = true
                    | go (x :: rest) = not (List.exists (fn y => y = x) rest) andalso go rest
                in
                  go xs
                end
            in
              if #opType nd' = "Constant" andalso isStdDomain nd' then
                (case (outName, constantNodeToDyn nd') of
                   ("", _) => nd'
                 | (nm, SOME d) => (constMap := StringMap.insert (!constMap, nm, d); nd')
                 | _ => nd')
              else if outName = "" orelse not (isStdDomain nd') then nd'
              else
                case (#opType nd', #input nd') of
                  ("Identity", [x]) =>
                    (case getC x of SOME d => mkConstNode (nd', outName, d) | NONE => nd')
                | ("Shape", [x]) =>
                    let
                      val shpOpt =
                        case StringMap.find (!shapeMap, x) of
                          SOME shp => SOME shp
                        | NONE => Option.map DynTensor.shape (getC x)
                    in
                      case shpOpt of
                        SOME shp =>
                          let
                            val (st, len) = sliceShapeRange (attrs, List.length shp)
                            val subShp = List.take (List.drop (shp, st), len)
                            val d = DynTensor.I64 (Tensor.fromList TensorDtype.i64
                              ([len], List.map Int64.fromInt subShp))
                          in mkConstNode (nd', outName, d) end
                      | NONE => nd'
                    end
                | ("Cast", [x]) =>
                    (case getC x of
                       SOME d =>
                         let
                           val targetIdOpt =
                             case safeIntInfToInt (getAttrInt (attrs, "to", IntInf.fromInt 0)) of
                               NONE => NONE
                             | SOME toCode =>
                                 ((case Onnx.dataTypeFromInt toCode of
                                     Onnx.DT_FLOAT => SOME TensorDtype.F32
                                   | Onnx.DT_DOUBLE => SOME TensorDtype.F64
                                   | Onnx.DT_FLOAT16 => SOME TensorDtype.F16
                                   | Onnx.DT_BFLOAT16 => SOME TensorDtype.BF16
                                   | Onnx.DT_INT64 => SOME TensorDtype.I64
                                   | Onnx.DT_INT32 => SOME TensorDtype.I32
                                   | Onnx.DT_INT16 => SOME TensorDtype.I16
                                   | Onnx.DT_INT8 => SOME TensorDtype.I8
                                   | Onnx.DT_UINT64 => SOME TensorDtype.U64
                                   | Onnx.DT_UINT32 => SOME TensorDtype.U32
                                   | Onnx.DT_UINT16 => SOME TensorDtype.U16
                                   | Onnx.DT_UINT8 => SOME TensorDtype.U8
                                   | Onnx.DT_BOOL => SOME TensorDtype.Bool
                                   | _ => NONE)
                                  handle E.NnError _ => NONE)
                         in
                           case targetIdOpt of
                             SOME tid =>
                               ((if smallEnough d then
                                   mkConstNode (nd', outName, DynTensor.cast tid d)
                                 else nd')
                                handle TensorError.TensorError _ => nd')
                           | NONE => nd'
                         end
                     | NONE => nd')
                | ("Add", [a, b]) =>
                    (case (getC a, getC b) of
                       (SOME da, SOME db) =>
                         if bcastFoldOk (da, db) then
                           (let val r = DynTensor.add (da, db)
                            in if smallEnough r then mkConstNode (nd', outName, r) else nd' end
                            handle TensorError.TensorError _ => nd')
                         else nd'
                     | _ => nd')
                | ("Sub", [a, b]) =>
                    (case (getC a, getC b) of
                       (SOME da, SOME db) =>
                         if bcastFoldOk (da, db) then
                           (let val r = DynTensor.sub (da, db)
                            in if smallEnough r then mkConstNode (nd', outName, r) else nd' end
                            handle TensorError.TensorError _ => nd')
                         else nd'
                     | _ => nd')
                | ("Mul", [a, b]) =>
                    (case (getC a, getC b) of
                       (SOME da, SOME db) =>
                         if bcastFoldOk (da, db) then
                           (let val r = DynTensor.mul (da, db)
                            in if smallEnough r then mkConstNode (nd', outName, r) else nd' end
                            handle TensorError.TensorError _ => nd')
                         else nd'
                     | _ => nd')
                | ("Div", [a, b]) =>
                    (case (getC a, getC b) of
                       (SOME da, SOME db) =>
                         if TensorDtype.isFloat (DynTensor.dtypeId da) andalso bcastFoldOk (da, db) then
                           (let val r = DynTensor.div (da, db)
                            in if smallEnough r then mkConstNode (nd', outName, r) else nd' end
                            handle TensorError.TensorError _ => nd')
                         else nd'
                     | _ => nd')
                | ("Neg", [a]) =>
                    (case getC a of
                       SOME da =>
                         (case foldUnaryReal (Real.~, da) of
                            SOME r => mkConstNode (nd', outName, r)
                          | NONE => nd')
                     | NONE => nd')
                | ("Abs", [a]) =>
                    (case getC a of
                       SOME da =>
                         (case foldUnaryReal (Real.abs, da) of
                            SOME r => mkConstNode (nd', outName, r)
                          | NONE => nd')
                     | NONE => nd')
                | ("Sqrt", [a]) =>
                    (case getC a of
                       SOME da =>
                         (case foldUnaryReal (Math.sqrt, da) of
                            SOME r => mkConstNode (nd', outName, r)
                          | NONE => nd')
                     | NONE => nd')
                | ("Exp", [a]) =>
                    (case getC a of
                       SOME da =>
                         (case foldUnaryReal (Math.exp, da) of
                            SOME r => mkConstNode (nd', outName, r)
                          | NONE => nd')
                     | NONE => nd')
                | ("Log", [a]) =>
                    (case getC a of
                       SOME da =>
                         (case foldUnaryReal (Math.ln, da) of
                            SOME r => mkConstNode (nd', outName, r)
                          | NONE => nd')
                     | NONE => nd')
                | ("Reshape", [a, s]) =>
                    (case (getC a, Option.mapPartial dynToIntInfList (getC s)) of
                       (SOME da, SOME rawTgt) =>
                         let
                           val allowZero = getAttrInt (attrs, "allowzero", IntInf.fromInt 0) <> IntInf.fromInt 0
                           val hasNeg1 = List.exists (fn td => td = IntInf.fromInt ~1) rawTgt
                           val hasZero = List.exists (fn td => td = IntInf.fromInt 0) rawTgt
                           val inShp = DynTensor.shape da
                           val tgtOpt =
                             if allowZero andalso hasNeg1 andalso hasZero then NONE
                             else
                               let
                                 val mapped =
                                   listMapi (fn (i, td) =>
                                     if td = IntInf.fromInt 0 andalso not allowZero then
                                       if i < List.length inShp then SOME (List.nth (inShp, i))
                                       else NONE
                                     else if IntInf.< (td, IntInf.fromInt ~1) then NONE
                                     else safeIntInfToInt td) rawTgt
                               in
                                 if List.all Option.isSome mapped then
                                   SOME (List.map Option.valOf mapped)
                                 else NONE
                               end
                         in
                           case tgtOpt of
                             SOME tgt =>
                               (mkConstNode (nd', outName, DynTensor.reshape (da, tgt))
                                handle TensorError.TensorError _ => nd')
                           | NONE => nd'
                         end
                     | _ => nd')
                | ("Unsqueeze", [a, axName]) =>
                    (case (getC a, Option.mapPartial dynToIntInfList (getC axName)) of
                       (SOME da, SOME axs) =>
                         let
                           val newRank = DynTensor.rank da + List.length axs
                           val axOpts = List.map safeIntInfToInt axs
                         in
                           if List.all Option.isSome axOpts then
                             let
                               val normAxs =
                                 List.map (fn opt =>
                                   let val i = Option.valOf opt
                                   in if i < 0 then i + newRank else i end) axOpts
                               val valid =
                                 List.all (fn i => i >= 0 andalso i < newRank) normAxs
                                 andalso allUnique normAxs
                             in
                               if valid then
                                 let
                                   val inShp = DynTensor.shape da
                                   fun build (i, rem) =
                                     if i >= newRank then []
                                     else if List.exists (fn x => x = i) normAxs then 1 :: build (i + 1, rem)
                                     else case rem of d :: ds => d :: build (i + 1, ds) | [] => []
                                   val newShp = build (0, inShp)
                                 in
                                   (mkConstNode (nd', outName, DynTensor.reshape (da, newShp))
                                    handle TensorError.TensorError _ => nd')
                                 end
                               else nd'
                             end
                           else nd'
                         end
                     | _ => nd')
                | ("Squeeze", [a, axName]) =>
                    (case (getC a, Option.mapPartial dynToIntInfList (getC axName)) of
                       (SOME da, SOME axs) =>
                         let
                           val r = DynTensor.rank da
                           val inShp = DynTensor.shape da
                           val axOpts = List.map safeIntInfToInt axs
                         in
                           if List.all Option.isSome axOpts then
                             let
                               val normAxs =
                                 List.map (fn opt =>
                                   let val i = Option.valOf opt
                                   in if i < 0 then i + r else i end) axOpts
                               val valid =
                                 List.all (fn i => i >= 0 andalso i < r andalso List.nth (inShp, i) = 1) normAxs
                                 andalso allUnique normAxs
                             in
                               if valid then
                                 let
                                   val newShp =
                                     List.mapPartial (fn (i, d) =>
                                       if List.exists (fn x => x = i) normAxs then NONE else SOME d)
                                       (List.tabulate (r, fn i => (i, List.nth (inShp, i))))
                                 in
                                   (mkConstNode (nd', outName, DynTensor.reshape (da, newShp))
                                    handle TensorError.TensorError _ => nd')
                                 end
                               else nd'
                             end
                           else nd'
                         end
                     | _ => nd')
                | ("Concat", ins) =>
                    if List.null ins then nd'
                    else
                      let
                        val cOpts = List.map getC ins
                      in
                        if List.all Option.isSome cOpts then
                          let
                            val ds = List.map Option.valOf cOpts
                            val axOk =
                              case safeIntInfToInt (getAttrInt (attrs, "axis", IntInf.fromInt 0)) of
                                SOME ax => ax = 0 orelse ax = ~1
                              | NONE => false
                            val allRank1 = List.all (fn d => DynTensor.rank d = 1) ds
                            val allI64 = List.all (fn DynTensor.I64 _ => true | _ => false) ds
                          in
                            if axOk andalso allRank1 andalso allI64 then
                              let
                                val totalLen =
                                  List.foldl (fn (d, acc) => IntInf.+ (acc, IntInf.fromInt (DynTensor.size d)))
                                    (IntInf.fromInt 0) ds
                              in
                                if IntInf.<= (totalLen, maxFoldElements) then
                                  let
                                    val lists = List.map (fn DynTensor.I64 t => Tensor.toList t | _ => []) ds
                                    val all = List.concat lists
                                  in
                                    mkConstNode (nd', outName,
                                      DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([List.length all], all)))
                                  end
                                else nd'
                              end
                            else nd'
                          end
                        else nd'
                      end
                | ("ConstantOfShape", [sName]) =>
                    (case Option.mapPartial dynToIntInfList (getC sName) of
                       SOME shpInf =>
                         let
                           val shpOpts = List.map safeIntInfToInt shpInf
                           val allValid =
                             List.all (fn SOME d => d >= 0 | NONE => false) shpOpts
                         in
                           if allValid then
                             let
                               val shp = List.map Option.valOf shpOpts
                               fun prodElems ([], acc) = SOME acc
                                 | prodElems (0 :: _, _) = SOME (IntInf.fromInt 0)
                                 | prodElems (d :: ds, acc) =
                                     let val next = IntInf.* (IntInf.fromInt d, acc)
                                     in
                                       if IntInf.> (next, maxFoldElements) then NONE
                                       else prodElems (ds, next)
                                     end
                             in
                               case prodElems (shp, IntInf.fromInt 1) of
                                 SOME _ =>
                                   let
                                     val fillOpt =
                                       case findAttr (attrs, "value") of
                                         SOME (Onnx.AttrTensor tp) =>
                                           (SOME (Onnx.toDynTensor tp) handle E.NnError _ => NONE)
                                       | _ => SOME (DynTensor.F32 (Tensor.scalar TensorDtype.f32 0.0))
                                   in
                                     (case fillOpt of
                                        SOME (DynTensor.F32 t) =>
                                          mkConstNode (nd', outName, DynTensor.F32 (Tensor.full TensorDtype.f32 (shp, Tensor.item t)))
                                      | SOME (DynTensor.F64 t) =>
                                          mkConstNode (nd', outName, DynTensor.F64 (Tensor.full TensorDtype.f64 (shp, Tensor.item t)))
                                      | SOME (DynTensor.I64 t) =>
                                          mkConstNode (nd', outName, DynTensor.I64 (Tensor.full TensorDtype.i64 (shp, Tensor.item t)))
                                      | SOME (DynTensor.I32 t) =>
                                          mkConstNode (nd', outName, DynTensor.I32 (Tensor.full TensorDtype.i32 (shp, Tensor.item t)))
                                      | _ => nd')
                                     handle TensorError.TensorError _ => nd'
                                   end
                               | NONE => nd'
                             end
                           else nd'
                         end
                     | NONE => nd')
                | _ => nd'
            end

          val nodes' = List.map tryFold nodes
        in
          (nodes', !changed)
        end

      fun fixpoint (nodes, round) =
        if round >= 8 then nodes
        else
          let val (nodes', ch) = onePass nodes
          in if ch then fixpoint (nodes', round + 1) else nodes' end

      val finalNodes = fixpoint (#node g, 0)
    in
      {
        name = #name g,
        node = finalNodes,
        initializer = #initializer g,
        input = #input g,
        output = #output g,
        valueInfo = #valueInfo g,
        docString = #docString g
      }
    end

  fun constantFold (m : Onnx.model) : Onnx.model =
    mapGraphOpt foldGraphConstants m

  (* ---- Dead Node Elimination ---- *)

  fun dceGraph (g : Onnx.graph) : Onnx.graph =
    let
      fun dceAttr (a : Onnx.attribute) : Onnx.attribute =
        case #value a of
          Onnx.AttrGraph sg => {name = #name a, value = Onnx.AttrGraph (dceGraph sg), docString = #docString a}
        | Onnx.AttrGraphs sgs => {name = #name a, value = Onnx.AttrGraphs (List.map dceGraph sgs), docString = #docString a}
        | _ => a

      val nodes0 =
        List.map (fn nd => {
          input = #input nd,
          output = #output nd,
          name = #name nd,
          opType = #opType nd,
          domain = #domain nd,
          attribute = List.map dceAttr (#attribute nd),
          docString = #docString nd
        }) (#node g)

      val prodMap =
        List.foldl (fn (nd, acc) =>
          List.foldl (fn (oName, a) =>
            if oName = "" then a else StringMap.insert (a, oName, nd)) acc (#output nd))
          StringMap.empty nodes0

      val initialLive =
        List.foldl (fn (vi, acc) => StringSet.add (acc, #name vi)) StringSet.empty (#output g)

      fun addNodeRefs (nd : Onnx.node, live : StringSet.set, work : string list) : StringSet.set * string list =
        let
          fun addName (s, (lv, wk)) =
            if s = "" orelse StringSet.member (lv, s) then (lv, wk)
            else (StringSet.add (lv, s), s :: wk)
          val st1 = List.foldl addName (live, work) (#input nd)
          fun walkAttr (at : Onnx.attribute, st) =
            case #value at of
              Onnx.AttrGraph sg => StringSet.foldl (fn (s, acc) => addName (s, acc)) st (collectGraphValueRefs sg)
            | Onnx.AttrGraphs sgs =>
                List.foldl (fn (sg, acc) =>
                  StringSet.foldl (fn (s, a) => addName (s, a)) acc (collectGraphValueRefs sg)) st sgs
            | _ => st
        in
          List.foldl walkAttr st1 (#attribute nd)
        end

      fun bfs (live : StringSet.set, []) : StringSet.set = live
        | bfs (live, v :: vs) =
            case StringMap.find (prodMap, v) of
              NONE => bfs (live, vs)
            | SOME nd =>
                let val (live', work') = addNodeRefs (nd, live, vs)
                in bfs (live', work') end

      val liveSet = bfs (initialLive, StringSet.toList initialLive)
      val keptNodes =
        List.filter (fn nd =>
          List.exists (fn oName => oName <> "" andalso StringSet.member (liveSet, oName)) (#output nd))
          nodes0
      val inputNames =
        List.foldl (fn (vi, acc) => StringSet.add (acc, #name vi)) StringSet.empty (#input g)
      val keptInits =
        List.filter (fn tp =>
          StringSet.member (liveSet, #name tp) orelse StringSet.member (inputNames, #name tp))
          (#initializer g)
    in
      {
        name = #name g,
        node = keptNodes,
        initializer = keptInits,
        input = #input g,
        output = #output g,
        valueInfo = #valueInfo g,
        docString = #docString g
      }
    end

  fun eliminateDeadNodes (m : Onnx.model) : Onnx.model =
    mapGraphOpt dceGraph m

  (* ---- Common Subexpression Elimination ---- *)

  fun canonicalFloatHex (r : real) : string =
    Hex.encode (BinaryFloat.encodeF64 (Binary.LittleEndian, r))

  fun canonicalLenStr (s : string) : string =
    Int.toString (String.size s) ^ ":" ^ s

  fun canonicalTensorKey (tp : Onnx.tensor_proto) : string =
    let
      val dimsS = String.concatWith "," (List.map IntInf.toString (#dims tp))
      val dtS = Onnx.dataTypeToString (#dataType tp)
      val locS =
        case #dataLocation tp of
          Onnx.LOC_DEFAULT => "D"
        | Onnx.LOC_EXTERNAL => "E"
      val extS =
        String.concatWith ";" (List.map (fn (k, v) => canonicalLenStr k ^ "=" ^ canonicalLenStr v) (#externalData tp))
      val strS =
        String.concatWith "," (List.map (fn v => Int.toString (Word8Vector.length v) ^ ":" ^ Hex.encode v) (#stringData tp))
      val rawS =
        case #rawData tp of
          SOME v => "R:" ^ Int.toString (Word8Vector.length v) ^ ":" ^ Hex.encode v
        | NONE =>
            "T:" ^ String.concatWith "," (List.map canonicalFloatHex (#floatData tp))
            ^ "|" ^ String.concatWith "," (List.map canonicalFloatHex (#doubleData tp))
            ^ "|" ^ String.concatWith "," (List.map Int.toString (#int32Data tp))
            ^ "|" ^ String.concatWith "," (List.map IntInf.toString (#int64Data tp))
            ^ "|" ^ String.concatWith "," (List.map IntInf.toString (#uint64Data tp))
            ^ "|" ^ strS
    in
      dtS ^ "[" ^ dimsS ^ "]@" ^ locS ^ "{" ^ extS ^ "}:" ^ rawS
    end

  fun canonicalAttrKey (a : Onnx.attribute) : string =
    let
      val vStr =
        case #value a of
          Onnx.AttrFloat r => "f:" ^ canonicalFloatHex r
        | Onnx.AttrInt i => "i:" ^ IntInf.toString i
        | Onnx.AttrString s => "s:" ^ canonicalLenStr s
        | Onnx.AttrTensor tp => "t:" ^ canonicalTensorKey tp
        | Onnx.AttrFloats rs => "fs:" ^ String.concatWith "," (List.map canonicalFloatHex rs)
        | Onnx.AttrInts is => "is:" ^ String.concatWith "," (List.map IntInf.toString is)
        | Onnx.AttrStrings ss => "ss:" ^ String.concatWith "|" (List.map canonicalLenStr ss)
        | Onnx.AttrTensors ts => "ts:" ^ String.concatWith ";" (List.map canonicalTensorKey ts)
        | _ => "other"
    in
      canonicalLenStr (#name a) ^ "=" ^ vStr
    end

  fun isPureForCse (nd : Onnx.node) : bool =
    let
      val opT = #opType nd
      val hasOpaqueAttr =
        List.exists (fn a =>
          case #value a of
            Onnx.AttrGraph _ => true
          | Onnx.AttrGraphs _ => true
          | Onnx.AttrTypeProto _ => true
          | Onnx.AttrTypeProtos _ => true
          | _ => false) (#attribute nd)
    in
      opT <> ""
      andalso not hasOpaqueAttr
      andalso opT <> "RandomUniform"
      andalso opT <> "RandomNormal"
      andalso opT <> "RandomUniformLike"
      andalso opT <> "RandomNormalLike"
      andalso opT <> "Multinomial"
      andalso opT <> "Bernoulli"
      andalso opT <> "Dropout"
    end

  fun isCommutativeOp (opT : string) : bool =
    opT = "Add" orelse opT = "Mul" orelse opT = "Max" orelse opT = "Min"
    orelse opT = "And" orelse opT = "Or" orelse opT = "Xor" orelse opT = "Equal"

  fun sortStrings (xs : string list) : string list =
    ListSort.sort String.compare xs

  fun cseGraph (g0 : Onnx.graph) : Onnx.graph =
    let
      val g = toposort g0
      val graphOuts =
        List.foldl (fn (vi, acc) => StringSet.add (acc, #name vi)) StringSet.empty (#output g)
      val protectedOuts =
        List.foldl (fn (nd, acc) => StringSet.union (acc, collectNodeSubgraphFreeRefs nd)) graphOuts (#node g)

      fun resolveAlias (aliases : string StringMap.map, nm : string) : string =
        if nm = "" then ""
        else
          case StringMap.find (aliases, nm) of
            NONE => nm
          | SOME target => resolveAlias (aliases, target)

      fun cseAttr (a : Onnx.attribute) : Onnx.attribute =
        case #value a of
          Onnx.AttrGraph sg => {name = #name a, value = Onnx.AttrGraph (cseGraph sg), docString = #docString a}
        | Onnx.AttrGraphs sgs => {name = #name a, value = Onnx.AttrGraphs (List.map cseGraph sgs), docString = #docString a}
        | _ => a

      fun nodeKey (nd : Onnx.node) : string =
        let
          val ins =
            if isCommutativeOp (#opType nd) andalso List.length (#input nd) = 2 then
              sortStrings (#input nd)
            else #input nd
          val attrKeys = sortStrings (List.map canonicalAttrKey (#attribute nd))
        in
          canonicalLenStr (#domain nd) ^ "::" ^ canonicalLenStr (#opType nd)
          ^ "(" ^ String.concatWith "," (List.map canonicalLenStr ins) ^ ")"
          ^ "{" ^ String.concatWith ";" attrKeys ^ "}"
        end

      fun walk ([], _, _, acc) = List.rev acc
        | walk (nd :: rest, seen : string list StringMap.map, aliases : string StringMap.map, acc) =
            let
              val ins' = List.map (fn s => resolveAlias (aliases, s)) (#input nd)
              val nd' = {
                input = ins',
                output = #output nd,
                name = #name nd,
                opType = #opType nd,
                domain = #domain nd,
                attribute = List.map cseAttr (#attribute nd),
                docString = #docString nd
              }
              val hasProtectedOut =
                List.exists (fn oName => oName <> "" andalso StringSet.member (protectedOuts, oName)) (#output nd')
            in
              if not (isPureForCse nd') orelse hasProtectedOut then
                walk (rest, seen, aliases, nd' :: acc)
              else
                let val key = nodeKey nd'
                in
                  case StringMap.find (seen, key) of
                    NONE =>
                      walk (rest, StringMap.insert (seen, key, #output nd'), aliases, nd' :: acc)
                  | SOME prevOuts =>
                      if List.length prevOuts = List.length (#output nd') then
                        let
                          val aliases' =
                            ListPair.foldl (fn (oldOut, canonOut, al) =>
                              if oldOut = "" orelse canonOut = "" orelse oldOut = canonOut then al
                              else StringMap.insert (al, oldOut, canonOut))
                              aliases (#output nd', prevOuts)
                        in
                          walk (rest, seen, aliases', acc)
                        end
                      else
                        walk (rest, seen, aliases, nd' :: acc)
                end
            end

      val dedupNodes = walk (#node g, StringMap.empty, StringMap.empty, [])
    in
      {
        name = #name g,
        node = dedupNodes,
        initializer = #initializer g,
        input = #input g,
        output = #output g,
        valueInfo = #valueInfo g,
        docString = #docString g
      }
    end

  fun eliminateCommonSubexpr (m : Onnx.model) : Onnx.model =
    mapGraphOpt cseGraph m

  (* ---- Inference Operator Fusion ---- *)

  fun isFloatDataType (dt : Onnx.data_type) : bool =
    dt = Onnx.DT_FLOAT orelse dt = Onnx.DT_DOUBLE
    orelse dt = Onnx.DT_FLOAT16 orelse dt = Onnx.DT_BFLOAT16

  fun dimEq (Onnx.DimValue a, Onnx.DimValue b) = a = b
    | dimEq (Onnx.DimParam a, Onnx.DimParam b) = a = b
    | dimEq _ = false

  fun isUnidirDimOk (src : Onnx.dim, dst : Onnx.dim) : bool =
    case src of
      Onnx.DimValue 1 => true
    | Onnx.DimUnknown => false
    | _ => dimEq (src, dst)

  fun isUnidirBroadcast2D (cShp : Onnx.tensor_shape, mDim : Onnx.dim, nDim : Onnx.dim) : bool =
    case cShp of
      [] => true
    | [c1] => isUnidirDimOk (c1, nDim)
    | [c0, c1] => isUnidirDimOk (c0, mDim) andalso isUnidirDimOk (c1, nDim)
    | _ => false

  fun fuseConvBn (wDyn : DynTensor.t, bOpt : DynTensor.t option,
                  scaleDyn : DynTensor.t, biasDyn : DynTensor.t,
                  meanDyn : DynTensor.t, varDyn : DynTensor.t,
                  eps : real) : (DynTensor.t * DynTensor.t) option =
    let
      val wShp = DynTensor.shape wDyn
    in
      if not (Real.isFinite eps) then NONE
      else
        case wShp of
          [] => NONE
        | outC :: restShp =>
            (case (dynToRealList wDyn,
                   dynToRealList scaleDyn,
                   dynToRealList biasDyn,
                   dynToRealList meanDyn,
                   dynToRealList varDyn) of
               (SOME wVals, SOME scVals, SOME bsVals, SOME mnVals, SOME vrVals) =>
                 let
                   val bValsOpt =
                     case bOpt of
                       NONE => SOME (List.tabulate (outC, fn _ => 0.0))
                     | SOME bd => dynToRealList bd
                 in
                   case bValsOpt of
                     NONE => NONE
                   | SOME bVals =>
                       let
                         val innerCount = List.foldl (fn (d, a) => d * a) 1 restShp
                       in
                         if outC <= 0 orelse innerCount <= 0
                            orelse List.length scVals <> outC orelse List.length bsVals <> outC
                            orelse List.length mnVals <> outC orelse List.length vrVals <> outC
                            orelse List.length bVals <> outC
                            orelse not (List.all Real.isFinite scVals)
                            orelse not (List.all Real.isFinite bsVals)
                            orelse not (List.all Real.isFinite mnVals)
                            orelse not (List.all Real.isFinite vrVals)
                            orelse not (List.all Real.isFinite bVals)
                            orelse not (List.all (fn v => v + eps > 0.0) vrVals) then
                           NONE
                         else
                           let
                             val scVec = Vector.fromList scVals
                             val bsVec = Vector.fromList bsVals
                             val mnVec = Vector.fromList mnVals
                             val vrVec = Vector.fromList vrVals
                             val bVec = Vector.fromList bVals
                             val multVec =
                               Vector.tabulate (outC, fn c =>
                                 Vector.sub (scVec, c) / Math.sqrt (Vector.sub (vrVec, c) + eps))
                             val allMultFinite =
                               Vector.all Real.isFinite multVec
                           in
                             if not allMultFinite then NONE
                             else
                               let
                                 val wArr = Vector.fromList wVals
                                 val newWVals =
                                   List.tabulate (outC * innerCount, fn idx =>
                                     let val c = idx div innerCount
                                     in Vector.sub (wArr, idx) * Vector.sub (multVec, c) end)
                                 val newBVals =
                                   List.tabulate (outC, fn c =>
                                     Vector.sub (multVec, c) * (Vector.sub (bVec, c) - Vector.sub (mnVec, c))
                                     + Vector.sub (bsVec, c))
                                 val origDt =
                                   case DynTensor.dtypeId wDyn of
                                     TensorDtype.F64 => Onnx.DT_DOUBLE
                                   | TensorDtype.F32 => Onnx.DT_FLOAT
                                   | TensorDtype.F16 => Onnx.DT_FLOAT16
                                   | TensorDtype.BF16 => Onnx.DT_BFLOAT16
                                   | _ => Onnx.DT_UNDEFINED
                               in
                                 if not (List.all Real.isFinite newBVals) then NONE
                                 else
                                   case (realListToDyn (origDt, wShp, newWVals),
                                         realListToDyn (origDt, [outC], newBVals)) of
                                     (SOME wd, SOME bd) => SOME (wd, bd)
                                   | _ => NONE
                               end
                           end
                       end
                 end
             | _ => NONE)
    end

  fun fuseGraphOps (g0 : Onnx.graph) : Onnx.graph =
    let
      val g = inferGraphShapes g0

      fun fuseAttr (a : Onnx.attribute) : Onnx.attribute =
        case #value a of
          Onnx.AttrGraph sg => {name = #name a, value = Onnx.AttrGraph (fuseGraphOps sg), docString = #docString a}
        | Onnx.AttrGraphs sgs => {name = #name a, value = Onnx.AttrGraphs (List.map fuseGraphOps sgs), docString = #docString a}
        | _ => a

      val nodes0 =
        List.map (fn nd => {
          input = #input nd,
          output = #output nd,
          name = #name nd,
          opType = #opType nd,
          domain = #domain nd,
          attribute = List.map fuseAttr (#attribute nd),
          docString = #docString nd
        }) (#node g)

      val graphOuts =
        List.foldl (fn (vi, acc) => StringSet.add (acc, #name vi)) StringSet.empty (#output g)

      val subgraphCaptured =
        List.foldl (fn (nd, acc) => StringSet.union (acc, collectNodeSubgraphFreeRefs nd))
          StringSet.empty nodes0

      val useCounts =
        List.foldl (fn (nd, acc) =>
          List.foldl (fn (s, a) =>
            if s = "" then a
            else StringMap.insertWith (op +) (a, s, 1)) acc (#input nd))
          StringMap.empty nodes0

      fun isSingleConsumer (nm : string) : bool =
        nm <> ""
        andalso not (StringSet.member (graphOuts, nm))
        andalso not (StringSet.member (subgraphCaptured, nm))
        andalso (case StringMap.find (useCounts, nm) of SOME 1 => true | _ => false)

      val constMap = ref (StringMap.empty : DynTensor.t StringMap.map)
      val () =
        List.app (fn tp =>
          let val dOpt = SOME (Onnx.toDynTensor tp) handle E.NnError _ => NONE
          in case dOpt of SOME d => constMap := StringMap.insert (!constMap, #name tp, d) | NONE => () end)
          (#initializer g)
      val () =
        List.app (fn nd =>
          case (#output nd, constantNodeToDyn nd) of
            ([nm], SOME d) => if nm <> "" then constMap := StringMap.insert (!constMap, nm, d) else ()
          | _ => ()) nodes0

      val shapeMap = ref (StringMap.empty : Onnx.tensor_shape StringMap.map)
      val dtypeMap = ref (StringMap.empty : Onnx.data_type StringMap.map)
      val () =
        List.app (fn vi =>
          case #typeProto vi of
            SOME {kind = Onnx.TypeTensor {elemType, shape}, ...} =>
              (if elemType <> Onnx.DT_UNDEFINED then
                 dtypeMap := StringMap.insert (!dtypeMap, #name vi, elemType)
               else ();
               case shape of
                 SOME shp => shapeMap := StringMap.insert (!shapeMap, #name vi, shp)
               | NONE => ())
          | _ => ()) (#input g @ #valueInfo g @ #output g)
      val () =
        List.app (fn tp =>
          if #name tp <> "" then
            (if #dataType tp <> Onnx.DT_UNDEFINED then
               dtypeMap := StringMap.insert (!dtypeMap, #name tp, #dataType tp)
             else ();
             shapeMap := StringMap.insert (!shapeMap, #name tp, List.map Onnx.DimValue (#dims tp)))
          else ()) (#initializer g)

      fun shapeOf (nm : string) : Onnx.tensor_shape option =
        case StringMap.find (!shapeMap, nm) of
          SOME shp => SOME shp
        | NONE =>
            (case StringMap.find (!constMap, nm) of
               SOME d => SOME (List.map (Onnx.DimValue o IntInf.fromInt) (DynTensor.shape d))
             | NONE => NONE)

      fun rankOf (nm : string) : int option =
        Option.map List.length (shapeOf nm)

      fun dtypeOf (nm : string) : Onnx.data_type option =
        case StringMap.find (!dtypeMap, nm) of
          SOME dt => SOME dt
        | NONE =>
            (case StringMap.find (!constMap, nm) of
               SOME d =>
                 (case DynTensor.dtypeId d of
                    TensorDtype.F64 => SOME Onnx.DT_DOUBLE
                  | TensorDtype.F32 => SOME Onnx.DT_FLOAT
                  | TensorDtype.F16 => SOME Onnx.DT_FLOAT16
                  | TensorDtype.BF16 => SOME Onnx.DT_BFLOAT16
                  | TensorDtype.I64 => SOME Onnx.DT_INT64
                  | TensorDtype.I32 => SOME Onnx.DT_INT32
                  | TensorDtype.I16 => SOME Onnx.DT_INT16
                  | TensorDtype.I8 => SOME Onnx.DT_INT8
                  | TensorDtype.U64 => SOME Onnx.DT_UINT64
                  | TensorDtype.U32 => SOME Onnx.DT_UINT32
                  | TensorDtype.U16 => SOME Onnx.DT_UINT16
                  | TensorDtype.U8 => SOME Onnx.DT_UINT8
                  | TensorDtype.Bool => SOME Onnx.DT_BOOL
                  | _ => NONE)
             | NONE => NONE)

      val prodMap = ref (StringMap.empty : Onnx.node StringMap.map)
      val () =
        List.app (fn nd =>
          case #output nd of
            [outNm] => if outNm <> "" then prodMap := StringMap.insert (!prodMap, outNm, nd) else ()
          | _ => ()) nodes0

      val usedNames = ref (StringSet.empty : StringSet.set)
      val () = List.app (fn tp => usedNames := StringSet.add (!usedNames, #name tp)) (#initializer g)
      val () = List.app (fn vi => usedNames := StringSet.add (!usedNames, #name vi)) (#input g @ #output g)
      val () = List.app (fn nd =>
        (usedNames := List.foldl (fn (s, a) => StringSet.add (a, s)) (!usedNames) (#input nd @ #output nd))) nodes0

      val freshCounter = ref 0
      fun freshName (base : string) : string =
        let
          val c = !freshCounter
          val () = freshCounter := c + 1
          val cand = base ^ "_fused_" ^ Int.toString c
        in
          if StringSet.member (!usedNames, cand) then freshName base
          else (usedNames := StringSet.add (!usedNames, cand); cand)
        end

      val newInitsRev = ref (List.rev (#initializer g))
      val consumedSet = ref (StringSet.empty : StringSet.set)
      val replacementMap = ref (StringMap.empty : Onnx.node StringMap.map)

      val () =
        List.app (fn nd =>
          case (#opType nd, #input nd, #output nd) of
            ("BatchNormalization", [convOut, scName, bsName, mnName, vrName], [bnOut]) =>
              if isStdDomain nd
                 andalso getAttrInt (#attribute nd, "training_mode", IntInf.fromInt 0) = IntInf.fromInt 0
                 andalso isSingleConsumer convOut then
                (case StringMap.find (!prodMap, convOut) of
                   SOME convNd =>
                     if #opType convNd = "Conv" andalso isStdDomain convNd then
                       let
                         val (xName, wName, bNameOpt) =
                           case #input convNd of
                             [x, w] => (x, w, NONE)
                           | [x, w, b] => (x, w, SOME b)
                           | _ => ("", "", NONE)
                       in
                         if xName <> "" then
                           case (StringMap.find (!constMap, wName),
                                 Option.mapPartial (fn b => StringMap.find (!constMap, b)) bNameOpt,
                                 StringMap.find (!constMap, scName),
                                 StringMap.find (!constMap, bsName),
                                 StringMap.find (!constMap, mnName),
                                 StringMap.find (!constMap, vrName)) of
                             (SOME wd, bDynOpt, SOME scd, SOME bsd, SOME mnd, SOME vrd) =>
                               if Option.isSome bNameOpt andalso not (Option.isSome bDynOpt) then ()
                               else
                                 let val eps = getAttrFloat (#attribute nd, "epsilon", 1e~5)
                                 in
                                   case fuseConvBn (wd, bDynOpt, scd, bsd, mnd, vrd, eps) of
                                     SOME (wFused, bFused) =>
                                       let
                                         val wNewName = freshName wName
                                         val bNewName = freshName (Option.getOpt (bNameOpt, convOut ^ "_bias"))
                                         val () = newInitsRev := Onnx.fromDynTensor bNewName bFused :: Onnx.fromDynTensor wNewName wFused :: !newInitsRev
                                         val () = constMap := StringMap.insert (!constMap, wNewName, wFused)
                                         val () = constMap := StringMap.insert (!constMap, bNewName, bFused)
                                         val fusedConv : Onnx.node = {
                                           input = [xName, wNewName, bNewName],
                                           output = [bnOut],
                                           name = #name convNd,
                                           opType = "Conv",
                                           domain = #domain convNd,
                                           attribute = #attribute convNd,
                                           docString = #docString convNd
                                         }
                                       in
                                         consumedSet := StringSet.add (!consumedSet, convOut);
                                         replacementMap := StringMap.insert (!replacementMap, bnOut, fusedConv)
                                       end
                                   | NONE => ()
                                 end
                           | _ => ()
                         else ()
                       end
                     else ()
                 | NONE => ())
              else ()
          | ("Add", [lhs, rhs], [addOut]) =>
              if isStdDomain nd then
                let
                  fun tryMatMul (mmOut, cName) =
                    if isSingleConsumer mmOut then
                      case StringMap.find (!prodMap, mmOut) of
                        SOME mmNd =>
                          if #opType mmNd = "MatMul" andalso isStdDomain mmNd then
                            (case #input mmNd of
                               [aName, bName] =>
                                 let
                                   val dtOk =
                                     (case dtypeOf aName of SOME dt => isFloatDataType dt | NONE => true)
                                     andalso (case dtypeOf bName of SOME dt => isFloatDataType dt | NONE => true)
                                     andalso (case dtypeOf cName of SOME dt => isFloatDataType dt | NONE => true)
                                 in
                                   if dtOk then
                                     case (shapeOf aName, shapeOf bName, shapeOf cName) of
                                       (SOME [mDim, _], SOME [_, nDim], SOME cShp) =>
                                         if isUnidirBroadcast2D (cShp, mDim, nDim) then
                                           let
                                             val gemmNd : Onnx.node = {
                                               input = [aName, bName, cName],
                                               output = [addOut],
                                               name = #name mmNd,
                                               opType = "Gemm",
                                               domain = "",
                                               attribute = [
                                                 {name = "alpha", value = Onnx.AttrFloat 1.0, docString = ""},
                                                 {name = "beta", value = Onnx.AttrFloat 1.0, docString = ""},
                                                 {name = "transA", value = Onnx.AttrInt (IntInf.fromInt 0), docString = ""},
                                                 {name = "transB", value = Onnx.AttrInt (IntInf.fromInt 0), docString = ""}
                                               ],
                                               docString = #docString mmNd
                                             }
                                           in
                                             consumedSet := StringSet.add (!consumedSet, mmOut);
                                             replacementMap := StringMap.insert (!replacementMap, addOut, gemmNd)
                                           end
                                         else ()
                                     | _ => ()
                                   else ()
                                 end
                             | _ => ())
                          else ()
                      | NONE => ()
                    else ()
                in
                  tryMatMul (lhs, rhs);
                  if not (StringMap.member (!replacementMap, addOut)) then
                    tryMatMul (rhs, lhs)
                  else ()
                end
              else ()
          | ("LayerNormalization", lnIns, [lnOut]) =>
              if isStdDomain nd then
                (case lnIns of
                   addOut :: scaleName :: restLn =>
                     if isSingleConsumer addOut then
                       let
                         val ax = getAttrInt (#attribute nd, "axis", IntInf.fromInt ~1)
                         val isLastAxis =
                           if ax = IntInf.fromInt ~1 then true
                           else
                             case rankOf addOut of
                               SOME r => ax = IntInf.fromInt (r - 1)
                             | NONE => false
                         val biasOpt = case restLn of [b] => SOME b | _ => NONE
                       in
                         if isLastAxis andalso List.length restLn <= 1 then
                           case StringMap.find (!prodMap, addOut) of
                             SOME addNd =>
                               if #opType addNd = "Add" andalso isStdDomain addNd then
                                 (case #input addNd of
                                    [aName, bName] =>
                                      let
                                        val eps = getAttrFloat (#attribute nd, "epsilon", 1e~5)
                                        val fusedLn : Onnx.node = {
                                          input = aName :: bName :: scaleName :: (case biasOpt of NONE => [] | SOME b => [b]),
                                          output = [lnOut],
                                          name = #name nd,
                                          opType = "SkipLayerNormalization",
                                          domain = "com.microsoft",
                                          attribute = [
                                            {name = "epsilon", value = Onnx.AttrFloat eps, docString = ""}
                                          ],
                                          docString = #docString nd
                                        }
                                      in
                                        consumedSet := StringSet.add (!consumedSet, addOut);
                                        replacementMap := StringMap.insert (!replacementMap, lnOut, fusedLn)
                                      end
                                  | _ => ())
                               else ()
                           | NONE => ()
                         else ()
                       end
                     else ()
                 | _ => ())
              else ()
          | _ => ()) nodes0

      val fusedNodes =
        List.mapPartial (fn nd =>
          case #output nd of
            [outNm] =>
              if StringSet.member (!consumedSet, outNm) then NONE
              else
                (case StringMap.find (!replacementMap, outNm) of
                   SOME repl => SOME repl
                 | NONE => SOME nd)
          | _ => SOME nd) nodes0
    in
      dceGraph {
        name = #name g,
        node = fusedNodes,
        initializer = List.rev (!newInitsRev),
        input = #input g,
        output = #output g,
        valueInfo = #valueInfo g,
        docString = #docString g
      }
    end

  fun fuseInferenceOps (m : Onnx.model) : Onnx.model =
    mapGraphOpt fuseGraphOps m

  (* ---- Top-Level Optimization Pipeline ---- *)

  fun optimize (level : opt_level) (m : Onnx.model) : Onnx.model =
    case level of
      O0 => mapGraphOpt toposort m
    | O1 =>
        (inferShapes
         o eliminateDeadNodes
         o eliminateCommonSubexpr
         o eliminateDeadNodes
         o constantFold
         o inferShapes
         o mapGraphOpt toposort) m
    | O2 =>
        (inferShapes
         o eliminateDeadNodes
         o eliminateCommonSubexpr
         o eliminateDeadNodes
         o fuseInferenceOps
         o eliminateDeadNodes
         o eliminateCommonSubexpr
         o eliminateDeadNodes
         o constantFold
         o inferShapes
         o mapGraphOpt toposort) m
end
