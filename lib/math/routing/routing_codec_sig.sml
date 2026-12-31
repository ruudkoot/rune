(* Pure zero-I/O string parsers and formatters for standard vehicle routing
   benchmark formats and canonical route solutions.

   Supports TSPLIB (`EUC_2D`, `CEIL_2D`, `GEO`, `ATT`, `EXPLICIT`), CVRPLIB,
   Solomon VRPTW, Li-Lim PDPTW, TSPTW, PDTSP, and CARP, enforcing `RoutingLimits`
   before allocating matrices or index managers.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/routing/parsers/*` (`tsplib`,
   `cvrptw_lib`, `solomon`, `lilim`, `tsptw`, `pdtsp`, `carp`,
   `solution_serializer`).

   See also: `ROUTING_MODEL`, `ROUTING_SOLVER`, `ROUTING_LIMITS` *)
signature ROUTING_CODEC =
sig
  (* Parsed route assignment and optional reported objective from `parseSolution`. *)
  type parsed_solution = {
    routes : int list vector,       (* Per-vehicle ordered internal visit index lists. *)
    reportedCost : IntInf.int option (* Reported `Cost <n>` header value when present. *)
  }

  (* `parseTsplib lim text` parses a TSPLIB TSP instance (`EUC_2D`, `CEIL_2D`, `GEO`, `ATT`, `EXPLICIT`).

     Raises: `RoutingError.Error` with `CodecError` or `LimitExceeded`. *)
  val parseTsplib : RoutingLimits.t -> string -> RoutingModel.t

  (* `parseCvrplib lim vehiclesOpt text` parses a CVRPLIB capacitated VRP instance into a `RoutingModel.t`.

     When `vehiclesOpt` is `NONE`, extracts vehicle count from `-k<V>` in `NAME` or total demand/capacity.

     Raises: `RoutingError.Error` with `CodecError` or `LimitExceeded`. *)
  val parseCvrplib : RoutingLimits.t -> int option -> string -> RoutingModel.t

  (* `parseSolomon lim text` parses a Solomon VRPTW benchmark instance into a `RoutingModel.t`.

     Raises: `RoutingError.Error` with `CodecError` or `LimitExceeded`. *)
  val parseSolomon : RoutingLimits.t -> string -> RoutingModel.t

  (* `parseLiLim lim text` parses a Li-Lim PDPTW benchmark instance into a `RoutingModel.t`.

     Raises: `RoutingError.Error` with `CodecError` or `LimitExceeded`. *)
  val parseLiLim : RoutingLimits.t -> string -> RoutingModel.t

  (* `parseTsptw lim text` parses a TSPTW instance (explicit distance matrix or coordinates with time windows).

     Raises: `RoutingError.Error` with `CodecError` or `LimitExceeded`. *)
  val parseTsptw : RoutingLimits.t -> string -> RoutingModel.t

  (* `parsePdtsp lim text` parses a single-vehicle PDTSP pickup-and-delivery instance.

     Raises: `RoutingError.Error` with `CodecError` or `LimitExceeded`. *)
  val parsePdtsp : RoutingLimits.t -> string -> RoutingModel.t

  (* `parseCarp lim text` parses a Capacitated Arc Routing Problem (CARP) instance.

     Raises: `RoutingError.Error` with `CodecError` or `LimitExceeded`. *)
  val parseCarp : RoutingLimits.t -> string -> RoutingModel.t

  (* `formatSolution (model, sol)` formats `sol` in canonical `Route #k: ... / Cost ...` text format. *)
  val formatSolution : RoutingModel.t * RoutingSolver.solution -> string

  (* `parseSolution lim idx text` parses a canonical `Route #k: ... / Cost ...` string into visit index routes.

     Raises: `RoutingError.Error` with `CodecError`, `InvalidNode`, or `LimitExceeded`. *)
  val parseSolution : RoutingLimits.t -> RoutingIndex.t -> string -> parsed_solution
end
