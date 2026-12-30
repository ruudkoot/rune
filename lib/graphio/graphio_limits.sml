(* Shared pre-allocation resource caps and parser limits for `lib/graphio`.

   Implements: GRAPH_IO_LIMITS *)
structure GraphIoLimits :> GRAPH_IO_LIMITS =
struct
  type limits = {
    maxNodes : int,
    maxEdges : int,
    maxDepth : int,
    maxXmlBytes : int,
    maxAttrCount : int
  }

  val defaultLimits : limits = {
    maxNodes = 1000000,
    maxEdges = 10000000,
    maxDepth = 128,
    maxXmlBytes = 67108864,
    maxAttrCount = 65536
  }

  val strictLimits : limits = {
    maxNodes = 100000,
    maxEdges = 500000,
    maxDepth = 64,
    maxXmlBytes = 8388608,
    maxAttrCount = 4096
  }

  fun validate (lim : limits) =
    if #maxNodes lim < 0 orelse #maxEdges lim < 0 orelse
       #maxDepth lim < 0 orelse #maxXmlBytes lim < 0 orelse
       #maxAttrCount lim < 0 then
      GraphIoError.fail (GraphIoError.ValidationError, "limits",
        "resource limit caps must be non-negative")
    else ()

  fun checkNodes (lim : limits, n : int) =
    if #maxNodes lim < 0 then
      GraphIoError.fail (GraphIoError.ValidationError, "limits",
        "resource limit caps must be non-negative")
    else if n < 0 then
      GraphIoError.fail (GraphIoError.ValidationError, "limits",
        "negative node count " ^ Int.toString n)
    else if n > #maxNodes lim then
      GraphIoError.fail (GraphIoError.LimitExceeded, "limits",
        "node count " ^ Int.toString n ^ " exceeds maxNodes " ^ Int.toString (#maxNodes lim))
    else ()

  fun checkNodesInf (lim : limits, n : IntInf.int) =
    if #maxNodes lim < 0 then
      GraphIoError.fail (GraphIoError.ValidationError, "limits",
        "resource limit caps must be non-negative")
    else if n < IntInf.fromInt 0 then
      GraphIoError.fail (GraphIoError.ValidationError, "limits",
        "negative node count " ^ IntInf.toString n)
    else if n > IntInf.fromInt (#maxNodes lim) then
      GraphIoError.fail (GraphIoError.LimitExceeded, "limits",
        "node count " ^ IntInf.toString n ^ " exceeds maxNodes " ^ Int.toString (#maxNodes lim))
    else ()

  fun checkEdges (lim : limits, m : int) =
    if #maxEdges lim < 0 then
      GraphIoError.fail (GraphIoError.ValidationError, "limits",
        "resource limit caps must be non-negative")
    else if m < 0 then
      GraphIoError.fail (GraphIoError.ValidationError, "limits",
        "negative edge count " ^ Int.toString m)
    else if m > #maxEdges lim then
      GraphIoError.fail (GraphIoError.LimitExceeded, "limits",
        "edge count " ^ Int.toString m ^ " exceeds maxEdges " ^ Int.toString (#maxEdges lim))
    else ()

  fun checkEdgesInf (lim : limits, m : IntInf.int) =
    if #maxEdges lim < 0 then
      GraphIoError.fail (GraphIoError.ValidationError, "limits",
        "resource limit caps must be non-negative")
    else if m < IntInf.fromInt 0 then
      GraphIoError.fail (GraphIoError.ValidationError, "limits",
        "negative edge count " ^ IntInf.toString m)
    else if m > IntInf.fromInt (#maxEdges lim) then
      GraphIoError.fail (GraphIoError.LimitExceeded, "limits",
        "edge count " ^ IntInf.toString m ^ " exceeds maxEdges " ^ Int.toString (#maxEdges lim))
    else ()

  fun checkDepth (lim : limits, d : int) =
    if #maxDepth lim < 0 then
      GraphIoError.fail (GraphIoError.ValidationError, "limits",
        "resource limit caps must be non-negative")
    else if d < 0 then
      GraphIoError.fail (GraphIoError.ValidationError, "limits",
        "negative nesting depth " ^ Int.toString d)
    else if d > #maxDepth lim then
      GraphIoError.fail (GraphIoError.LimitExceeded, "limits",
        "nesting depth " ^ Int.toString d ^ " exceeds maxDepth " ^ Int.toString (#maxDepth lim))
    else ()

  fun checkBytes (lim : limits, n : int) =
    if #maxXmlBytes lim < 0 then
      GraphIoError.fail (GraphIoError.ValidationError, "limits",
        "resource limit caps must be non-negative")
    else if n < 0 then
      GraphIoError.fail (GraphIoError.ValidationError, "limits",
        "negative byte length " ^ Int.toString n)
    else if n > #maxXmlBytes lim then
      GraphIoError.fail (GraphIoError.LimitExceeded, "limits",
        "input size " ^ Int.toString n ^ " exceeds maxXmlBytes " ^ Int.toString (#maxXmlBytes lim))
    else ()

  fun checkAttrs (lim : limits, n : int) =
    if #maxAttrCount lim < 0 then
      GraphIoError.fail (GraphIoError.ValidationError, "limits",
        "resource limit caps must be non-negative")
    else if n < 0 then
      GraphIoError.fail (GraphIoError.ValidationError, "limits",
        "negative attribute count " ^ Int.toString n)
    else if n > #maxAttrCount lim then
      GraphIoError.fail (GraphIoError.LimitExceeded, "limits",
        "attribute count " ^ Int.toString n ^ " exceeds maxAttrCount " ^ Int.toString (#maxAttrCount lim))
    else ()

  fun toGraphLimits (lim : limits) : GraphLimits.limits =
    let
      val () = validate lim
      val def = GraphLimits.defaultLimits
    in
      {
        maxNodes = #maxNodes lim,
        maxEdges = #maxEdges lim,
        maxCrossings = #maxCrossings def,
        maxIsoStates = #maxIsoStates def,
        exactBudget = #exactBudget def
      }
    end

  fun toXmlConfig (lim : limits) : XmlConfig.config =
    let
      val () = validate lim
      val xmlLim : XmlConfig.limits = {
        maxInputBytes = SOME (#maxXmlBytes lim),
        maxElementDepth = SOME (#maxDepth lim),
        maxEntityDepth = SOME 8,
        maxEntityExpansions = SOME 64,
        maxExpandedBytes = SOME 65536,
        maxAttributes = SOME (#maxAttrCount lim),
        maxTokenBytes = SOME (Int.min (#maxXmlBytes lim, 4194304)),
        maxDtdStates = SOME 256
      }
    in
      XmlConfig.withResolver XmlConfig.Deny
        (XmlConfig.withLimits xmlLim XmlConfig.default)
    end

  fun toJsonConfig (lim : limits) : JsonConfig.config =
    let
      val () = validate lim
      val jLim : JsonConfig.limits = {
        maxDepth = SOME (#maxDepth lim),
        maxStringBytes = SOME (Int.min (#maxXmlBytes lim, 16777216)),
        maxNumberBytes = SOME 1024,
        maxArrayItems = SOME (Int.max (#maxNodes lim, #maxEdges lim)),
        maxObjectMembers = SOME (#maxAttrCount lim),
        maxInputBytes = SOME (#maxXmlBytes lim),
        maxPatchCopyNodes = NONE
      }
    in
      JsonConfig.withLimits jLim JsonConfig.default
    end
end
