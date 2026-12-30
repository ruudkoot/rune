(* Parameter-efficient fine-tuning via Low-Rank Adaptation (`LoRA`):
   `loraLinear`, adapter freezing/extraction, and lossless weight merge/unmerge.

   Implements: NN_LORA *)
structure NnLora :> NN_LORA =
struct
  structure A = Autograd
  structure D = TensorDtype

  fun scalarOf (dt : 'a D.dtype, r : real) : 'a =
    Tensor.item (Tensor.cast dt (Tensor.scalar D.f64 r))

  fun checkLoraCfg (opName : string, rank : int, alpha : real, dropout : real) : unit =
    if rank <= 0 then
      NnError.argError (opName, "rank must be positive")
    else if not (Real.isFinite alpha) then
      NnError.argError (opName, "alpha must be finite")
    else if not (Real.isFinite dropout) orelse dropout < 0.0 orelse dropout >= 1.0 then
      NnError.argError (opName, "dropout must be in [0.0, 1.0)")
    else ()

  fun loraApply {rank : int, alpha : real, dropout : real}
      (vt : 'a ParamTree.var_tree, ctx : NnContext.t, x : 'a A.var)
    : 'a A.var * NnContext.t =
    let
      val opName = "NnLora.loraApply"
      val () = checkLoraCfg (opName, rank, alpha, dropout)
      val w = ParamTree.lookupVar (vt, "weight")
      val loraA = ParamTree.lookupVar (vt, "lora_A")
      val loraB = ParamTree.lookupVar (vt, "lora_B")
      val bOpt = ParamTree.findVar (vt, "bias")
      val (outF, inF) =
        case A.shape w of
          [oF, iF] => (oF, iF)
        | _ => NnError.shapeError (opName, "weight must be 2-D [outFeatures, inFeatures]")
      val () =
        if A.shape loraA <> [rank, inF] then
          NnError.shapeError (opName, "lora_A must have shape [rank, inFeatures]")
        else if A.shape loraB <> [outF, rank] then
          NnError.shapeError (opName, "lora_B must have shape [outFeatures, rank]")
        else ()
      val xShp = A.shape x
      val xRk = List.length xShp
      val () =
        if xRk < 1 orelse List.nth (xShp, xRk - 1) <> inF then
          NnError.shapeError (opName, "input trailing dimension must match inFeatures")
        else ()
      val () =
        case bOpt of
          NONE => ()
        | SOME b =>
            if A.shape b = [outF] then ()
            else NnError.shapeError (opName, "bias must have shape [outFeatures]")
      val base0 = A.matmul (x, A.transpose2d w)
      val base =
        case bOpt of
          NONE => base0
        | SOME b => A.add (base0, b)
      val (xDrop, ctx') = NnLayer.dropoutFn dropout (ctx, x)
      val scale = alpha / Real.fromInt rank
      val sc = scalarOf (A.dtype x, scale)
      val lowRank = A.matmul (A.matmul (xDrop, A.transpose2d loraA), A.transpose2d loraB)
      val delta = A.scale (sc, lowRank)
    in
      (A.add (base, delta), ctx')
    end

  fun loraLinear {inFeatures : int, outFeatures : int, rank : int,
                  alpha : real, dropout : real, bias : bool}
    : ('a, unit) NnLayer.module =
    let
      val opName = "NnLora.loraLinear"
      val () =
        if inFeatures <= 0 orelse outFeatures <= 0 then
          NnError.argError (opName, "inFeatures and outFeatures must be positive")
        else checkLoraCfg (opName, rank, alpha, dropout)
      val baseLin = NnLayer.linear {inFeatures = inFeatures, outFeatures = outFeatures, bias = bias}
    in
      {
        init = (fn dt => fn g0 =>
          let
            val (basePt, (), g1) = #init baseLin dt g0
            val (aW, g2) =
              NnInit.kaimingUniform
                {mode = NnInit.FanIn, nonlinearity = NnInit.LeakyReLU (Math.sqrt 5.0)}
                dt [rank, inFeatures] g1
            val bW = NnInit.zeros dt [outFeatures, rank]
            val pt = ParamTree.merge (basePt, ParamTree.fromList [("lora_A", aW), ("lora_B", bW)])
          in
            (pt, (), g2)
          end),
        apply = (fn (vt, (), ctx, x) =>
          let val (y, ctx') = loraApply {rank = rank, alpha = alpha, dropout = dropout} (vt, ctx, x)
          in (y, (), ctx') end)
      }
    end

  fun isLoraKey (k : string) : bool =
    k = "lora_A" orelse k = "lora_B"
    orelse String.isSuffix ".lora_A" k
    orelse String.isSuffix ".lora_B" k

  fun trainableMask (tree : 'a ParamTree.t) : 'a ParamTree.t =
    ParamTree.filter (fn (k, _) => isLoraKey k) tree

  fun freezeBase (grads : 'a ParamTree.t) : 'a ParamTree.t =
    ParamTree.mapi (fn (k, t) =>
      if isLoraKey k then t else Tensor.zerosLike t) grads

  fun extractAdapter (tree : 'a ParamTree.t) : 'a ParamTree.t =
    trainableMask tree

  fun splitPrefixAndLeaf (k : string) : string * string =
    let
      val n = String.size k
      fun findLastDot i =
        if i < 0 then NONE
        else if String.sub (k, i) = #"." then SOME i
        else findLastDot (i - 1)
    in
      case findLastDot (n - 1) of
        NONE => ("", k)
      | SOME idx => (String.substring (k, 0, idx + 1), String.extract (k, idx + 1, NONE))
    end

  fun adjustWeights (opName : string, sign : real, {rank : int, alpha : real},
                     tree : 'a ParamTree.t) : 'a ParamTree.t =
    let
      val () =
        if rank <= 0 then NnError.argError (opName, "rank must be positive")
        else if not (Real.isFinite alpha) then NnError.argError (opName, "alpha must be finite")
        else ()
      val scale = sign * alpha / Real.fromInt rank
      val allKeys = ParamTree.keys tree
      val () =
        List.app (fn k =>
          if k = "lora_B" orelse String.isSuffix ".lora_B" k then
            let val (pfx, _) = splitPrefixAndLeaf k
            in
              if ParamTree.mem (tree, pfx ^ "lora_A") then ()
              else NnError.paramError (opName, "missing matching '" ^ pfx ^ "lora_A' for '" ^ k ^ "'")
            end
          else ()) allKeys
      val loraKeys =
        List.filter (fn k => k = "lora_A" orelse String.isSuffix ".lora_A" k) allKeys
      fun applyPrefix (aKey : string, curTree : 'a ParamTree.t) : 'a ParamTree.t =
        let
          val (pfx, _) = splitPrefixAndLeaf aKey
          val bKey = pfx ^ "lora_B"
          val wKey = pfx ^ "weight"
          val tA = ParamTree.lookup (curTree, aKey)
          val tB = ParamTree.lookup (curTree, bKey)
          val tW = ParamTree.lookup (curTree, wKey)
          val (outF, rB) =
            case Tensor.shape tB of
              [oD, r] => (oD, r)
            | _ => NnError.shapeError (opName, bKey ^ " must be 2-D [outFeatures, rank]")
          val (rA, inF) =
            case Tensor.shape tA of
              [r, iD] => (r, iD)
            | _ => NnError.shapeError (opName, aKey ^ " must be 2-D [rank, inFeatures]")
          val () =
            if rA <> rank orelse rB <> rank then
              NnError.shapeError (opName,
                "LoRA adapter rank mismatch (expected " ^ Int.toString rank ^ ")")
            else if Tensor.shape tW <> [outF, inF] then
              NnError.shapeError (opName,
                wKey ^ " shape does not match [outFeatures, inFeatures]")
            else ()
          val dt = Tensor.dtype tW
          val delta64 = Blas.scal (scale,
            Blas.matmul (Tensor.cast D.f64 tB, Tensor.cast D.f64 tA))
          val wNew = Tensor.cast dt (Tensor.add (Tensor.cast D.f64 tW, delta64))
        in
          ParamTree.insert (curTree, wKey, wNew)
        end
    in
      List.foldl applyPrefix tree loraKeys
    end

  fun mergeWeights opts tree = adjustWeights ("NnLora.mergeWeights", 1.0, opts, tree)
  fun unmergeWeights opts tree = adjustWeights ("NnLora.unmergeWeights", ~1.0, opts, tree)
end
