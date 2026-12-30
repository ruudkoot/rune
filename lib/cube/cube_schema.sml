(* Declarative multidimensional catalog, cube, virtual multi-cube, measure
   group, additive/non-additive/semi-additive measure, snowflake dimension
   usage, perspective, and dialect schema builders and validators.

   Implements: CUBE_SCHEMA *)
structure CubeSchema :> CUBE_SCHEMA =
struct
  (* ---- Types & Exceptions ---- *)

  datatype account_type =
      AcctAsset
    | AcctLiability
    | AcctEquity
    | AcctIncome
    | AcctExpense
    | AcctFlow
    | AcctBalance
    | AcctStatistical

  datatype agg_kind =
      AggSum
    | AggCount
    | AggMin
    | AggMax
    | AggDistinctCount
    | AggAvg
    | AggFirstChild
    | AggLastChild
    | AggFirstNonEmpty
    | AggLastNonEmpty
    | AggAvgOfChildren
    | AggByAccount of account_type -> agg_kind

  datatype precision_mode =
      PrecReal
    | PrecRational
    | PrecInt64

  datatype dialect_mode =
      DialectSsas
    | DialectMondrian3

  type measure_def = {
    name : string,
    sourceCol : string,
    aggKind : agg_kind,
    precision : precision_mode,
    formatString : string option,
    visible : bool,
    timeDim : string option,
    accountDim : string option,
    nonEmptyBehavior : string list,
    description : string
  }

  type snowflake_join = {
    tableName : string,
    leftKey : string,
    rightKey : string
  }

  type dim_usage = {
    roleName : string,
    dimName : string,
    factKeyCol : string,
    dimKeyCol : string,
    snowflake : snowflake_join list,
    degenerate : bool
  }

  type measure_group = {
    name : string,
    factTable : string,
    dimUsages : dim_usage list,
    measures : measure_def list,
    ignoreUnrelatedDims : bool
  }

  type calc_member_def = {
    uniqueName : string,
    formulaMdx : string,
    solveOrder : int,
    formatString : string option,
    visible : bool
  }

  type named_set_def = {
    name : string,
    formulaMdx : string
  }

  type perspective_def = {
    name : string,
    measures : string list,
    dimensions : string list,
    namedSets : string list
  }

  type cube_def = {
    name : string,
    description : string,
    measureGroups : measure_group list,
    calcMembers : calc_member_def list,
    namedSets : named_set_def list,
    mdxScript : string option,
    perspectives : perspective_def list,
    defaultMeasure : string option,
    defaultDialect : dialect_mode
  }

  type catalog_def = {
    name : string,
    cubes : cube_def list
  }

  exception SchemaError of string

  (* ---- Builders ---- *)

  fun measure {name : string, sourceCol : string, aggKind : agg_kind} : measure_def = {
    name = name,
    sourceCol = sourceCol,
    aggKind = aggKind,
    precision = PrecReal,
    formatString = NONE,
    visible = true,
    timeDim = NONE,
    accountDim = NONE,
    nonEmptyBehavior = [],
    description = ""
  }

  fun rationalMeasure {name : string, sourceCol : string, aggKind : agg_kind} : measure_def = {
    name = name,
    sourceCol = sourceCol,
    aggKind = aggKind,
    precision = PrecRational,
    formatString = NONE,
    visible = true,
    timeDim = NONE,
    accountDim = NONE,
    nonEmptyBehavior = [],
    description = ""
  }

  fun withFormat (fmt : string, m : measure_def) : measure_def = {
    name = #name m,
    sourceCol = #sourceCol m,
    aggKind = #aggKind m,
    precision = #precision m,
    formatString = SOME fmt,
    visible = #visible m,
    timeDim = #timeDim m,
    accountDim = #accountDim m,
    nonEmptyBehavior = #nonEmptyBehavior m,
    description = #description m
  }

  fun withTimeDim (dimRole : string, m : measure_def) : measure_def = {
    name = #name m,
    sourceCol = #sourceCol m,
    aggKind = #aggKind m,
    precision = #precision m,
    formatString = #formatString m,
    visible = #visible m,
    timeDim = SOME dimRole,
    accountDim = #accountDim m,
    nonEmptyBehavior = #nonEmptyBehavior m,
    description = #description m
  }

  fun dimUsage {roleName : string, dimName : string, factKeyCol : string, dimKeyCol : string} : dim_usage = {
    roleName = roleName,
    dimName = dimName,
    factKeyCol = factKeyCol,
    dimKeyCol = dimKeyCol,
    snowflake = [],
    degenerate = false
  }

  fun starCube {name : string, factTable : string, dims : dim_usage list, measures : measure_def list} : cube_def = {
    name = name,
    description = "",
    measureGroups = [
      {
        name = name,
        factTable = factTable,
        dimUsages = dims,
        measures = measures,
        ignoreUnrelatedDims = false
      }
    ],
    calcMembers = [],
    namedSets = [],
    mdxScript = NONE,
    perspectives = [],
    defaultMeasure =
      (case measures of
         m :: _ => SOME (#name m)
       | [] => NONE),
    defaultDialect = DialectSsas
  }

  fun virtualCube {
    name : string,
    measureGroups : measure_group list,
    calcMembers : calc_member_def list,
    namedSets : named_set_def list
  } : cube_def =
    let
      fun firstMeasure [] = NONE
        | firstMeasure (mg :: rest) =
            case #measures mg of
              m :: _ => SOME (#name m)
            | [] => firstMeasure rest
    in
      {
        name = name,
        description = "",
        measureGroups = measureGroups,
        calcMembers = calcMembers,
        namedSets = namedSets,
        mdxScript = NONE,
        perspectives = [],
        defaultMeasure = firstMeasure measureGroups,
        defaultDialect = DialectSsas
      }
    end

  (* ---- Classification & Inspection ---- *)

  fun allMeasures (cube : cube_def) : measure_def list =
    List.concat (List.map #measures (#measureGroups cube))

  val lowerAscii = CubeUtil.lowerAscii
  val trimAscii = CubeUtil.trimAscii

  fun allDimRoles (cube : cube_def) : string list =
    let
      fun walkGroups ([], seen, acc) = List.rev acc
        | walkGroups (mg :: mgs, seen, acc) =
            let
              fun addUsages ([], s, a) = (s, a)
                | addUsages ((du : dim_usage) :: dus, s, a) =
                    let
                      val r = #roleName du
                      val rl = lowerAscii r
                    in
                      if StringSet.member (s, rl) then addUsages (dus, s, a)
                      else addUsages (dus, StringSet.add (s, rl), r :: a)
                    end
              val (seen', acc') = addUsages (#dimUsages mg, seen, acc)
            in
              walkGroups (mgs, seen', acc')
            end
    in
      walkGroups (#measureGroups cube, StringSet.empty, [])
    end

  fun isAdditive (k : agg_kind) : bool =
    case k of
      AggSum => true
    | AggCount => true
    | AggMin => true
    | AggMax => true
    | _ => false

  fun isSemiAdditive (k : agg_kind) : bool =
    case k of
      AggFirstChild => true
    | AggLastChild => true
    | AggFirstNonEmpty => true
    | AggLastNonEmpty => true
    | AggAvgOfChildren => true
    | AggByAccount _ => true
    | _ => false

  (* ---- Schema Validation ---- *)

  fun validate (cube : cube_def) : string list =
    let
      val errs = ref ([] : string list)
      fun err msg = errs := msg :: (!errs)

      val () =
        if trimAscii (#name cube) = "" then
          err "Cube name must not be empty"
        else ()

      val mgs = #measureGroups cube
      val () =
        if List.null mgs then
          err ("Cube '" ^ #name cube ^ "' must define at least one measure group")
        else ()

      val mgNamesSeen = ref StringSet.empty
      val allMeasSeen = ref StringSet.empty
      val allDimRoleSet = ref StringSet.empty

      fun validateSnowflake (mgName : string, roleName : string, joins : snowflake_join list) =
        List.app (fn j =>
          (if trimAscii (#tableName j) = "" then
             err ("Measure group '" ^ mgName ^ "' dim '" ^ roleName ^ "' has snowflake join with empty tableName")
           else ();
           if trimAscii (#leftKey j) = "" then
             err ("Measure group '" ^ mgName ^ "' dim '" ^ roleName ^ "' has snowflake join with empty leftKey")
           else ();
           if trimAscii (#rightKey j) = "" then
             err ("Measure group '" ^ mgName ^ "' dim '" ^ roleName ^ "' has snowflake join with empty rightKey")
           else ())) joins

      fun validateGroup (mg : measure_group) =
        let
          val mgName = #name mg
          val mgLower = lowerAscii mgName
          val () =
            if trimAscii mgName = "" then
              err "Measure group name must not be empty"
            else if StringSet.member (!mgNamesSeen, mgLower) then
              err ("Duplicate measure group name '" ^ mgName ^ "'")
            else
              mgNamesSeen := StringSet.add (!mgNamesSeen, mgLower)

          val () =
            if trimAscii (#factTable mg) = "" then
              err ("Measure group '" ^ mgName ^ "' must have a non-empty factTable")
            else ()

          val roleSet = ref StringSet.empty
          val () =
            List.app (fn du =>
              let
                val rName = #roleName du
                val rLow = lowerAscii rName
              in
                if trimAscii rName = "" then
                  err ("Measure group '" ^ mgName ^ "' has dimension usage with empty roleName")
                else if StringSet.member (!roleSet, rLow) then
                  err ("Measure group '" ^ mgName ^ "' has duplicate dimension role '" ^ rName ^ "'")
                else
                  (roleSet := StringSet.add (!roleSet, rLow);
                   allDimRoleSet := StringSet.add (!allDimRoleSet, rLow));
                if trimAscii (#dimName du) = "" then
                  err ("Measure group '" ^ mgName ^ "' dim '" ^ rName ^ "' must have non-empty dimName")
                else ();
                if trimAscii (#factKeyCol du) = "" then
                  err ("Measure group '" ^ mgName ^ "' dim '" ^ rName ^ "' must have non-empty factKeyCol")
                else ();
                if not (#degenerate du) andalso trimAscii (#dimKeyCol du) = "" then
                  err ("Measure group '" ^ mgName ^ "' dim '" ^ rName ^ "' must have non-empty dimKeyCol")
                else ();
                validateSnowflake (mgName, rName, #snowflake du)
              end) (#dimUsages mg)

          val mgMeasSet = ref StringSet.empty
          val () =
            List.app (fn m =>
              let
                val mName = #name m
                val mLow = lowerAscii mName
              in
                if trimAscii mName = "" then
                  err ("Measure group '" ^ mgName ^ "' has measure with empty name")
                else if StringSet.member (!allMeasSeen, mLow) then
                  err ("Duplicate measure name '" ^ mName ^ "' across cube '" ^ #name cube ^ "'")
                else
                  (allMeasSeen := StringSet.add (!allMeasSeen, mLow);
                   mgMeasSet := StringSet.add (!mgMeasSet, mLow));

                (case #aggKind m of
                   AggCount => ()
                 | _ =>
                     if trimAscii (#sourceCol m) = "" then
                       err ("Measure '" ^ mName ^ "' in measure group '" ^ mgName ^ "' must specify non-empty sourceCol")
                     else ());

                if isSemiAdditive (#aggKind m) then
                  (case #timeDim m of
                     NONE =>
                       err ("Semi-additive measure '" ^ mName ^ "' must specify timeDim")
                   | SOME td =>
                       if trimAscii td = "" then
                         err ("Semi-additive measure '" ^ mName ^ "' has empty timeDim")
                       else if not (StringSet.member (!roleSet, lowerAscii td)) then
                         err ("Semi-additive measure '" ^ mName ^ "' references unknown timeDim '" ^ td ^ "' in measure group '" ^ mgName ^ "'")
                       else ())
                else ();

                case #aggKind m of
                  AggByAccount _ =>
                    (case #accountDim m of
                       NONE =>
                         err ("AggByAccount measure '" ^ mName ^ "' must specify accountDim")
                     | SOME ad =>
                         if trimAscii ad = "" then
                           err ("AggByAccount measure '" ^ mName ^ "' has empty accountDim")
                         else if not (StringSet.member (!roleSet, lowerAscii ad)) then
                           err ("AggByAccount measure '" ^ mName ^ "' references unknown accountDim '" ^ ad ^ "' in measure group '" ^ mgName ^ "'")
                         else ())
                | _ => ()
              end) (#measures mg)
        in
          List.app (fn m =>
            List.app (fn neb =>
              if not (StringSet.member (!mgMeasSet, lowerAscii neb)) then
                err ("Measure '" ^ #name m ^ "' nonEmptyBehavior references unknown measure '" ^ neb ^ "' in measure group '" ^ mgName ^ "'")
              else ()) (#nonEmptyBehavior m)
          ) (#measures mg)
        end

      val () = List.app validateGroup mgs

      (* Calculated members *)
      val calcFullSeen = ref StringSet.empty
      val calcLeafSet = ref StringSet.empty
      fun extractCalcLeaf (uname : string) : string =
        let
          val t = trimAscii uname
          val n = String.size t
          fun scan (i : int, lastSeg : string option) : string option =
            if i >= n then lastSeg
            else if String.sub (t, i) = #"[" then
              let
                fun scanBr (j, acc) =
                  if j >= n then NONE
                  else
                    let val ch = String.sub (t, j)
                    in
                      if ch = #"]" then
                        if j + 1 < n andalso String.sub (t, j + 1) = #"]" then
                          scanBr (j + 2, #"]" :: acc)
                        else
                          SOME (String.implode (List.rev acc), j + 1)
                      else
                        scanBr (j + 1, ch :: acc)
                    end
              in
                case scanBr (i + 1, []) of
                  NONE => NONE
                | SOME (seg, nextI) =>
                    if nextI >= n then SOME seg
                    else if String.sub (t, nextI) = #"." then scan (nextI + 1, SOME seg)
                    else NONE
              end
            else
              let
                fun findDot j =
                  if j >= n then j
                  else if String.sub (t, j) = #"." then j
                  else findDot (j + 1)
                val dotJ = findDot i
                val seg = trimAscii (String.substring (t, i, dotJ - i))
              in
                if dotJ >= n then SOME seg
                else scan (dotJ + 1, SOME seg)
              end
        in
          case scan (0, NONE) of
            SOME leaf => leaf
          | NONE => t
        end

      val () =
        List.app (fn cm =>
          let
            val u = #uniqueName cm
            val ul = lowerAscii (trimAscii u)
          in
            if trimAscii u = "" then
              err "Calculated member uniqueName must not be empty"
            else if StringSet.member (!calcFullSeen, ul) then
              err ("Duplicate calculated member '" ^ u ^ "'")
            else
              (calcFullSeen := StringSet.add (!calcFullSeen, ul);
               calcLeafSet := StringSet.add (!calcLeafSet, lowerAscii (extractCalcLeaf u)));
            if trimAscii (#formulaMdx cm) = "" then
              err ("Calculated member '" ^ u ^ "' must have non-empty formulaMdx")
            else ()
          end) (#calcMembers cube)

      (* Named sets *)
      val namedSetSeen = ref StringSet.empty
      val () =
        List.app (fn ns =>
          let
            val nm = #name ns
            val nml = lowerAscii (trimAscii nm)
          in
            if trimAscii nm = "" then
              err "Named set name must not be empty"
            else if StringSet.member (!namedSetSeen, nml) then
              err ("Duplicate named set '" ^ nm ^ "'")
            else
              namedSetSeen := StringSet.add (!namedSetSeen, nml);
            if trimAscii (#formulaMdx ns) = "" then
              err ("Named set '" ^ nm ^ "' must have non-empty formulaMdx")
            else ()
          end) (#namedSets cube)

      fun measureExists (mRef : string) : bool =
        let
          val ml = lowerAscii (trimAscii mRef)
          val leaf = lowerAscii (extractCalcLeaf mRef)
        in
          StringSet.member (!allMeasSeen, ml)
          orelse StringSet.member (!allMeasSeen, leaf)
          orelse StringSet.member (!calcFullSeen, ml)
          orelse StringSet.member (!calcLeafSet, leaf)
        end

      (* Default measure *)
      val () =
        case #defaultMeasure cube of
          NONE => ()
        | SOME dm =>
            if trimAscii dm = "" then
              err "defaultMeasure must not be empty when specified"
            else if not (measureExists dm) then
              err ("defaultMeasure '" ^ dm ^ "' does not match any measure in cube '" ^ #name cube ^ "'")
            else ()

      (* Perspectives *)
      val perspSeen = ref StringSet.empty
      val () =
        List.app (fn p =>
          let
            val pn = #name p
            val pnl = lowerAscii (trimAscii pn)
          in
            if trimAscii pn = "" then
              err "Perspective name must not be empty"
            else if StringSet.member (!perspSeen, pnl) then
              err ("Duplicate perspective '" ^ pn ^ "'")
            else
              perspSeen := StringSet.add (!perspSeen, pnl);
            List.app (fn mRef =>
              if not (measureExists mRef) then
                err ("Perspective '" ^ pn ^ "' references unknown measure '" ^ mRef ^ "'")
              else ()) (#measures p);
            List.app (fn dRef =>
              if not (StringSet.member (!allDimRoleSet, lowerAscii (trimAscii dRef))) then
                err ("Perspective '" ^ pn ^ "' references unknown dimension '" ^ dRef ^ "'")
              else ()) (#dimensions p);
            List.app (fn sRef =>
              if not (StringSet.member (!namedSetSeen, lowerAscii (trimAscii sRef))) then
                err ("Perspective '" ^ pn ^ "' references unknown named set '" ^ sRef ^ "'")
              else ()) (#namedSets p)
          end) (#perspectives cube)
    in
      List.rev (!errs)
    end

  fun validateOrRaise (cube : cube_def) : unit =
    case validate cube of
      [] => ()
    | errs => raise SchemaError (String.concatWith "; " errs)
end
