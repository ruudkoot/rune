(* Logical and physical OLAP/MDX query plans, subcube batch descriptors,
   ROLAP/MOLAP/HOLAP storage routing inspection, and Pretty plan explainers.

   Implements: CUBE_PLAN *)
structure CubePlan :> CUBE_PLAN =
struct
  (* ---- Types ---- *)

  type subcube_req = {
    measureGroup : string,
    measures : string list,
    cuboidId : CubeStore.cuboid_id,
    dimFilters : (string * CubeDim.member_id list) list
  }

  datatype plan_node =
      MolapCuboidScan of {
        measureGroup : string,
        cuboidId : CubeStore.cuboid_id,
        layout : CubeStore.cuboid_layout,
        exact : bool
      }
    | RolapRelScan of {
        measureGroup : string,
        cuboidId : CubeStore.cuboid_id,
        relPlanDesc : string
      }
    | RolapSqlitePushdown of {
        measureGroup : string,
        cuboidId : CubeStore.cuboid_id,
        sqlPreview : string
      }
    | SemiAdditiveScan of {
        measure : string,
        aggKind : CubeSchema.agg_kind,
        timeDim : string,
        child : plan_node
      }
    | ParentChildRollup of {
        dimRole : string,
        hierName : string,
        child : plan_node
      }
    | WritebackOverlay of {
        scenarioName : string,
        deltaCount : int,
        child : plan_node
      }
    | SecurityFilter of {
        roleName : string,
        visualTotals : bool,
        child : plan_node
      }
    | CalcPassEval of {
        calcMembers : string list,
        scopeCount : int,
        maxSolveOrder : int,
        children : plan_node list
      }
    | AxisAssemble of {
        axisCount : int,
        nonEmptyAxes : int list,
        dialect : CubeSchema.dialect_mode,
        child : plan_node
      }
    | DrillthroughScan of {
        measureGroup : string,
        maxRows : int option,
        pushedSql : string option
      }

  type t = {
    cubeName : string,
    mode : CubeStore.storage_mode,
    root : plan_node,
    subcubes : subcube_req list,
    estimatedCost : real
  }

  (* ---- Construction & Accessors ---- *)

  fun make {
    cubeName : string,
    mode : CubeStore.storage_mode,
    root : plan_node,
    subcubes : subcube_req list,
    estimatedCost : real
  } : t = {
    cubeName = cubeName,
    mode = mode,
    root = root,
    subcubes = subcubes,
    estimatedCost = estimatedCost
  }

  fun cubeName (p : t) : string = #cubeName p
  fun storageMode (p : t) : CubeStore.storage_mode = #mode p
  fun root (p : t) : plan_node = #root p
  fun subcubeRequests (p : t) : subcube_req list = #subcubes p
  fun estimatedCost (p : t) : real = #estimatedCost p

  (* ---- Plan Tree Predicates ---- *)

  fun nodeUsesMolap (nd : plan_node) : bool =
    case nd of
      MolapCuboidScan _ => true
    | RolapRelScan _ => false
    | RolapSqlitePushdown _ => false
    | DrillthroughScan _ => false
    | SemiAdditiveScan {child, ...} => nodeUsesMolap child
    | ParentChildRollup {child, ...} => nodeUsesMolap child
    | WritebackOverlay {child, ...} => nodeUsesMolap child
    | SecurityFilter {child, ...} => nodeUsesMolap child
    | AxisAssemble {child, ...} => nodeUsesMolap child
    | CalcPassEval {children, ...} => List.exists nodeUsesMolap children

  fun nodeUsesSqlite (nd : plan_node) : bool =
    case nd of
      RolapSqlitePushdown _ => true
    | MolapCuboidScan _ => false
    | RolapRelScan _ => false
    | DrillthroughScan _ => false
    | SemiAdditiveScan {child, ...} => nodeUsesSqlite child
    | ParentChildRollup {child, ...} => nodeUsesSqlite child
    | WritebackOverlay {child, ...} => nodeUsesSqlite child
    | SecurityFilter {child, ...} => nodeUsesSqlite child
    | AxisAssemble {child, ...} => nodeUsesSqlite child
    | CalcPassEval {children, ...} => List.exists nodeUsesSqlite children

  fun usesMolapCuboid (p : t) : bool = nodeUsesMolap (#root p)
  fun usesSqlitePushdown (p : t) : bool = nodeUsesSqlite (#root p)

  (* ---- Formatting Helpers ---- *)

  fun tildeToMinus (s : string) : string =
    let
      val n = String.size s
      fun hasTilde i =
        if i >= n then false
        else if String.sub (s, i) = #"~" then true
        else hasTilde (i + 1)
    in
      if not (hasTilde 0) then s
      else String.translate (fn #"~" => "-" | c => String.str c) s
    end

  fun intToStr (n : int) : string = tildeToMinus (Int.toString n)

  fun realToStr (r : real) : string =
    if Real.isNan r then "NaN"
    else if not (Real.isFinite r) then (if Real.signBit r then "-inf" else "inf")
    else tildeToMinus (Real.fmt (StringCvt.FIX (SOME 2)) r)

  fun modeToStr (m : CubeStore.storage_mode) : string =
    case m of
      CubeStore.ModeRolap => "ROLAP"
    | CubeStore.ModeMolap => "MOLAP"
    | CubeStore.ModeHolap => "HOLAP"

  fun layoutToStr (l : CubeStore.cuboid_layout) : string =
    case l of
      CubeStore.DenseTile => "DenseTile"
    | CubeStore.SparseCsr => "SparseCsr"

  fun dialectToStr (d : CubeSchema.dialect_mode) : string =
    case d of
      CubeSchema.DialectSsas => "SSAS"
    | CubeSchema.DialectMondrian3 => "Mondrian3"

  fun aggKindToStr (k : CubeSchema.agg_kind) : string =
    case k of
      CubeSchema.AggSum => "Sum"
    | CubeSchema.AggCount => "Count"
    | CubeSchema.AggMin => "Min"
    | CubeSchema.AggMax => "Max"
    | CubeSchema.AggDistinctCount => "DistinctCount"
    | CubeSchema.AggAvg => "Avg"
    | CubeSchema.AggFirstChild => "FirstChild"
    | CubeSchema.AggLastChild => "LastChild"
    | CubeSchema.AggFirstNonEmpty => "FirstNonEmpty"
    | CubeSchema.AggLastNonEmpty => "LastNonEmpty"
    | CubeSchema.AggAvgOfChildren => "AvgOfChildren"
    | CubeSchema.AggByAccount _ => "ByAccount"

  fun safeText (s : string) : unit Pretty.doc =
    let
      val parts = String.fields (fn c => c = #"\n") s
      fun interleave [] = []
        | interleave [x] = [Pretty.text x]
        | interleave (x :: xs) = Pretty.text x :: Pretty.hardline :: interleave xs
    in
      case parts of
        [one] => Pretty.text one
      | _ => Pretty.concat (interleave parts)
    end

  fun singleLine (s : string) : string =
    String.translate (fn #"\n" => " " | #"\r" => "" | c => String.str c) s

  fun nodeDoc (header : string, children : unit Pretty.doc list) : unit Pretty.doc =
    case children of
      [] => safeText header
    | _ =>
        Pretty.concat (
          safeText header ::
          List.map (fn c => Pretty.nest 2 (Pretty.concat [Pretty.hardline, c])) children
        )

  fun planNodeToDoc (nd : plan_node) : unit Pretty.doc =
    case nd of
      MolapCuboidScan {measureGroup, cuboidId, layout, exact} =>
        nodeDoc
          ("MolapCuboidScan(mg=" ^ measureGroup
           ^ ", cuboid=" ^ CubeStore.cuboidIdToString cuboidId
           ^ ", layout=" ^ layoutToStr layout
           ^ ", exact=" ^ Bool.toString exact ^ ")",
           [])
    | RolapRelScan {measureGroup, cuboidId, relPlanDesc} =>
        let
          val hdr =
            "RolapRelScan(mg=" ^ measureGroup
            ^ ", cuboid=" ^ CubeStore.cuboidIdToString cuboidId ^ ")"
          val children =
            if relPlanDesc = "" then []
            else [safeText relPlanDesc]
        in
          nodeDoc (hdr, children)
        end
    | RolapSqlitePushdown {measureGroup, cuboidId, sqlPreview} =>
        let
          val hdr =
            "RolapSqlitePushdown(mg=" ^ measureGroup
            ^ ", cuboid=" ^ CubeStore.cuboidIdToString cuboidId
            ^ ", sql=\"" ^ singleLine sqlPreview ^ "\")"
        in
          nodeDoc (hdr, [])
        end
    | SemiAdditiveScan {measure, aggKind, timeDim, child} =>
        nodeDoc
          ("SemiAdditiveScan(measure=" ^ measure
           ^ ", agg=" ^ aggKindToStr aggKind
           ^ ", timeDim=" ^ timeDim ^ ")",
           [planNodeToDoc child])
    | ParentChildRollup {dimRole, hierName, child} =>
        nodeDoc
          ("ParentChildRollup(dim=" ^ dimRole
           ^ ", hier=" ^ hierName ^ ")",
           [planNodeToDoc child])
    | WritebackOverlay {scenarioName, deltaCount, child} =>
        nodeDoc
          ("WritebackOverlay(scenario=" ^ scenarioName
           ^ ", deltas=" ^ intToStr deltaCount ^ ")",
           [planNodeToDoc child])
    | SecurityFilter {roleName, visualTotals, child} =>
        nodeDoc
          ("SecurityFilter(role=" ^ roleName
           ^ ", visualTotals=" ^ Bool.toString visualTotals ^ ")",
           [planNodeToDoc child])
    | CalcPassEval {calcMembers, scopeCount, maxSolveOrder, children} =>
        nodeDoc
          ("CalcPassEval(calcMembers=[" ^ String.concatWith ", " calcMembers ^ "]"
           ^ ", scopes=" ^ intToStr scopeCount
           ^ ", maxSolveOrder=" ^ intToStr maxSolveOrder ^ ")",
           List.map planNodeToDoc children)
    | AxisAssemble {axisCount, nonEmptyAxes, dialect, child} =>
        nodeDoc
          ("AxisAssemble(axes=" ^ intToStr axisCount
           ^ ", nonEmpty=[" ^ String.concatWith ", " (List.map intToStr nonEmptyAxes) ^ "]"
           ^ ", dialect=" ^ dialectToStr dialect ^ ")",
           [planNodeToDoc child])
    | DrillthroughScan {measureGroup, maxRows, pushedSql} =>
        let
          val maxStr =
            case maxRows of
              NONE => "NONE"
            | SOME n => intToStr n
          val sqlPart =
            case pushedSql of
              NONE => ""
            | SOME s => ", sql=\"" ^ singleLine s ^ "\""
        in
          nodeDoc
            ("DrillthroughScan(mg=" ^ measureGroup
             ^ ", maxRows=" ^ maxStr ^ sqlPart ^ ")",
             [])
        end

  fun toDoc (p : t) : unit Pretty.doc =
    let
      val hdr =
        "CubePlan(cube=" ^ #cubeName p
        ^ ", mode=" ^ modeToStr (#mode p)
        ^ ", subcubes=" ^ intToStr (List.length (#subcubes p))
        ^ ", estCost=" ^ realToStr (#estimatedCost p) ^ ")"
    in
      nodeDoc (hdr, [planNodeToDoc (#root p)])
    end

  fun explain (p : t) : string =
    Pretty.render 100 (toDoc p)
end
