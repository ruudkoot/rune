(* Internal logical and physical query-plan AST, schema inference,
   plan/expression depth guards, and Pretty.doc explainers shared across
   `RelOptInternal`, `RelExec`, `RelPlan`, and `Rel`. *)
structure RelPlanInternal =
struct
  type backend_caps = {
    pushFilter : bool,
    pushProject : bool,
    pushJoin : bool,
    pushGroupBy : bool,
    pushGroupingSets : bool,
    pushSort : bool,
    pushLimit : bool,
    pushDistinct : bool
  }

  type exec_telemetry = {
    rowsFetched : int,
    pushedFilter : bool,
    pushedJoin : bool,
    pushedGroupBy : bool,
    pushedCols : string list,
    pushedLimit : int option,
    backendDetail : string
  }

  datatype join_kind =
      JoinInner
    | JoinLeft
    | JoinRight
    | JoinFull
    | JoinSemi
    | JoinAnti

  datatype push_op =
      PushFilter of bool RelExpr.t
    | PushProject of string list
    | PushJoin of {kind : join_kind, right : backend_source, on : (string * string) list}
    | PushGroupBy of {by : RelCol.any_col list, aggs : RelExpr.agg list}
    | PushSort of RelExpr.sort_spec list
    | PushLimit of int
    | PushDistinct

  and backend_source = BackendSource of {
    backendId : string,
    schema : (string * RelCol.col_kind) list,
    caps : backend_caps,
    tryPush : push_op -> backend_source option,
    execute : unit -> RelCol.col_data list * int * exec_telemetry,
    describe : unit -> string
  }

  type opt_config = {
    pruneProjections : bool,
    pushPredicates : bool,
    fuseFilters : bool,
    pushToBackends : bool,
    latticeRollup : bool,
    autoCyclicWcoj : bool
  }

  datatype set_op =
      SetUnion
    | SetUnionAll
    | SetIntersect
    | SetDiff

  datatype lattice_node = LatticeNode of {
    cuboidIdx : int,
    cols : RelCol.any_col list,
    activeSet : FdSet.attr_set,
    parentIdx : int option
  }

  type lattice_plan = {
    allKeyCols : RelCol.any_col list,
    nodes : lattice_node vector,
    evalOrder : int list
  }

  datatype proj_item = ProjItem of {
    outCol : RelCol.any_col,
    deps : FdSet.attr_set,
    pushable : bool,
    exprDepth : int,
    eval : (string -> RelCol.col_data) -> int -> RelCol.col_data,
    renameDeps : (string * string) list -> proj_item,
    show : string
  }

  datatype plan =
      Scan of {cols : RelCol.col_data list, fds : FdSet.t, rejectNaN : bool}
    | ExternalScan of backend_source
    | Select of bool RelExpr.t * plan
    | Project of {cols : RelCol.any_col list, dropKeys : bool, input : plan}
    | ProjectNames of {names : string list, dropKeys : bool, input : plan}
    | DropCols of {names : string list, dropKeys : bool, input : plan}
    | Rename of (string * string) list * plan
    | Extend of {item : proj_item, input : plan}
    | WithCols of {items : proj_item list, input : plan}
    | Join of {kind : join_kind, on : (string * string) list, left : plan, right : plan}
    | ThetaJoin of {pred : bool RelExpr.t, left : plan, right : plan}
    | Product of {left : plan, right : plan}
    | CrossJoinWithSuffix of {leftSuffix : string, rightSuffix : string, left : plan, right : plan}
    | Divide of {left : plan, right : plan}
    | SetOp of {setOp : set_op, left : plan, right : plan}
    | Distinct of plan
    | DistinctOn of RelCol.any_col list * plan
    | Limit of int * plan
    | Sort of RelExpr.sort_spec list * plan
    | GroupBy of {by : RelCol.any_col list, aggs : RelExpr.agg list, input : plan}
    | AggAll of {aggs : RelExpr.agg list, input : plan}
    | GroupingSets of {sets : RelCol.any_col list list,
                       aggs : RelExpr.agg list,
                       isCube : bool,
                       lattice : lattice_plan option,
                       input : plan}
    | WcojNode of {vars : string list,
                   atoms : {plan : plan, colVars : (string * string) list} list,
                   outCols : {name : string, atomIdx : int, srcCol : string} list,
                   residual : bool RelExpr.t option}

  exception PlanError of string
  exception SchemaViolation of string
  exception ExecViolation of string
  exception ColumnNotFound of string
  exception LengthMismatch of string
  exception KeyConflict of string
  exception NaNKey = OrdHash.NaNKey

  val maxPlanDepth : int = 512
  val maxExprDepth : int = 512
  val maxCubeDims : int = 12
  val maxCubeCuboids : int = 4096

  val defaultConfig : opt_config = {
    pruneProjections = true,
    pushPredicates = true,
    fuseFilters = true,
    pushToBackends = true,
    latticeRollup = true,
    autoCyclicWcoj = true
  }

  val emptyTelemetry : exec_telemetry = {
    rowsFetched = 0,
    pushedFilter = false,
    pushedJoin = false,
    pushedGroupBy = false,
    pushedCols = [],
    pushedLimit = NONE,
    backendDetail = ""
  }

  fun colAssign (c : 'a RelCol.col) (e : 'a RelExpr.t) : proj_item =
    ProjItem {
      outCol = RelCol.any c,
      deps = RelExprInternal.deps e,
      pushable = RelExprInternal.isPushable e,
      exprDepth = RelExprInternal.exprDepth e,
      eval = fn lookupCol => fn n => RelExprInternal.evalToColData c e lookupCol n,
      renameDeps = fn mapping => colAssign c (RelExprInternal.renameExpr mapping e),
      show = RelCol.name c ^ " := " ^ RelExprInternal.showExpr e
    }

  fun externalScan (src : backend_source) : plan = ExternalScan src

  (* ---- Depth Guards ---- *)

  fun aggExprDepth (a : RelExpr.agg) : int =
    case RelExprInternal.aggKind a of
      RelExprInternal.AggSumExpr e => RelExprInternal.exprDepth e
    | RelExprInternal.AggSumIntExpr e => RelExprInternal.exprDepth e
    | RelExprInternal.AggMeanExpr e => RelExprInternal.exprDepth e
    | RelExprInternal.AggFilter (p, inner) => Int.max (RelExprInternal.exprDepth p, aggExprDepth inner)
    | _ => 1

  fun checkExprDepthVal (d : int) : unit =
    if d > maxExprDepth then
      raise ExecViolation ("RelPlan: expression depth " ^ Int.toString d
                           ^ " exceeds maxExprDepth = " ^ Int.toString maxExprDepth)
    else ()

  fun checkDepths (p : plan) : unit =
    let
      fun go (depth, node) =
        if depth > maxPlanDepth then
          raise ExecViolation ("RelPlan: plan depth exceeds maxPlanDepth = "
                               ^ Int.toString maxPlanDepth)
        else
          case node of
            Scan _ => ()
          | ExternalScan _ => ()
          | Select (pred, inp) =>
              (checkExprDepthVal (RelExprInternal.exprDepth pred);
               go (depth + 1, inp))
          | Project {input, ...} => go (depth + 1, input)
          | ProjectNames {input, ...} => go (depth + 1, input)
          | DropCols {input, ...} => go (depth + 1, input)
          | Rename (_, inp) => go (depth + 1, inp)
          | Extend {item = ProjItem r, input} =>
              (checkExprDepthVal (#exprDepth r);
               go (depth + 1, input))
          | WithCols {items, input} =>
              (List.app (fn ProjItem r => checkExprDepthVal (#exprDepth r)) items;
               go (depth + 1, input))
          | Join {left, right, ...} =>
              (go (depth + 1, left); go (depth + 1, right))
          | ThetaJoin {pred, left, right} =>
              (checkExprDepthVal (RelExprInternal.exprDepth pred);
               go (depth + 1, left);
               go (depth + 1, right))
          | Product {left, right} =>
              (go (depth + 1, left); go (depth + 1, right))
          | CrossJoinWithSuffix {left, right, ...} =>
              (go (depth + 1, left); go (depth + 1, right))
          | Divide {left, right} =>
              (go (depth + 1, left); go (depth + 1, right))
          | SetOp {left, right, ...} =>
              (go (depth + 1, left); go (depth + 1, right))
          | Distinct inp => go (depth + 1, inp)
          | DistinctOn (_, inp) => go (depth + 1, inp)
          | Limit (_, inp) => go (depth + 1, inp)
          | Sort (_, inp) => go (depth + 1, inp)
          | GroupBy {aggs, input, ...} =>
              (List.app (checkExprDepthVal o aggExprDepth) aggs;
               go (depth + 1, input))
          | AggAll {aggs, input} =>
              (List.app (checkExprDepthVal o aggExprDepth) aggs;
               go (depth + 1, input))
          | GroupingSets {aggs, input, ...} =>
              (List.app (checkExprDepthVal o aggExprDepth) aggs;
               go (depth + 1, input))
          | WcojNode {atoms, residual, ...} =>
              ((case residual of
                  NONE => ()
                | SOME e => checkExprDepthVal (RelExprInternal.exprDepth e));
               List.app (fn a => go (depth + 1, #plan a)) atoms)
    in
      go (1, p)
    end

  (* ---- Schema Inference ---- *)

  fun collectUniqueGroupingCols (sets : RelCol.any_col list list) : RelCol.any_col list =
    let
      val seen = StringTable.new 16
      val acc = ref ([] : RelCol.any_col list)
      val () =
        List.app (fn s =>
          List.app (fn c =>
            let val nm = RelCol.anyName c
            in
              case StringTable.find (seen, nm) of
                NONE => (StringTable.insert (seen, nm, c); acc := c :: !acc)
              | SOME prev =>
                  if RelCol.anyPrismId prev <> RelCol.anyPrismId c then
                    raise RelCol.TypeMismatch ("GroupingSets: column '" ^ nm ^ "' type mismatch across sets")
                  else ()
            end) s) sets
    in
      List.rev (!acc)
    end

  fun inferSchema (p : plan) : (string * RelCol.col_kind option) list =
    let
      fun findCol (sch : (string * RelCol.col_kind option) list, nm : string) =
        case List.find (fn (n, _) => n = nm) sch of
          SOME entry => entry
        | NONE => raise ColumnNotFound ("Column '" ^ nm ^ "' not found in plan schema")

      fun hasName (sch : (string * RelCol.col_kind option) list, nm : string) : bool =
        List.exists (fn (n, _) => n = nm) sch

      fun infer pNode =
        case pNode of
          Scan {cols, ...} =>
            List.map (fn c => (RelCol.dataName c, SOME (RelCol.dataKind c))) cols
        | ExternalScan (BackendSource s) =>
            List.map (fn (n, k) => (n, SOME k)) (#schema s)
        | Select (_, inp) => infer inp
        | Project {cols, input, ...} =>
            let val _ = infer input
            in List.map (fn c => (RelCol.anyName c, SOME (RelCol.anyKind c))) cols end
        | ProjectNames {names, input, ...} =>
            let val sch = infer input
            in List.map (fn nm => findCol (sch, nm)) names end
        | DropCols {names, input, ...} =>
            let
              val sch = infer input
              val _ = List.app (fn nm => ignore (findCol (sch, nm))) names
            in
              List.filter (fn (n, _) => not (List.exists (fn d => d = n) names)) sch
            end
        | Rename (mapping, inp) =>
            let
              val sch = infer inp
              val tbl = StringTable.new (List.length mapping * 2 + 4)
              val () = List.app (fn (oldN, newN) => StringTable.insert (tbl, oldN, newN)) mapping
            in
              List.map (fn (n, k) =>
                case StringTable.find (tbl, n) of
                  SOME n' => (n', k)
                | NONE => (n, k)) sch
            end
        | Extend {item = ProjItem r, input} =>
            let
              val sch = infer input
              val nm = RelCol.anyName (#outCol r)
            in
              if hasName (sch, nm) then
                raise SchemaViolation ("extend: column '" ^ nm ^ "' already exists (use withCol to overwrite)")
              else
                sch @ [(nm, SOME (RelCol.anyKind (#outCol r)))]
            end
        | WithCols {items, input} =>
            let
              val sch = infer input
              val itemTbl = StringTable.new (List.length items * 2 + 4)
              val () =
                List.app (fn ProjItem r =>
                  let val nm = RelCol.anyName (#outCol r)
                  in
                    if StringTable.member (itemTbl, nm) then
                      raise SchemaViolation ("withCols: duplicate target column '" ^ nm ^ "'")
                    else
                      StringTable.insert (itemTbl, nm, SOME (RelCol.anyKind (#outCol r)))
                  end) items
              val updated =
                List.map (fn (n, k) =>
                  case StringTable.find (itemTbl, n) of
                    SOME k' => (n, k')
                  | NONE => (n, k)) sch
              val added =
                List.foldr (fn (ProjItem r, acc) =>
                  let val nm = RelCol.anyName (#outCol r)
                  in
                    if hasName (sch, nm) then acc
                    else (nm, SOME (RelCol.anyKind (#outCol r))) :: acc
                  end) [] items
            in
              updated @ added
            end
        | Join {kind, on, left, right} =>
            let
              val ls = infer left
              val rs = infer right
            in
              case kind of
                JoinSemi => ls
              | JoinAnti => ls
              | _ =>
                  let
                    val droppedRight =
                      List.foldl (fn ((lc, rc), acc) =>
                        if lc = rc then rc :: acc else acc) [] on
                    val rightKept =
                      List.filter (fn (rn, _) => not (List.exists (fn d => d = rn) droppedRight)) rs
                    val () =
                      List.app (fn (rn, _) =>
                        if hasName (ls, rn) then
                          raise SchemaViolation ("join: duplicate non-unified column '" ^ rn ^ "'")
                        else ()) rightKept
                  in
                    ls @ rightKept
                  end
            end
        | ThetaJoin {left, right, ...} =>
            let
              val ls = infer left
              val rs = infer right
              val () =
                List.app (fn (rn, _) =>
                  if hasName (ls, rn) then
                    raise SchemaViolation ("thetaJoin: duplicate column '" ^ rn ^ "'")
                  else ()) rs
            in
              ls @ rs
            end
        | Product {left, right} =>
            let
              val ls = infer left
              val rs = infer right
              val () =
                List.app (fn (rn, _) =>
                  if hasName (ls, rn) then
                    raise SchemaViolation ("product: overlapping column '" ^ rn ^ "' (use crossJoinWithSuffix)")
                  else ()) rs
            in
              ls @ rs
            end
        | CrossJoinWithSuffix {leftSuffix, rightSuffix, left, right} =>
            let
              val ls = infer left
              val rs = infer right
              val ls' =
                List.map (fn (ln, k) =>
                  if hasName (rs, ln) then (ln ^ leftSuffix, k) else (ln, k)) ls
              val rs' =
                List.map (fn (rn, k) =>
                  if hasName (ls, rn) then (rn ^ rightSuffix, k) else (rn, k)) rs
              val combined = ls' @ rs'
              val seen = StringTable.new (List.length combined * 2 + 4)
              val () =
                List.app (fn (nm, _) =>
                  if StringTable.member (seen, nm) then
                    raise SchemaViolation ("crossJoinWithSuffix: column collision '" ^ nm ^ "' after suffixing")
                  else
                    StringTable.insert (seen, nm, ())) combined
            in
              combined
            end
        | Divide {left, right} =>
            let
              val ls = infer left
              val rs = infer right
            in
              List.filter (fn (ln, _) => not (hasName (rs, ln))) ls
            end
        | SetOp {left, ...} => infer left
        | Distinct inp => infer inp
        | DistinctOn (_, inp) => infer inp
        | Limit (_, inp) => infer inp
        | Sort (_, inp) => infer inp
        | GroupBy {by, aggs, input = _} =>
            let
              val keySch = List.map (fn c => (RelCol.anyName c, SOME (RelCol.anyKind c))) by
              val aggSch = List.map (fn a =>
                let val c = RelExprInternal.Agg.outCol a
                in (RelCol.anyName c, SOME (RelCol.anyKind c)) end) aggs
            in
              keySch @ aggSch
            end
        | AggAll {aggs, input = _} =>
            List.map (fn a =>
              let val c = RelExprInternal.Agg.outCol a
              in (RelCol.anyName c, SOME (RelCol.anyKind c)) end) aggs
        | GroupingSets {sets, aggs, isCube = _, lattice, input = _} =>
            let
              val keyCols =
                case lattice of
                  SOME lp => #allKeyCols lp
                | NONE => collectUniqueGroupingCols sets
              val keySch = List.map (fn c => (RelCol.anyName c, SOME (RelCol.anyKind c))) keyCols
              val aggSch = List.map (fn a =>
                let val c = RelExprInternal.Agg.outCol a
                in (RelCol.anyName c, SOME (RelCol.anyKind c)) end) aggs
            in
              keySch @ aggSch
            end
        | WcojNode {atoms, outCols, ...} =>
            let
              val atomSchemas = Vector.fromList (List.map (infer o #plan) atoms)
            in
              List.map (fn {name, atomIdx, srcCol} =>
                let
                  val sch = Vector.sub (atomSchemas, atomIdx)
                  val (_, kOpt) = findCol (sch, srcCol)
                in
                  (name, kOpt)
                end) outCols
            end
    in
      infer p
    end

  fun usesCyclicWcoj (p : plan) : bool =
    case p of
      Scan _ => false
    | ExternalScan _ => false
    | Select (_, inp) => usesCyclicWcoj inp
    | Project {input, ...} => usesCyclicWcoj input
    | ProjectNames {input, ...} => usesCyclicWcoj input
    | DropCols {input, ...} => usesCyclicWcoj input
    | Rename (_, inp) => usesCyclicWcoj inp
    | Extend {input, ...} => usesCyclicWcoj input
    | WithCols {input, ...} => usesCyclicWcoj input
    | Join {left, right, ...} => usesCyclicWcoj left orelse usesCyclicWcoj right
    | ThetaJoin {left, right, ...} => usesCyclicWcoj left orelse usesCyclicWcoj right
    | Product {left, right} => usesCyclicWcoj left orelse usesCyclicWcoj right
    | CrossJoinWithSuffix {left, right, ...} => usesCyclicWcoj left orelse usesCyclicWcoj right
    | Divide {left, right} => usesCyclicWcoj left orelse usesCyclicWcoj right
    | SetOp {left, right, ...} => usesCyclicWcoj left orelse usesCyclicWcoj right
    | Distinct inp => usesCyclicWcoj inp
    | DistinctOn (_, inp) => usesCyclicWcoj inp
    | Limit (_, inp) => usesCyclicWcoj inp
    | Sort (_, inp) => usesCyclicWcoj inp
    | GroupBy {input, ...} => usesCyclicWcoj input
    | AggAll {input, ...} => usesCyclicWcoj input
    | GroupingSets {input, ...} => usesCyclicWcoj input
    | WcojNode _ => true

  (* ---- Plan Explainers (`toDoc` / `toString`) ---- *)

  fun joinKindStr (k : join_kind) : string =
    case k of
      JoinInner => "INNER"
    | JoinLeft => "LEFT"
    | JoinRight => "RIGHT"
    | JoinFull => "FULL"
    | JoinSemi => "SEMI"
    | JoinAnti => "ANTI"

  fun setOpStr (opS : set_op) : string =
    case opS of
      SetUnion => "Union"
    | SetUnionAll => "UnionAll"
    | SetIntersect => "Intersect"
    | SetDiff => "Difference"

  fun nodeDoc (header : string, children : unit Pretty.doc list) : unit Pretty.doc =
    case children of
      [] => Pretty.text header
    | _ =>
        Pretty.concat (
          Pretty.text header ::
          List.map (fn c => Pretty.nest 2 (Pretty.concat [Pretty.hardline, c])) children
        )

  fun toDoc (p : plan) : unit Pretty.doc =
    case p of
      Scan {cols, ...} =>
        let
          val nrows = case cols of [] => 0 | c :: _ => RelCol.dataLen c
          val cNames = String.concatWith ", " (List.map RelCol.dataName cols)
        in
          Pretty.text ("Scan(cols=[" ^ cNames ^ "], rows=" ^ Int.toString nrows ^ ")")
        end
    | ExternalScan (BackendSource s) =>
        Pretty.text ("ExternalScan(" ^ #describe s () ^ ")")
    | Select (pred, inp) =>
        nodeDoc ("Select(" ^ RelExprInternal.showExpr pred ^ ")", [toDoc inp])
    | Project {cols, dropKeys, input} =>
        let
          val tag = if dropKeys then "ProjectDroppingKeys" else "Project"
          val cs = String.concatWith ", " (List.map RelCol.anyName cols)
        in
          nodeDoc (tag ^ "([" ^ cs ^ "])", [toDoc input])
        end
    | ProjectNames {names, dropKeys, input} =>
        let
          val tag = if dropKeys then "ProjectNamesDroppingKeys" else "ProjectNames"
        in
          nodeDoc (tag ^ "([" ^ String.concatWith ", " names ^ "])", [toDoc input])
        end
    | DropCols {names, dropKeys, input} =>
        let
          val tag = if dropKeys then "DropColsDroppingKeys" else "DropCols"
        in
          nodeDoc (tag ^ "([" ^ String.concatWith ", " names ^ "])", [toDoc input])
        end
    | Rename (mapping, inp) =>
        let
          val ms = String.concatWith ", " (List.map (fn (a, b) => a ^ "->" ^ b) mapping)
        in
          nodeDoc ("Rename([" ^ ms ^ "])", [toDoc inp])
        end
    | Extend {item = ProjItem r, input} =>
        nodeDoc ("Extend(" ^ #show r ^ ")", [toDoc input])
    | WithCols {items, input} =>
        let
          val is = String.concatWith ", " (List.map (fn ProjItem r => #show r) items)
        in
          nodeDoc ("WithCols([" ^ is ^ "])", [toDoc input])
        end
    | Join {kind, on, left, right} =>
        let
          val os = String.concatWith ", " (List.map (fn (l, r) => l ^ "=" ^ r) on)
        in
          nodeDoc ("Join(" ^ joinKindStr kind ^ ", on=[" ^ os ^ "])", [toDoc left, toDoc right])
        end
    | ThetaJoin {pred, left, right} =>
        nodeDoc ("ThetaJoin(" ^ RelExprInternal.showExpr pred ^ ")", [toDoc left, toDoc right])
    | Product {left, right} =>
        nodeDoc ("Product", [toDoc left, toDoc right])
    | CrossJoinWithSuffix {leftSuffix, rightSuffix, left, right} =>
        nodeDoc ("CrossJoinWithSuffix(" ^ leftSuffix ^ ", " ^ rightSuffix ^ ")", [toDoc left, toDoc right])
    | Divide {left, right} =>
        nodeDoc ("Divide", [toDoc left, toDoc right])
    | SetOp {setOp = opS, left, right} =>
        nodeDoc (setOpStr opS, [toDoc left, toDoc right])
    | Distinct inp =>
        nodeDoc ("Distinct", [toDoc inp])
    | DistinctOn (cols, inp) =>
        nodeDoc ("DistinctOn([" ^ String.concatWith ", " (List.map RelCol.anyName cols) ^ "])", [toDoc inp])
    | Limit (n, inp) =>
        nodeDoc ("Limit(" ^ Int.toString n ^ ")", [toDoc inp])
    | Sort (specs, inp) =>
        nodeDoc ("Sort([" ^ String.concatWith ", " (List.map RelExprInternal.showSort specs) ^ "])", [toDoc inp])
    | GroupBy {by, aggs, input} =>
        let
          val bs = String.concatWith ", " (List.map RelCol.anyName by)
          val ags = String.concatWith ", " (List.map RelExprInternal.showAgg aggs)
        in
          nodeDoc ("GroupBy(by=[" ^ bs ^ "], aggs=[" ^ ags ^ "])", [toDoc input])
        end
    | AggAll {aggs, input} =>
        let
          val ags = String.concatWith ", " (List.map RelExprInternal.showAgg aggs)
        in
          nodeDoc ("AggAll([" ^ ags ^ "])", [toDoc input])
        end
    | GroupingSets {sets, aggs, isCube, lattice, input} =>
        let
          val kindTag = if isCube then "Cube" else "GroupingSets"
          val latTag =
            case lattice of
              NONE => "lattice=false"
            | SOME lp =>
                let
                  val edges =
                    Vector.foldr (fn (LatticeNode n, acc) =>
                      case #parentIdx n of
                        NONE => ("C" ^ Int.toString (#cuboidIdx n) ^ "<-base") :: acc
                      | SOME p => ("C" ^ Int.toString (#cuboidIdx n) ^ "<-C" ^ Int.toString p) :: acc)
                      [] (#nodes lp)
                in
                  "lattice=true(" ^ String.concatWith "," edges ^ ")"
                end
          val ags = String.concatWith ", " (List.map RelExprInternal.showAgg aggs)
        in
          nodeDoc (kindTag ^ "(sets=" ^ Int.toString (List.length sets) ^ ", " ^ latTag ^ ", aggs=[" ^ ags ^ "])",
                   [toDoc input])
        end
    | WcojNode {vars, atoms, outCols = _, residual} =>
        let
          val vs = String.concatWith ", " vars
          val resStr =
            case residual of
              NONE => ""
            | SOME r => ", residual=" ^ RelExprInternal.showExpr r
          val atomDocs =
            List.map (fn a =>
              let
                val cvs = String.concatWith ", " (List.map (fn (c, v) => c ^ "->" ^ v) (#colVars a))
              in
                nodeDoc ("Atom([" ^ cvs ^ "])", [toDoc (#plan a)])
              end) atoms
        in
          nodeDoc ("WcojNode(vars=[" ^ vs ^ "]" ^ resStr ^ ")", atomDocs)
        end

  fun toString (p : plan) : string =
    Pretty.render 100 (toDoc p)
end
