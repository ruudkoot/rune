(* Pure string benchmark parsers and formatters for combinatorial OR formats.

   Zero file I/O: parses and formats Beasley OR-Library and Italian Railway
   Set Cover, Vector Bin Packing (VBP), 2D Bin Packing (2D-BP), Taillard and
   OR-Library JSSP, Brandimarte FJSSP, PSPLIB, Patterson, ProGenMax RCPSP,
   and QAPLIB text directly from SML `string` values while enforcing
   `CombOptLimits.t` pre-allocation caps.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/set_cover/set_cover_reader`,
   `ortools/packing/vector_bin_packing_parser`, `binpacking_2d_parser`,
   `ortools/scheduling/jobshop_scheduling_parser`, `rcpsp_parser`, and
   `ortools/util/qap_reader`.

   See also: `SET_COVER`, `BIN_PACK`, `SCHEDULE`, `QAP`, `COMBOPT_LIMITS` *)
signature COMBOPT_CODEC =
sig
  (* ---- Set Cover (Beasley OR-Library & Rail) ---- *)

  (* `parseSetCoverOrlib lim text` parses a Beasley OR-Library row-based set cover string bounded by `lim`.

     Raises: `CombOptError.Error` (`CodecError`, `InvalidModel`, or `LimitExceeded`). *)
  val parseSetCoverOrlib : CombOptLimits.t -> string -> SetCover.model

  (* `formatSetCoverOrlib m` formats set cover model `m` in Beasley OR-Library text format. *)
  val formatSetCoverOrlib : SetCover.model -> string

  (* `parseSetCoverRail lim text` parses an Italian Railway column-based set cover string bounded by `lim`.

     Raises: `CombOptError.Error` (`CodecError`, `InvalidModel`, or `LimitExceeded`). *)
  val parseSetCoverRail : CombOptLimits.t -> string -> SetCover.model

  (* `formatSetCoverRail m` formats set cover model `m` in Italian Railway (Rail) text format. *)
  val formatSetCoverRail : SetCover.model -> string

  (* ---- Bin Packing (VBP & 2D-BP) ---- *)

  (* `parseVbp lim text` parses a Vector Bin Packing (VBP) benchmark string bounded by `lim`.

     Raises: `CombOptError.Error` (`CodecError`, `InvalidModel`, or `LimitExceeded`). *)
  val parseVbp : CombOptLimits.t -> string -> BinPack.vbp_problem

  (* `formatVbp prob` formats vector bin packing problem `prob` in canonical VBP text format. *)
  val formatVbp : BinPack.vbp_problem -> string

  (* `parsePack2d lim instance text` parses 1-based instance `instance` from UNIBO 2D-BP text bounded by `lim`.

     Raises: `CombOptError.Error` (`CodecError`, `InvalidModel`, or `LimitExceeded`). *)
  val parsePack2d : CombOptLimits.t -> int -> string -> BinPack.pack2d_problem

  (* `formatPack2d prob` formats 2D bin packing problem `prob` as a single UNIBO 2D-BP instance. *)
  val formatPack2d : BinPack.pack2d_problem -> string

  (* ---- Scheduling (JSSP, FJSSP, PSPLIB, Patterson, ProGenMax) ---- *)

  (* `parseJssp lim text` parses an OR-Library, Taillard, SDST, or JET JSSP string bounded by `lim`.

     Raises: `CombOptError.Error` (`CodecError`, `InvalidModel`, or `LimitExceeded`). *)
  val parseJssp : CombOptLimits.t -> string -> Schedule.jssp_problem

  (* `formatJssp prob` formats standard single-mode JSSP `prob` in OR-Library text format. *)
  val formatJssp : Schedule.jssp_problem -> string

  (* `parseFjssp lim text` parses a Brandimarte Flexible Job-Shop (`.fjs`) string bounded by `lim`.

     Raises: `CombOptError.Error` (`CodecError`, `InvalidModel`, or `LimitExceeded`). *)
  val parseFjssp : CombOptLimits.t -> string -> Schedule.jssp_problem

  (* `formatFjssp prob` formats flexible job-shop `prob` in Brandimarte `.fjs` text format. *)
  val formatFjssp : Schedule.jssp_problem -> string

  (* `parseRcpspPsplib lim text` parses a single- or multi-mode PSPLIB (`.sm`/`.mm`) string bounded by `lim`.

     Raises: `CombOptError.Error` (`CodecError`, `InvalidModel`, `CyclicGraph`, or `LimitExceeded`). *)
  val parseRcpspPsplib : CombOptLimits.t -> string -> Schedule.rcpsp_problem

  (* `formatRcpspPsplib prob` formats RCPSP problem `prob` in PSPLIB text format. *)
  val formatRcpspPsplib : Schedule.rcpsp_problem -> string

  (* `parseRcpspPatterson lim text` parses a Patterson (`.rcp`) RCPSP string bounded by `lim`.

     Raises: `CombOptError.Error` (`CodecError`, `InvalidModel`, `CyclicGraph`, or `LimitExceeded`). *)
  val parseRcpspPatterson : CombOptLimits.t -> string -> Schedule.rcpsp_problem

  (* `formatRcpspPatterson prob` formats single-mode renewable RCPSP `prob` in Patterson text format. *)
  val formatRcpspPatterson : Schedule.rcpsp_problem -> string

  (* `parseRcpspProgenMax lim text` parses a ProGen/max (`.sch`) RCPSP/max, RIP/max, or CP string bounded by `lim`.

     Raises: `CombOptError.Error` (`CodecError`, `InvalidModel`, `CyclicGraph`, or `LimitExceeded`). *)
  val parseRcpspProgenMax : CombOptLimits.t -> string -> Schedule.rcpsp_problem

  (* ---- Quadratic Assignment (QAPLIB) ---- *)

  (* `parseQap lim text` parses a QAPLIB (`.dat`) instance string bounded by `lim`.

     Raises: `CombOptError.Error` (`CodecError`, `InvalidModel`, or `LimitExceeded`). *)
  val parseQap : CombOptLimits.t -> string -> Qap.problem

  (* `formatQap prob` formats QAP problem `prob` in canonical QAPLIB text format. *)
  val formatQap : Qap.problem -> string
end
