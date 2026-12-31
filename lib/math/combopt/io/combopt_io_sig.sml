(* Bounded plain and Gzip file readers and atomic writers for combinatorial OR.

   Delegates text parsing to `CombOptCodec` and binary wire serialization to
   `CombOptProto`, strictly enforcing `#maxBytes` on both compressed and
   decompressed streams.

   Area: Numerical computing and statistics

   Equivalents: `RoutingIo`; `OptIo`; Google OR-Tools file loaders for
   Set Cover, Packing, Scheduling, and QAPLIB.

   See also: `COMBOPT_CODEC`, `COMBOPT_PROTO`, `COMBOPT_LIMITS`, `COMBOPT_ERROR` *)
signature COMBOPT_IO =
sig
  (* ---- Set Cover ---- *)

  (* `readSetCoverOrlib lim path` reads a plain or `.gz` Beasley OR-Library set cover file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit, codec, or model validation failures. *)
  val readSetCoverOrlib : CombOptLimits.t -> string -> SetCover.model

  (* `writeSetCoverOrlib {compress} (path, m)` atomically writes `m` in Beasley OR-Library format.

     Raises: `IO.Io` on file write errors. *)
  val writeSetCoverOrlib : {compress : bool} -> string * SetCover.model -> unit

  (* `readSetCoverRail lim path` reads a plain or `.gz` Italian Railway set cover file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit, codec, or model validation failures. *)
  val readSetCoverRail : CombOptLimits.t -> string -> SetCover.model

  (* `writeSetCoverRail {compress} (path, m)` atomically writes `m` in Rail format.

     Raises: `IO.Io` on file write errors. *)
  val writeSetCoverRail : {compress : bool} -> string * SetCover.model -> unit

  (* `readSetCoverProto lim path` reads a plain or `.gz` SetCoverProto binary file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit or protobuf decode failures. *)
  val readSetCoverProto : CombOptLimits.t -> string -> SetCover.model

  (* `writeSetCoverProto {compress} (path, m)` atomically writes `m` as SetCoverProto binary bytes.

     Raises: `IO.Io` on file write errors.

     Raises: `CombOptError.Error` on protobuf encode failures. *)
  val writeSetCoverProto : {compress : bool} -> string * SetCover.model -> unit

  (* `readSetCoverSolutionProto lim path` reads a plain or `.gz` SetCoverSolutionResponse binary file.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit or protobuf decode failures. *)
  val readSetCoverSolutionProto : CombOptLimits.t -> string -> SetCover.solution

  (* `writeSetCoverSolutionProto {compress} (path, name, sol)` atomically writes a SetCoverSolutionResponse file.

     Raises: `IO.Io` on file write errors.

     Raises: `CombOptError.Error` on protobuf encode failures. *)
  val writeSetCoverSolutionProto : {compress : bool} -> string * string * SetCover.solution -> unit

  (* ---- Bin Packing ---- *)

  (* `readVbp lim path` reads a plain or `.gz` VBP benchmark file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit or codec failures. *)
  val readVbp : CombOptLimits.t -> string -> BinPack.vbp_problem

  (* `writeVbp {compress} (path, prob)` atomically writes `prob` in canonical VBP text format.

     Raises: `IO.Io` on file write errors. *)
  val writeVbp : {compress : bool} -> string * BinPack.vbp_problem -> unit

  (* `readVbpProto lim path` reads a plain or `.gz` VectorBinPackingProblem binary file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit or protobuf decode failures. *)
  val readVbpProto : CombOptLimits.t -> string -> BinPack.vbp_problem

  (* `writeVbpProto {compress} (path, prob)` atomically writes `prob` as VectorBinPackingProblem binary bytes.

     Raises: `IO.Io` on file write errors.

     Raises: `CombOptError.Error` on protobuf encode failures. *)
  val writeVbpProto : {compress : bool} -> string * BinPack.vbp_problem -> unit

  (* `readPack2d lim instance path` reads 1-based `instance` from a plain or `.gz` UNIBO 2D-BP file.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit or codec failures. *)
  val readPack2d : CombOptLimits.t -> int -> string -> BinPack.pack2d_problem

  (* `writePack2d {compress} (path, prob)` atomically writes `prob` in UNIBO 2D-BP text format.

     Raises: `IO.Io` on file write errors. *)
  val writePack2d : {compress : bool} -> string * BinPack.pack2d_problem -> unit

  (* `readPack2dProto lim path` reads a plain or `.gz` MultipleDimensionsBinPackingProblem binary file.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit or protobuf decode failures. *)
  val readPack2dProto : CombOptLimits.t -> string -> BinPack.pack2d_problem

  (* `writePack2dProto {compress} (path, prob)` atomically writes `prob` as binary Protobuf bytes.

     Raises: `IO.Io` on file write errors.

     Raises: `CombOptError.Error` on protobuf encode failures. *)
  val writePack2dProto : {compress : bool} -> string * BinPack.pack2d_problem -> unit

  (* ---- Scheduling ---- *)

  (* `readJssp lim path` reads a plain or `.gz` OR-Library, Taillard, SDST, or JET JSSP file.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit or codec failures. *)
  val readJssp : CombOptLimits.t -> string -> Schedule.jssp_problem

  (* `writeJssp {compress} (path, prob)` atomically writes `prob` in OR-Library JSSP text format.

     Raises: `IO.Io` on file write errors. *)
  val writeJssp : {compress : bool} -> string * Schedule.jssp_problem -> unit

  (* `readFjssp lim path` reads a plain or `.gz` Brandimarte FJSSP file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit or codec failures. *)
  val readFjssp : CombOptLimits.t -> string -> Schedule.jssp_problem

  (* `writeFjssp {compress} (path, prob)` atomically writes `prob` in Brandimarte FJSSP text format.

     Raises: `IO.Io` on file write errors. *)
  val writeFjssp : {compress : bool} -> string * Schedule.jssp_problem -> unit

  (* `readJsspProto lim path` reads a plain or `.gz` JsspInputProblem binary file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit or protobuf decode failures. *)
  val readJsspProto : CombOptLimits.t -> string -> Schedule.jssp_problem

  (* `writeJsspProto {compress} (path, prob)` atomically writes `prob` as JsspInputProblem binary bytes.

     Raises: `IO.Io` on file write errors.

     Raises: `CombOptError.Error` on protobuf encode failures. *)
  val writeJsspProto : {compress : bool} -> string * Schedule.jssp_problem -> unit

  (* `readRcpspPsplib lim path` reads a plain or `.gz` PSPLIB RCPSP file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit, cycle, or codec failures. *)
  val readRcpspPsplib : CombOptLimits.t -> string -> Schedule.rcpsp_problem

  (* `readRcpspPatterson lim path` reads a plain or `.gz` Patterson RCPSP file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit, cycle, or codec failures. *)
  val readRcpspPatterson : CombOptLimits.t -> string -> Schedule.rcpsp_problem

  (* `readRcpspProgenMax lim path` reads a plain or `.gz` ProGen/max RCPSP file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit, cycle, or codec failures. *)
  val readRcpspProgenMax : CombOptLimits.t -> string -> Schedule.rcpsp_problem

  (* `writeRcpspPatterson {compress} (path, prob)` atomically writes `prob` in Patterson text format.

     Raises: `IO.Io` on file write errors. *)
  val writeRcpspPatterson : {compress : bool} -> string * Schedule.rcpsp_problem -> unit

  (* `readRcpspProto lim path` reads a plain or `.gz` RcpspProblem binary file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit or protobuf decode failures. *)
  val readRcpspProto : CombOptLimits.t -> string -> Schedule.rcpsp_problem

  (* `writeRcpspProto {compress} (path, prob)` atomically writes `prob` as RcpspProblem binary bytes.

     Raises: `IO.Io` on file write errors.

     Raises: `CombOptError.Error` on protobuf encode failures. *)
  val writeRcpspProto : {compress : bool} -> string * Schedule.rcpsp_problem -> unit

  (* `readCourseProto lim path` reads a plain or `.gz` CourseSchedulingModel binary file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit or protobuf decode failures. *)
  val readCourseProto : CombOptLimits.t -> string -> Schedule.course_problem

  (* `writeCourseProto {compress} (path, prob)` atomically writes `prob` as CourseSchedulingModel binary bytes.

     Raises: `IO.Io` on file write errors.

     Raises: `CombOptError.Error` on protobuf encode failures. *)
  val writeCourseProto : {compress : bool} -> string * Schedule.course_problem -> unit

  (* ---- Quadratic Assignment (QAPLIB) ---- *)

  (* `readQap lim path` reads a plain or `.gz` QAPLIB file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CombOptError.Error` on limit or codec failures. *)
  val readQap : CombOptLimits.t -> string -> Qap.problem

  (* `writeQap {compress} (path, prob)` atomically writes `prob` in QAPLIB text format.

     Raises: `IO.Io` on file write errors. *)
  val writeQap : {compress : bool} -> string * Qap.problem -> unit
end
