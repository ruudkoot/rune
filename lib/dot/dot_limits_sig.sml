(* Resource caps and DoS guards for DOT lexing, parsing, HTML labels, and xdot.

   Area: Data formats *)
signature DOT_LIMITS =
sig
  (* Resource limits enforced across `DotLex`, `DotParse`, `DotHtml`, `DotXdot`, and `lib/dot/graph`'s `DotGraph`. *)
  type limits = {
    maxInputBytes : int,
    maxNodes : int,
    maxEdges : int,
    maxSubgraphDepth : int,
    maxChainLen : int,
    maxHtmlDepth : int,
    maxTableCells : int,
    maxAttrBytes : int,
    maxXdotOps : int
  }

  (* Default caps: 16 MiB input, 1M nodes, 2M edges, depth 128 subgraphs,
     chain 4096, HTML depth 64, 50000 table cells, 1 MiB attrs, 1M xdot ops.

     Example: `#maxSubgraphDepth DotLimits.defaultLimits = 128 andalso #maxHtmlDepth DotLimits.defaultLimits = 64` *)
  val defaultLimits : limits

  (* `validate lim` checks that all fields in `lim` are non-negative.

     Raises: `DotError.DotError` with `InvalidArgument` if any limit is negative. *)
  val validate : limits -> unit

  (* `checkInputBytes (lim, n)` verifies `0 <= n <= #maxInputBytes lim`.

     Raises: `DotError.DotError` with `LimitExceeded` if `n > #maxInputBytes lim`. *)
  val checkInputBytes : limits * int -> unit

  (* `checkNodes (lim, n)` verifies `0 <= n <= #maxNodes lim`.

     Raises: `DotError.DotError` with `LimitExceeded` if `n > #maxNodes lim`. *)
  val checkNodes : limits * int -> unit

  (* `checkEdges (lim, n)` verifies `0 <= n <= #maxEdges lim`.

     Raises: `DotError.DotError` with `LimitExceeded` if `n > #maxEdges lim`. *)
  val checkEdges : limits * int -> unit

  (* `checkSubgraphDepth (lim, d)` verifies `0 <= d <= #maxSubgraphDepth lim`.

     Raises: `DotError.DotError` with `LimitExceeded` if `d > #maxSubgraphDepth lim`. *)
  val checkSubgraphDepth : limits * int -> unit

  (* `checkChainLen (lim, n)` verifies `0 <= n <= #maxChainLen lim`.

     Raises: `DotError.DotError` with `LimitExceeded` if `n > #maxChainLen lim`. *)
  val checkChainLen : limits * int -> unit

  (* `checkHtmlDepth (lim, d)` verifies `0 <= d <= #maxHtmlDepth lim`.

     Raises: `DotError.DotError` with `LimitExceeded` if `d > #maxHtmlDepth lim`. *)
  val checkHtmlDepth : limits * int -> unit

  (* `checkTableCells (lim, n)` verifies `0 <= n <= #maxTableCells lim`.

     Raises: `DotError.DotError` with `LimitExceeded` if `n > #maxTableCells lim`. *)
  val checkTableCells : limits * int -> unit

  (* `checkAttrBytes (lim, n)` verifies `0 <= n <= #maxAttrBytes lim`.

     Raises: `DotError.DotError` with `LimitExceeded` if `n > #maxAttrBytes lim`. *)
  val checkAttrBytes : limits * int -> unit

  (* `checkXdotOps (lim, n)` verifies `0 <= n <= #maxXdotOps lim`.

     Raises: `DotError.DotError` with `LimitExceeded` if `n > #maxXdotOps lim`. *)
  val checkXdotOps : limits * int -> unit
end
