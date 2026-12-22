(* Resource caps and DoS guards for DOT lexing, parsing, HTML labels, and xdot.

   Implements: DOT_LIMITS *)
structure DotLimits :> DOT_LIMITS =
struct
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

  val defaultLimits : limits = {
    maxInputBytes = 16777216,
    maxNodes = 1000000,
    maxEdges = 2000000,
    maxSubgraphDepth = 128,
    maxChainLen = 4096,
    maxHtmlDepth = 64,
    maxTableCells = 50000,
    maxAttrBytes = 1048576,
    maxXdotOps = 1000000
  }

  fun validate (lim : limits) =
    if #maxInputBytes lim < 0 orelse #maxNodes lim < 0
       orelse #maxEdges lim < 0 orelse #maxSubgraphDepth lim < 0
       orelse #maxChainLen lim < 0 orelse #maxHtmlDepth lim < 0
       orelse #maxTableCells lim < 0 orelse #maxAttrBytes lim < 0
       orelse #maxXdotOps lim < 0
    then DotError.fail (DotError.InvalidArgument, "negative DOT limit")
    else ()

  fun checkCap (label, cap, n) =
    if n < 0 then
      DotError.fail (DotError.InvalidArgument, "negative " ^ label)
    else if n > cap then
      DotError.fail (DotError.LimitExceeded,
        label ^ " " ^ Int.toString n ^ " exceeds limit " ^ Int.toString cap)
    else ()

  fun checkInputBytes (lim : limits, n) = (validate lim; checkCap ("input bytes", #maxInputBytes lim, n))
  fun checkNodes (lim : limits, n) = (validate lim; checkCap ("node count", #maxNodes lim, n))
  fun checkEdges (lim : limits, n) = (validate lim; checkCap ("edge count", #maxEdges lim, n))
  fun checkSubgraphDepth (lim : limits, d) = (validate lim; checkCap ("subgraph depth", #maxSubgraphDepth lim, d))
  fun checkChainLen (lim : limits, n) = (validate lim; checkCap ("edge chain length", #maxChainLen lim, n))
  fun checkHtmlDepth (lim : limits, d) = (validate lim; checkCap ("HTML nesting depth", #maxHtmlDepth lim, d))
  fun checkTableCells (lim : limits, n) = (validate lim; checkCap ("HTML table cells", #maxTableCells lim, n))
  fun checkAttrBytes (lim : limits, n) = (validate lim; checkCap ("attribute bytes", #maxAttrBytes lim, n))
  fun checkXdotOps (lim : limits, n) = (validate lim; checkCap ("xdot op count", #maxXdotOps lim, n))
end
