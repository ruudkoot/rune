(* file: lib/sqlite/sqlite_window.sml *)
(* Internal SQLite 3.45 window function evaluation: ROW_NUMBER, RANK, DENSE_RANK,
   NTILE, PERCENT_RANK, CUME_DIST, LAG, LEAD, FIRST_VALUE, LAST_VALUE,
   NTH_VALUE, aggregate window functions (COUNT, SUM, TOTAL, AVG, MIN, MAX,
   GROUP_CONCAT, STRING_AGG, JSON_GROUP_ARRAY, JSON_GROUP_OBJECT, plus custom
   aggregate/window UDF hooks with step/inverse/value/final and FILTER),
   ROWS/RANGE/GROUPS frames with UNBOUNDED/offset/CURRENT ROW bounds and
   EXCLUDE NO OTHERS/CURRENT ROW/GROUP/TIES, and named WINDOW inheritance with
   cycle detection. *)
structure SqliteWindow =
struct
  structure Q = SqliteSql

  exception WindowError of string

  type window_acc =
    {step : SqliteValue.value list -> unit,
     inverse : (SqliteValue.value list -> unit) option,
     value : (unit -> SqliteValue.value) option,
     final : unit -> SqliteValue.value}

  type agg_acc =
    {step : SqliteValue.value list -> unit,
     final : unit -> SqliteValue.value}

  type tagged_agg_acc =
    {step : (SqliteValue.value * bool) list -> unit,
     final : unit -> SqliteValue.value}

  type eval_ctx =
    {hooks : SqliteExpr.eval_hooks,
     mkRowEnv : SqliteValue.value vector -> SqliteExpr.env,
     mkWindow : (string -> (unit -> window_acc) option) option,
     mkAggregate : (string -> (unit -> agg_acc) option) option,
     mkAggregateWithSubtypes : (string -> (unit -> tagged_agg_acc) option) option,
     progressCheck : unit -> unit}

  fun norm (s : string) : string = Ascii.toLower s

  fun normVal (v : SqliteValue.value) : SqliteValue.value =
    case v of
      SqliteValue.Real r => if Real.isNan r then SqliteValue.Null else v
    | _ => v

  (* ====================================================================== *)
  (* Named WINDOW Resolution & Inheritance                                  *)
  (* ====================================================================== *)

  fun buildNamedMap (namedWindows : (string * Q.window_spec) list)
      : Q.window_spec StringMap.map =
    List.foldl (fn ((nm, spec), m) =>
      let val k = norm nm
      in
        case StringMap.find (m, k) of
          SOME _ => raise WindowError ("window " ^ nm ^ " is already defined")
        | NONE => StringMap.insert (m, k, spec)
      end) StringMap.empty namedWindows

  fun resolveSpecWithMap (namedMap : Q.window_spec StringMap.map,
                          visiting : StringSet.set,
                          Q.WindowSpec {baseName, partitionBy, orderBy, frame})
      : {partitionBy : Q.expr list,
         orderBy : Q.order_term list,
         frame : {frameUnit : Q.frame_unit,
                  start : Q.frame_bound,
                  finish : Q.frame_bound option,
                  exclude : Q.frame_exclude} option} =
    case baseName of
      NONE =>
        {partitionBy = partitionBy, orderBy = orderBy, frame = frame}
    | SOME bn =>
        let
          val bk = norm bn
        in
          if StringSet.member (visiting, bk) then
            raise WindowError ("window " ^ bn ^ " cannot reference itself")
          else
            case StringMap.find (namedMap, bk) of
              NONE => raise WindowError ("no such window: " ^ bn)
            | SOME baseSpec =>
                let
                  val base = resolveSpecWithMap (namedMap, StringSet.add (visiting, bk), baseSpec)
                  val () =
                    if not (List.null partitionBy) then
                      raise WindowError ("cannot override PARTITION clause of window: " ^ bn)
                    else ()
                  val () =
                    if not (List.null (#orderBy base)) andalso not (List.null orderBy) then
                      raise WindowError ("cannot override ORDER BY clause of window: " ^ bn)
                    else ()
                  val () =
                    if Option.isSome (#frame base) andalso Option.isSome frame then
                      raise WindowError ("cannot override frame specification of window: " ^ bn)
                    else ()
                in
                  {partitionBy = #partitionBy base,
                   orderBy = if List.null orderBy then #orderBy base else orderBy,
                   frame = case frame of NONE => #frame base | SOME _ => frame}
                end
        end

  fun resolveWindowSpecs (namedWindows : (string * Q.window_spec) list)
                         (ws : Q.window_spec) : Q.window_spec =
    let
      val nmap = buildNamedMap namedWindows
      val res = resolveSpecWithMap (nmap, StringSet.empty, ws)
    in
      Q.WindowSpec
        {baseName = NONE,
         partitionBy = #partitionBy res,
         orderBy = #orderBy res,
         frame = #frame res}
    end

  (* ====================================================================== *)
  (* Window Function Classification & Extraction                            *)
  (* ====================================================================== *)

  datatype win_fn_kind =
      WfRowNumber
    | WfRank
    | WfDenseRank
    | WfNtile
    | WfPercentRank
    | WfCumeDist
    | WfLag
    | WfLead
    | WfFirstValue
    | WfLastValue
    | WfNthValue
    | WfAgg of string

  fun classifyWinFn (name : string) : win_fn_kind =
    case norm name of
      "row_number" => WfRowNumber
    | "rank" => WfRank
    | "dense_rank" => WfDenseRank
    | "ntile" => WfNtile
    | "percent_rank" => WfPercentRank
    | "cume_dist" => WfCumeDist
    | "lag" => WfLag
    | "lead" => WfLead
    | "first_value" => WfFirstValue
    | "last_value" => WfLastValue
    | "nth_value" => WfNthValue
    | other => WfAgg other

  fun isNonAggWinKind (k : win_fn_kind) : bool =
    case k of
      WfAgg _ => false
    | _ => true

  fun exprContainsWindow (e : Q.expr) : bool =
    case e of
      Q.ELiteral _ => false
    | Q.EParam _ => false
    | Q.EColumn _ => false
    | Q.EUnary (_, x) => exprContainsWindow x
    | Q.EBinary (_, l, r) => exprContainsWindow l orelse exprContainsWindow r
    | Q.ECollate (x, _) => exprContainsWindow x
    | Q.EBetween {value, low, high, ...} =>
        exprContainsWindow value orelse exprContainsWindow low orelse exprContainsWindow high
    | Q.EInList {value, items, ...} =>
        exprContainsWindow value orelse List.exists exprContainsWindow items
    | Q.EInSelect {value, ...} => exprContainsWindow value
    | Q.EInTable {value, ...} => exprContainsWindow value
    | Q.ELike {value, pattern, escape, ...} =>
        exprContainsWindow value orelse exprContainsWindow pattern orelse
        (case escape of SOME es => exprContainsWindow es | NONE => false)
    | Q.EMatch {value, pattern, ...} =>
        exprContainsWindow value orelse exprContainsWindow pattern
    | Q.EIsNull {value, ...} => exprContainsWindow value
    | Q.ECast (x, _) => exprContainsWindow x
    | Q.ECase {operand, whens, elseExpr} =>
        (case operand of SOME x => exprContainsWindow x | NONE => false) orelse
        List.exists (fn (w, t) => exprContainsWindow w orelse exprContainsWindow t) whens orelse
        (case elseExpr of SOME x => exprContainsWindow x | NONE => false)
    | Q.ECall {args, filter, over, ...} =>
        Option.isSome over orelse
        List.exists exprContainsWindow args orelse
        (case filter of SOME f => exprContainsWindow f | NONE => false)
    | Q.ESubquery _ => false
    | Q.EExists _ => false
    | Q.ERaise _ => false
    | Q.ETuple xs => List.exists exprContainsWindow xs

  type resolved_win_spec =
    {partitionBy : Q.expr list,
     orderBy : Q.order_term list,
     frame : {frameUnit : Q.frame_unit,
              start : Q.frame_bound,
              finish : Q.frame_bound option,
              exclude : Q.frame_exclude} option}

  type win_call =
    {name : string,
     kind : win_fn_kind,
     args : Q.expr list,
     star : bool,
     filter : Q.expr option,
     spec : resolved_win_spec}

  fun validateWinCall (namedMap : Q.window_spec StringMap.map,
                       {name, distinct, args, star, filter, over} :
                       {name : string, distinct : bool, args : Q.expr list,
                        star : bool, filter : Q.expr option, over : Q.window_spec}) : win_call =
    let
      val () =
        if distinct then raise WindowError "DISTINCT is not supported for window functions"
        else ()
      val kind = classifyWinFn name
      val () =
        if isNonAggWinKind kind andalso Option.isSome filter then
          raise WindowError "FILTER clause may only be used with aggregate window functions"
        else ()
      val () =
        if List.exists exprContainsWindow args then
          raise WindowError ("misuse of window function " ^ name ^ "()")
        else ()
      val () =
        case filter of
          SOME f =>
            if exprContainsWindow f then
              raise WindowError ("misuse of window function " ^ name ^ "()")
            else ()
        | NONE => ()
      val spec = resolveSpecWithMap (namedMap, StringSet.empty, over)
      val () =
        if List.exists exprContainsWindow (#partitionBy spec) orelse
           List.exists (fn Q.OrderTerm {expr, ...} => exprContainsWindow expr) (#orderBy spec)
        then
          raise WindowError ("misuse of window function " ^ name ^ "()")
        else ()
      val nArgs = List.length args
      val () =
        case kind of
          WfRowNumber =>
            if star orelse nArgs <> 0 then
              raise WindowError "wrong number of arguments to function row_number()"
            else ()
        | WfRank =>
            if star orelse nArgs <> 0 then
              raise WindowError "wrong number of arguments to function rank()"
            else ()
        | WfDenseRank =>
            if star orelse nArgs <> 0 then
              raise WindowError "wrong number of arguments to function dense_rank()"
            else ()
        | WfPercentRank =>
            if star orelse nArgs <> 0 then
              raise WindowError "wrong number of arguments to function percent_rank()"
            else ()
        | WfCumeDist =>
            if star orelse nArgs <> 0 then
              raise WindowError "wrong number of arguments to function cume_dist()"
            else ()
        | WfNtile =>
            if star orelse nArgs <> 1 then
              raise WindowError "wrong number of arguments to function ntile()"
            else ()
        | WfLag =>
            if star orelse nArgs < 1 orelse nArgs > 3 then
              raise WindowError "wrong number of arguments to function lag()"
            else ()
        | WfLead =>
            if star orelse nArgs < 1 orelse nArgs > 3 then
              raise WindowError "wrong number of arguments to function lead()"
            else ()
        | WfFirstValue =>
            if star orelse nArgs <> 1 then
              raise WindowError "wrong number of arguments to function first_value()"
            else ()
        | WfLastValue =>
            if star orelse nArgs <> 1 then
              raise WindowError "wrong number of arguments to function last_value()"
            else ()
        | WfNthValue =>
            if star orelse nArgs <> 2 then
              raise WindowError "wrong number of arguments to function nth_value()"
            else ()
        | WfAgg _ => ()
    in
      {name = name, kind = kind, args = args, star = star, filter = filter, spec = spec}
    end

  fun extractWinCalls (namedMap : Q.window_spec StringMap.map, es : Q.expr list)
      : Q.expr list * win_call list =
    let
      val callsRev : win_call list ref = ref []
      val counter = ref 0
      fun rewrite e =
        case e of
          Q.ELiteral _ => e
        | Q.EParam _ => e
        | Q.EColumn _ => e
        | Q.EUnary (u, x) => Q.EUnary (u, rewrite x)
        | Q.EBinary (b, l, r) => Q.EBinary (b, rewrite l, rewrite r)
        | Q.ECollate (x, c) => Q.ECollate (rewrite x, c)
        | Q.EBetween {value, negated, low, high} =>
            Q.EBetween {value = rewrite value, negated = negated,
                        low = rewrite low, high = rewrite high}
        | Q.EInList {value, negated, items} =>
            Q.EInList {value = rewrite value, negated = negated,
                       items = List.map rewrite items}
        | Q.EInSelect {value, negated, query} =>
            Q.EInSelect {value = rewrite value, negated = negated, query = query}
        | Q.EInTable {value, negated, schema, table, args} =>
            Q.EInTable {value = rewrite value, negated = negated,
                        schema = schema, table = table, args = args}
        | Q.ELike {value, negated, pattern, escape, isGlob} =>
            Q.ELike {value = rewrite value, negated = negated,
                     pattern = rewrite pattern,
                     escape = Option.map rewrite escape, isGlob = isGlob}
        | Q.EMatch {value, negated, pattern, matchOp} =>
            Q.EMatch {value = rewrite value, negated = negated,
                      pattern = rewrite pattern, matchOp = matchOp}
        | Q.EIsNull {value, negated} =>
            Q.EIsNull {value = rewrite value, negated = negated}
        | Q.ECast (x, t) => Q.ECast (rewrite x, t)
        | Q.ECase {operand, whens, elseExpr} =>
            Q.ECase {operand = Option.map rewrite operand,
                     whens = List.map (fn (w, t) => (rewrite w, rewrite t)) whens,
                     elseExpr = Option.map rewrite elseExpr}
        | Q.ECall {name, distinct, args, star, filter, over = SOME ws} =>
            let
              val wc = validateWinCall (namedMap,
                {name = name, distinct = distinct, args = args,
                 star = star, filter = filter, over = ws})
              val idx = !counter
              val () = counter := idx + 1
              val () = callsRev := wc :: !callsRev
            in
              Q.EColumn {schema = NONE, table = SOME "__sqlite_win",
                         column = "__win_" ^ Int.toString idx}
            end
        | Q.ECall {name, distinct, args, star, filter, over = NONE} =>
            Q.ECall {name = name, distinct = distinct,
                     args = List.map rewrite args, star = star,
                     filter = Option.map rewrite filter, over = NONE}
        | Q.ESubquery _ => e
        | Q.EExists _ => e
        | Q.ERaise _ => e
        | Q.ETuple xs => Q.ETuple (List.map rewrite xs)
      val rewritten = List.map rewrite es
    in
      (rewritten, List.rev (!callsRev))
    end

  (* ====================================================================== *)
  (* Built-in Aggregate / Window Accumulators                               *)
  (* ====================================================================== *)

  fun valToJson (v : SqliteValue.value) : Json.value =
    case normVal v of
      SqliteValue.Null => Json.Null
    | SqliteValue.Int i => Json.Number (SqliteValue.toText (SqliteValue.Int i))
    | SqliteValue.Real r =>
        if not (Real.isFinite r) then
          if r < 0.0 then Json.Number "-9e999" else Json.Number "9e999"
        else Json.Number (SqliteValue.toText (SqliteValue.Real r))
    | SqliteValue.Text s => Json.String s
    | SqliteValue.Blob _ => raise WindowError "JSON cannot hold BLOB values"

  fun valToJsonTagged (v : SqliteValue.value, isJson : bool) : Json.value =
    if isJson then
      case normVal v of
        SqliteValue.Null => Json.Null
      | SqliteValue.Text s => (Json.decode s handle _ => Json.String s)
      | vn => valToJson vn
    else valToJson v

  fun makeJsonGroupArrayWindowTagged () :
      {step : (SqliteValue.value * bool) list -> unit,
       value : (unit -> SqliteValue.value) option,
       final : unit -> SqliteValue.value} =
    let
      val itemsRev : Json.value list ref = ref []
      fun getVal () =
        SqliteValue.Text (Json.encode (Json.Array (List.rev (!itemsRev))))
    in
      {step = fn vs =>
         (case vs of
            [(v, isJson)] => itemsRev := valToJsonTagged (v, isJson) :: !itemsRev
          | _ => raise WindowError "wrong number of arguments to function json_group_array()"),
       value = SOME getVal,
       final = getVal}
    end

  fun makeJsonGroupObjectWindowTagged () :
      {step : (SqliteValue.value * bool) list -> unit,
       value : (unit -> SqliteValue.value) option,
       final : unit -> SqliteValue.value} =
    let
      val pairsRev : (string * Json.value) list ref = ref []
      fun getVal () =
        SqliteValue.Text (Json.encode (Json.Object (List.rev (!pairsRev))))
    in
      {step = fn vs =>
         (case vs of
            [(kV, _), (vV, isJson)] =>
              (case normVal kV of
                 SqliteValue.Null => ()
               | SqliteValue.Blob _ =>
                   raise WindowError "json_group_object() labels must be TEXT"
               | kn =>
                   pairsRev := (SqliteValue.toText kn, valToJsonTagged (vV, isJson)) :: !pairsRev)
          | _ => raise WindowError "wrong number of arguments to function json_group_object()"),
       value = SOME getVal,
       final = getVal}
    end

  fun makeBuiltinWindowAcc (ctx : eval_ctx, name : string, star : bool) : window_acc =
    let
      val ln = norm name
      val hooks = #hooks ctx
      val customWinOpt =
        case #mkWindow ctx of
          SOME mk => mk name
        | NONE => NONE
    in
      case customWinOpt of
        SOME mkAcc => mkAcc ()
      | NONE =>
          let
            val customTaggedOpt =
              case #mkAggregateWithSubtypes ctx of
                SOME mk => mk name
              | NONE => NONE
          in
            case customTaggedOpt of
              SOME mkTagged =>
                let val tAcc = mkTagged ()
                in
                  {step = fn vs => (#step tAcc) (List.map (fn v => (v, false)) vs),
                   inverse = NONE,
                   value = NONE,
                   final = #final tAcc}
                end
            | NONE =>
                let
                  val customAggOpt =
                    case #mkAggregate ctx of
                      SOME mk => mk name
                    | NONE => NONE
                in
                  case customAggOpt of
                    SOME mkAgg =>
                      let val aAcc = mkAgg ()
                      in
                        {step = #step aAcc,
                         inverse = NONE,
                         value = NONE,
                         final = #final aAcc}
                      end
                  | NONE =>
                if ln = "count" andalso star then
                  let
                    val cnt = ref (0 : Int64.int)
                  in
                    {step = fn _ => cnt := !cnt + 1,
                     inverse = SOME (fn _ => cnt := !cnt - 1),
                     value = SOME (fn () => SqliteValue.Int (!cnt)),
                     final = fn () => SqliteValue.Int (!cnt)}
                  end
                else if ln = "count" then
                  let
                    val cnt = ref (0 : Int64.int)
                  in
                    {step = fn vs =>
                       (case vs of
                          v :: _ => if SqliteValue.isNull (normVal v) then () else cnt := !cnt + 1
                        | [] => ()),
                     inverse = SOME (fn vs =>
                       (case vs of
                          v :: _ => if SqliteValue.isNull (normVal v) then () else cnt := !cnt - 1
                        | [] => ())),
                     value = SOME (fn () => SqliteValue.Int (!cnt)),
                     final = fn () => SqliteValue.Int (!cnt)}
                  end
                else if ln = "sum" then
                  let
                    val nonNullCnt = ref 0
                    val intSum = ref (0 : Int64.int)
                    val isReal = ref false
                    val realSum = ref 0.0
                    fun addVal v =
                      case normVal v of
                        SqliteValue.Null => ()
                      | SqliteValue.Int i =>
                          (nonNullCnt := !nonNullCnt + 1;
                           if !isReal then realSum := !realSum + Real.fromLargeInt (Int64.toLarge i)
                           else
                             intSum := !intSum + i
                             handle Overflow => raise WindowError "integer overflow")
                      | SqliteValue.Real r =>
                          (nonNullCnt := !nonNullCnt + 1;
                           if not (!isReal) then
                             (isReal := true;
                              realSum := Real.fromLargeInt (Int64.toLarge (!intSum)) + r)
                           else realSum := !realSum + r)
                      | other =>
                          let val num = SqliteValue.applyAffinity (SqliteValue.AffinityNumeric, other)
                          in
                            case num of
                              SqliteValue.Int _ => addVal num
                            | SqliteValue.Real _ => addVal num
                            | _ => addVal (SqliteValue.Real (SqliteValue.toReal other))
                          end
                    fun getVal () =
                      if !nonNullCnt = 0 then SqliteValue.Null
                      else if !isReal then
                        if Real.isNan (!realSum) then SqliteValue.Null else SqliteValue.Real (!realSum)
                      else SqliteValue.Int (!intSum)
                  in
                    {step = fn vs => (case vs of v :: _ => addVal v | [] => ()),
                     inverse = NONE,
                     value = SOME getVal,
                     final = getVal}
                  end
                else if ln = "total" then
                  let
                    val sum = ref 0.0
                    fun addVal v =
                      case normVal v of
                        SqliteValue.Null => ()
                      | vn =>
                          let val r = SqliteValue.toReal vn
                          in if Real.isNan r then () else sum := !sum + r
                          end
                  in
                    {step = fn vs => (case vs of v :: _ => addVal v | [] => ()),
                     inverse = NONE,
                     value = SOME (fn () => SqliteValue.Real (!sum)),
                     final = fn () => SqliteValue.Real (!sum)}
                  end
                else if ln = "avg" then
                  let
                    val cnt = ref (0 : Int64.int)
                    val sum = ref 0.0
                    fun addVal v =
                      case normVal v of
                        SqliteValue.Null => ()
                      | vn =>
                          let val r = SqliteValue.toReal vn
                          in if Real.isNan r then () else (cnt := !cnt + 1; sum := !sum + r)
                          end
                    fun getVal () =
                      if !cnt = 0 then SqliteValue.Null
                      else SqliteValue.Real (!sum / Real.fromLargeInt (Int64.toLarge (!cnt)))
                  in
                    {step = fn vs => (case vs of v :: _ => addVal v | [] => ()),
                     inverse = NONE,
                     value = SOME getVal,
                     final = getVal}
                  end
                else if ln = "min" then
                  let
                    val best : SqliteValue.value option ref = ref NONE
                    val coll = #getCollation hooks "BINARY"
                  in
                    {step = fn vs =>
                       (case vs of
                          v :: _ =>
                            let val vn = normVal v
                            in
                              if SqliteValue.isNull vn then ()
                              else
                                case !best of
                                  NONE => best := SOME vn
                                | SOME b =>
                                    if SqliteValue.compareWith coll (vn, b) = LESS then best := SOME vn
                                    else ()
                            end
                        | [] => ()),
                     inverse = NONE,
                     value = SOME (fn () => Option.getOpt (!best, SqliteValue.Null)),
                     final = fn () => Option.getOpt (!best, SqliteValue.Null)}
                  end
                else if ln = "max" then
                  let
                    val best : SqliteValue.value option ref = ref NONE
                    val coll = #getCollation hooks "BINARY"
                  in
                    {step = fn vs =>
                       (case vs of
                          v :: _ =>
                            let val vn = normVal v
                            in
                              if SqliteValue.isNull vn then ()
                              else
                                case !best of
                                  NONE => best := SOME vn
                                | SOME b =>
                                    if SqliteValue.compareWith coll (vn, b) = GREATER then best := SOME vn
                                    else ()
                            end
                        | [] => ()),
                     inverse = NONE,
                     value = SOME (fn () => Option.getOpt (!best, SqliteValue.Null)),
                     final = fn () => Option.getOpt (!best, SqliteValue.Null)}
                  end
                else if ln = "group_concat" orelse ln = "string_agg" then
                  let
                    val itemsRev : string list ref = ref []
                    val sepRef = ref ","
                    fun getVal () =
                      if List.null (!itemsRev) then SqliteValue.Null
                      else SqliteValue.Text (String.concatWith (!sepRef) (List.rev (!itemsRev)))
                  in
                    {step = fn vs =>
                       (case vs of
                          [v] =>
                            let val vn = normVal v
                            in if SqliteValue.isNull vn then ()
                               else itemsRev := SqliteValue.toText vn :: !itemsRev
                            end
                        | [v, sepV] =>
                            let
                              val vn = normVal v
                              val sn = normVal sepV
                            in
                              if SqliteValue.isNull vn then ()
                              else
                                (sepRef := (if SqliteValue.isNull sn then "" else SqliteValue.toText sn);
                                 itemsRev := SqliteValue.toText vn :: !itemsRev)
                            end
                        | _ => raise WindowError ("wrong number of arguments to function " ^ name ^ "()")),
                     inverse = NONE,
                     value = SOME getVal,
                     final = getVal}
                  end
                else if ln = "json_group_array" then
                  let
                    val itemsRev : Json.value list ref = ref []
                    fun getVal () =
                      SqliteValue.Text (Json.encode (Json.Array (List.rev (!itemsRev))))
                  in
                    {step = fn vs =>
                       (case vs of
                          [v] => itemsRev := valToJson v :: !itemsRev
                        | _ => raise WindowError "wrong number of arguments to function json_group_array()"),
                     inverse = NONE,
                     value = SOME getVal,
                     final = getVal}
                  end
                else if ln = "json_group_object" then
                  let
                    val pairsRev : (string * Json.value) list ref = ref []
                    fun getVal () =
                      SqliteValue.Text (Json.encode (Json.Object (List.rev (!pairsRev))))
                  in
                    {step = fn vs =>
                       (case vs of
                          [kV, vV] =>
                            (case normVal kV of
                               SqliteValue.Null => ()
                             | SqliteValue.Blob _ =>
                                 raise WindowError "json_group_object() labels must be TEXT"
                             | kn =>
                                 pairsRev := (SqliteValue.toText kn, valToJson vV) :: !pairsRev)
                        | _ => raise WindowError "wrong number of arguments to function json_group_object()"),
                     inverse = NONE,
                     value = SOME getVal,
                     final = getVal}
                  end
                else
                  raise WindowError ("no such window function: " ^ name)
                end
          end
    end

  (* ====================================================================== *)
  (* Frame & Offset Parsing / Validation                                    *)
  (* ====================================================================== *)

  fun parseNonNegIntOffset (v : SqliteValue.value, isStart : bool) : int =
    let
      val which = if isStart then "starting" else "ending"
      val vn = normVal v
      fun bad () =
        raise WindowError ("frame " ^ which ^ " offset must be a non-negative integer")
    in
      case vn of
        SqliteValue.Int i =>
          if i < 0 then bad ()
          else Int64.toInt (Int64.min (i, 2147483647))
      | SqliteValue.Text s =>
          let
            val num = SqliteValue.applyAffinity (SqliteValue.AffinityNumeric, SqliteValue.Text s)
          in
            case num of
              SqliteValue.Int i =>
                if i < 0 then bad ()
                else Int64.toInt (Int64.min (i, 2147483647))
            | _ => bad ()
          end
      | _ => bad ()
    end

  fun parseNonNegNumOffset (v : SqliteValue.value, isStart : bool) : SqliteValue.value =
    let
      val which = if isStart then "starting" else "ending"
      val vn = normVal v
      fun bad () =
        raise WindowError ("frame " ^ which ^ " offset must be a non-negative number")
    in
      case vn of
        SqliteValue.Int i => if i < 0 then bad () else vn
      | SqliteValue.Real r => if r < 0.0 then bad () else vn
      | SqliteValue.Text s =>
          let val num = SqliteValue.applyAffinity (SqliteValue.AffinityNumeric, SqliteValue.Text s)
          in
            case num of
              SqliteValue.Int i => if i < 0 then bad () else num
            | SqliteValue.Real r => if r < 0.0 then bad () else num
            | _ => bad ()
          end
      | _ => bad ()
    end

  fun validateFrameSpec (orderLen : int,
                         frameOpt : {frameUnit : Q.frame_unit,
                                     start : Q.frame_bound,
                                     finish : Q.frame_bound option,
                                     exclude : Q.frame_exclude} option)
      : {frameUnit : Q.frame_unit,
         start : Q.frame_bound,
         finish : Q.frame_bound,
         exclude : Q.frame_exclude} =
    case frameOpt of
      NONE =>
        if orderLen = 0 then
          {frameUnit = Q.FrameRange,
           start = Q.UnboundedPreceding,
           finish = Q.UnboundedFollowing,
           exclude = Q.ExcludeNoOthers}
        else
          {frameUnit = Q.FrameRange,
           start = Q.UnboundedPreceding,
           finish = Q.CurrentRow,
           exclude = Q.ExcludeNoOthers}
    | SOME {frameUnit, start, finish, exclude} =>
        let
          val fin = Option.getOpt (finish, Q.CurrentRow)
          val () =
            case start of
              Q.UnboundedFollowing =>
                raise WindowError "frame start cannot be UNBOUNDED FOLLOWING"
            | _ => ()
          val () =
            case fin of
              Q.UnboundedPreceding =>
                raise WindowError "frame end cannot be UNBOUNDED PRECEDING"
            | _ => ()
          val () =
            case (start, fin) of
              (Q.CurrentRow, Q.Preceding _) =>
                raise WindowError "unsupported frame specification"
            | (Q.Following _, Q.Preceding _) =>
                raise WindowError "unsupported frame specification"
            | (Q.Following _, Q.CurrentRow) =>
                raise WindowError "unsupported frame specification"
            | _ => ()
          fun isOffsetBound (Q.Preceding _) = true
            | isOffsetBound (Q.Following _) = true
            | isOffsetBound _ = false
          val () =
            if frameUnit = Q.FrameRange andalso
               (isOffsetBound start orelse isOffsetBound fin) andalso
               orderLen <> 1
            then
              raise WindowError "RANGE with offset PRECEDING/FOLLOWING requires one ORDER BY expression"
            else ()
        in
          {frameUnit = frameUnit, start = start, finish = fin, exclude = exclude}
        end

  (* ====================================================================== *)
  (* Sorting, Partitioning & Evaluation                                     *)
  (* ====================================================================== *)

  fun exprCollationFor (hooks : SqliteExpr.eval_hooks, env : SqliteExpr.env, e : Q.expr)
      : SqliteValue.collation =
    let
      val cName = Option.getOpt (SqliteExpr.exprCollation (env, e), "BINARY")
    in
      #getCollation hooks cName
    end

  fun compareOrderKey (dir : Q.sort_order, nullsOrd : Q.nulls_order,
                       coll : SqliteValue.collation,
                       va : SqliteValue.value, vb : SqliteValue.value) : order =
    let
      val aNull = SqliteValue.isNull va
      val bNull = SqliteValue.isNull vb
    in
      if aNull andalso bNull then EQUAL
      else if aNull then
        case nullsOrd of Q.NullsFirst => LESS | Q.NullsLast => GREATER
      else if bNull then
        case nullsOrd of Q.NullsFirst => GREATER | Q.NullsLast => LESS
      else
        let val c = SqliteValue.compareWith coll (va, vb)
        in
          case dir of
            Q.Asc => c
          | Q.Desc => (case c of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL)
        end
    end

  fun isNumericVal (v : SqliteValue.value) : bool =
    case v of
      SqliteValue.Int _ => true
    | SqliteValue.Real _ => true
    | _ => false

  fun parsePositiveIntArg (v : SqliteValue.value, msg : string) : Int64.int =
    let val vn = normVal v
    in
      case vn of
        SqliteValue.Int i => if i >= 1 then i else raise WindowError msg
      | SqliteValue.Real _ => raise WindowError msg
      | SqliteValue.Text s =>
          (case SqliteValue.applyAffinity (SqliteValue.AffinityNumeric, SqliteValue.Text s) of
             SqliteValue.Int i => if i >= 1 then i else raise WindowError msg
           | _ => raise WindowError msg)
      | _ => raise WindowError msg
    end

  fun parseNtileArg (v : SqliteValue.value) : Int64.int =
    let
      val msg = "argument of ntile must be a positive integer"
      val vn = normVal v
    in
      case vn of
        SqliteValue.Null => raise WindowError msg
      | SqliteValue.Int i => if i >= 1 then i else raise WindowError msg
      | SqliteValue.Real r =>
          if not (Real.isFinite r) then raise WindowError msg
          else
            let val i = SqliteValue.toInt64 vn
            in if i >= 1 then i else raise WindowError msg
            end
      | SqliteValue.Text s =>
          (case SqliteValue.applyAffinity (SqliteValue.AffinityNumeric, SqliteValue.Text s) of
             SqliteValue.Int i => if i >= 1 then i else raise WindowError msg
           | SqliteValue.Real r =>
               if not (Real.isFinite r) then raise WindowError msg
               else
                 let val i = SqliteValue.toInt64 (SqliteValue.Real r)
                 in if i >= 1 then i else raise WindowError msg
                 end
           | _ => raise WindowError msg)
      | SqliteValue.Blob _ => raise WindowError msg
    end

  fun evalWindowQuery {ctx : eval_ctx,
                       namedWindows : (string * Q.window_spec) list,
                       exprs : Q.expr list,
                       rows : SqliteValue.value vector list}
      : SqliteValue.value vector list =
    let
      val namedMap = buildNamedMap namedWindows
      val (rewrittenExprs, winCalls) = extractWinCalls (namedMap, exprs)
      val rCount = List.length rows
    in
      if rCount = 0 then []
      else
        let
          val hooks = #hooks ctx
          val rowVec = Vector.fromList rows
          val rowEnvs = Vector.tabulate (rCount, fn r => (#mkRowEnv ctx) (Vector.sub (rowVec, r)))
          val sampleEnv = Vector.sub (rowEnvs, 0)
          val wCount = List.length winCalls
          val winResults =
            Array.tabulate (wCount, fn _ => Array.array (rCount, SqliteValue.Null))
          val lastOrderRef : int array option ref = ref NONE

          fun evalOneCall (wIdx : int, wc : win_call) : unit =
            let
              val () = #progressCheck ctx ()
              val spec = #spec wc
              val partExprs = Vector.fromList (#partitionBy spec)
              val nPart = Vector.length partExprs
              val partColls = Vector.tabulate (nPart, fn k =>
                exprCollationFor (hooks, sampleEnv, Vector.sub (partExprs, k)))

              val ordTerms = Vector.fromList (#orderBy spec)
              val nOrd = Vector.length ordTerms
              val ordSpecs = Vector.tabulate (nOrd, fn k =>
                let
                  val Q.OrderTerm {expr, order, nulls} = Vector.sub (ordTerms, k)
                  val nullsOrd =
                    Option.getOpt (nulls, case order of Q.Asc => Q.NullsFirst | Q.Desc => Q.NullsLast)
                  val coll = exprCollationFor (hooks, sampleEnv, expr)
                in
                  (expr, order, nullsOrd, coll)
                end)

              val partKeys = Vector.tabulate (rCount, fn r =>
                let val env = Vector.sub (rowEnvs, r)
                in
                  #progressCheck ctx ();
                  Vector.tabulate (nPart, fn k =>
                    normVal (SqliteExpr.eval hooks env (Vector.sub (partExprs, k))))
                end)

              val orderKeys = Vector.tabulate (rCount, fn r =>
                let val env = Vector.sub (rowEnvs, r)
                in
                  Vector.tabulate (nOrd, fn k =>
                    let val (e, _, _, _) = Vector.sub (ordSpecs, k)
                    in normVal (SqliteExpr.eval hooks env e)
                    end)
                end)

              fun cmpParts (r1 : int, r2 : int) : order =
                let
                  val p1 = Vector.sub (partKeys, r1)
                  val p2 = Vector.sub (partKeys, r2)
                  fun loop k =
                    if k >= nPart then EQUAL
                    else
                      let
                        val coll = Vector.sub (partColls, k)
                        val ord = SqliteValue.compareWith coll (Vector.sub (p1, k), Vector.sub (p2, k))
                      in
                        case ord of EQUAL => loop (k + 1) | _ => ord
                      end
                in
                  loop 0
                end

              fun cmpOrders (r1 : int, r2 : int) : order =
                let
                  val o1 = Vector.sub (orderKeys, r1)
                  val o2 = Vector.sub (orderKeys, r2)
                  fun loop k =
                    if k >= nOrd then EQUAL
                    else
                      let
                        val (_, dir, nullsOrd, coll) = Vector.sub (ordSpecs, k)
                        val ord = compareOrderKey (dir, nullsOrd, coll,
                                                   Vector.sub (o1, k), Vector.sub (o2, k))
                      in
                        case ord of EQUAL => loop (k + 1) | _ => ord
                      end
                in
                  loop 0
                end

              val sorted = Array.tabulate (rCount, fn i => i)
              val () =
                if nPart > 0 orelse nOrd > 0 then
                  ArraySort.sort (fn (r1, r2) =>
                    case cmpParts (r1, r2) of
                      EQUAL =>
                        (case cmpOrders (r1, r2) of
                           EQUAL => Int.compare (r1, r2)
                         | ord => ord)
                    | ord => ord) sorted
                else ()

              val () =
                if nPart > 0 orelse nOrd > 0 then lastOrderRef := SOME sorted
                else ()

              val outArr = Array.sub (winResults, wIdx)

              (* Partition range [pStart .. pEnd] *)
              fun evalPartition (pStart : int, pEnd : int) : unit =
                let
                  val m = pEnd - pStart + 1
                  (* Compute peer groups inside [pStart .. pEnd] *)
                  val gStartsBuf = DynArray.new (16, 0)
                  val gEndsBuf = DynArray.new (16, 0)
                  val groupOf = Array.array (m, 0)

                  fun buildPeerGroups (j : int, gStart : int, gId : int) =
                    if j >= m then
                      (DynArray.push (gStartsBuf, gStart);
                       DynArray.push (gEndsBuf, m - 1))
                    else
                      let
                        val prevOrig = Array.sub (sorted, pStart + j - 1)
                        val curOrig = Array.sub (sorted, pStart + j)
                      in
                        if cmpOrders (prevOrig, curOrig) = EQUAL then
                          (Array.update (groupOf, j, gId);
                           buildPeerGroups (j + 1, gStart, gId))
                        else
                          (DynArray.push (gStartsBuf, gStart);
                           DynArray.push (gEndsBuf, j - 1);
                           Array.update (groupOf, j, gId + 1);
                           buildPeerGroups (j + 1, j, gId + 1))
                      end
                  val () =
                    if m > 0 then
                      (Array.update (groupOf, 0, 0);
                       buildPeerGroups (1, 0, 0))
                    else ()
                  val gCount = DynArray.length gStartsBuf
                  val gStarts = DynArray.toVector gStartsBuf
                  val gEnds = DynArray.toVector gEndsBuf

                  fun setRes (j : int, v : SqliteValue.value) =
                    Array.update (outArr, Array.sub (sorted, pStart + j), normVal v)

                  fun rowEnvAt (j : int) = Vector.sub (rowEnvs, Array.sub (sorted, pStart + j))
                in
                  case #kind wc of
                    WfRowNumber =>
                      let
                        fun loop j =
                          if j >= m then ()
                          else (setRes (j, SqliteValue.Int (Int64.fromInt (j + 1))); loop (j + 1))
                      in
                        loop 0
                      end
                  | WfRank =>
                      let
                        fun loop j =
                          if j >= m then ()
                          else
                            let val gs = Vector.sub (gStarts, Array.sub (groupOf, j))
                            in setRes (j, SqliteValue.Int (Int64.fromInt (gs + 1)));
                               loop (j + 1)
                            end
                      in
                        loop 0
                      end
                  | WfDenseRank =>
                      let
                        fun loop j =
                          if j >= m then ()
                          else
                            (setRes (j, SqliteValue.Int (Int64.fromInt (Array.sub (groupOf, j) + 1)));
                             loop (j + 1))
                      in
                        loop 0
                      end
                  | WfNtile =>
                      let
                        val nExpr = List.hd (#args wc)
                        fun loop j =
                          if j >= m then ()
                          else
                            let
                              val n64 = parseNtileArg (SqliteExpr.eval hooks (rowEnvAt j) nExpr)
                              val b =
                                if n64 >= Int64.fromInt m then j + 1
                                else
                                  let
                                    val nInt = Int64.toInt n64
                                    val q = m div nInt
                                    val rem = m mod nInt
                                    val bigTotal = rem * (q + 1)
                                  in
                                    if j < bigTotal then (j div (q + 1)) + 1
                                    else rem + ((j - bigTotal) div q) + 1
                                  end
                            in
                              setRes (j, SqliteValue.Int (Int64.fromInt b));
                              loop (j + 1)
                            end
                      in
                        loop 0
                      end
                  | WfPercentRank =>
                      let
                        fun loop j =
                          if j >= m then ()
                          else
                            let
                              val pr =
                                if m <= 1 then 0.0
                                else
                                  let val gs = Vector.sub (gStarts, Array.sub (groupOf, j))
                                  in Real.fromInt gs / Real.fromInt (m - 1)
                                  end
                            in
                              setRes (j, SqliteValue.Real pr);
                              loop (j + 1)
                            end
                      in
                        loop 0
                      end
                  | WfCumeDist =>
                      let
                        fun loop j =
                          if j >= m then ()
                          else
                            let
                              val ge = Vector.sub (gEnds, Array.sub (groupOf, j))
                              val cd = Real.fromInt (ge + 1) / Real.fromInt m
                            in
                              setRes (j, SqliteValue.Real cd);
                              loop (j + 1)
                            end
                      in
                        loop 0
                      end
                  | WfLag =>
                      let
                        val args = #args wc
                        val expr0 = List.nth (args, 0)
                        val offExprOpt = if List.length args >= 2 then SOME (List.nth (args, 1)) else NONE
                        val defExprOpt = if List.length args >= 3 then SOME (List.nth (args, 2)) else NONE
                        val m64 = Int64.fromInt m
                        fun evalDefault env =
                          case defExprOpt of
                            NONE => SqliteValue.Null
                          | SOME de => SqliteExpr.eval hooks env de
                        fun loop j =
                          if j >= m then ()
                          else
                            let
                              val env = rowEnvAt j
                              val v =
                                case offExprOpt of
                                  NONE =>
                                    if j >= 1 then SqliteExpr.eval hooks (rowEnvAt (j - 1)) expr0
                                    else evalDefault env
                                | SOME oe =>
                                    let val ov = normVal (SqliteExpr.eval hooks env oe)
                                    in
                                      if SqliteValue.isNull ov then evalDefault env
                                      else
                                        let
                                          val off64 = SqliteValue.toInt64 ov
                                          val j64 = Int64.fromInt j
                                        in
                                          if off64 > j64 orelse off64 <= j64 - m64 then
                                            evalDefault env
                                          else
                                            let val target = Int64.toInt (j64 - off64)
                                            in
                                              if target >= 0 andalso target < m then
                                                SqliteExpr.eval hooks (rowEnvAt target) expr0
                                              else evalDefault env
                                            end
                                        end
                                    end
                            in
                              setRes (j, v);
                              loop (j + 1)
                            end
                      in
                        loop 0
                      end
                  | WfLead =>
                      let
                        val args = #args wc
                        val expr0 = List.nth (args, 0)
                        val offExprOpt = if List.length args >= 2 then SOME (List.nth (args, 1)) else NONE
                        val defExprOpt = if List.length args >= 3 then SOME (List.nth (args, 2)) else NONE
                        val m64 = Int64.fromInt m
                        fun evalDefault env =
                          case defExprOpt of
                            NONE => SqliteValue.Null
                          | SOME de => SqliteExpr.eval hooks env de
                        fun loop j =
                          if j >= m then ()
                          else
                            let
                              val env = rowEnvAt j
                              val v =
                                case offExprOpt of
                                  NONE =>
                                    if j + 1 < m then SqliteExpr.eval hooks (rowEnvAt (j + 1)) expr0
                                    else evalDefault env
                                | SOME oe =>
                                    let val ov = normVal (SqliteExpr.eval hooks env oe)
                                    in
                                      if SqliteValue.isNull ov then evalDefault env
                                      else
                                        let
                                          val off64 = SqliteValue.toInt64 ov
                                          val j64 = Int64.fromInt j
                                        in
                                          if off64 >= m64 - j64 orelse off64 < ~j64 then
                                            evalDefault env
                                          else
                                            let val target = Int64.toInt (j64 + off64)
                                            in
                                              if target >= 0 andalso target < m then
                                                SqliteExpr.eval hooks (rowEnvAt target) expr0
                                              else evalDefault env
                                            end
                                        end
                                    end
                            in
                              setRes (j, v);
                              loop (j + 1)
                            end
                      in
                        loop 0
                      end
                  | otherKind =>
                      (* Frame-based evaluation: FIRST_VALUE, LAST_VALUE, NTH_VALUE, Aggregates *)
                      let
                        val fSpec = validateFrameSpec (nOrd, #frame spec)
                        val frameUnit = #frameUnit fSpec
                        val startB = #start fSpec
                        val finishB = #finish fSpec
                        val excl = #exclude fSpec

                        fun isExcluded (j : int, k : int) : bool =
                          case excl of
                            Q.ExcludeNoOthers => false
                          | Q.ExcludeCurrentRow => k = j
                          | Q.ExcludeGroup =>
                              let val cg = Array.sub (groupOf, j)
                              in k >= Vector.sub (gStarts, cg) andalso k <= Vector.sub (gEnds, cg)
                              end
                          | Q.ExcludeTies =>
                              let val cg = Array.sub (groupOf, j)
                              in k <> j andalso k >= Vector.sub (gStarts, cg) andalso k <= Vector.sub (gEnds, cg)
                              end

                        fun rangeOffsetStart (j : int, curK : SqliteValue.value, off : SqliteValue.value,
                                              isPreceding : bool, dir : Q.sort_order,
                                              nullsOrd : Q.nulls_order, coll : SqliteValue.collation) : int =
                          if not (isNumericVal curK) then
                            Vector.sub (gStarts, Array.sub (groupOf, j))
                          else
                            let
                              val target =
                                case (dir, isPreceding) of
                                  (Q.Asc, true) => normVal (SqliteValue.sub (curK, off))
                                | (Q.Asc, false) => normVal (SqliteValue.add (curK, off))
                                | (Q.Desc, true) => normVal (SqliteValue.add (curK, off))
                                | (Q.Desc, false) => normVal (SqliteValue.sub (curK, off))
                              (* Binary search first k in [0..m-1] where orderKey[k] >= target in partition order *)
                              fun bsearch (lo, hi) =
                                if lo >= hi then lo
                                else
                                  let
                                    val mid = lo + (hi - lo) div 2
                                    val midK = Vector.sub (Vector.sub (orderKeys, Array.sub (sorted, pStart + mid)), 0)
                                    val c = compareOrderKey (dir, nullsOrd, coll, midK, target)
                                  in
                                    if c = LESS then bsearch (mid + 1, hi)
                                    else bsearch (lo, mid)
                                  end
                            in
                              if SqliteValue.isNull target then Vector.sub (gStarts, Array.sub (groupOf, j))
                              else bsearch (0, m)
                            end

                        fun rangeOffsetEnd (j : int, curK : SqliteValue.value, off : SqliteValue.value,
                                            isPreceding : bool, dir : Q.sort_order,
                                            nullsOrd : Q.nulls_order, coll : SqliteValue.collation) : int =
                          if not (isNumericVal curK) then
                            Vector.sub (gEnds, Array.sub (groupOf, j))
                          else
                            let
                              val target =
                                case (dir, isPreceding) of
                                  (Q.Asc, true) => normVal (SqliteValue.sub (curK, off))
                                | (Q.Asc, false) => normVal (SqliteValue.add (curK, off))
                                | (Q.Desc, true) => normVal (SqliteValue.add (curK, off))
                                | (Q.Desc, false) => normVal (SqliteValue.sub (curK, off))
                              (* Binary search last k in [0..m-1] where orderKey[k] <= target in partition order *)
                              fun bsearch (lo, hi) =
                                if lo >= hi then lo - 1
                                else
                                  let
                                    val mid = lo + (hi - lo) div 2
                                    val midK = Vector.sub (Vector.sub (orderKeys, Array.sub (sorted, pStart + mid)), 0)
                                    val c = compareOrderKey (dir, nullsOrd, coll, midK, target)
                                  in
                                    if c = GREATER then bsearch (lo, mid)
                                    else bsearch (mid + 1, hi)
                                  end
                            in
                              if SqliteValue.isNull target then Vector.sub (gEnds, Array.sub (groupOf, j))
                              else bsearch (0, m)
                            end

                        fun frameRangeFor (j : int) : int * int =
                          let
                            val env = rowEnvAt j
                            val cg = Array.sub (groupOf, j)
                          in
                            case frameUnit of
                              Q.FrameRows =>
                                let
                                  val loRaw =
                                    case startB of
                                      Q.UnboundedPreceding => 0
                                    | Q.Preceding e => j - parseNonNegIntOffset (SqliteExpr.eval hooks env e, true)
                                    | Q.CurrentRow => j
                                    | Q.Following e => j + parseNonNegIntOffset (SqliteExpr.eval hooks env e, true)
                                    | Q.UnboundedFollowing => m
                                  val hiRaw =
                                    case finishB of
                                      Q.UnboundedPreceding => ~1
                                    | Q.Preceding e => j - parseNonNegIntOffset (SqliteExpr.eval hooks env e, false)
                                    | Q.CurrentRow => j
                                    | Q.Following e => j + parseNonNegIntOffset (SqliteExpr.eval hooks env e, false)
                                    | Q.UnboundedFollowing => m - 1
                                in
                                  (Int.max (0, loRaw), Int.min (m - 1, hiRaw))
                                end
                            | Q.FrameGroups =>
                                let
                                  val sgRaw =
                                    case startB of
                                      Q.UnboundedPreceding => 0
                                    | Q.Preceding e => cg - parseNonNegIntOffset (SqliteExpr.eval hooks env e, true)
                                    | Q.CurrentRow => cg
                                    | Q.Following e => cg + parseNonNegIntOffset (SqliteExpr.eval hooks env e, true)
                                    | Q.UnboundedFollowing => gCount
                                  val fgRaw =
                                    case finishB of
                                      Q.UnboundedPreceding => ~1
                                    | Q.Preceding e => cg - parseNonNegIntOffset (SqliteExpr.eval hooks env e, false)
                                    | Q.CurrentRow => cg
                                    | Q.Following e => cg + parseNonNegIntOffset (SqliteExpr.eval hooks env e, false)
                                    | Q.UnboundedFollowing => gCount - 1
                                  val sg = Int.max (0, sgRaw)
                                  val fg = Int.min (gCount - 1, fgRaw)
                                in
                                  if sg > fg then (1, 0)
                                  else (Vector.sub (gStarts, sg), Vector.sub (gEnds, fg))
                                end
                            | Q.FrameRange =>
                                let
                                  val lo =
                                    case startB of
                                      Q.UnboundedPreceding => 0
                                    | Q.CurrentRow => Vector.sub (gStarts, cg)
                                    | Q.Preceding e =>
                                        let
                                          val off = parseNonNegNumOffset (SqliteExpr.eval hooks env e, true)
                                          val (_, dir, nullsOrd, coll) = Vector.sub (ordSpecs, 0)
                                          val curK = Vector.sub (Vector.sub (orderKeys, Array.sub (sorted, pStart + j)), 0)
                                        in
                                          rangeOffsetStart (j, curK, off, true, dir, nullsOrd, coll)
                                        end
                                    | Q.Following e =>
                                        let
                                          val off = parseNonNegNumOffset (SqliteExpr.eval hooks env e, true)
                                          val (_, dir, nullsOrd, coll) = Vector.sub (ordSpecs, 0)
                                          val curK = Vector.sub (Vector.sub (orderKeys, Array.sub (sorted, pStart + j)), 0)
                                        in
                                          rangeOffsetStart (j, curK, off, false, dir, nullsOrd, coll)
                                        end
                                    | Q.UnboundedFollowing => m
                                  val hi =
                                    case finishB of
                                      Q.UnboundedFollowing => m - 1
                                    | Q.CurrentRow => Vector.sub (gEnds, cg)
                                    | Q.Preceding e =>
                                        let
                                          val off = parseNonNegNumOffset (SqliteExpr.eval hooks env e, false)
                                          val (_, dir, nullsOrd, coll) = Vector.sub (ordSpecs, 0)
                                          val curK = Vector.sub (Vector.sub (orderKeys, Array.sub (sorted, pStart + j)), 0)
                                        in
                                          rangeOffsetEnd (j, curK, off, true, dir, nullsOrd, coll)
                                        end
                                    | Q.Following e =>
                                        let
                                          val off = parseNonNegNumOffset (SqliteExpr.eval hooks env e, false)
                                          val (_, dir, nullsOrd, coll) = Vector.sub (ordSpecs, 0)
                                          val curK = Vector.sub (Vector.sub (orderKeys, Array.sub (sorted, pStart + j)), 0)
                                        in
                                          rangeOffsetEnd (j, curK, off, false, dir, nullsOrd, coll)
                                        end
                                    | Q.UnboundedPreceding => ~1
                                in
                                  (lo, hi)
                                end
                          end
                      in
                        case otherKind of
                          WfFirstValue =>
                            let
                              val e0 = List.hd (#args wc)
                              fun loop j =
                                if j >= m then ()
                                else
                                  let
                                    val (lo, hi) = frameRangeFor j
                                    fun findFirst k =
                                      if k > hi then SqliteValue.Null
                                      else if isExcluded (j, k) then findFirst (k + 1)
                                      else SqliteExpr.eval hooks (rowEnvAt k) e0
                                  in
                                    setRes (j, findFirst lo);
                                    loop (j + 1)
                                  end
                            in
                              loop 0
                            end
                        | WfLastValue =>
                            let
                              val e0 = List.hd (#args wc)
                              fun loop j =
                                if j >= m then ()
                                else
                                  let
                                    val (lo, hi) = frameRangeFor j
                                    fun findLast k =
                                      if k < lo then SqliteValue.Null
                                      else if isExcluded (j, k) then findLast (k - 1)
                                      else SqliteExpr.eval hooks (rowEnvAt k) e0
                                  in
                                    setRes (j, findLast hi);
                                    loop (j + 1)
                                  end
                            in
                              loop 0
                            end
                        | WfNthValue =>
                            let
                              val e0 = List.nth (#args wc, 0)
                              val nExpr = List.nth (#args wc, 1)
                              val msg = "second argument to nth_value must be a positive integer"
                              fun loop j =
                                if j >= m then ()
                                else
                                  let
                                    val n64 = parsePositiveIntArg (SqliteExpr.eval hooks (rowEnvAt j) nExpr, msg)
                                    val (lo, hi) = frameRangeFor j
                                    fun findNth (k, rem : Int64.int) =
                                      if k > hi then SqliteValue.Null
                                      else if isExcluded (j, k) then findNth (k + 1, rem)
                                      else if rem = 1 then SqliteExpr.eval hooks (rowEnvAt k) e0
                                      else findNth (k + 1, rem - 1)
                                  in
                                    setRes (j, findNth (lo, n64));
                                    loop (j + 1)
                                  end
                            in
                              loop 0
                            end
                        | WfAgg _ =>
                            let
                              val ln = norm (#name wc)
                              val passFilter =
                                case #filter wc of
                                  NONE => Vector.tabulate (m, fn _ => true)
                                | SOME fExpr =>
                                    Vector.tabulate (m, fn k => SqliteExpr.isTrue hooks (rowEnvAt k) fExpr)
                              val hasCustomWin =
                                case #mkWindow ctx of
                                  SOME mk => Option.isSome (mk (#name wc))
                                | NONE => false
                              val mkTaggedWinOpt :
                                  (unit -> {step : (SqliteValue.value * bool) list -> unit,
                                            value : (unit -> SqliteValue.value) option,
                                            final : unit -> SqliteValue.value}) option =
                                if hasCustomWin then NONE
                                else
                                  case (case #mkAggregateWithSubtypes ctx of
                                          SOME mk => mk (#name wc)
                                        | NONE => NONE) of
                                    SOME mkT => SOME (fn () =>
                                      let val a = mkT ()
                                      in {step = #step a, value = NONE, final = #final a}
                                      end)
                                  | NONE =>
                                      let
                                        val hasCustomAgg =
                                          case #mkAggregate ctx of
                                            SOME mk => Option.isSome (mk (#name wc))
                                          | NONE => false
                                      in
                                        if hasCustomAgg then NONE
                                        else if ln = "json_group_array" then
                                          SOME makeJsonGroupArrayWindowTagged
                                        else if ln = "json_group_object" then
                                          SOME makeJsonGroupObjectWindowTagged
                                        else NONE
                                      end
                            in
                              case mkTaggedWinOpt of
                                SOME mkTaggedWin =>
                                  let
                                    val evaledTagged =
                                      Vector.tabulate (m, fn k =>
                                        if not (Vector.sub (passFilter, k)) then []
                                        else if #star wc then []
                                        else List.map (SqliteExpr.evalWithSubtypes hooks (rowEnvAt k)) (#args wc))
                                    val probeT = mkTaggedWin ()
                                    val isMonoUnb =
                                      (case startB of Q.UnboundedPreceding => true | _ => false) andalso
                                      excl = Q.ExcludeNoOthers andalso
                                      Option.isSome (#value probeT) andalso
                                      (case finishB of
                                         Q.UnboundedFollowing => true
                                       | Q.CurrentRow => true
                                       | _ => false)
                                  in
                                    if isMonoUnb then
                                      let
                                        val valFn = Option.valOf (#value probeT)
                                        val curHi = ref ~1
                                        fun stepMono j =
                                          if j >= m then ()
                                          else
                                            let
                                              val () = #progressCheck ctx ()
                                              val (_, hi) = frameRangeFor j
                                              fun adv k =
                                                if k > hi then ()
                                                else
                                                  (if Vector.sub (passFilter, k) then
                                                     (#step probeT) (Vector.sub (evaledTagged, k))
                                                   else ();
                                                   adv (k + 1))
                                              val () = adv (!curHi + 1)
                                              val () = if hi > !curHi then curHi := hi else ()
                                              val res = if j = m - 1 then (#final probeT) () else valFn ()
                                            in
                                              setRes (j, res);
                                              stepMono (j + 1)
                                            end
                                      in
                                        stepMono 0
                                      end
                                    else
                                      let
                                        fun stepPerRow j =
                                          if j >= m then ()
                                          else
                                            let
                                              val () = #progressCheck ctx ()
                                              val (lo, hi) = frameRangeFor j
                                              val acc = mkTaggedWin ()
                                              fun feed k =
                                                if k > hi then ()
                                                else
                                                  (if Vector.sub (passFilter, k) andalso not (isExcluded (j, k)) then
                                                     (#step acc) (Vector.sub (evaledTagged, k))
                                                   else ();
                                                   feed (k + 1))
                                              val () = feed lo
                                            in
                                              setRes (j, (#final acc) ());
                                              stepPerRow (j + 1)
                                            end
                                      in
                                        stepPerRow 0
                                      end
                                  end
                              | NONE =>
                            let
                              val evaledArgs =
                                Vector.tabulate (m, fn k =>
                                  if not (Vector.sub (passFilter, k)) then []
                                  else if #star wc then []
                                  else List.map (SqliteExpr.eval hooks (rowEnvAt k)) (#args wc))
                              val probeAcc = makeBuiltinWindowAcc (ctx, #name wc, #star wc)
                              val hasInverse = Option.isSome (#inverse probeAcc) andalso Option.isSome (#value probeAcc)
                              val isMonotonicUnbounded =
                                (case startB of Q.UnboundedPreceding => true | _ => false) andalso
                                excl = Q.ExcludeNoOthers andalso
                                Option.isSome (#value probeAcc) andalso
                                (case finishB of
                                   Q.UnboundedFollowing => true
                                 | Q.CurrentRow => true
                                 | _ => false)
                            in
                              if hasInverse then
                                let
                                  val invFn = Option.valOf (#inverse probeAcc)
                                  val valFn = Option.valOf (#value probeAcc)
                                  val active = Array.array (m, false)
                                  fun updateRange (lo : int, hi : int, j : int) =
                                    let
                                      fun setActive (k : int, want : bool) =
                                        let val cur = Array.sub (active, k)
                                        in
                                          if cur = want then ()
                                          else if want then
                                            (Array.update (active, k, true);
                                             (#step probeAcc) (Vector.sub (evaledArgs, k)))
                                          else
                                            (Array.update (active, k, false);
                                             invFn (Vector.sub (evaledArgs, k)))
                                        end
                                      fun loopOff (k : int) =
                                        if k >= m then ()
                                        else
                                          let
                                            val want =
                                              k >= lo andalso k <= hi andalso
                                              Vector.sub (passFilter, k) andalso
                                              not (isExcluded (j, k))
                                          in
                                            setActive (k, want);
                                            loopOff (k + 1)
                                          end
                                    in
                                      (* Track incremental range when ExcludeNoOthers *)
                                      loopOff 0
                                    end
                                  val prevLo = ref 0
                                  val prevHi = ref ~1
                                  fun stepSliding (j : int) =
                                    if j >= m then ()
                                    else
                                      let
                                        val () = #progressCheck ctx ()
                                        val (lo, hi) = frameRangeFor j
                                        val () =
                                          if excl = Q.ExcludeNoOthers then
                                            let
                                              val pL = !prevLo
                                              val pH = !prevHi
                                              fun dropRange (a, b) =
                                                if a > b then ()
                                                else
                                                  let fun lp k =
                                                        if k > b then ()
                                                        else
                                                          (if Array.sub (active, k) then
                                                             (Array.update (active, k, false);
                                                              invFn (Vector.sub (evaledArgs, k)))
                                                           else ();
                                                           lp (k + 1))
                                                  in lp a
                                                  end
                                              fun addRange (a, b) =
                                                if a > b then ()
                                                else
                                                  let fun lp k =
                                                        if k > b then ()
                                                        else
                                                          (if Vector.sub (passFilter, k) andalso not (Array.sub (active, k)) then
                                                             (Array.update (active, k, true);
                                                              (#step probeAcc) (Vector.sub (evaledArgs, k)))
                                                           else ();
                                                           lp (k + 1))
                                                  in lp a
                                                  end
                                            in
                                              if pL > pH then
                                                addRange (lo, hi)
                                              else if lo > hi then
                                                dropRange (pL, pH)
                                              else if hi < pL orelse lo > pH then
                                                (dropRange (pL, pH); addRange (lo, hi))
                                              else
                                                (if pL < lo then dropRange (pL, lo - 1) else ();
                                                 if hi < pH then dropRange (hi + 1, pH) else ();
                                                 if lo < pL then addRange (lo, pL - 1) else ();
                                                 if pH < hi then addRange (pH + 1, hi) else ());
                                              prevLo := lo;
                                              prevHi := hi
                                            end
                                          else
                                            updateRange (lo, hi, j)
                                        val res =
                                          if j = m - 1 then (#final probeAcc) ()
                                          else valFn ()
                                      in
                                        setRes (j, res);
                                        stepSliding (j + 1)
                                      end
                                in
                                  stepSliding 0
                                end
                              else if isMonotonicUnbounded then
                                let
                                  val valFn = Option.valOf (#value probeAcc)
                                  val curHi = ref ~1
                                  fun stepMono j =
                                    if j >= m then ()
                                    else
                                      let
                                        val () = #progressCheck ctx ()
                                        val (_, hi) = frameRangeFor j
                                        fun adv k =
                                          if k > hi then ()
                                          else
                                            (if Vector.sub (passFilter, k) then
                                               (#step probeAcc) (Vector.sub (evaledArgs, k))
                                             else ();
                                             adv (k + 1))
                                        val () = adv (!curHi + 1)
                                        val () = if hi > !curHi then curHi := hi else ()
                                        val res = if j = m - 1 then (#final probeAcc) () else valFn ()
                                      in
                                        setRes (j, res);
                                        stepMono (j + 1)
                                      end
                                in
                                  stepMono 0
                                end
                              else
                                let
                                  fun stepPerRow j =
                                    if j >= m then ()
                                    else
                                      let
                                        val () = #progressCheck ctx ()
                                        val (lo, hi) = frameRangeFor j
                                        val acc = makeBuiltinWindowAcc (ctx, #name wc, #star wc)
                                        fun feed k =
                                          if k > hi then ()
                                          else
                                            (if Vector.sub (passFilter, k) andalso not (isExcluded (j, k)) then
                                               (#step acc) (Vector.sub (evaledArgs, k))
                                             else ();
                                             feed (k + 1))
                                        val () = feed lo
                                      in
                                        setRes (j, (#final acc) ());
                                        stepPerRow (j + 1)
                                      end
                                in
                                  stepPerRow 0
                                end
                            end
                            end
                        | _ => ()
                      end
                end

              fun scanPartitions (i : int, pStart : int) : unit =
                if i >= rCount then
                  evalPartition (pStart, rCount - 1)
                else if cmpParts (Array.sub (sorted, pStart), Array.sub (sorted, i)) = EQUAL then
                  scanPartitions (i + 1, pStart)
                else
                  (evalPartition (pStart, i - 1);
                   scanPartitions (i + 1, i))
            in
              scanPartitions (1, 0)
            end

          val () =
            let
              fun lp (_, []) = ()
                | lp (i, wc :: rest) = (evalOneCall (i, wc); lp (i + 1, rest))
            in
              lp (0, winCalls)
            end

          fun withWinEnv (origIdx : int) : SqliteExpr.env =
            let
              val SqliteExpr.Env baseEnv = Vector.sub (rowEnvs, origIdx)
              fun lookupWin ({schema = NONE, table = SOME "__sqlite_win", column} : SqliteExpr.col_ref) =
                    if String.isPrefix "__win_" column then
                      let val numS = String.extract (column, 6, NONE)
                      in
                        case Int.fromString numS of
                          SOME wi =>
                            if wi >= 0 andalso wi < wCount then
                              SOME (Array.sub (Array.sub (winResults, wi), origIdx))
                            else NONE
                        | NONE => NONE
                      end
                    else NONE
                | lookupWin _ = NONE
            in
              SqliteExpr.Env
                {lookupCol = fn cr =>
                   (case lookupWin cr of
                      SOME v => SOME v
                    | NONE => #lookupCol baseEnv cr),
                 lookupAffinity = #lookupAffinity baseEnv,
                 lookupCollation = #lookupCollation baseEnv,
                 caseSensitiveLike = #caseSensitiveLike baseEnv,
                 outer = #outer baseEnv}
            end

          val emitOrder =
            case !lastOrderRef of
              SOME arr => List.tabulate (rCount, fn i => Array.sub (arr, i))
            | NONE => List.tabulate (rCount, fn i => i)
          val rewVec = Vector.fromList rewrittenExprs
          val nOut = Vector.length rewVec
        in
          List.map (fn origIdx =>
            let val env = withWinEnv origIdx
            in
              #progressCheck ctx ();
              Vector.tabulate (nOut, fn i => SqliteExpr.eval hooks env (Vector.sub (rewVec, i)))
            end) emitOrder
        end
    end
end
