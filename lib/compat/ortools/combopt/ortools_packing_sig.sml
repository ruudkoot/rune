(* Shallow vendor-isolated Google OR-Tools v10.0 `packing` facade.

   Provides pure immutable handle-passing adapters mirroring OR-Tools
   `BuildArcFlowGraph`, `SolveVectorBinPackingWithArcFlow`,
   `MultipleDimensionsBinPackingProblem`, and their Protobuf codecs,
   delegating 100% to `BinPack`, `CombOptCodec`, and `CombOptProto`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/packing` (`ArcFlowBuilder`,
   `SolveVectorBinPackingWithArcFlow`, `BinPacking2dParser`).

   See also: `BIN_PACK`, `COMBOPT_CODEC`, `COMBOPT_PROTO` *)
signature ORTOOLS_PACKING =
sig
  (* Termination status replicated from `BinPack.status`. *)
  datatype status = datatype BinPack.status

  (* Vector bin packing problem aliasing `BinPack.vbp_problem`. *)
  type vbp_problem = BinPack.vbp_problem

  (* Vector bin packing item aliasing `BinPack.vbp_item`. *)
  type vbp_item = BinPack.vbp_item

  (* Compressed Brandao-Pedroso Arc-Flow DAG aliasing `BinPack.arc_flow_graph`. *)
  type arc_flow_graph = BinPack.arc_flow_graph

  (* Vector bin packing solution aliasing `BinPack.vbp_solution`. *)
  type vbp_solution = BinPack.vbp_solution

  (* 2D orthogonal bin packing problem aliasing `BinPack.pack2d_problem`. *)
  type pack2d_problem = BinPack.pack2d_problem

  (* 2D orthogonal bin packing solution aliasing `BinPack.pack2d_solution`. *)
  type pack2d_solution = BinPack.pack2d_solution

  (* `createVbpProblem {name, resourceCapacity, maxBins, costPerBin}` creates an empty VBP problem.

     Raises: `CombOptError.Error` on non-positive capacities or negative limits. *)
  val createVbpProblem : {
    name : string,
    resourceCapacity : IntInf.int vector,
    maxBins : int,
    costPerBin : real option
  } -> vbp_problem

  (* `addVbpItem item prob` returns a copy of `prob` with `item` appended.

     Raises: `CombOptError.Error` on invalid item dimensions or negative counts. *)
  val addVbpItem : vbp_item -> vbp_problem -> vbp_problem

  (* `buildArcFlowGraph prob` constructs the compressed Arc-Flow DAG under `CombOptLimits.default`.

     Raises: `CombOptError.Error` on invalid models or exceeded `maxArcFlowStates`. *)
  val buildArcFlowGraph : vbp_problem -> arc_flow_graph

  (* `solveVectorBinPackingWithArcFlow prob` solves VBP `prob` via Brandao-Pedroso Arc-Flow.

     Raises: `CombOptError.Error` on invalid models or exceeded resource limits. *)
  val solveVectorBinPackingWithArcFlow : vbp_problem -> vbp_solution

  (* `solveVectorBinPackingWithBackend backend prob` solves VBP `prob` using explicit `backend`.

     Raises: `CombOptError.Error` on invalid models or exceeded resource limits. *)
  val solveVectorBinPackingWithBackend : BinPack.vbp_backend -> vbp_problem -> vbp_solution

  (* `checkVbpSolution (prob, sol)` independently verifies VBP capacities, copies, and objective. *)
  val checkVbpSolution : vbp_problem * vbp_solution -> BinPack.vbp_check_report

  (* `parseVbp text` parses a VBP text benchmark under `CombOptLimits.default`.

     Raises: `CombOptError.Error` on malformed input or exceeded limits. *)
  val parseVbp : string -> vbp_problem

  (* `encodeVbpProblemProto prob` encodes `prob` as VectorBinPackingProblem wire bytes.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val encodeVbpProblemProto : vbp_problem -> Word8Vector.vector

  (* `decodeVbpProblemProto bytes` decodes VectorBinPackingProblem wire bytes.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val decodeVbpProblemProto : Word8Vector.vector -> vbp_problem

  (* `encodeVbpSolutionProto sol` encodes `sol` as VectorBinPackingSolution wire bytes.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val encodeVbpSolutionProto : vbp_solution -> Word8Vector.vector

  (* `decodeVbpSolutionProto bytes` decodes VectorBinPackingSolution wire bytes.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val decodeVbpSolutionProto : Word8Vector.vector -> vbp_solution

  (* `solvePack2d prob` solves 2D orthogonal bin packing `prob` over CP-SAT `NoOverlap2D`.

     Raises: `CombOptError.Error` on invalid models or exceeded limits. *)
  val solvePack2d : pack2d_problem -> pack2d_solution

  (* `checkPack2dSolution (prob, sol)` independently verifies 2D bounds, shapes, demands, and non-overlap. *)
  val checkPack2dSolution : pack2d_problem * pack2d_solution -> BinPack.pack2d_check_report

  (* `parsePack2d (instance, text)` parses 1-based UNIBO 2D-BP instance `instance` from `text`.

     Raises: `CombOptError.Error` on malformed input or exceeded limits. *)
  val parsePack2d : int * string -> pack2d_problem

  (* `encodePack2dProblemProto prob` encodes `prob` as MultipleDimensionsBinPackingProblem wire bytes.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val encodePack2dProblemProto : pack2d_problem -> Word8Vector.vector

  (* `decodePack2dProblemProto bytes` decodes MultipleDimensionsBinPackingProblem wire bytes.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val decodePack2dProblemProto : Word8Vector.vector -> pack2d_problem
end
