(* Static shape and type inference, constant folding, dead-node and
   common-subexpression elimination, and inference operator fusion for ONNX graphs.

   External equivalents: ONNX Optimizer (`onnxoptimizer`), ONNX Runtime
   Graph Optimizations (`GraphTransformer`).

   Area: Machine learning, NLP, and vision *)
signature ONNX_OPT =
sig
  (* Optimization level controlling graph transformation passes. *)
  datatype opt_level =
      O0 (* Canonical topological sort and cycle check only. *)
    | O1 (* Topological sort, shape inference, constant folding, DCE, and CSE. *)
    | O2 (* Full `O1` pipeline plus inference operator fusion (`Conv+BN`, `MatMul+Add`, `Add+LayerNorm`). *)

  (* `toposort g` returns `g` (and nested subgraphs) with nodes in valid topological order.

     Raises: `NnError` with `FormatError` if any graph contains a cycle or duplicate output name. *)
  val toposort : Onnx.graph -> Onnx.graph

  (* `inferShapes m` propagates static element types and symbolic/concrete shapes into `valueInfo` and `output`.

     Raises: `NnError` with `FormatError` on cyclic graphs or invalid node metadata. *)
  val inferShapes : Onnx.model -> Onnx.model

  (* `constantFold m` evaluates compile-time constant subgraphs into `Constant` nodes.

     Raises: `NnError` with `FormatError` on cyclic graphs or invalid constant tensors. *)
  val constantFold : Onnx.model -> Onnx.model

  (* `eliminateDeadNodes m` removes nodes and initializers unreachable from graph outputs. *)
  val eliminateDeadNodes : Onnx.model -> Onnx.model

  (* `eliminateCommonSubexpr m` deduplicates pure structurally identical nodes. *)
  val eliminateCommonSubexpr : Onnx.model -> Onnx.model

  (* `fuseInferenceOps m` folds `Conv + BatchNormalization`, `MatMul + Add -> Gemm`, and `Add + LayerNormalization`. *)
  val fuseInferenceOps : Onnx.model -> Onnx.model

  (* `optimize level m` runs the ONNX optimization pipeline selected by `level`.

     Raises: `NnError` with `FormatError` if the model graph is cyclic or malformed. *)
  val optimize : opt_level -> Onnx.model -> Onnx.model
end
