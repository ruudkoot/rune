(* Core composable neural-network module abstraction (`('a, 's) module`),
   dense/embedding/dropout/flatten layers, structural combinators, activation
   checkpointing, and parameter summaries.

   Implements: NN_LAYER *)
structure NnLayer :> NN_LAYER =
struct
  structure A = Autograd
  structure D = TensorDtype

  type ('a, 's) module = {
    init : 'a D.dtype -> Random.gen -> 'a ParamTree.t * 's * Random.gen,
    apply : 'a ParamTree.var_tree * 's * NnContext.t * 'a A.var
            -> 'a A.var * 's * NnContext.t
  }

  fun scalarOf (dt : 'a D.dtype, r : real) : 'a =
    Tensor.item (Tensor.cast dt (Tensor.scalar D.f64 r))

  fun checkFiniteProb (opName : string, p : real) : unit =
    if not (Real.isFinite p) orelse p < 0.0 orelse p > 1.0 then
      NnError.argError (opName, "dropout probability must be in [0.0, 1.0]")
    else ()

  fun linear {inFeatures : int, outFeatures : int, bias : bool} : ('a, unit) module =
    let
      val opName = "NnLayer.linear"
      val () =
        if inFeatures <= 0 orelse outFeatures <= 0 then
          NnError.argError (opName, "inFeatures and outFeatures must be positive")
        else ()
    in
      {
        init = (fn dt => fn g0 =>
          let
            val (w, g1) =
              NnInit.kaimingUniform
                {mode = NnInit.FanIn, nonlinearity = NnInit.LeakyReLU (Math.sqrt 5.0)}
                dt [outFeatures, inFeatures] g0
          in
            if bias then
              let
                val bound = 1.0 / Math.sqrt (Real.fromInt inFeatures)
                val (b, g2) = NnInit.uniform {low = ~bound, high = bound} dt [outFeatures] g1
                val pt = ParamTree.fromList [("weight", w), ("bias", b)]
              in
                (pt, (), g2)
              end
            else
              (ParamTree.singleton ("weight", w), (), g1)
          end),
        apply = (fn (vt, (), ctx, x) =>
          let
            val w = ParamTree.lookupVar (vt, "weight")
            val bOpt = if bias then SOME (ParamTree.lookupVar (vt, "bias")) else NONE
            val xShp = A.shape x
            val xRk = List.length xShp
            val () =
              if xRk < 1 then
                NnError.shapeError (opName, "expected input rank >= 1, got scalar")
              else if List.nth (xShp, xRk - 1) <> inFeatures then
                NnError.shapeError (opName,
                  "expected last dimension " ^ Int.toString inFeatures ^ ", got "
                  ^ Int.toString (List.nth (xShp, xRk - 1)))
              else if A.shape w <> [outFeatures, inFeatures] then
                NnError.shapeError (opName,
                  "weight must have shape [" ^ Int.toString outFeatures ^ ", "
                  ^ Int.toString inFeatures ^ "]")
              else ()
            val () =
              case bOpt of
                NONE => ()
              | SOME b =>
                  if A.shape b = [outFeatures] then ()
                  else NnError.shapeError (opName,
                         "bias must have shape [" ^ Int.toString outFeatures ^ "]")
            val tracked =
              A.isGradEnabled ()
              andalso (A.isTracked x orelse A.isTracked w
                       orelse (case bOpt of SOME b => A.isTracked b | NONE => false))
            val outShp = List.take (xShp, xRk - 1) @ [outFeatures]
            val yOut =
              if not tracked then
                A.const (NnOps.linear {weight = A.primal w, bias = Option.map A.primal bOpt} (A.primal x))
              else if A.size x = 0 then
                A.const (Tensor.zeros (A.dtype x) outShp)
              else
                let val y = A.matmul (x, A.transpose2d w)
                in case bOpt of SOME b => A.add (y, b) | NONE => y end
          in
            (yOut, (), ctx)
          end)
      }
    end

  fun bilinearApply (vt : 'a ParamTree.var_tree, x1 : 'a A.var, x2 : 'a A.var) : 'a A.var =
    let
      val opName = "NnLayer.bilinearApply"
      val w = ParamTree.lookupVar (vt, "weight")
      val bOpt = ParamTree.findVar (vt, "bias")
      val (outF, in1F, in2F) =
        case A.shape w of
          [outD, i1, i2] => (outD, i1, i2)
        | _ => NnError.shapeError (opName, "bilinear weight must be 3-D [out, in1, in2]")
      val s1 = A.shape x1
      val s2 = A.shape x2
      val r1 = List.length s1
      val r2 = List.length s2
      val () =
        if r1 < 1 orelse r2 < 1 then
          NnError.shapeError (opName, "inputs must have rank >= 1")
        else if r1 <> r2 then
          NnError.shapeError (opName, "x1 and x2 must have identical rank")
        else ()
      val batch1 = List.take (s1, r1 - 1)
      val batch2 = List.take (s2, r2 - 1)
      val d1 = List.nth (s1, r1 - 1)
      val d2 = List.nth (s2, r2 - 1)
      val () =
        if batch1 <> batch2 then
          NnError.shapeError (opName, "x1 and x2 batch dimensions do not match")
        else if d1 <> in1F orelse d2 <> in2F then
          NnError.shapeError (opName, "input feature dimensions do not match bilinear weight")
        else ()
      val () =
        case bOpt of
          NONE => ()
        | SOME b =>
            if D.id (A.dtype b) <> D.id (A.dtype x1) then
              NnError.dtypeError (opName, "bias dtype mismatch")
            else if A.shape b <> [outF] then
              NnError.shapeError (opName, "bias must have shape [" ^ Int.toString outF ^ "]")
            else ()
      val batchSize = List.foldl (op * ) 1 batch1
      val outShp = batch1 @ [outF]
    in
      if batchSize = 0 then
        A.const (Tensor.zeros (A.dtype x1) outShp)
      else
        let
          val x1Flat = A.reshape (x1, [batchSize, in1F])
          val x2Flat = A.reshape (x2, [batchSize, in2F])
          val wPerm = A.permute (w, [1, 0, 2])
          val wFlat = A.reshape (wPerm, [in1F, outF * in2F])
          val tmp = A.reshape (A.matmul (x1Flat, wFlat), [batchSize, outF, in2F])
          val prod = A.bmm (tmp, A.unsqueeze (x2Flat, 2))
          val yFlat = A.squeeze (prod, SOME [2])
          val y = A.reshape (yFlat, outShp)
        in
          case bOpt of
            SOME b => A.add (y, b)
          | NONE => y
        end
    end

  fun bilinear {in1Features : int, in2Features : int, outFeatures : int, bias : bool} =
    let
      val opName = "NnLayer.bilinear"
      val () =
        if in1Features <= 0 orelse in2Features <= 0 orelse outFeatures <= 0 then
          NnError.argError (opName, "all feature dimensions must be positive")
        else ()
    in
      {
        init = (fn dt => fn g0 =>
          let
            val bound = 1.0 / Math.sqrt (Real.fromInt in1Features)
            val (w, g1) = NnInit.uniform {low = ~bound, high = bound} dt
                            [outFeatures, in1Features, in2Features] g0
          in
            if bias then
              let
                val (b, g2) = NnInit.uniform {low = ~bound, high = bound} dt [outFeatures] g1
              in
                (ParamTree.fromList [("weight", w), ("bias", b)], g2)
              end
            else
              (ParamTree.singleton ("weight", w), g1)
          end),
        apply = (fn (vt, ctx, (x1, x2)) => (bilinearApply (vt, x1, x2), ctx))
      }
    end

  fun normalizePadIdx (opName : string, numEmbeddings : int, padOpt : int option) : int option =
    case padOpt of
      NONE => NONE
    | SOME p =>
        let
          val pNorm = if p < 0 then numEmbeddings + p else p
        in
          if pNorm < 0 orelse pNorm >= numEmbeddings then
            NnError.argError (opName, "paddingIdx out of range [0, " ^ Int.toString numEmbeddings ^ ")")
          else SOME pNorm
        end

  fun embeddingLookup {paddingIdx : int option}
      (weight : 'a A.var, indices : Tensor.i64) : 'a A.var =
    if not (A.isGradEnabled () andalso A.isTracked weight) then
      A.const (NnOps.embedding {paddingIdx = paddingIdx} (A.primal weight, indices))
    else
    let
      val opName = "NnLayer.embeddingLookup"
      val (numEmb, embDim) =
        case A.shape weight of
          [n, d] => (n, d)
        | _ => NnError.shapeError (opName, "embedding weight must be 2-D [numEmbeddings, embeddingDim]")
      val padNormOpt = normalizePadIdx (opName, numEmb, paddingIdx)
      val idxShp = Tensor.shape indices
      val nIdx = Tensor.size indices
      val outShp = idxShp @ [embDim]
    in
      if nIdx = 0 then
        A.const (Tensor.zeros (A.dtype weight) outShp)
      else
        let
          val idxVec64 = Tensor.toVector (Tensor.contiguous indices)
          val intVec =
            Vector.tabulate (nIdx, fn i =>
              let
                val v =
                  Int64.toInt (Vector.sub (idxVec64, i))
                  handle Overflow => NnError.argError (opName, "embedding index overflow")
              in
                if v < 0 orelse v >= numEmb then
                  NnError.argError (opName,
                    "embedding index " ^ Int.toString v ^ " out of bounds [0, "
                    ^ Int.toString numEmb ^ ")")
                else v
              end)
          val gathered = A.indexSelect {axis = 0} (weight, intVec)
          val reshaped = A.reshape (gathered, outShp)
        in
          case padNormOpt of
            NONE => reshaped
          | SOME pidx =>
              let
                val padScal = Tensor.scalar D.i64 (Int64.fromInt pidx)
                val notPad = Tensor.ne (Tensor.unsqueeze (indices, Tensor.rank indices), padScal)
                val notPadMask = Tensor.broadcastTo (notPad, outShp)
                val zeros = A.const (Tensor.zerosLike (A.primal reshaped))
              in
                A.whereOp (notPadMask, reshaped, zeros)
              end
        end
    end

  fun embedding {numEmbeddings : int, embeddingDim : int, paddingIdx : int option} =
    let
      val opName = "NnLayer.embedding"
      val () =
        if numEmbeddings <= 0 orelse embeddingDim <= 0 then
          NnError.argError (opName, "numEmbeddings and embeddingDim must be positive")
        else ()
      val padNormOpt = normalizePadIdx (opName, numEmbeddings, paddingIdx)
    in
      {
        init = (fn dt => fn g0 =>
          let
            val (w, g1) = NnInit.normal {mean = 0.0, std = 1.0} dt [numEmbeddings, embeddingDim] g0
            val wFinal =
              case padNormOpt of
                NONE => w
              | SOME pidx =>
                  let
                    val w64 = Tensor.cast D.f64 w
                    val m = Tensor.Mut.thaw w64
                    fun zeroCol j =
                      if j >= embeddingDim then ()
                      else (Tensor.Mut.set (m, [pidx, j], 0.0); zeroCol (j + 1))
                    val () = zeroCol 0
                  in
                    Tensor.cast dt (Tensor.Mut.freeze m)
                  end
          in
            (ParamTree.singleton ("weight", wFinal), g1)
          end),
        lookup = (fn (vt, indices) =>
          embeddingLookup {paddingIdx = padNormOpt} (ParamTree.lookupVar (vt, "weight"), indices))
      }
    end

  fun dropoutFn (p : real) (ctx : NnContext.t, x : 'a A.var) : 'a A.var * NnContext.t =
    let
      val () = checkFiniteProb ("NnLayer.dropout", p)
    in
      if not (NnContext.isTrain ctx) orelse Real.== (p, 0.0) then
        (x, ctx)
      else if Real.== (p, 1.0) then
        let
          val shp = A.shape x
          val allFalse = Tensor.full D.bool (shp, false)
          val zeroVal = A.const (Tensor.zerosLike (A.primal x))
        in
          (A.whereOp (allFalse, x, zeroVal), ctx)
        end
      else
        let
          val (gChild, ctx') = NnContext.splitRng ctx
          val shp = A.shape x
          val dt = A.dtype x
          val keepProb = 1.0 - p
          val scale = 1.0 / keepProb
          val (u, _) = Tensor.randUniform {low = 0.0, high = 1.0} shp gChild
          val mask = Tensor.lt (u, Tensor.scalar D.f64 keepProb)
          val zeroVal = A.const (Tensor.zeros dt shp)
        in
          (A.whereOp (mask, A.scale (scalarOf (dt, scale), x), zeroVal), ctx')
        end
    end

  fun dropout (p : real) : ('a, unit) module =
    let
      val () = checkFiniteProb ("NnLayer.dropout", p)
    in
      {
        init = (fn _ => fn g => (ParamTree.empty, (), g)),
        apply = (fn (_, (), ctx, x) =>
          let val (y, ctx') = dropoutFn p (ctx, x)
          in (y, (), ctx') end)
      }
    end

  fun dropout2dFn (p : real) (ctx : NnContext.t, x : 'a A.var) : 'a A.var * NnContext.t =
    let
      val opName = "NnLayer.dropout2d"
      val () = checkFiniteProb (opName, p)
      val shp = A.shape x
      val rk = List.length shp
      val () =
        if rk < 3 then
          NnError.shapeError (opName, "expected rank >= 3 ([C, H, W] or [N, C, H, W]), got rank "
            ^ Int.toString rk)
        else ()
    in
      if not (NnContext.isTrain ctx) orelse Real.== (p, 0.0) then
        (x, ctx)
      else if Real.== (p, 1.0) then
        let
          val allFalse = Tensor.full D.bool (shp, false)
          val zeroVal = A.const (Tensor.zerosLike (A.primal x))
        in
          (A.whereOp (allFalse, x, zeroVal), ctx)
        end
      else
        let
          val (gChild, ctx') = NnContext.splitRng ctx
          val dt = A.dtype x
          val keepProb = 1.0 - p
          val scale = 1.0 / keepProb
          val maskShp =
            if rk = 3 then [List.nth (shp, 0), 1, 1]
            else
              let val tailOnes = List.tabulate (rk - 2, fn _ => 1)
              in List.nth (shp, 0) :: List.nth (shp, 1) :: tailOnes end
          val (u, _) = Tensor.randUniform {low = 0.0, high = 1.0} maskShp gChild
          val mask = Tensor.broadcastTo (Tensor.lt (u, Tensor.scalar D.f64 keepProb), shp)
          val zeroVal = A.const (Tensor.zeros dt shp)
        in
          (A.whereOp (mask, A.scale (scalarOf (dt, scale), x), zeroVal), ctx')
        end
    end

  fun dropout2d (p : real) : ('a, unit) module =
    let
      val () = checkFiniteProb ("NnLayer.dropout2d", p)
    in
      {
        init = (fn _ => fn g => (ParamTree.empty, (), g)),
        apply = (fn (_, (), ctx, x) =>
          let val (y, ctx') = dropout2dFn p (ctx, x)
          in (y, (), ctx') end)
      }
    end

  fun flattenFn {startAxis : int, endAxis : int} (x : 'a A.var) : 'a A.var =
    let
      val opName = "NnLayer.flatten"
      val shp = A.shape x
      val rk = List.length shp
      val () =
        if rk = 0 then
          NnError.shapeError (opName, "cannot flatten 0-D scalar tensor")
        else ()
      val s = if startAxis < 0 then rk + startAxis else startAxis
      val e = if endAxis < 0 then rk + endAxis else endAxis
      val () =
        if s < 0 orelse s >= rk orelse e < 0 orelse e >= rk orelse s > e then
          NnError.argError (opName,
            "invalid flatten axes (" ^ Int.toString startAxis ^ ", "
            ^ Int.toString endAxis ^ ") for rank " ^ Int.toString rk)
        else ()
      val prefixDims = List.take (shp, s)
      val midDims = List.take (List.drop (shp, s), e - s + 1)
      val suffixDims = List.drop (shp, e + 1)
      val maxIntInf =
        case Int.maxInt of
          SOME m => IntInf.fromInt m
        | NONE => IntInf.fromInt 1073741823
      val flatDimInf =
        List.foldl (fn (d, acc) => IntInf.* (acc, IntInf.fromInt d)) (IntInf.fromInt 1) midDims
      val flatDim =
        if IntInf.> (flatDimInf, maxIntInf) then
          NnError.limitError (opName, "flattened dimension overflows int")
        else IntInf.toInt flatDimInf
    in
      A.reshape (x, prefixDims @ [flatDim] @ suffixDims)
    end

  fun flatten (axes : {startAxis : int, endAxis : int}) : ('a, unit) module =
    {
      init = (fn _ => fn g => (ParamTree.empty, (), g)),
      apply = (fn (_, (), ctx, x) => (flattenFn axes x, (), ctx))
    }

  val identity : ('a, unit) module = {
    init = (fn _ => fn g => (ParamTree.empty, (), g)),
    apply = (fn (_, (), ctx, x) => (x, (), ctx))
  }

  fun lambda (f : 'a A.var -> 'a A.var) : ('a, unit) module = {
    init = (fn _ => fn g => (ParamTree.empty, (), g)),
    apply = (fn (_, (), ctx, x) => (f x, (), ctx))
  }

  (* ---- Combinators ---- *)

  fun sequential (ms : ('a, unit) module list) : ('a, unit) module = {
    init = (fn dt => fn g0 =>
      let
        val (_, accTree, gEnd) =
          List.foldl (fn (m, (idx, acc, g)) =>
            let
              val (pt, (), g') = #init m dt g
              val pfxPt = ParamTree.prefix (Int.toString idx) pt
            in
              (idx + 1, ParamTree.merge (acc, pfxPt), g')
            end) (0, ParamTree.empty, g0) ms
      in
        (accTree, (), gEnd)
      end),
    apply = (fn (vt, (), ctx0, x0) =>
      let
        val (_, ctxEnd, yEnd) =
          List.foldl (fn (m, (idx, ctx, x)) =>
            let
              val subVt = ParamTree.subVarTree (Int.toString idx) vt
              val (y, (), ctx') = #apply m (subVt, (), ctx, x)
            in
              (idx + 1, ctx', y)
            end) (0, ctx0, x0) ms
      in
        (yEnd, (), ctxEnd)
      end)
  }

  fun pair (m1 : ('a, 's1) module, m2 : ('a, 's2) module) : ('a, 's1 * 's2) module = {
    init = (fn dt => fn g0 =>
      let
        val (pt1, s1, g1) = #init m1 dt g0
        val (pt2, s2, g2) = #init m2 dt g1
        val pt = ParamTree.merge (ParamTree.prefix "0" pt1, ParamTree.prefix "1" pt2)
      in
        (pt, (s1, s2), g2)
      end),
    apply = (fn (vt, (s1, s2), ctx0, x0) =>
      let
        val vt1 = ParamTree.subVarTree "0" vt
        val vt2 = ParamTree.subVarTree "1" vt
        val (y1, s1', ctx1) = #apply m1 (vt1, s1, ctx0, x0)
        val (y2, s2', ctx2) = #apply m2 (vt2, s2, ctx1, y1)
      in
        (y2, (s1', s2'), ctx2)
      end)
  }

  fun liftUnit (m : ('a, unit) module) : ('a, 'a ParamTree.t) module = {
    init = (fn dt => fn g0 =>
      let val (pt, (), g1) = #init m dt g0
      in (pt, ParamTree.empty, g1) end),
    apply = (fn (vt, st, ctx, x) =>
      let val (y, (), ctx') = #apply m (vt, (), ctx, x)
      in (y, st, ctx') end)
  }

  fun sequentialState (ms : ('a, 'a ParamTree.t) module list) : ('a, 'a ParamTree.t list) module = {
    init = (fn dt => fn g0 =>
      let
        val (_, accTree, revSt, gEnd) =
          List.foldl (fn (m, (idx, acc, sts, g)) =>
            let
              val (pt, st, g') = #init m dt g
              val pfxPt = ParamTree.prefix (Int.toString idx) pt
            in
              (idx + 1, ParamTree.merge (acc, pfxPt), st :: sts, g')
            end) (0, ParamTree.empty, [], g0) ms
      in
        (accTree, List.rev revSt, gEnd)
      end),
    apply = (fn (vt, sts0, ctx0, x0) =>
      let
        val opName = "NnLayer.sequentialState"
        val () =
          if List.length sts0 <> List.length ms then
            NnError.argError (opName,
              "state list length " ^ Int.toString (List.length sts0)
              ^ " does not match module count " ^ Int.toString (List.length ms))
          else ()
        val (_, ctxEnd, xEnd, revSt) =
          ListPair.foldl (fn (m, st, (idx, ctx, x, accSt)) =>
            let
              val subVt = ParamTree.subVarTree (Int.toString idx) vt
              val (y, st', ctx') = #apply m (subVt, st, ctx, x)
            in
              (idx + 1, ctx', y, st' :: accSt)
            end) (0, ctx0, x0, []) (ms, sts0)
      in
        (xEnd, List.rev revSt, ctxEnd)
      end)
  }

  fun residual (m : ('a, 's) module) : ('a, 's) module = {
    init = #init m,
    apply = (fn (vt, st, ctx, x) =>
      let
        val (y, st', ctx') = #apply m (vt, st, ctx, x)
      in
        (A.add (x, y), st', ctx')
      end)
  }

  fun parallelAdd (m1 : ('a, 's1) module, m2 : ('a, 's2) module) : ('a, 's1 * 's2) module = {
    init = (fn dt => fn g0 =>
      let
        val (pt1, s1, g1) = #init m1 dt g0
        val (pt2, s2, g2) = #init m2 dt g1
        val pt = ParamTree.merge (ParamTree.prefix "0" pt1, ParamTree.prefix "1" pt2)
      in
        (pt, (s1, s2), g2)
      end),
    apply = (fn (vt, (s1, s2), ctx0, x) =>
      let
        val vt1 = ParamTree.subVarTree "0" vt
        val vt2 = ParamTree.subVarTree "1" vt
        val (y1, s1', ctx1) = #apply m1 (vt1, s1, ctx0, x)
        val (y2, s2', ctx2) = #apply m2 (vt2, s2, ctx1, x)
      in
        (A.add (y1, y2), (s1', s2'), ctx2)
      end)
  }

  fun parallelConcat (axis : int)
      (m1 : ('a, 's1) module, m2 : ('a, 's2) module) : ('a, 's1 * 's2) module = {
    init = (fn dt => fn g0 =>
      let
        val (pt1, s1, g1) = #init m1 dt g0
        val (pt2, s2, g2) = #init m2 dt g1
        val pt = ParamTree.merge (ParamTree.prefix "0" pt1, ParamTree.prefix "1" pt2)
      in
        (pt, (s1, s2), g2)
      end),
    apply = (fn (vt, (s1, s2), ctx0, x) =>
      let
        val vt1 = ParamTree.subVarTree "0" vt
        val vt2 = ParamTree.subVarTree "1" vt
        val (y1, s1', ctx1) = #apply m1 (vt1, s1, ctx0, x)
        val (y2, s2', ctx2) = #apply m2 (vt2, s2, ctx1, x)
      in
        (A.concat {axis = axis} [y1, y2], (s1', s2'), ctx2)
      end)
  }

  fun singletonVarTree (k : string, v : 'a A.var) : 'a ParamTree.var_tree =
    ParamTree.mapVar (fn _ => v)
      (ParamTree.constVarTree (ParamTree.singleton (k, A.primal v)))

  fun checkpointed (m : ('a, unit) module) : ('a, unit) module = {
    init = #init m,
    apply = (fn (vt, (), ctx, x) =>
      let
        val (gChild, ctx') = NnContext.splitRng ctx
        val ks = ParamTree.varKeys vt
        val vs = List.map (fn k => ParamTree.lookupVar (vt, k)) ks
        fun runCkpt (allVars : 'a A.var list) (g : Random.gen) : 'a A.var list =
          case allVars of
            xLocal :: vLocals =>
              let
                val emptyVt = ParamTree.constVarTree ParamTree.empty
                val vtLocal =
                  ListPair.foldl (fn (k, v, acc) =>
                    ParamTree.mergeVar (acc, singletonVarTree (k, v))) emptyVt (ks, vLocals)
                val ctxLocal = NnContext.setRng g ctx
                val (yOut, (), _) = #apply m (vtLocal, (), ctxLocal, xLocal)
              in
                [yOut]
              end
          | [] => NnError.argError ("NnLayer.checkpointed", "internal checkpoint arity")
      in
        case A.checkpoint runCkpt (x :: vs) gChild of
          [y] => (y, (), ctx')
        | _ => NnError.argError ("NnLayer.checkpointed", "internal checkpoint output arity")
      end)
  }

  fun formatShape (shp : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString shp) ^ "]"

  fun summary (tree : 'a ParamTree.t) : unit Pretty.doc =
    let
      val entries = ParamTree.toList tree
      val rows =
        List.map (fn (k, t) =>
          Pretty.concat [
            Pretty.text k,
            Pretty.text " : ",
            Pretty.text (TensorDtype.idName (Tensor.dtypeId t)),
            Pretty.text " ",
            Pretty.text (formatShape (Tensor.shape t)),
            Pretty.text " (",
            Pretty.text (Int.toString (Tensor.size t)),
            Pretty.text ")"
          ]) entries
      val footer =
        Pretty.concat [
          Pretty.text "Total params: ",
          Pretty.text (IntInf.toString (ParamTree.numParams tree)),
          Pretty.text ", bytes: ",
          Pretty.text (IntInf.toString (ParamTree.totalBytes tree))
        ]
      val allLines =
        if List.null rows then [Pretty.text "(empty ParamTree)", footer]
        else rows @ [footer]
    in
      Pretty.concat (List.foldr (fn (d, acc) =>
        if List.null acc then [d] else d :: Pretty.hardline :: acc) [] allLines)
    end
end
