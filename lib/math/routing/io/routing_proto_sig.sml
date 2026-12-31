(* Bounded Protobuf v3 wire encoder and decoder for `RoutingSearchParameters`
   and `IteratedLocalSearchParameters` matching OR-Tools v10.0 field numbers.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/routing/parameters.proto`,
   `enums.proto`, and `ils.proto`.

   See also: `ROUTING_SOLVER`, `ROUTING_IO`, `PROTO_WIRE` *)
signature ROUTING_PROTO =
sig
  (* `encodeSearchParameters params` encodes `params` in OR-Tools `RoutingSearchParameters` wire format.

     Raises: `RoutingError.Error` with `CodecError` or `LimitExceeded` if encoding fails or exceeds `#maxBytes (#limits params)`. *)
  val encodeSearchParameters : RoutingSolver.search_parameters -> Word8Vector.vector

  (* `decodeSearchParameters lim bytes` decodes an OR-Tools `RoutingSearchParameters` message bounded by `lim`.

     Unknown fields are skipped safely within depth and byte caps.

     Raises: `RoutingError.Error` with `CodecError` or `LimitExceeded`. *)
  val decodeSearchParameters : RoutingLimits.t -> Word8Vector.vector -> RoutingSolver.search_parameters

  (* `encodeIlsParameters ils` encodes `ils` in OR-Tools `IteratedLocalSearchParameters` wire format.

     Raises: `RoutingError.Error` with `CodecError` if wire encoding fails. *)
  val encodeIlsParameters : RoutingSolver.ils_options -> Word8Vector.vector

  (* `decodeIlsParameters lim bytes` decodes an OR-Tools `IteratedLocalSearchParameters` message bounded by `lim`.

     Raises: `RoutingError.Error` with `CodecError` or `LimitExceeded`. *)
  val decodeIlsParameters : RoutingLimits.t -> Word8Vector.vector -> RoutingSolver.ils_options
end
