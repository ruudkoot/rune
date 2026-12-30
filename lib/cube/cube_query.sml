(* Idiomatic pure-SML typed OLAP/MDX query builder DSL compiling directly to
   `MdxAst.select_query` without string interpolation.

   Implements: CUBE_QUERY *)
structure CubeQuery :> CUBE_QUERY =
struct
  (* ---- Core Types ---- *)

  type set_expr = MdxAst.expr
  type member_expr = MdxAst.expr
  type val_expr = MdxAst.expr
  type bool_expr = MdxAst.expr
  type query = MdxAst.select_query

  datatype sort_dir =
      Asc
    | Desc
    | BAsc
    | BDesc

  datatype desc_flag =
      Self
    | After
    | Before
    | BeforeAndAfter
    | SelfAndAfter
    | SelfAndBefore
    | SelfBeforeAfter
    | Leaves

  (* ---- Internal Helpers ---- *)

  fun mkMun (segs : string list) : MdxAst.expr =
    MdxAst.MunRef (List.map MdxAst.SegName segs)

  fun flagExpr (name : string) : MdxAst.expr =
    MdxAst.MunRef [MdxAst.SegName name]

  fun sortDirStr (d : sort_dir) : string =
    case d of
      Asc => "ASC"
    | Desc => "DESC"
    | BAsc => "BASC"
    | BDesc => "BDESC"

  fun descFlagStr (f : desc_flag) : string =
    case f of
      Self => "SELF"
    | After => "AFTER"
    | Before => "BEFORE"
    | BeforeAndAfter => "BEFORE_AND_AFTER"
    | SelfAndAfter => "SELF_AND_AFTER"
    | SelfAndBefore => "SELF_AND_BEFORE"
    | SelfBeforeAfter => "SELF_BEFORE_AFTER"
    | Leaves => "LEAVES"

  (* ---- References & Literals ---- *)

  fun member (path : string list) : member_expr = mkMun path

  fun memberKey (prefix : string list, key : string) : member_expr =
    MdxAst.MunRef (List.map MdxAst.SegName prefix @ [MdxAst.SegKey [key]])

  fun measure (name : string) : member_expr =
    mkMun ["Measures", name]

  fun currentMember (hierPath : string list) : member_expr =
    MdxAst.DotProp (mkMun hierPath, "CurrentMember")

  fun tuple (ms : member_expr list) : member_expr =
    case ms of
      [m] => m
    | _ => MdxAst.TupleExpr ms

  fun litReal (r : real) : val_expr =
    if not (Real.isFinite r) then MdxAst.LitVal (CubeVal.VReal r)
    else if Real.== (r, 0.0) then MdxAst.LitVal (CubeVal.VReal 0.0)
    else if Real.signBit r then MdxAst.UnOp (MdxAst.UnNeg, MdxAst.LitVal (CubeVal.VReal (Real.~ r)))
    else MdxAst.LitVal (CubeVal.VReal r)

  fun litRational (q : Rational.t) : val_expr =
    MdxAst.LitVal (CubeVal.VRational q)

  fun litInt (n : int) : val_expr =
    let val ii = Int.toLarge n
    in
      if IntInf.< (ii, IntInf.fromInt 0) then
        (MdxAst.UnOp (MdxAst.UnNeg, MdxAst.LitVal (CubeVal.VInt64 (Int64.fromLarge (IntInf.~ ii))))
         handle General.Overflow => MdxAst.LitVal (CubeVal.VInt64 (Int64.fromLarge ii)))
      else
        MdxAst.LitVal (CubeVal.VInt64 (Int64.fromLarge ii))
    end

  fun litString (s : string) : val_expr =
    MdxAst.LitVal (CubeVal.VString s)

  fun cellOf (m : member_expr) : val_expr = m

  (* ---- Hierarchy Navigation & Time Intelligence ---- *)

  fun members (path : string list) : set_expr =
    MdxAst.DotProp (mkMun path, "Members")

  fun allMembers (path : string list) : set_expr =
    MdxAst.DotProp (mkMun path, "AllMembers")

  fun children (m : member_expr) : set_expr =
    MdxAst.DotProp (m, "Children")

  fun parent (m : member_expr) : member_expr =
    MdxAst.DotProp (m, "Parent")

  fun siblings (m : member_expr) : set_expr =
    MdxAst.DotProp (m, "Siblings")

  fun lag (m : member_expr, n : int) : member_expr =
    MdxAst.MethodCall (m, "Lag", [litInt n])

  fun lead (m : member_expr, n : int) : member_expr =
    MdxAst.MethodCall (m, "Lead", [litInt n])

  fun descendants (m : member_expr, levelOpt : string list option, flag : desc_flag) : set_expr =
    let
      val lvlExpr =
        case levelOpt of
          SOME lvl => mkMun lvl
        | NONE => MdxAst.LitVal CubeVal.Empty
    in
      MdxAst.FuncCall ("Descendants", [m, lvlExpr, flagExpr (descFlagStr flag)])
    end

  fun ytd (mOpt : member_expr option) : set_expr =
    MdxAst.FuncCall ("YTD", case mOpt of SOME m => [m] | NONE => [])

  fun qtd (mOpt : member_expr option) : set_expr =
    MdxAst.FuncCall ("QTD", case mOpt of SOME m => [m] | NONE => [])

  fun mtd (mOpt : member_expr option) : set_expr =
    MdxAst.FuncCall ("MTD", case mOpt of SOME m => [m] | NONE => [])

  fun wtd (mOpt : member_expr option) : set_expr =
    MdxAst.FuncCall ("WTD", case mOpt of SOME m => [m] | NONE => [])

  fun periodsToDate (levelPath : string list, mOpt : member_expr option) : set_expr =
    MdxAst.FuncCall ("PeriodsToDate",
      mkMun levelPath :: (case mOpt of SOME m => [m] | NONE => []))

  fun parallelPeriod (levelPath : string list, n : int, mOpt : member_expr option) : member_expr =
    MdxAst.FuncCall ("ParallelPeriod",
      mkMun levelPath :: litInt n :: (case mOpt of SOME m => [m] | NONE => []))

  fun lastPeriods (n : int, mOpt : member_expr option) : set_expr =
    MdxAst.FuncCall ("LastPeriods",
      litInt n :: (case mOpt of SOME m => [m] | NONE => []))

  (* ---- Set Combinators ---- *)

  fun setOf (ms : member_expr list) : set_expr = MdxAst.SetExpr ms

  fun range (m1 : member_expr, m2 : member_expr) : set_expr =
    MdxAst.BinOp (MdxAst.BinRange, m1, m2)

  fun crossJoin (s1 : set_expr, s2 : set_expr) : set_expr =
    MdxAst.BinOp (MdxAst.BinCrossJoin, s1, s2)

  fun nonEmpty (s : set_expr, measureSetOpt : set_expr option) : set_expr =
    MdxAst.FuncCall ("NonEmpty",
      s :: (case measureSetOpt of SOME ms => [ms] | NONE => []))

  fun filter (s : set_expr, pred : bool_expr) : set_expr =
    MdxAst.FuncCall ("Filter", [s, pred])

  fun order (s : set_expr, byExpr : val_expr, dir : sort_dir) : set_expr =
    MdxAst.FuncCall ("Order", [s, byExpr, flagExpr (sortDirStr dir)])

  fun hierarchize (s : set_expr) : set_expr =
    MdxAst.FuncCall ("Hierarchize", [s])

  fun union (s1 : set_expr, s2 : set_expr) : set_expr =
    MdxAst.FuncCall ("Union", [s1, s2])

  fun intersect (s1 : set_expr, s2 : set_expr) : set_expr =
    MdxAst.FuncCall ("Intersect", [s1, s2])

  fun except (s1 : set_expr, s2 : set_expr) : set_expr =
    MdxAst.FuncCall ("Except", [s1, s2])

  fun topCount (s : set_expr, n : int, byExpr : val_expr) : set_expr =
    MdxAst.FuncCall ("TopCount", [s, litInt n, byExpr])

  fun bottomCount (s : set_expr, n : int, byExpr : val_expr) : set_expr =
    MdxAst.FuncCall ("BottomCount", [s, litInt n, byExpr])

  fun topPercent (s : set_expr, pct : real, byExpr : val_expr) : set_expr =
    MdxAst.FuncCall ("TopPercent", [s, litReal pct, byExpr])

  fun head (s : set_expr, n : int) : set_expr =
    MdxAst.FuncCall ("Head", [s, litInt n])

  fun tail (s : set_expr, n : int) : set_expr =
    MdxAst.FuncCall ("Tail", [s, litInt n])

  fun visualTotals (s : set_expr) : set_expr =
    MdxAst.FuncCall ("VisualTotals", [s])

  (* ---- Numeric, Aggregate & Logical Expressions ---- *)

  fun add (a : val_expr, b : val_expr) : val_expr = MdxAst.BinOp (MdxAst.BinAdd, a, b)
  fun sub (a : val_expr, b : val_expr) : val_expr = MdxAst.BinOp (MdxAst.BinSub, a, b)
  fun mul (a : val_expr, b : val_expr) : val_expr = MdxAst.BinOp (MdxAst.BinMul, a, b)
  fun divide (a : val_expr, b : val_expr) : val_expr = MdxAst.BinOp (MdxAst.BinDiv, a, b)

  fun sum (s : set_expr, vOpt : val_expr option) : val_expr =
    MdxAst.FuncCall ("Sum", s :: (case vOpt of SOME v => [v] | NONE => []))

  fun avg (s : set_expr, vOpt : val_expr option) : val_expr =
    MdxAst.FuncCall ("Avg", s :: (case vOpt of SOME v => [v] | NONE => []))

  fun min (s : set_expr, vOpt : val_expr option) : val_expr =
    MdxAst.FuncCall ("Min", s :: (case vOpt of SOME v => [v] | NONE => []))

  fun max (s : set_expr, vOpt : val_expr option) : val_expr =
    MdxAst.FuncCall ("Max", s :: (case vOpt of SOME v => [v] | NONE => []))

  fun count (s : set_expr, excludeEmpty : bool) : val_expr =
    MdxAst.FuncCall ("Count",
      [s, flagExpr (if excludeEmpty then "EXCLUDEEMPTY" else "INCLUDEEMPTY")])

  fun median (s : set_expr, vOpt : val_expr option) : val_expr =
    MdxAst.FuncCall ("Median", s :: (case vOpt of SOME v => [v] | NONE => []))

  fun stddev (s : set_expr, vOpt : val_expr option) : val_expr =
    MdxAst.FuncCall ("Stddev", s :: (case vOpt of SOME v => [v] | NONE => []))

  fun percentile (s : set_expr, v : val_expr, pct : real) : val_expr =
    MdxAst.FuncCall ("Percentile", [s, v, litReal pct])

  fun rank (m : member_expr, s : set_expr, byOpt : val_expr option) : val_expr =
    MdxAst.FuncCall ("Rank", [m, s] @ (case byOpt of SOME b => [b] | NONE => []))

  fun iif (cond : bool_expr, tExpr : val_expr, fExpr : val_expr) : val_expr =
    MdxAst.IIfExpr (cond, tExpr, fExpr)

  fun isEmpty (v : val_expr) : bool_expr =
    MdxAst.FuncCall ("IsEmpty", [v])

  fun eq (a : val_expr, b : val_expr) : bool_expr = MdxAst.BinOp (MdxAst.BinEq, a, b)
  fun gt (a : val_expr, b : val_expr) : bool_expr = MdxAst.BinOp (MdxAst.BinGt, a, b)
  fun ge (a : val_expr, b : val_expr) : bool_expr = MdxAst.BinOp (MdxAst.BinGe, a, b)
  fun lt (a : val_expr, b : val_expr) : bool_expr = MdxAst.BinOp (MdxAst.BinLt, a, b)
  fun le (a : val_expr, b : val_expr) : bool_expr = MdxAst.BinOp (MdxAst.BinLe, a, b)
  fun andb (a : bool_expr, b : bool_expr) : bool_expr = MdxAst.BinOp (MdxAst.BinAnd, a, b)
  fun orb (a : bool_expr, b : bool_expr) : bool_expr = MdxAst.BinOp (MdxAst.BinOr, a, b)
  fun notb (a : bool_expr) : bool_expr = MdxAst.UnOp (MdxAst.UnNot, a)

  (* ---- Query Assembly & Lowering to `MdxAst` ---- *)

  fun fromCube (name : string) : query =
    MdxAst.SelectQuery {
      withItems = [],
      axes = [],
      from = MdxAst.FromCube name,
      whereSlicer = NONE,
      cellProps = []
    }

  fun fromSubselect (sub : query) : query =
    MdxAst.SelectQuery {
      withItems = [],
      axes = [],
      from = MdxAst.FromSubselect sub,
      whereSlicer = NONE,
      cellProps = []
    }

  fun withMember {mun, expr, solveOrder, formatString} (MdxAst.SelectQuery q) : query =
    let
      val item = MdxAst.WithMember {
        mun = List.map MdxAst.SegName mun,
        expr = expr,
        solveOrder = solveOrder,
        formatString = formatString,
        nonEmptyBehavior = [],
        props = []
      }
    in
      MdxAst.SelectQuery {
        withItems = #withItems q @ [item],
        axes = #axes q,
        from = #from q,
        whereSlicer = #whereSlicer q,
        cellProps = #cellProps q
      }
    end

  fun withSet {name, expr} (MdxAst.SelectQuery q) : query =
    let
      val item = MdxAst.WithSet {
        name = [MdxAst.SegName name],
        expr = expr
      }
    in
      MdxAst.SelectQuery {
        withItems = #withItems q @ [item],
        axes = #axes q,
        from = #from q,
        whereSlicer = #whereSlicer q,
        cellProps = #cellProps q
      }
    end

  fun onAxis {axis, nonEmpty, expr, having} (MdxAst.SelectQuery q) : query =
    let
      val ord = MdxAst.axisOrdinal axis
      val spec : MdxAst.axis_spec = {
        axis = axis,
        nonEmpty = nonEmpty,
        expr = expr,
        having = having,
        dimProps = []
      }
      fun upsert [] = [spec]
        | upsert (a :: rest) =
            if MdxAst.axisOrdinal (#axis a) = ord then spec :: rest
            else a :: upsert rest
    in
      MdxAst.SelectQuery {
        withItems = #withItems q,
        axes = upsert (#axes q),
        from = #from q,
        whereSlicer = #whereSlicer q,
        cellProps = #cellProps q
      }
    end

  fun onColumns (nonEmpty, s) q =
    onAxis {axis = MdxAst.AxisColumns, nonEmpty = nonEmpty, expr = s, having = NONE} q

  fun onRows (nonEmpty, s) q =
    onAxis {axis = MdxAst.AxisRows, nonEmpty = nonEmpty, expr = s, having = NONE} q

  fun onPages (nonEmpty, s) q =
    onAxis {axis = MdxAst.AxisPages, nonEmpty = nonEmpty, expr = s, having = NONE} q

  fun whereSlicer (m : member_expr) (MdxAst.SelectQuery q) : query =
    MdxAst.SelectQuery {
      withItems = #withItems q,
      axes = #axes q,
      from = #from q,
      whereSlicer = SOME m,
      cellProps = #cellProps q
    }

  fun toSelectQuery (q : query) : MdxAst.select_query = q

  fun toMdxString (q : query) : string = MdxAst.queryToString q
end
