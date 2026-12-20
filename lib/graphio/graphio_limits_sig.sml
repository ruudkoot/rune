(* Shared pre-allocation resource caps and parser limits for `lib/graphio`.

   Area: Data formats *)
signature GRAPH_IO_LIMITS =
sig
  (* Shared pre-allocation and nesting caps enforced by all graph format decoders. *)
  type limits = {
    maxNodes : int,
    maxEdges : int,
    maxDepth : int,
    maxXmlBytes : int,
    maxAttrCount : int
  }

  (* Default resource caps allowing large graphs while blocking resource bombs.

     Example: `#maxNodes defaultLimits > 0 andalso #maxDepth defaultLimits > 0` *)
  val defaultLimits : limits

  (* Strict resource caps suitable for untrusted network or user inputs.

     Example: `#maxNodes strictLimits <= #maxNodes defaultLimits` *)
  val strictLimits : limits

  (* `validate lim` verifies that every cap in `lim` is non-negative.

     Raises: `GraphIoError.GraphIoError` with `ValidationError` if any field is negative. *)
  val validate : limits -> unit

  (* `checkNodes (lim, n)` verifies `0 <= n <= #maxNodes lim`.

     Raises: `GraphIoError.GraphIoError` on negative or overflowing node counts. *)
  val checkNodes : limits * int -> unit

  (* `checkNodesInf (lim, n)` verifies `0 <= n <= #maxNodes lim` using arbitrary-precision integers.

     Raises: `GraphIoError.GraphIoError` on negative or overflowing node counts. *)
  val checkNodesInf : limits * IntInf.int -> unit

  (* `checkEdges (lim, m)` verifies `0 <= m <= #maxEdges lim`.

     Raises: `GraphIoError.GraphIoError` on negative or overflowing edge counts. *)
  val checkEdges : limits * int -> unit

  (* `checkEdgesInf (lim, m)` verifies `0 <= m <= #maxEdges lim` using arbitrary-precision integers.

     Raises: `GraphIoError.GraphIoError` on negative or overflowing edge counts. *)
  val checkEdgesInf : limits * IntInf.int -> unit

  (* `checkDepth (lim, d)` verifies `0 <= d <= #maxDepth lim`.

     Raises: `GraphIoError.GraphIoError` on negative or excessive nesting depth. *)
  val checkDepth : limits * int -> unit

  (* `checkBytes (lim, n)` verifies `0 <= n <= #maxXmlBytes lim`.

     Raises: `GraphIoError.GraphIoError` on negative or excessive byte counts. *)
  val checkBytes : limits * int -> unit

  (* `checkAttrs (lim, n)` verifies `0 <= n <= #maxAttrCount lim`.

     Raises: `GraphIoError.GraphIoError` on negative or excessive attribute counts. *)
  val checkAttrs : limits * int -> unit

  (* `toGraphLimits lim` translates `lim` into a `GraphLimits.limits` record. *)
  val toGraphLimits : limits -> GraphLimits.limits

  (* `toXmlConfig lim` builds a strict XXE-safe `XmlConfig.config` bounded by `lim`. *)
  val toXmlConfig : limits -> XmlConfig.config

  (* `toJsonConfig lim` builds a strict `JsonConfig.config` bounded by `lim`. *)
  val toJsonConfig : limits -> JsonConfig.config
end
