(* Bounded plain and Gzip-compressed file readers and atomic writers for
   routing benchmarks, canonical solutions, and Protobuf search parameters.

   Delegates all benchmark parsing to `RoutingCodec` and wire encoding/decoding
   to `RoutingProto`, strictly enforcing `#maxBytes` on both compressed and
   decompressed streams.

   Area: Numerical computing and statistics

   Equivalents: `OptIo`; Google OR-Tools `ortools/routing/parsers/*` file loaders.

   See also: `ROUTING_CODEC`, `ROUTING_PROTO`, `ROUTING_LIMITS`, `ROUTING_ERROR` *)
signature ROUTING_IO =
sig
  (* `readTsplib lim path` reads a plain or `.gz`-compressed TSPLIB file capped by `#maxBytes lim`.

     Raises: `IO.Io` on file read errors (also raises RoutingError.Error on limit or codec failures). *)
  val readTsplib : RoutingLimits.t -> string -> RoutingModel.t

  (* `readCvrplib lim vehiclesOpt path` reads a plain or `.gz`-compressed CVRPLIB file capped by `lim`.

     Raises: `IO.Io` on file read errors (also raises RoutingError.Error on limit or codec failures). *)
  val readCvrplib : RoutingLimits.t -> int option -> string -> RoutingModel.t

  (* `readSolomon lim path` reads a plain or `.gz`-compressed Solomon VRPTW file capped by `lim`.

     Raises: `IO.Io` on file read errors (also raises RoutingError.Error on limit or codec failures). *)
  val readSolomon : RoutingLimits.t -> string -> RoutingModel.t

  (* `readLiLim lim path` reads a plain or `.gz`-compressed Li-Lim PDPTW file capped by `lim`.

     Raises: `IO.Io` on file read errors (also raises RoutingError.Error on limit or codec failures). *)
  val readLiLim : RoutingLimits.t -> string -> RoutingModel.t

  (* `readTsptw lim path` reads a plain or `.gz`-compressed TSPTW file capped by `lim`.

     Raises: `IO.Io` on file read errors (also raises RoutingError.Error on limit or codec failures). *)
  val readTsptw : RoutingLimits.t -> string -> RoutingModel.t

  (* `readPdtsp lim path` reads a plain or `.gz`-compressed PDTSP file capped by `lim`.

     Raises: `IO.Io` on file read errors (also raises RoutingError.Error on limit or codec failures). *)
  val readPdtsp : RoutingLimits.t -> string -> RoutingModel.t

  (* `readCarp lim path` reads a plain or `.gz`-compressed CARP file capped by `lim`.

     Raises: `IO.Io` on file read errors (also raises RoutingError.Error on limit or codec failures). *)
  val readCarp : RoutingLimits.t -> string -> RoutingModel.t

  (* `readSolution lim idx path` reads a plain or `.gz` canonical route solution file capped by `lim`.

     Raises: `IO.Io` on file read errors (also raises RoutingError.Error on limit or codec failures). *)
  val readSolution : RoutingLimits.t -> RoutingIndex.t -> string -> RoutingCodec.parsed_solution

  (* `writeSolution {compress} (path, model, sol)` atomically writes a plain or `.gz` canonical solution.

     Raises: `IO.Io` on file write errors. *)
  val writeSolution : {compress : bool} -> string * RoutingModel.t * RoutingSolver.solution -> unit

  (* `readSearchParameters lim path` reads a plain or `.gz` Protobuf `RoutingSearchParameters` file.

     Raises: `IO.Io` on file read errors (also raises RoutingError.Error on limit or codec failures). *)
  val readSearchParameters : RoutingLimits.t -> string -> RoutingSolver.search_parameters

  (* `writeSearchParameters {compress} (path, params)` atomically writes Protobuf `RoutingSearchParameters`.

     Raises: `IO.Io` on file write errors (also raises RoutingError.Error on limit or codec failures). *)
  val writeSearchParameters : {compress : bool} -> string * RoutingSolver.search_parameters -> unit
end
