(* Demand-loaded Mondrian 3/4 XML (`lib/xml`) and JSON (`lib/json`) schema
   parsers and emitters for `CubeSchema.catalog_def` and `CubeSchema.cube_def`.

   Implements: CUBE_SCHEMA_CODEC *)
structure CubeSchemaCodec :> CUBE_SCHEMA_CODEC =
struct
  exception CodecError of string

  (* ---- Shared Helpers ---- *)

  fun lowerAscii (s : string) : string = String.map Char.toLower s

  fun trimAscii (s : string) : string =
    let
      val n = String.size s
      fun left i =
        if i < n andalso Char.isSpace (String.sub (s, i)) then left (i + 1)
        else i
      fun right j =
        if j > 0 andalso Char.isSpace (String.sub (s, j - 1)) then right (j - 1)
        else j
      val l = left 0
      val r = right n
    in
      if l >= r then "" else String.substring (s, l, r - l)
    end

  fun splitCommaTrim (s : string) : string list =
    if trimAscii s = "" then []
    else
      let
        val parts = String.fields (fn c => c = #",") s
      in
        List.mapPartial
          (fn p =>
             let val t = trimAscii p
             in if t = "" then NONE else SOME t end)
          parts
      end

  fun tildeToMinus (s : string) : string =
    String.translate (fn #"~" => "-" | c => String.str c) s

  fun parseSignedInt (s : string) : int option =
    let
      val t = trimAscii s
      val n = String.size t
    in
      if n = 0 then NONE
      else
        let
          val (neg, startIdx) =
            case String.sub (t, 0) of
              #"-" => (true, 1)
            | #"~" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
        in
          if startIdx >= n then NONE
          else
            let
              fun allDigits i =
                if i >= n then true
                else Char.isDigit (String.sub (t, i)) andalso allDigits (i + 1)
            in
              if not (allDigits startIdx) then NONE
              else
                let
                  val magStr = String.substring (t, startIdx, n - startIdx)
                  val smlStr = if neg then "~" ^ magStr else magStr
                in
                  Int.fromString smlStr
                end
            end
        end
    end

  fun parseBoolStr (s : string) : bool option =
    case lowerAscii (trimAscii s) of
      "true" => SOME true
    | "1" => SOME true
    | "yes" => SOME true
    | "false" => SOME false
    | "0" => SOME false
    | "no" => SOME false
    | _ => NONE

  (* ---- Account / Aggregator / Precision / Dialect Codecs ---- *)

  fun defaultAccountAgg (acct : CubeSchema.account_type) : CubeSchema.agg_kind =
    case acct of
      CubeSchema.AcctAsset => CubeSchema.AggLastNonEmpty
    | CubeSchema.AcctLiability => CubeSchema.AggLastNonEmpty
    | CubeSchema.AcctEquity => CubeSchema.AggLastNonEmpty
    | CubeSchema.AcctIncome => CubeSchema.AggSum
    | CubeSchema.AcctExpense => CubeSchema.AggSum
    | CubeSchema.AcctFlow => CubeSchema.AggSum
    | CubeSchema.AcctBalance => CubeSchema.AggLastNonEmpty
    | CubeSchema.AcctStatistical => CubeSchema.AggAvgOfChildren

  val allAccountTypes : (string * CubeSchema.account_type) list = [
    ("asset", CubeSchema.AcctAsset),
    ("liability", CubeSchema.AcctLiability),
    ("equity", CubeSchema.AcctEquity),
    ("income", CubeSchema.AcctIncome),
    ("expense", CubeSchema.AcctExpense),
    ("flow", CubeSchema.AcctFlow),
    ("balance", CubeSchema.AcctBalance),
    ("statistical", CubeSchema.AcctStatistical)
  ]

  fun accountTypeFromString (s : string) : CubeSchema.account_type =
    case lowerAscii (trimAscii s) of
      "asset" => CubeSchema.AcctAsset
    | "liability" => CubeSchema.AcctLiability
    | "equity" => CubeSchema.AcctEquity
    | "income" => CubeSchema.AcctIncome
    | "expense" => CubeSchema.AcctExpense
    | "flow" => CubeSchema.AcctFlow
    | "balance" => CubeSchema.AcctBalance
    | "statistical" => CubeSchema.AcctStatistical
    | _ => raise CodecError ("Unknown account type '" ^ s ^ "'")

  fun makeAccountMapFn (rules : (CubeSchema.account_type * CubeSchema.agg_kind) list)
      : CubeSchema.account_type -> CubeSchema.agg_kind =
    let
      fun findRule (_, []) = NONE
        | findRule (a, (k, v) :: rest) =
            if a = k then SOME v else findRule (a, rest)
      val rAsset = Option.getOpt (findRule (CubeSchema.AcctAsset, rules), defaultAccountAgg CubeSchema.AcctAsset)
      val rLiab = Option.getOpt (findRule (CubeSchema.AcctLiability, rules), defaultAccountAgg CubeSchema.AcctLiability)
      val rEq = Option.getOpt (findRule (CubeSchema.AcctEquity, rules), defaultAccountAgg CubeSchema.AcctEquity)
      val rInc = Option.getOpt (findRule (CubeSchema.AcctIncome, rules), defaultAccountAgg CubeSchema.AcctIncome)
      val rExp = Option.getOpt (findRule (CubeSchema.AcctExpense, rules), defaultAccountAgg CubeSchema.AcctExpense)
      val rFlow = Option.getOpt (findRule (CubeSchema.AcctFlow, rules), defaultAccountAgg CubeSchema.AcctFlow)
      val rBal = Option.getOpt (findRule (CubeSchema.AcctBalance, rules), defaultAccountAgg CubeSchema.AcctBalance)
      val rStat = Option.getOpt (findRule (CubeSchema.AcctStatistical, rules), defaultAccountAgg CubeSchema.AcctStatistical)
    in
      fn CubeSchema.AcctAsset => rAsset
       | CubeSchema.AcctLiability => rLiab
       | CubeSchema.AcctEquity => rEq
       | CubeSchema.AcctIncome => rInc
       | CubeSchema.AcctExpense => rExp
       | CubeSchema.AcctFlow => rFlow
       | CubeSchema.AcctBalance => rBal
       | CubeSchema.AcctStatistical => rStat
    end

  fun aggKindFromString (allowByAccount : bool) (s : string) : CubeSchema.agg_kind =
    case lowerAscii (trimAscii s) of
      "sum" => CubeSchema.AggSum
    | "count" => CubeSchema.AggCount
    | "min" => CubeSchema.AggMin
    | "max" => CubeSchema.AggMax
    | "distinct-count" => CubeSchema.AggDistinctCount
    | "distinct count" => CubeSchema.AggDistinctCount
    | "distinctcount" => CubeSchema.AggDistinctCount
    | "avg" => CubeSchema.AggAvg
    | "average" => CubeSchema.AggAvg
    | "first-child" => CubeSchema.AggFirstChild
    | "firstchild" => CubeSchema.AggFirstChild
    | "last-child" => CubeSchema.AggLastChild
    | "lastchild" => CubeSchema.AggLastChild
    | "first-non-empty" => CubeSchema.AggFirstNonEmpty
    | "firstnonempty" => CubeSchema.AggFirstNonEmpty
    | "last-non-empty" => CubeSchema.AggLastNonEmpty
    | "lastnonempty" => CubeSchema.AggLastNonEmpty
    | "average-of-children" => CubeSchema.AggAvgOfChildren
    | "avg-of-children" => CubeSchema.AggAvgOfChildren
    | "averageofchildren" => CubeSchema.AggAvgOfChildren
    | "avgofchildren" => CubeSchema.AggAvgOfChildren
    | "by-account" =>
        if allowByAccount then CubeSchema.AggByAccount defaultAccountAgg
        else raise CodecError "Nested 'by-account' aggregator is not allowed inside account rules"
    | "byaccount" =>
        if allowByAccount then CubeSchema.AggByAccount defaultAccountAgg
        else raise CodecError "Nested 'by-account' aggregator is not allowed inside account rules"
    | _ => raise CodecError ("Unknown measure aggregator '" ^ s ^ "'")

  fun aggKindToString (k : CubeSchema.agg_kind) : string =
    case k of
      CubeSchema.AggSum => "sum"
    | CubeSchema.AggCount => "count"
    | CubeSchema.AggMin => "min"
    | CubeSchema.AggMax => "max"
    | CubeSchema.AggDistinctCount => "distinct-count"
    | CubeSchema.AggAvg => "avg"
    | CubeSchema.AggFirstChild => "first-child"
    | CubeSchema.AggLastChild => "last-child"
    | CubeSchema.AggFirstNonEmpty => "first-non-empty"
    | CubeSchema.AggLastNonEmpty => "last-non-empty"
    | CubeSchema.AggAvgOfChildren => "average-of-children"
    | CubeSchema.AggByAccount _ => "by-account"

  fun precisionFromString (s : string) : CubeSchema.precision_mode =
    case lowerAscii (trimAscii s) of
      "real" => CubeSchema.PrecReal
    | "rational" => CubeSchema.PrecRational
    | "int64" => CubeSchema.PrecInt64
    | _ => raise CodecError ("Unknown measure precision '" ^ s ^ "'")

  fun precisionToString (p : CubeSchema.precision_mode) : string =
    case p of
      CubeSchema.PrecReal => "real"
    | CubeSchema.PrecRational => "rational"
    | CubeSchema.PrecInt64 => "int64"

  fun dialectFromString (s : string) : CubeSchema.dialect_mode =
    case lowerAscii (trimAscii s) of
      "ssas" => CubeSchema.DialectSsas
    | "mondrian4" => CubeSchema.DialectSsas
    | "mondrian3" => CubeSchema.DialectMondrian3
    | _ => raise CodecError ("Unknown MDX dialect '" ^ s ^ "'")

  fun dialectToString (d : CubeSchema.dialect_mode) : string =
    case d of
      CubeSchema.DialectSsas => "ssas"
    | CubeSchema.DialectMondrian3 => "mondrian3"

  fun accountRulesToString (f : CubeSchema.account_type -> CubeSchema.agg_kind) : string option =
    let
      val pairs =
        List.map (fn (nm, at) => (nm, aggKindToString (f at), aggKindToString (defaultAccountAgg at)))
          allAccountTypes
      val nonDefault = List.exists (fn (_, got, def) => got <> def) pairs
    in
      if not nonDefault then NONE
      else
        SOME (String.concatWith "," (List.map (fn (nm, got, _) => nm ^ ":" ^ got) pairs))
    end

  fun parseAccountRules (s : string) : CubeSchema.account_type -> CubeSchema.agg_kind =
    let
      val entries = splitCommaTrim s
      val rules =
        List.map
          (fn entry =>
             case String.fields (fn c => c = #":") entry of
               [k, v] => (accountTypeFromString k, aggKindFromString false v)
             | _ => raise CodecError ("Malformed accountRules entry '" ^ entry ^ "'"))
          entries
    in
      makeAccountMapFn rules
    end

  (* ---- Mondrian 3/4 XML Codec (`lib/xml`) ---- *)

  fun elLocalName (e : Xml.element) : string = #localName (#name e)
  fun elLocalLower (e : Xml.element) : string = lowerAscii (elLocalName e)

  fun childElements (e : Xml.element) : Xml.element list =
    List.mapPartial
      (fn Xml.Element child => SOME child
        | _ => NONE)
      (#children e)

  fun childElementsNamed (e : Xml.element, nameLower : string) : Xml.element list =
    List.filter (fn c => elLocalLower c = nameLower) (childElements e)

  fun firstChildNamed (e : Xml.element, nameLower : string) : Xml.element option =
    List.find (fn c => elLocalLower c = nameLower) (childElements e)

  fun elementText (e : Xml.element) : string =
    let
      val parts =
        List.mapPartial
          (fn Xml.Text s => SOME s
            | _ => NONE)
          (#children e)
    in
      String.concat parts
    end

  fun findAttr (e : Xml.element, attrName : string) : string option =
    let
      val attrs = #attributes e
      val exact = List.find (fn a => #localName (#name a) = attrName) attrs
    in
      case exact of
        SOME a => SOME (#value a)
      | NONE =>
          let val low = lowerAscii attrName
          in
            case List.find (fn a => lowerAscii (#localName (#name a)) = low) attrs of
              SOME a => SOME (#value a)
            | NONE => NONE
          end
    end

  fun reqAttr (ctx : string, e : Xml.element, attrName : string) : string =
    case findAttr (e, attrName) of
      SOME v =>
        if trimAscii v = "" then
          raise CodecError ("Empty required attribute '" ^ attrName ^ "' on <" ^ elLocalName e ^ "> in " ^ ctx)
        else v
    | NONE =>
        raise CodecError ("Missing required attribute '" ^ attrName ^ "' on <" ^ elLocalName e ^ "> in " ^ ctx)

  fun optAttrNonEmpty (e : Xml.element, attrName : string) : string option =
    case findAttr (e, attrName) of
      SOME v => if trimAscii v = "" then NONE else SOME v
    | NONE => NONE

  fun parseBoolAttr (ctx : string, e : Xml.element, attrName : string, default : bool) : bool =
    case findAttr (e, attrName) of
      NONE => default
    | SOME s =>
        case parseBoolStr s of
          SOME b => b
        | NONE =>
            raise CodecError ("Invalid boolean '" ^ s ^ "' for '" ^ attrName ^ "' on <" ^ elLocalName e ^ "> in " ^ ctx)

  fun parseIntAttr (ctx : string, e : Xml.element, attrName : string, default : int) : int =
    case findAttr (e, attrName) of
      NONE => default
    | SOME s =>
        case parseSignedInt s of
          SOME n => n
        | NONE =>
            raise CodecError ("Invalid integer '" ^ s ^ "' for '" ^ attrName ^ "' on <" ^ elLocalName e ^ "> in " ^ ctx)

  (* Shared dimension metadata extracted from <Dimension>/<Hierarchy>/<Level>/<Closure> *)
  type shared_dim_info = {
    dimKeyCol : string option,
    snowflake : CubeSchema.snowflake_join list,
    degenerate : bool
  }

  (* Extract snowflake joins from a Mondrian <Join> tree inside <Hierarchy> *)
  fun extractJoinSnowflake (joinEl : Xml.element) : CubeSchema.snowflake_join list =
    let
      val leftKey = reqAttr ("<Join>", joinEl, "leftKey")
      val rightKey = reqAttr ("<Join>", joinEl, "rightKey")
      val children = childElements joinEl
      fun relTableName (rel : Xml.element) : string option =
        case elLocalLower rel of
          "table" => SOME (reqAttr ("<Table>", rel, "name"))
        | "view" => optAttrNonEmpty (rel, "alias")
        | "join" =>
            (case childElements rel of
               first :: _ =>
                 if elLocalLower first = "table" then SOME (reqAttr ("<Table>", first, "name"))
                 else optAttrNonEmpty (first, "name")
             | [] => NONE)
        | _ => NONE
    in
      case children of
        [leftRel, rightRel] =>
          let
            val leftJoins =
              if elLocalLower leftRel = "join" then extractJoinSnowflake leftRel else []
            val rightHead =
              case relTableName rightRel of
                SOME t => [{tableName = t, leftKey = leftKey, rightKey = rightKey}]
              | NONE => []
            val rightJoins =
              if elLocalLower rightRel = "join" then extractJoinSnowflake rightRel else []
          in
            leftJoins @ rightHead @ rightJoins
          end
      | _ => raise CodecError "<Join> must contain exactly 2 child relation elements"
    end

  fun parseLevelEl (ctx : string, lvlEl : Xml.element) : unit =
    let
      val _ = reqAttr (ctx, lvlEl, "name")
      val () =
        List.app
          (fn ch =>
             case elLocalLower ch of
               "closure" =>
                 let
                   val _ = reqAttr (ctx ^ "/<Closure>", ch, "parentColumn")
                   val _ = reqAttr (ctx ^ "/<Closure>", ch, "childColumn")
                 in
                   case firstChildNamed (ch, "table") of
                     SOME t => ignore (reqAttr (ctx ^ "/<Closure>/<Table>", t, "name"))
                   | NONE => raise CodecError ("<Closure> in " ^ ctx ^ " requires a child <Table name=\"...\"/>")
                 end
             | "property" => ignore (reqAttr (ctx ^ "/<Property>", ch, "name"))
             | _ => ())
          (childElements lvlEl)
    in
      ()
    end

  fun parseHierarchyEl (ctx : string, hEl : Xml.element) : shared_dim_info =
    let
      val pkOpt = optAttrNonEmpty (hEl, "primaryKey")
      val hasTable = ref false
      val sfRef = ref ([] : CubeSchema.snowflake_join list)
      val () =
        List.app
          (fn ch =>
             case elLocalLower ch of
               "table" =>
                 (ignore (reqAttr (ctx ^ "/<Hierarchy>", ch, "name"));
                  hasTable := true)
             | "view" => (hasTable := true)
             | "inlinetable" => (hasTable := true)
             | "join" =>
                 (hasTable := true;
                  sfRef := !sfRef @ extractJoinSnowflake ch)
             | "level" => parseLevelEl (ctx ^ "/<Hierarchy>", ch)
             | _ => ())
          (childElements hEl)
    in
      {dimKeyCol = pkOpt, snowflake = !sfRef, degenerate = false}
    end

  fun parseDimensionEl (ctx : string, dimEl : Xml.element) : string * shared_dim_info =
    let
      val name = reqAttr (ctx, dimEl, "name")
      val degenAttr = parseBoolAttr (ctx, dimEl, "degenerate", false)
      val keyAttr = optAttrNonEmpty (dimEl, "key")
      val hierEls = childElementsNamed (dimEl, "hierarchy")
      val infos = List.map (fn h => parseHierarchyEl (ctx ^ "/<Dimension name=\"" ^ name ^ "\">", h)) hierEls
      val pk =
        case infos of
          h :: _ =>
            (case #dimKeyCol h of
               SOME k => SOME k
             | NONE => keyAttr)
        | [] => keyAttr
      val sf =
        case infos of
          h :: _ => #snowflake h
        | [] => []
      val hasAnyTable =
        List.exists
          (fn h =>
             List.exists (fn ch =>
               let val ln = elLocalLower ch
               in ln = "table" orelse ln = "join" orelse ln = "view" orelse ln = "inlinetable" end)
               (childElements h))
          hierEls
    in
      (name, {
        dimKeyCol = pk,
        snowflake = sf,
        degenerate = degenAttr orelse (not (List.null hierEls) andalso not hasAnyTable)
      })
    end

  fun parseRoleEl (roleEl : Xml.element) : unit =
    let
      val _ = reqAttr ("<Schema>", roleEl, "name")
    in
      ()
    end

  fun parseMeasureEl (ctx : string, mEl : Xml.element) : CubeSchema.measure_def =
    let
      val name = reqAttr (ctx, mEl, "name")
      val sourceCol = Option.getOpt (findAttr (mEl, "column"), "")
      val aggStr = reqAttr (ctx, mEl, "aggregator")
      val aggKindBase = aggKindFromString true aggStr
      val aggKind =
        case aggKindBase of
          CubeSchema.AggByAccount _ =>
            (case optAttrNonEmpty (mEl, "accountRules") of
               SOME rulesStr => CubeSchema.AggByAccount (parseAccountRules rulesStr)
             | NONE => aggKindBase)
        | other => other
      val precision =
        case optAttrNonEmpty (mEl, "precision") of
          SOME ps => precisionFromString ps
        | NONE => CubeSchema.PrecReal
      val formatString = findAttr (mEl, "formatString")
      val visible = parseBoolAttr (ctx, mEl, "visible", true)
      val timeDim = optAttrNonEmpty (mEl, "timeDim")
      val accountDim = optAttrNonEmpty (mEl, "accountDim")
      val nonEmptyBehavior =
        case findAttr (mEl, "nonEmptyBehavior") of
          SOME s => splitCommaTrim s
        | NONE => []
      val description = Option.getOpt (findAttr (mEl, "description"), "")
    in
      {
        name = name,
        sourceCol = sourceCol,
        aggKind = aggKind,
        precision = precision,
        formatString = formatString,
        visible = visible,
        timeDim = timeDim,
        accountDim = accountDim,
        nonEmptyBehavior = nonEmptyBehavior,
        description = description
      }
    end

  fun parseDimUsageEl (ctx : string, sharedDims : shared_dim_info StringMap.map, duEl : Xml.element)
      : CubeSchema.dim_usage =
    let
      val roleName = reqAttr (ctx, duEl, "name")
      val dimName = Option.getOpt (optAttrNonEmpty (duEl, "source"), roleName)
      val degenerate = parseBoolAttr (ctx, duEl, "degenerate", false)
      val factKeyCol =
        case findAttr (duEl, "foreignKey") of
          SOME fk =>
            if trimAscii fk = "" then
              raise CodecError ("Empty 'foreignKey' on <DimensionUsage name=\"" ^ roleName ^ "\"> in " ^ ctx)
            else fk
        | NONE =>
            (case findAttr (duEl, "factKeyCol") of
               SOME fk => fk
             | NONE =>
                 raise CodecError ("Missing 'foreignKey' on <DimensionUsage name=\"" ^ roleName ^ "\"> in " ^ ctx))
      val sharedInfoOpt = StringMap.find (sharedDims, lowerAscii dimName)
      val dimKeyCol =
        case findAttr (duEl, "dimKey") of
          SOME dk => dk
        | NONE =>
            (case findAttr (duEl, "dimKeyCol") of
               SOME dk => dk
             | NONE =>
                 (case sharedInfoOpt of
                    SOME info =>
                      (case #dimKeyCol info of
                         SOME pk => pk
                       | NONE => if degenerate then "" else factKeyCol)
                  | NONE => if degenerate then "" else factKeyCol))
      val explicitSf =
        List.mapPartial
          (fn ch =>
             case elLocalLower ch of
               "snowflakejoin" =>
                 SOME {
                   tableName = reqAttr (ctx ^ "/<DimensionUsage>", ch, "tableName"),
                   leftKey = reqAttr (ctx ^ "/<DimensionUsage>", ch, "leftKey"),
                   rightKey = reqAttr (ctx ^ "/<DimensionUsage>", ch, "rightKey")
                 }
             | _ => NONE)
          (childElements duEl)
      val snowflake =
        if not (List.null explicitSf) then explicitSf
        else
          case sharedInfoOpt of
            SOME info => #snowflake info
          | NONE => []
    in
      {
        roleName = roleName,
        dimName = dimName,
        factKeyCol = factKeyCol,
        dimKeyCol = dimKeyCol,
        snowflake = snowflake,
        degenerate = degenerate
      }
    end

  fun parseInlineCubeDimension (ctx : string, dimEl : Xml.element) : CubeSchema.dim_usage =
    let
      val (name, info) = parseDimensionEl (ctx, dimEl)
      val factKeyCol =
        case optAttrNonEmpty (dimEl, "foreignKey") of
          SOME fk => fk
        | NONE =>
            (case firstChildNamed (dimEl, "hierarchy") of
               SOME h =>
                 (case firstChildNamed (h, "level") of
                    SOME l =>
                      (case optAttrNonEmpty (l, "column") of
                         SOME col => col
                       | NONE => name)
                  | NONE => name)
             | NONE => name)
      val dimKeyCol =
        case #dimKeyCol info of
          SOME pk => pk
        | NONE => if #degenerate info then "" else factKeyCol
    in
      {
        roleName = name,
        dimName = name,
        factKeyCol = factKeyCol,
        dimKeyCol = dimKeyCol,
        snowflake = #snowflake info,
        degenerate = #degenerate info
      }
    end

  fun parseCalcMemberEl (ctx : string, cmEl : Xml.element) : CubeSchema.calc_member_def =
    let
      val nameOpt = optAttrNonEmpty (cmEl, "name")
      val dimOpt = optAttrNonEmpty (cmEl, "dimension")
      val uniqueNameOpt = optAttrNonEmpty (cmEl, "uniqueName")
      val uniqueName =
        case uniqueNameOpt of
          SOME u => u
        | NONE =>
            let
              val nm =
                case nameOpt of
                  SOME n => n
                | NONE => raise CodecError ("<CalculatedMember> requires 'name' or 'uniqueName' in " ^ ctx)
            in
              if String.size nm >= 1 andalso String.sub (nm, 0) = #"[" then nm
              else
                let val d = Option.getOpt (dimOpt, "Measures")
                in "[" ^ d ^ "].[" ^ nm ^ "]" end
            end
      val formulaMdx =
        case findAttr (cmEl, "formula") of
          SOME f => f
        | NONE =>
            (case firstChildNamed (cmEl, "formula") of
               SOME fEl => trimAscii (elementText fEl)
             | NONE => raise CodecError ("<CalculatedMember> '" ^ uniqueName ^ "' missing formula in " ^ ctx))
      val solveOrderAttr =
        case findAttr (cmEl, "solveOrder") of
          SOME s =>
            (case parseSignedInt s of
               SOME n => SOME n
             | NONE => raise CodecError ("Invalid solveOrder '" ^ s ^ "' on <CalculatedMember> '" ^ uniqueName ^ "'"))
        | NONE => NONE
      val fmtAttr = findAttr (cmEl, "formatString")
      val props = childElementsNamed (cmEl, "calculatedmemberproperty")
      fun findProp pNameLower =
        List.find
          (fn p =>
             case findAttr (p, "name") of
               SOME nm => lowerAscii (trimAscii nm) = pNameLower
             | NONE => false)
          props
      val solveOrder =
        case solveOrderAttr of
          SOME n => n
        | NONE =>
            (case findProp "solve_order" of
               SOME p =>
                 let val v = reqAttr (ctx ^ "/<CalculatedMemberProperty>", p, "value")
                 in
                   case parseSignedInt v of
                     SOME n => n
                   | NONE => raise CodecError ("Invalid SOLVE_ORDER property '" ^ v ^ "'")
                 end
             | NONE => 0)
      val formatString =
        case fmtAttr of
          SOME f => SOME f
        | NONE =>
            (case findProp "format_string" of
               SOME p => SOME (Option.getOpt (findAttr (p, "value"), ""))
             | NONE => NONE)
      val visible = parseBoolAttr (ctx, cmEl, "visible", true)
    in
      {
        uniqueName = uniqueName,
        formulaMdx = formulaMdx,
        solveOrder = solveOrder,
        formatString = formatString,
        visible = visible
      }
    end

  fun parseNamedSetEl (ctx : string, nsEl : Xml.element) : CubeSchema.named_set_def =
    let
      val name = reqAttr (ctx, nsEl, "name")
      val formulaMdx =
        case findAttr (nsEl, "formula") of
          SOME f => f
        | NONE =>
            (case firstChildNamed (nsEl, "formula") of
               SOME fEl => trimAscii (elementText fEl)
             | NONE => raise CodecError ("<NamedSet> '" ^ name ^ "' missing formula in " ^ ctx))
    in
      {name = name, formulaMdx = formulaMdx}
    end

  fun parsePerspectiveEl (ctx : string, pEl : Xml.element) : CubeSchema.perspective_def =
    let
      val name = reqAttr (ctx, pEl, "name")
      val measAttr =
        case findAttr (pEl, "measures") of
          SOME s => splitCommaTrim s
        | NONE => []
      val dimAttr =
        case findAttr (pEl, "dimensions") of
          SOME s => splitCommaTrim s
        | NONE => []
      val setAttr =
        case findAttr (pEl, "namedSets") of
          SOME s => splitCommaTrim s
        | NONE => []
      val measEls =
        List.map (fn c => reqAttr (ctx ^ "/<Perspective>", c, "name"))
          (childElementsNamed (pEl, "measureref"))
      val dimEls =
        List.map (fn c => reqAttr (ctx ^ "/<Perspective>", c, "name"))
          (childElementsNamed (pEl, "dimensionref"))
      val setEls =
        List.map (fn c => reqAttr (ctx ^ "/<Perspective>", c, "name"))
          (childElementsNamed (pEl, "namedsetref"))
    in
      {
        name = name,
        measures = measAttr @ measEls,
        dimensions = dimAttr @ dimEls,
        namedSets = setAttr @ setEls
      }
    end

  fun parseMeasureGroupEl (
    ctx : string,
    sharedDims : shared_dim_info StringMap.map,
    defaultMgName : string,
    mgEl : Xml.element
  ) : CubeSchema.measure_group =
    let
      val mgName = Option.getOpt (optAttrNonEmpty (mgEl, "name"), defaultMgName)
      val tableElOpt = firstChildNamed (mgEl, "table")
      val factTable =
        case optAttrNonEmpty (mgEl, "factTable") of
          SOME t => t
        | NONE =>
            (case optAttrNonEmpty (mgEl, "table") of
               SOME t => t
             | NONE =>
                 (case tableElOpt of
                    SOME tEl => reqAttr (ctx ^ "/<MeasureGroup>", tEl, "name")
                  | NONE => raise CodecError ("<MeasureGroup name=\"" ^ mgName ^ "\"> missing factTable / <Table>")))
      val ignoreUnrelated = parseBoolAttr (ctx, mgEl, "ignoreUnrelatedDimensions", false)
      val dimUsages = ref ([] : CubeSchema.dim_usage list)
      val measures = ref ([] : CubeSchema.measure_def list)
      fun handleChild ch =
        case elLocalLower ch of
          "dimensionusage" =>
            dimUsages := parseDimUsageEl (ctx, sharedDims, ch) :: (!dimUsages)
        | "dimension" =>
            dimUsages := parseInlineCubeDimension (ctx, ch) :: (!dimUsages)
        | "dimensionlinks" =>
            List.app
              (fn lnk =>
                 case elLocalLower lnk of
                   "foreignkeylink" =>
                     let
                       val d = reqAttr (ctx ^ "/<ForeignKeyLink>", lnk, "dimension")
                       val fk = reqAttr (ctx ^ "/<ForeignKeyLink>", lnk, "foreignKeyColumn")
                       val sharedInfoOpt = StringMap.find (sharedDims, lowerAscii d)
                       val dk =
                         case sharedInfoOpt of
                           SOME info => Option.getOpt (#dimKeyCol info, fk)
                         | NONE => fk
                       val sf =
                         case sharedInfoOpt of
                           SOME info => #snowflake info
                         | NONE => []
                     in
                       dimUsages := {
                         roleName = d,
                         dimName = d,
                         factKeyCol = fk,
                         dimKeyCol = dk,
                         snowflake = sf,
                         degenerate = false
                       } :: (!dimUsages)
                     end
                 | "factlink" =>
                     let
                       val d = reqAttr (ctx ^ "/<FactLink>", lnk, "dimension")
                     in
                       dimUsages := {
                         roleName = d,
                         dimName = d,
                         factKeyCol = d,
                         dimKeyCol = "",
                         snowflake = [],
                         degenerate = true
                       } :: (!dimUsages)
                     end
                 | _ => ())
              (childElements ch)
        | "measure" =>
            measures := parseMeasureEl (ctx, ch) :: (!measures)
        | "measures" =>
            List.app
              (fn m => if elLocalLower m = "measure" then measures := parseMeasureEl (ctx, m) :: (!measures) else ())
              (childElements ch)
        | _ => ()
      val () = List.app handleChild (childElements mgEl)
    in
      {
        name = mgName,
        factTable = factTable,
        dimUsages = List.rev (!dimUsages),
        measures = List.rev (!measures),
        ignoreUnrelatedDims = ignoreUnrelated
      }
    end

  fun parseCubeEl (sharedDims : shared_dim_info StringMap.map, cubeEl : Xml.element) : CubeSchema.cube_def =
    let
      val cubeName = reqAttr ("<Schema>", cubeEl, "name")
      val ctx = "<Cube name=\"" ^ cubeName ^ "\">"
      val description = Option.getOpt (findAttr (cubeEl, "description"), "")
      val defaultMeasure = optAttrNonEmpty (cubeEl, "defaultMeasure")
      val defaultDialect =
        case optAttrNonEmpty (cubeEl, "defaultDialect") of
          SOME ds => dialectFromString ds
        | NONE => CubeSchema.DialectSsas
      val mgElsDirect = childElementsNamed (cubeEl, "measuregroup")
      val mgElsNested =
        case firstChildNamed (cubeEl, "measuregroups") of
          SOME mgsEl => childElementsNamed (mgsEl, "measuregroup")
        | NONE => []
      val allMgEls = mgElsDirect @ mgElsNested

      val calcMembers = ref ([] : CubeSchema.calc_member_def list)
      val namedSets = ref ([] : CubeSchema.named_set_def list)
      val perspectives = ref ([] : CubeSchema.perspective_def list)
      val mdxScript = ref (NONE : string option)

      fun collectCommon ch =
        case elLocalLower ch of
          "calculatedmember" =>
            calcMembers := parseCalcMemberEl (ctx, ch) :: (!calcMembers)
        | "calculatedmembers" =>
            List.app
              (fn c => if elLocalLower c = "calculatedmember" then calcMembers := parseCalcMemberEl (ctx, c) :: (!calcMembers) else ())
              (childElements ch)
        | "namedset" =>
            namedSets := parseNamedSetEl (ctx, ch) :: (!namedSets)
        | "namedsets" =>
            List.app
              (fn s => if elLocalLower s = "namedset" then namedSets := parseNamedSetEl (ctx, s) :: (!namedSets) else ())
              (childElements ch)
        | "perspective" =>
            perspectives := parsePerspectiveEl (ctx, ch) :: (!perspectives)
        | "perspectives" =>
            List.app
              (fn p => if elLocalLower p = "perspective" then perspectives := parsePerspectiveEl (ctx, p) :: (!perspectives) else ())
              (childElements ch)
        | "mdxscript" =>
            mdxScript := SOME (elementText ch)
        | _ => ()

      val () = List.app collectCommon (childElements cubeEl)

      val measureGroups =
        if not (List.null allMgEls) then
          List.map (fn mg => parseMeasureGroupEl (ctx, sharedDims, cubeName, mg)) allMgEls
        else
          let
            val mgName = Option.getOpt (optAttrNonEmpty (cubeEl, "measureGroupName"), cubeName)
            val factTable =
              case firstChildNamed (cubeEl, "table") of
                SOME tEl => reqAttr (ctx ^ "/<Table>", tEl, "name")
              | NONE =>
                  (case optAttrNonEmpty (cubeEl, "factTable") of
                     SOME ft => ft
                   | NONE => raise CodecError (ctx ^ " must specify <Table name=\"...\"/> or <MeasureGroup>"))
            val ignoreUnrelated = parseBoolAttr (ctx, cubeEl, "ignoreUnrelatedDimensions", false)
            val dimUsages = ref ([] : CubeSchema.dim_usage list)
            val measures = ref ([] : CubeSchema.measure_def list)
            val () =
              List.app
                (fn ch =>
                   case elLocalLower ch of
                     "dimensionusage" =>
                       dimUsages := parseDimUsageEl (ctx, sharedDims, ch) :: (!dimUsages)
                   | "dimension" =>
                       dimUsages := parseInlineCubeDimension (ctx, ch) :: (!dimUsages)
                   | "measure" =>
                       measures := parseMeasureEl (ctx, ch) :: (!measures)
                   | _ => ())
                (childElements cubeEl)
          in
            [{
              name = mgName,
              factTable = factTable,
              dimUsages = List.rev (!dimUsages),
              measures = List.rev (!measures),
              ignoreUnrelatedDims = ignoreUnrelated
            }]
          end
    in
      {
        name = cubeName,
        description = description,
        measureGroups = measureGroups,
        calcMembers = List.rev (!calcMembers),
        namedSets = List.rev (!namedSets),
        mdxScript = !mdxScript,
        perspectives = List.rev (!perspectives),
        defaultMeasure = defaultMeasure,
        defaultDialect = defaultDialect
      }
    end

  fun stripMeasuresPrefix (s : string) : string =
    let
      val t = trimAscii s
      val low = lowerAscii t
      val pfx = "[measures]."
      val plen = String.size pfx
    in
      if String.size t > plen andalso String.substring (low, 0, plen) = pfx then
        let
          val rest = trimAscii (String.substring (t, plen, String.size t - plen))
          val rlen = String.size rest
        in
          if rlen >= 2 andalso String.sub (rest, 0) = #"[" andalso String.sub (rest, rlen - 1) = #"]" then
            String.substring (rest, 1, rlen - 2)
          else rest
        end
      else if String.size t >= 2 andalso String.sub (t, 0) = #"[" andalso String.sub (t, String.size t - 1) = #"]" then
        String.substring (t, 1, String.size t - 2)
      else t
    end

  fun parseVirtualCubeEl (
    sharedDims : shared_dim_info StringMap.map,
    cubesByName : CubeSchema.cube_def StringMap.map,
    vcEl : Xml.element
  ) : CubeSchema.cube_def =
    let
      val vcName = reqAttr ("<Schema>", vcEl, "name")
      val ctx = "<VirtualCube name=\"" ^ vcName ^ "\">"
      val description = Option.getOpt (findAttr (vcEl, "description"), "")
      val defaultMeasure = optAttrNonEmpty (vcEl, "defaultMeasure")
      val defaultDialect =
        case optAttrNonEmpty (vcEl, "defaultDialect") of
          SOME ds => dialectFromString ds
        | NONE => CubeSchema.DialectSsas

      val mgElsDirect = childElementsNamed (vcEl, "measuregroup")
      val mgElsNested =
        case firstChildNamed (vcEl, "measuregroups") of
          SOME mgsEl => childElementsNamed (mgsEl, "measuregroup")
        | NONE => []
      val allMgEls = mgElsDirect @ mgElsNested

      val calcMembers = ref ([] : CubeSchema.calc_member_def list)
      val namedSets = ref ([] : CubeSchema.named_set_def list)
      val perspectives = ref ([] : CubeSchema.perspective_def list)
      val mdxScript = ref (NONE : string option)
      val cubeUsages = ref ([] : (string * bool) list)
      val vcDims = ref ([] : (string option * string) list)
      val vcMeasures = ref ([] : (string option * string * bool option) list)

      fun handleChild ch =
        case elLocalLower ch of
          "cubeusages" =>
            List.app
              (fn cu =>
                 if elLocalLower cu = "cubeusage" then
                   let
                     val cn = reqAttr (ctx ^ "/<CubeUsage>", cu, "cubeName")
                     val ign = parseBoolAttr (ctx, cu, "ignoreUnrelatedDimensions", false)
                   in
                     cubeUsages := (cn, ign) :: (!cubeUsages)
                   end
                 else ())
              (childElements ch)
        | "virtualcubedimension" =>
            let
              val cnOpt = optAttrNonEmpty (ch, "cubeName")
              val dName = reqAttr (ctx ^ "/<VirtualCubeDimension>", ch, "name")
            in
              vcDims := (cnOpt, dName) :: (!vcDims)
            end
        | "virtualcubemeasure" =>
            let
              val cnOpt = optAttrNonEmpty (ch, "cubeName")
              val mName = reqAttr (ctx ^ "/<VirtualCubeMeasure>", ch, "name")
              val visOpt =
                case findAttr (ch, "visible") of
                  NONE => NONE
                | SOME s =>
                    (case parseBoolStr s of
                       SOME b => SOME b
                     | NONE => raise CodecError ("Invalid visible attribute '" ^ s ^ "' on <VirtualCubeMeasure>"))
            in
              vcMeasures := (cnOpt, mName, visOpt) :: (!vcMeasures)
            end
        | "calculatedmember" =>
            calcMembers := parseCalcMemberEl (ctx, ch) :: (!calcMembers)
        | "namedset" =>
            namedSets := parseNamedSetEl (ctx, ch) :: (!namedSets)
        | "perspective" =>
            perspectives := parsePerspectiveEl (ctx, ch) :: (!perspectives)
        | "perspectives" =>
            List.app
              (fn p => if elLocalLower p = "perspective" then perspectives := parsePerspectiveEl (ctx, p) :: (!perspectives) else ())
              (childElements ch)
        | "mdxscript" =>
            mdxScript := SOME (elementText ch)
        | _ => ()

      val () = List.app handleChild (childElements vcEl)

      val measureGroups =
        if not (List.null allMgEls) then
          List.map (fn mg => parseMeasureGroupEl (ctx, sharedDims, vcName, mg)) allMgEls
        else
          let
            val usagesRev = List.rev (!cubeUsages)
            val dimsList = List.rev (!vcDims)
            val measList = List.rev (!vcMeasures)
            val usedCubeNames =
              if not (List.null usagesRev) then usagesRev
              else
                let
                  fun addUnique (cn, (seen, acc)) =
                    let val low = lowerAscii cn
                    in
                      if StringSet.member (seen, low) then (seen, acc)
                      else (StringSet.add (seen, low), (cn, false) :: acc)
                    end
                  val (s1, a1) =
                    List.foldl (fn ((SOME cn, _), st) => addUnique (cn, st) | ((NONE, _), st) => st)
                      (StringSet.empty, []) dimsList
                  val (_, a2) =
                    List.foldl (fn ((SOME cn, _, _), st) => addUnique (cn, st) | ((NONE, _, _), st) => st)
                      (s1, a1) measList
                in
                  List.rev a2
                end

            fun buildForCube (cn : string, ign : bool) : CubeSchema.measure_group list =
              case StringMap.find (cubesByName, lowerAscii cn) of
                NONE => raise CodecError (ctx ^ " references unknown <Cube> '" ^ cn ^ "'")
              | SOME srcCube =>
                  let
                    val cnLow = lowerAscii cn
                    val wantDim = fn (du : CubeSchema.dim_usage) =>
                      List.exists
                        (fn (cOpt, dn) =>
                           let val dl = lowerAscii (trimAscii dn)
                           in
                             (case cOpt of NONE => true | SOME c => lowerAscii c = cnLow)
                             andalso (lowerAscii (#roleName du) = dl orelse lowerAscii (#dimName du) = dl)
                           end)
                        dimsList
                    fun findMeasSpec (m : CubeSchema.measure_def) =
                      List.find
                        (fn (cOpt, mn, _) =>
                           let val ml = lowerAscii (stripMeasuresPrefix mn)
                           in
                             (case cOpt of NONE => true | SOME c => lowerAscii c = cnLow)
                             andalso lowerAscii (#name m) = ml
                           end)
                        measList
                  in
                    List.map
                      (fn mg =>
                         let
                           val filteredDims =
                             if List.null dimsList then #dimUsages mg
                             else List.filter wantDim (#dimUsages mg)
                           val filteredMeasures =
                             if List.null measList then #measures mg
                             else
                               List.mapPartial
                                 (fn m =>
                                    case findMeasSpec m of
                                      NONE => NONE
                                    | SOME (_, _, visOpt) =>
                                        SOME {
                                          name = #name m,
                                          sourceCol = #sourceCol m,
                                          aggKind = #aggKind m,
                                          precision = #precision m,
                                          formatString = #formatString m,
                                          visible = Option.getOpt (visOpt, #visible m),
                                          timeDim = #timeDim m,
                                          accountDim = #accountDim m,
                                          nonEmptyBehavior = #nonEmptyBehavior m,
                                          description = #description m
                                        })
                                 (#measures mg)
                         in
                           {
                             name = #name mg,
                             factTable = #factTable mg,
                             dimUsages = filteredDims,
                             measures = filteredMeasures,
                             ignoreUnrelatedDims = ign orelse #ignoreUnrelatedDims mg
                           }
                         end)
                      (#measureGroups srcCube)
                  end
          in
            List.concat (List.map buildForCube usedCubeNames)
          end
    in
      {
        name = vcName,
        description = description,
        measureGroups = measureGroups,
        calcMembers = List.rev (!calcMembers),
        namedSets = List.rev (!namedSets),
        mdxScript = !mdxScript,
        perspectives = List.rev (!perspectives),
        defaultMeasure = defaultMeasure,
        defaultDialect = defaultDialect
      }
    end

  fun rejectUnexpandedEntities (e : Xml.element) : unit =
    List.app
      (fn Xml.UnexpandedEntity nm =>
            raise CodecError ("Unexpanded XML entity '&" ^ nm ^ ";' is not permitted in Mondrian schema")
        | Xml.Element ch => rejectUnexpandedEntities ch
        | _ => ())
      (#children e)

  fun fromMondrianDoc (doc : Xml.document) : CubeSchema.catalog_def =
    let
      val root = #root doc
      val () = rejectUnexpandedEntities root
      val () =
        if elLocalLower root <> "schema" then
          raise CodecError ("Expected root element <Schema>, got <" ^ elLocalName root ^ ">")
        else ()
      val schemaName = reqAttr ("document root", root, "name")
      val children = childElements root

      (* Pass 1: collect shared <Dimension>s and validate <Role>s *)
      val sharedDims =
        List.foldl
          (fn (ch, acc) =>
             case elLocalLower ch of
               "dimension" =>
                 let val (nm, info) = parseDimensionEl ("<Schema>", ch)
                 in StringMap.insert (acc, lowerAscii nm, info) end
             | "role" => (parseRoleEl ch; acc)
             | _ => acc)
          StringMap.empty
          children

      (* Pass 2a: parse all <Cube>s first so <VirtualCube>s can reference them regardless of order *)
      val cubesByName =
        List.foldl
          (fn (ch, acc) =>
             if elLocalLower ch = "cube" then
               let val c = parseCubeEl (sharedDims, ch)
               in StringMap.insert (acc, lowerAscii (#name c), c) end
             else acc)
          StringMap.empty
          children

      (* Pass 2b: assemble catalog cubes in document order *)
      val cubes =
        List.mapPartial
          (fn ch =>
             case elLocalLower ch of
               "cube" =>
                 let val c = parseCubeEl (sharedDims, ch)
                 in SOME c end
             | "virtualcube" =>
                 SOME (parseVirtualCubeEl (sharedDims, cubesByName, ch))
             | _ => NONE)
          children
    in
      {name = schemaName, cubes = cubes}
    end

  fun fromMondrianXmlWith (limits : CubeVal.limits) (xml : string) : CubeSchema.catalog_def =
    let
      val maxBytes = #maxSchemaBytes limits
      val () =
        if String.size xml > maxBytes then
          raise CodecError ("Mondrian XML payload (" ^ Int.toString (String.size xml) ^
                            " bytes) exceeds maxSchemaBytes (" ^ Int.toString maxBytes ^ ")")
        else ()
      val xlimits : XmlConfig.limits = {
        maxInputBytes = SOME maxBytes,
        maxElementDepth = SOME (#maxXmlDepth limits),
        maxEntityDepth = #maxEntityDepth XmlConfig.defaultLimits,
        maxEntityExpansions = #maxEntityExpansions XmlConfig.defaultLimits,
        maxExpandedBytes = SOME maxBytes,
        maxAttributes = #maxAttributes XmlConfig.defaultLimits,
        maxTokenBytes = SOME maxBytes,
        maxDtdStates = #maxDtdStates XmlConfig.defaultLimits
      }
      val cfg = XmlConfig.withLimits xlimits (XmlConfig.withResolver XmlConfig.Deny XmlConfig.default)
      val doc =
        Xml.parseWith cfg xml
        handle XmlPos.XmlError e => raise CodecError (XmlPos.formatError e)
    in
      fromMondrianDoc doc
    end

  fun fromMondrianXml (xml : string) : CubeSchema.catalog_def =
    fromMondrianXmlWith CubeVal.defaultLimits xml

  (* ---- Mondrian XML Emission ---- *)

  fun optAttr (k : string, SOME v) = [XmlBuild.attr (k, v)]
    | optAttr (_, NONE) = []

  fun optNonEmptyAttr (k : string, v : string) =
    if v = "" then [] else [XmlBuild.attr (k, v)]

  fun boolAttr (k : string, b : bool) =
    XmlBuild.attr (k, if b then "true" else "false")

  fun intStr (n : int) : string = tildeToMinus (Int.toString n)

  fun splitTwoBracketSegs (u : string) : (string * string) option =
    let
      val t = trimAscii u
      val n = String.size t
    in
      if n < 5 orelse String.sub (t, 0) <> #"[" orelse String.sub (t, n - 1) <> #"]" then NONE
      else
        let
          fun scanSeg (i, acc) =
            if i >= n then NONE
            else if String.sub (t, i) = #"]" then
              if i + 1 < n andalso String.sub (t, i + 1) = #"]" then
                scanSeg (i + 2, #"]" :: acc)
              else
                SOME (String.implode (List.rev acc), i + 1)
            else
              scanSeg (i + 1, String.sub (t, i) :: acc)
        in
          case scanSeg (1, []) of
            SOME (d, after1) =>
              if after1 + 2 <= n
                 andalso String.sub (t, after1) = #"."
                 andalso String.sub (t, after1 + 1) = #"["
              then
                case scanSeg (after1 + 2, []) of
                  SOME (m, after2) =>
                    if after2 = n then SOME (d, m) else NONE
                | NONE => NONE
              else NONE
          | NONE => NONE
        end
    end

  fun emitDimUsage (du : CubeSchema.dim_usage) : Xml.node =
    let
      val attrs =
        [XmlBuild.attr ("name", #roleName du),
         XmlBuild.attr ("source", #dimName du),
         XmlBuild.attr ("foreignKey", #factKeyCol du)]
        @ optNonEmptyAttr ("dimKey", #dimKeyCol du)
        @ (if #degenerate du then [XmlBuild.attr ("degenerate", "true")] else [])
      val sfNodes =
        List.map
          (fn sj =>
             XmlBuild.node
               (XmlBuild.el "SnowflakeJoin"
                  [XmlBuild.attr ("tableName", #tableName sj),
                   XmlBuild.attr ("leftKey", #leftKey sj),
                   XmlBuild.attr ("rightKey", #rightKey sj)]
                  []))
          (#snowflake du)
    in
      XmlBuild.node (XmlBuild.el "DimensionUsage" attrs sfNodes)
    end

  fun emitMeasure (m : CubeSchema.measure_def) : Xml.node =
    let
      val acctRulesAttr =
        case #aggKind m of
          CubeSchema.AggByAccount f => optAttr ("accountRules", accountRulesToString f)
        | _ => []
      val precAttr =
        case #precision m of
          CubeSchema.PrecReal => []
        | p => [XmlBuild.attr ("precision", precisionToString p)]
      val nebAttr =
        case #nonEmptyBehavior m of
          [] => []
        | xs => [XmlBuild.attr ("nonEmptyBehavior", String.concatWith "," xs)]
      val attrs =
        [XmlBuild.attr ("name", #name m)]
        @ optNonEmptyAttr ("column", #sourceCol m)
        @ [XmlBuild.attr ("aggregator", aggKindToString (#aggKind m))]
        @ precAttr
        @ optAttr ("formatString", #formatString m)
        @ [boolAttr ("visible", #visible m)]
        @ optAttr ("timeDim", #timeDim m)
        @ optAttr ("accountDim", #accountDim m)
        @ nebAttr
        @ optNonEmptyAttr ("description", #description m)
        @ acctRulesAttr
    in
      XmlBuild.node (XmlBuild.el "Measure" attrs [])
    end

  fun emitCalcMember (cm : CubeSchema.calc_member_def) : Xml.node =
    let
      val u = #uniqueName cm
      val (dimNm, memNm, needUniqueAttr) =
        case splitTwoBracketSegs u of
          SOME (d, m) =>
            if "[" ^ d ^ "].[" ^ m ^ "]" = u then (d, m, false)
            else (d, m, true)
        | NONE => ("Measures", u, true)
      val attrs =
        [XmlBuild.attr ("name", memNm),
         XmlBuild.attr ("dimension", dimNm)]
        @ (if needUniqueAttr then [XmlBuild.attr ("uniqueName", u)] else [])
        @ [XmlBuild.attr ("formula", #formulaMdx cm),
           boolAttr ("visible", #visible cm)]
      val propNodes =
        (case #formatString cm of
           SOME f =>
             [XmlBuild.node
                (XmlBuild.el "CalculatedMemberProperty"
                   [XmlBuild.attr ("name", "FORMAT_STRING"),
                    XmlBuild.attr ("value", f)]
                   [])]
         | NONE => [])
        @ (if #solveOrder cm <> 0 then
             [XmlBuild.node
                (XmlBuild.el "CalculatedMemberProperty"
                   [XmlBuild.attr ("name", "SOLVE_ORDER"),
                    XmlBuild.attr ("value", intStr (#solveOrder cm))]
                   [])]
           else [])
    in
      XmlBuild.node (XmlBuild.el "CalculatedMember" attrs propNodes)
    end

  fun emitNamedSet (ns : CubeSchema.named_set_def) : Xml.node =
    XmlBuild.node
      (XmlBuild.el "NamedSet"
         [XmlBuild.attr ("name", #name ns),
          XmlBuild.attr ("formula", #formulaMdx ns)]
         [])

  fun emitPerspective (p : CubeSchema.perspective_def) : Xml.node =
    let
      val children =
        List.map (fn m => XmlBuild.node (XmlBuild.el "MeasureRef" [XmlBuild.attr ("name", m)] [])) (#measures p)
        @ List.map (fn d => XmlBuild.node (XmlBuild.el "DimensionRef" [XmlBuild.attr ("name", d)] [])) (#dimensions p)
        @ List.map (fn s => XmlBuild.node (XmlBuild.el "NamedSetRef" [XmlBuild.attr ("name", s)] [])) (#namedSets p)
    in
      XmlBuild.node (XmlBuild.el "Perspective" [XmlBuild.attr ("name", #name p)] children)
    end

  fun emitMeasureGroup (mg : CubeSchema.measure_group) : Xml.node =
    let
      val attrs =
        [XmlBuild.attr ("name", #name mg),
         XmlBuild.attr ("factTable", #factTable mg)]
        @ (if #ignoreUnrelatedDims mg then [XmlBuild.attr ("ignoreUnrelatedDimensions", "true")] else [])
      val children =
        [XmlBuild.node (XmlBuild.el "Table" [XmlBuild.attr ("name", #factTable mg)] [])]
        @ List.map emitDimUsage (#dimUsages mg)
        @ List.map emitMeasure (#measures mg)
    in
      XmlBuild.node (XmlBuild.el "MeasureGroup" attrs children)
    end

  fun emitCube (cube : CubeSchema.cube_def) : Xml.node =
    let
      val commonAttrs =
        [XmlBuild.attr ("name", #name cube)]
        @ optNonEmptyAttr ("description", #description cube)
        @ optAttr ("defaultMeasure", #defaultMeasure cube)
        @ (case #defaultDialect cube of
             CubeSchema.DialectSsas => []
           | CubeSchema.DialectMondrian3 => [XmlBuild.attr ("defaultDialect", "mondrian3")])
      val commonTailNodes =
        List.map emitCalcMember (#calcMembers cube)
        @ List.map emitNamedSet (#namedSets cube)
        @ List.map emitPerspective (#perspectives cube)
        @ (case #mdxScript cube of
             SOME s => [XmlBuild.node (XmlBuild.el "MdxScript" [] [XmlBuild.txt s])]
           | NONE => [])
    in
      case #measureGroups cube of
        [mg] =>
          let
            val mgNameAttr =
              if #name mg <> #name cube then [XmlBuild.attr ("measureGroupName", #name mg)]
              else []
            val ignAttr =
              if #ignoreUnrelatedDims mg then [XmlBuild.attr ("ignoreUnrelatedDimensions", "true")]
              else []
            val bodyNodes =
              [XmlBuild.node (XmlBuild.el "Table" [XmlBuild.attr ("name", #factTable mg)] [])]
              @ List.map emitDimUsage (#dimUsages mg)
              @ List.map emitMeasure (#measures mg)
              @ commonTailNodes
          in
            XmlBuild.node (XmlBuild.el "Cube" (commonAttrs @ mgNameAttr @ ignAttr) bodyNodes)
          end
      | mgs =>
          let
            val bodyNodes =
              List.map emitMeasureGroup mgs
              @ commonTailNodes
          in
            XmlBuild.node (XmlBuild.el "VirtualCube" commonAttrs bodyNodes)
          end
    end

  fun toMondrianDoc (cat : CubeSchema.catalog_def) : Xml.document =
    (let
       val cubeNodes = List.map emitCube (#cubes cat)
       val root = XmlBuild.el "Schema" [XmlBuild.attr ("name", #name cat)] cubeNodes
     in
       XmlBuild.doc root
     end)
    handle XmlPos.XmlError e => raise CodecError (XmlPos.formatError e)

  fun toMondrianXml (cat : CubeSchema.catalog_def) : string =
    Xml.pretty 100 (toMondrianDoc cat)

  (* ---- JSON Schema Codec (`lib/json`) ---- *)

  fun jsonExpectObj (ctx : string, v : Json.value) : (string * Json.value) list =
    case Json.toObject v of
      SOME ms => ms
    | NONE => raise CodecError ("Expected JSON object for " ^ ctx)

  fun jsonReqField (ctx : string, obj : Json.value, key : string) : Json.value =
    case Json.getField (key, obj) of
      SOME v => v
    | NONE => raise CodecError ("Missing required JSON field '" ^ key ^ "' in " ^ ctx)

  fun jsonReqString (ctx : string, obj : Json.value, key : string) : string =
    let val v = jsonReqField (ctx, obj, key)
    in
      case Json.toStringVal v of
        SOME s => s
      | NONE => raise CodecError ("Expected JSON string for '" ^ key ^ "' in " ^ ctx)
    end

  fun jsonOptString (ctx : string, obj : Json.value, key : string) : string option =
    case Json.getField (key, obj) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME v =>
        case Json.toStringVal v of
          SOME s => SOME s
        | NONE => raise CodecError ("Expected JSON string or null for '" ^ key ^ "' in " ^ ctx)

  fun jsonDefString (ctx : string, obj : Json.value, key : string, def : string) : string =
    case Json.getField (key, obj) of
      NONE => def
    | SOME v =>
        case Json.toStringVal v of
          SOME s => s
        | NONE => raise CodecError ("Expected JSON string for '" ^ key ^ "' in " ^ ctx)

  fun jsonDefBool (ctx : string, obj : Json.value, key : string, def : bool) : bool =
    case Json.getField (key, obj) of
      NONE => def
    | SOME v =>
        case Json.toBool v of
          SOME b => b
        | NONE => raise CodecError ("Expected JSON boolean for '" ^ key ^ "' in " ^ ctx)

  fun jsonDefInt (ctx : string, obj : Json.value, key : string, def : int) : int =
    case Json.getField (key, obj) of
      NONE => def
    | SOME v =>
        case Json.toInt v of
          SOME n => n
        | NONE => raise CodecError ("Expected JSON integer for '" ^ key ^ "' in " ^ ctx)

  fun jsonStringList (ctx : string, v : Json.value) : string list =
    case Json.toArray v of
      NONE => raise CodecError ("Expected JSON array of strings for " ^ ctx)
    | SOME xs =>
        List.map
          (fn item =>
             case Json.toStringVal item of
               SOME s => s
             | NONE => raise CodecError ("Expected JSON string element in " ^ ctx))
          xs

  fun jsonDefStringList (ctx : string, obj : Json.value, key : string) : string list =
    case Json.getField (key, obj) of
      NONE => []
    | SOME v => jsonStringList (ctx ^ "." ^ key, v)

  fun jsonListField (ctx : string, obj : Json.value, key : string, req : bool) : Json.value list =
    case Json.getField (key, obj) of
      NONE =>
        if req then raise CodecError ("Missing required JSON array '" ^ key ^ "' in " ^ ctx)
        else []
    | SOME v =>
        case Json.toArray v of
          SOME xs => xs
        | NONE => raise CodecError ("Expected JSON array for '" ^ key ^ "' in " ^ ctx)

  fun aggKindFromJson (ctx : string, v : Json.value) : CubeSchema.agg_kind =
    case Json.toStringVal v of
      SOME s => aggKindFromString true s
    | NONE =>
        case Json.toObject v of
          SOME _ =>
            let
              val mapObj =
                case Json.getField ("byAccount", v) of
                  SOME inner => inner
                | NONE => raise CodecError ("Expected 'byAccount' object for aggKind in " ^ ctx)
              val ms = jsonExpectObj (ctx ^ ".byAccount", mapObj)
              val rules =
                List.map
                  (fn (k, av) =>
                     case Json.toStringVal av of
                       SOME asStr => (accountTypeFromString k, aggKindFromString false asStr)
                     | NONE => raise CodecError ("Expected string aggregator for account '" ^ k ^ "' in " ^ ctx))
                  ms
            in
              CubeSchema.AggByAccount (makeAccountMapFn rules)
            end
        | NONE => raise CodecError ("Expected string or {\"byAccount\": ...} for aggKind in " ^ ctx)

  fun aggKindToJson (k : CubeSchema.agg_kind) : Json.value =
    case k of
      CubeSchema.AggByAccount f =>
        Json.Object [
          ("byAccount",
           Json.Object
             (List.map (fn (nm, at) => (nm, Json.String (aggKindToString (f at)))) allAccountTypes))
        ]
    | _ => Json.String (aggKindToString k)

  fun snowflakeFromJson (ctx : string, v : Json.value) : CubeSchema.snowflake_join =
    let val _ = jsonExpectObj (ctx, v)
    in
      {
        tableName = jsonReqString (ctx, v, "tableName"),
        leftKey = jsonReqString (ctx, v, "leftKey"),
        rightKey = jsonReqString (ctx, v, "rightKey")
      }
    end

  fun snowflakeToJson (sj : CubeSchema.snowflake_join) : Json.value =
    Json.Object [
      ("tableName", Json.String (#tableName sj)),
      ("leftKey", Json.String (#leftKey sj)),
      ("rightKey", Json.String (#rightKey sj))
    ]

  fun dimUsageFromJson (ctx : string, v : Json.value) : CubeSchema.dim_usage =
    let
      val _ = jsonExpectObj (ctx, v)
      val degenerate = jsonDefBool (ctx, v, "degenerate", false)
      val dimKeyCol =
        case Json.getField ("dimKeyCol", v) of
          SOME dv =>
            (case Json.toStringVal dv of
               SOME s => s
             | NONE => raise CodecError ("Expected JSON string for 'dimKeyCol' in " ^ ctx))
        | NONE => if degenerate then "" else jsonReqString (ctx, v, "dimKeyCol")
      val sf = List.map (fn j => snowflakeFromJson (ctx ^ ".snowflake", j))
        (jsonListField (ctx, v, "snowflake", false))
    in
      {
        roleName = jsonReqString (ctx, v, "roleName"),
        dimName = jsonReqString (ctx, v, "dimName"),
        factKeyCol = jsonReqString (ctx, v, "factKeyCol"),
        dimKeyCol = dimKeyCol,
        snowflake = sf,
        degenerate = degenerate
      }
    end

  fun dimUsageToJson (du : CubeSchema.dim_usage) : Json.value =
    Json.Object [
      ("roleName", Json.String (#roleName du)),
      ("dimName", Json.String (#dimName du)),
      ("factKeyCol", Json.String (#factKeyCol du)),
      ("dimKeyCol", Json.String (#dimKeyCol du)),
      ("snowflake", Json.Array (List.map snowflakeToJson (#snowflake du))),
      ("degenerate", Json.Bool (#degenerate du))
    ]

  fun measureFromJson (ctx : string, v : Json.value) : CubeSchema.measure_def =
    let
      val _ = jsonExpectObj (ctx, v)
      val name = jsonReqString (ctx, v, "name")
      val sourceCol = jsonDefString (ctx, v, "sourceCol", "")
      val aggKind = aggKindFromJson (ctx ^ "." ^ name, jsonReqField (ctx, v, "aggKind"))
      val precision =
        case Json.getField ("precision", v) of
          NONE => CubeSchema.PrecReal
        | SOME pv =>
            case Json.toStringVal pv of
              SOME s => precisionFromString s
            | NONE => raise CodecError ("Expected JSON string for 'precision' in " ^ ctx)
      val formatString = jsonOptString (ctx, v, "formatString")
      val visible = jsonDefBool (ctx, v, "visible", true)
      val timeDim = jsonOptString (ctx, v, "timeDim")
      val accountDim = jsonOptString (ctx, v, "accountDim")
      val nonEmptyBehavior = jsonDefStringList (ctx, v, "nonEmptyBehavior")
      val description = jsonDefString (ctx, v, "description", "")
    in
      {
        name = name,
        sourceCol = sourceCol,
        aggKind = aggKind,
        precision = precision,
        formatString = formatString,
        visible = visible,
        timeDim = timeDim,
        accountDim = accountDim,
        nonEmptyBehavior = nonEmptyBehavior,
        description = description
      }
    end

  fun optStrJson (SOME s) = Json.String s
    | optStrJson NONE = Json.Null

  fun measureToJson (m : CubeSchema.measure_def) : Json.value =
    Json.Object [
      ("name", Json.String (#name m)),
      ("sourceCol", Json.String (#sourceCol m)),
      ("aggKind", aggKindToJson (#aggKind m)),
      ("precision", Json.String (precisionToString (#precision m))),
      ("formatString", optStrJson (#formatString m)),
      ("visible", Json.Bool (#visible m)),
      ("timeDim", optStrJson (#timeDim m)),
      ("accountDim", optStrJson (#accountDim m)),
      ("nonEmptyBehavior", Json.Array (List.map Json.String (#nonEmptyBehavior m))),
      ("description", Json.String (#description m))
    ]

  fun measureGroupFromJson (ctx : string, v : Json.value) : CubeSchema.measure_group =
    let
      val _ = jsonExpectObj (ctx, v)
      val name = jsonReqString (ctx, v, "name")
      val factTable = jsonReqString (ctx, v, "factTable")
      val dimUsages = List.map (fn d => dimUsageFromJson (ctx ^ ".dimUsages", d))
        (jsonListField (ctx, v, "dimUsages", false))
      val measures = List.map (fn m => measureFromJson (ctx ^ ".measures", m))
        (jsonListField (ctx, v, "measures", true))
      val ignoreUnrelatedDims = jsonDefBool (ctx, v, "ignoreUnrelatedDims", false)
    in
      {
        name = name,
        factTable = factTable,
        dimUsages = dimUsages,
        measures = measures,
        ignoreUnrelatedDims = ignoreUnrelatedDims
      }
    end

  fun measureGroupToJson (mg : CubeSchema.measure_group) : Json.value =
    Json.Object [
      ("name", Json.String (#name mg)),
      ("factTable", Json.String (#factTable mg)),
      ("dimUsages", Json.Array (List.map dimUsageToJson (#dimUsages mg))),
      ("measures", Json.Array (List.map measureToJson (#measures mg))),
      ("ignoreUnrelatedDims", Json.Bool (#ignoreUnrelatedDims mg))
    ]

  fun calcMemberFromJson (ctx : string, v : Json.value) : CubeSchema.calc_member_def =
    let val _ = jsonExpectObj (ctx, v)
    in
      {
        uniqueName = jsonReqString (ctx, v, "uniqueName"),
        formulaMdx = jsonReqString (ctx, v, "formulaMdx"),
        solveOrder = jsonDefInt (ctx, v, "solveOrder", 0),
        formatString = jsonOptString (ctx, v, "formatString"),
        visible = jsonDefBool (ctx, v, "visible", true)
      }
    end

  fun calcMemberToJson (cm : CubeSchema.calc_member_def) : Json.value =
    Json.Object [
      ("uniqueName", Json.String (#uniqueName cm)),
      ("formulaMdx", Json.String (#formulaMdx cm)),
      ("solveOrder", Json.int (#solveOrder cm)),
      ("formatString", optStrJson (#formatString cm)),
      ("visible", Json.Bool (#visible cm))
    ]

  fun namedSetFromJson (ctx : string, v : Json.value) : CubeSchema.named_set_def =
    let val _ = jsonExpectObj (ctx, v)
    in
      {
        name = jsonReqString (ctx, v, "name"),
        formulaMdx = jsonReqString (ctx, v, "formulaMdx")
      }
    end

  fun namedSetToJson (ns : CubeSchema.named_set_def) : Json.value =
    Json.Object [
      ("name", Json.String (#name ns)),
      ("formulaMdx", Json.String (#formulaMdx ns))
    ]

  fun perspectiveFromJson (ctx : string, v : Json.value) : CubeSchema.perspective_def =
    let val _ = jsonExpectObj (ctx, v)
    in
      {
        name = jsonReqString (ctx, v, "name"),
        measures = jsonDefStringList (ctx, v, "measures"),
        dimensions = jsonDefStringList (ctx, v, "dimensions"),
        namedSets = jsonDefStringList (ctx, v, "namedSets")
      }
    end

  fun perspectiveToJson (p : CubeSchema.perspective_def) : Json.value =
    Json.Object [
      ("name", Json.String (#name p)),
      ("measures", Json.Array (List.map Json.String (#measures p))),
      ("dimensions", Json.Array (List.map Json.String (#dimensions p))),
      ("namedSets", Json.Array (List.map Json.String (#namedSets p)))
    ]

  fun cubeFromJson (ctx : string, v : Json.value) : CubeSchema.cube_def =
    let
      val _ = jsonExpectObj (ctx, v)
      val name = jsonReqString (ctx, v, "name")
      val cctx = ctx ^ "[" ^ name ^ "]"
      val description = jsonDefString (cctx, v, "description", "")
      val measureGroups = List.map (fn mg => measureGroupFromJson (cctx ^ ".measureGroups", mg))
        (jsonListField (cctx, v, "measureGroups", true))
      val calcMembers = List.map (fn cm => calcMemberFromJson (cctx ^ ".calcMembers", cm))
        (jsonListField (cctx, v, "calcMembers", false))
      val namedSets = List.map (fn ns => namedSetFromJson (cctx ^ ".namedSets", ns))
        (jsonListField (cctx, v, "namedSets", false))
      val mdxScript = jsonOptString (cctx, v, "mdxScript")
      val perspectives = List.map (fn p => perspectiveFromJson (cctx ^ ".perspectives", p))
        (jsonListField (cctx, v, "perspectives", false))
      val defaultMeasure = jsonOptString (cctx, v, "defaultMeasure")
      val defaultDialect =
        case Json.getField ("defaultDialect", v) of
          NONE => CubeSchema.DialectSsas
        | SOME dv =>
            case Json.toStringVal dv of
              SOME s => dialectFromString s
            | NONE => raise CodecError ("Expected JSON string for 'defaultDialect' in " ^ cctx)
    in
      {
        name = name,
        description = description,
        measureGroups = measureGroups,
        calcMembers = calcMembers,
        namedSets = namedSets,
        mdxScript = mdxScript,
        perspectives = perspectives,
        defaultMeasure = defaultMeasure,
        defaultDialect = defaultDialect
      }
    end

  fun cubeToJson (c : CubeSchema.cube_def) : Json.value =
    Json.Object [
      ("name", Json.String (#name c)),
      ("description", Json.String (#description c)),
      ("measureGroups", Json.Array (List.map measureGroupToJson (#measureGroups c))),
      ("calcMembers", Json.Array (List.map calcMemberToJson (#calcMembers c))),
      ("namedSets", Json.Array (List.map namedSetToJson (#namedSets c))),
      ("mdxScript", optStrJson (#mdxScript c)),
      ("perspectives", Json.Array (List.map perspectiveToJson (#perspectives c))),
      ("defaultMeasure", optStrJson (#defaultMeasure c)),
      ("defaultDialect", Json.String (dialectToString (#defaultDialect c)))
    ]

  fun fromJson (v : Json.value) : CubeSchema.catalog_def =
    let
      val _ = jsonExpectObj ("catalog", v)
      val name = jsonReqString ("catalog", v, "name")
      val cubes = List.map (fn c => cubeFromJson ("catalog.cubes", c))
        (jsonListField ("catalog", v, "cubes", true))
    in
      {name = name, cubes = cubes}
    end

  fun fromJsonStringWith (limits : CubeVal.limits) (s : string) : CubeSchema.catalog_def =
    let
      val maxBytes = #maxSchemaBytes limits
      val () =
        if String.size s > maxBytes then
          raise CodecError ("Schema JSON payload (" ^ Int.toString (String.size s) ^
                            " bytes) exceeds maxSchemaBytes (" ^ Int.toString maxBytes ^ ")")
        else ()
      val jlimits : JsonConfig.limits = {
        maxDepth = SOME (#maxXmlDepth limits),
        maxStringBytes = SOME maxBytes,
        maxNumberBytes = #maxNumberBytes JsonConfig.defaultLimits,
        maxArrayItems = #maxArrayItems JsonConfig.defaultLimits,
        maxObjectMembers = #maxObjectMembers JsonConfig.defaultLimits,
        maxInputBytes = SOME maxBytes,
        maxPatchCopyNodes = #maxPatchCopyNodes JsonConfig.defaultLimits
      }
      val cfg = JsonConfig.withLimits jlimits JsonConfig.default
      val v =
        Json.parseWith cfg s
        handle JsonPos.JsonError e => raise CodecError (JsonPos.formatError e)
    in
      fromJson v
    end

  fun fromJsonString (s : string) : CubeSchema.catalog_def =
    fromJsonStringWith CubeVal.defaultLimits s

  fun toJson (cat : CubeSchema.catalog_def) : Json.value =
    Json.Object [
      ("name", Json.String (#name cat)),
      ("cubes", Json.Array (List.map cubeToJson (#cubes cat)))
    ]

  fun toJsonString (cat : CubeSchema.catalog_def) : string =
    Json.encodeIndented 2 (toJson cat)
end
