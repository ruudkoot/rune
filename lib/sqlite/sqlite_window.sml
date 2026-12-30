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

  val norm = SqliteUtil.norm

  val normVal = SqliteUtil.normVal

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
                    if Option.isSome (#frame base) andalso
                       (Option.isSome frame orelse not (List.null orderBy))
                    then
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
                        schema = schema, table = table,
                        args = Option.map (List.map rewrite) args}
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

  val valToJson = SqliteUtil.valToJson WindowError
  val valToJsonTagged = SqliteUtil.valToJsonTagged WindowError

  fun maxLenLimitOf (hooks : SqliteExpr.eval_hooks) : int option =
    case #getLimits hooks of
      NONE => NONE
    | SOME f => #maxLength (f ())

  fun checkWindowLenLimit (maxLenOpt : int option, n : int) : unit =
    case maxLenOpt of
      NONE => ()
    | SOME lim =>
        if n > lim then raise WindowError "string or blob too big"
        else ()

  fun makeJsonGroupArrayWindowTagged (maxLenOpt : int option) () :
      {step : (SqliteValue.value * bool) list -> unit,
       value : (unit -> SqliteValue.value) option,
       final : unit -> SqliteValue.value} =
    let
      val itemsRev : Json.value list ref = ref []
      val minBytes = ref 2
      fun getVal () =
        let val s = Json.encode (Json.Array (List.rev (!itemsRev)))
        in
          checkWindowLenLimit (maxLenOpt, String.size s);
          SqliteValue.Text s
        end
    in
      {step = fn vs =>
         (case vs of
            [(v, isJson)] =>
              let
                val jv = valToJsonTagged (v, isJson)
                val nextMin = !minBytes + (if List.null (!itemsRev) then 1 else 2)
              in
                checkWindowLenLimit (maxLenOpt, nextMin);
                minBytes := nextMin;
                itemsRev := jv :: !itemsRev
              end
          | _ => raise WindowError "wrong number of arguments to function json_group_array()"),
       value = SOME getVal,
       final = getVal}
    end

  fun makeJsonGroupObjectWindowTagged (maxLenOpt : int option) () :
      {step : (SqliteValue.value * bool) list -> unit,
       value : (unit -> SqliteValue.value) option,
       final : unit -> SqliteValue.value} =
    let
      val pairsRev : (string * Json.value) list ref = ref []
      val minBytes = ref 2
      fun getVal () =
        let val s = Json.encode (Json.Object (List.rev (!pairsRev)))
        in
          checkWindowLenLimit (maxLenOpt, String.size s);
          SqliteValue.Text s
        end
    in
      {step = fn vs =>
         (case vs of
            [(kV, _), (vV, isJson)] =>
              (case normVal kV of
                 SqliteValue.Null => ()
               | SqliteValue.Blob _ =>
                   raise WindowError "json_group_object() labels must be TEXT"
               | kn =>
                   let
                     val ks = SqliteValue.toText kn
                     val jv = valToJsonTagged (vV, isJson)
                     val nextMin = !minBytes + String.size ks + 4
                   in
                     checkWindowLenLimit (maxLenOpt, nextMin);
                     minBytes := nextMin;
                     pairsRev := (ks, jv) :: !pairsRev
                   end)
          | _ => raise WindowError "wrong number of arguments to function json_group_object()"),
       value = SOME getVal,
       final = getVal}
    end

  fun isBuiltinWinAggName (ln : string) : bool =
    ln = "count" orelse ln = "sum" orelse ln = "total" orelse ln = "avg" orelse
    ln = "min" orelse ln = "max" orelse ln = "group_concat" orelse ln = "string_agg" orelse
    ln = "json_group_array" orelse ln = "json_group_object"

  fun makeBuiltinWindowAcc (ctx : eval_ctx, name : string, star : bool, argCount : int,
                            argColl : SqliteValue.collation) : window_acc =
    let
      val ln = norm name
      val hooks = #hooks ctx
      val maxLenOpt = maxLenLimitOf hooks
      val customWinOpt =
        case #mkWindow ctx of
          SOME mk => mk name
        | NONE => NONE
    in
      case customWinOpt of
        SOME mkAcc => mkAcc ()
      | NONE =>
          if ln = "count" then
            if star orelse argCount = 0 then
              let
                val cnt = ref (0 : Int64.int)
              in
                {step = fn _ => cnt := !cnt + 1,
                 inverse = SOME (fn _ => cnt := !cnt - 1),
                 value = SOME (fn () => SqliteValue.Int (!cnt)),
                 final = fn () => SqliteValue.Int (!cnt)}
              end
            else if argCount = 1 then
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
            else
              raise WindowError "wrong number of arguments to function count()"
          else if ln = "sum" then
            if star orelse argCount <> 1 then
              raise WindowError "wrong number of arguments to function sum()"
            else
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
            if star orelse argCount <> 1 then
              raise WindowError "wrong number of arguments to function total()"
            else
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
            if star orelse argCount <> 1 then
              raise WindowError "wrong number of arguments to function avg()"
            else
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
            if star orelse argCount <> 1 then
              raise WindowError "wrong number of arguments to function min()"
            else
              let
                val best : SqliteValue.value option ref = ref NONE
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
                                if SqliteValue.compareWith argColl (vn, b) = LESS then best := SOME vn
                                else ()
                        end
                    | [] => ()),
                 inverse = NONE,
                 value = SOME (fn () => Option.getOpt (!best, SqliteValue.Null)),
                 final = fn () => Option.getOpt (!best, SqliteValue.Null)}
              end
          else if ln = "max" then
            if star orelse argCount <> 1 then
              raise WindowError "wrong number of arguments to function max()"
            else
              let
                val best : SqliteValue.value option ref = ref NONE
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
                                if SqliteValue.compareWith argColl (vn, b) = GREATER then best := SOME vn
                                else ()
                        end
                    | [] => ()),
                 inverse = NONE,
                 value = SOME (fn () => Option.getOpt (!best, SqliteValue.Null)),
                 final = fn () => Option.getOpt (!best, SqliteValue.Null)}
              end
          else if ln = "group_concat" orelse ln = "string_agg" then
            if star orelse
               (ln = "string_agg" andalso argCount <> 2) orelse
               (ln = "group_concat" andalso argCount <> 1 andalso argCount <> 2)
            then
              raise WindowError ("wrong number of arguments to function " ^ name ^ "()")
            else
              let
                val buf = CharBuf.new 64
                val hasAny = ref false
                fun appendItem (sep : string, txt : string) : unit =
                  let
                    val extra = (if !hasAny then String.size sep else 0) + String.size txt
                  in
                    checkWindowLenLimit (maxLenOpt, CharBuf.length buf + extra);
                    if !hasAny then CharBuf.pushString (buf, sep) else hasAny := true;
                    CharBuf.pushString (buf, txt)
                  end
                fun getVal () =
                  if not (!hasAny) then SqliteValue.Null
                  else
                    let val s = CharBuf.toString buf
                    in
                      checkWindowLenLimit (maxLenOpt, String.size s);
                      SqliteValue.Text s
                    end
              in
                {step = fn vs =>
                   (case vs of
                      [v] =>
                        let val vn = normVal v
                        in if SqliteValue.isNull vn then ()
                           else appendItem (",", SqliteValue.toText vn)
                        end
                    | [v, sepV] =>
                        let
                          val vn = normVal v
                          val sn = normVal sepV
                        in
                          if SqliteValue.isNull vn then ()
                          else
                            let val sep = if SqliteValue.isNull sn then "" else SqliteValue.toText sn
                            in appendItem (sep, SqliteValue.toText vn)
                            end
                        end
                    | _ => raise WindowError ("wrong number of arguments to function " ^ name ^ "()")),
                 inverse = NONE,
                 value = SOME getVal,
                 final = getVal}
              end
          else if ln = "json_group_array" then
            let
              val tAcc = makeJsonGroupArrayWindowTagged maxLenOpt ()
            in
              {step = fn vs => (#step tAcc) (List.map (fn v => (v, false)) vs),
               inverse = NONE,
               value = #value tAcc,
               final = #final tAcc}
            end
          else if ln = "json_group_object" then
            let
              val tAcc = makeJsonGroupObjectWindowTagged maxLenOpt ()
            in
              {step = fn vs => (#step tAcc) (List.map (fn v => (v, false)) vs),
               inverse = NONE,
               value = #value tAcc,
               final = #final tAcc}
            end
          else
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
                    | NONE => raise WindowError ("no such window function: " ^ name)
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
      fun exactIntFromReal (r : real) : int =
        if not (Real.isFinite r) orelse r < 0.0 orelse not (Real.== (Real.realTrunc r, r)) then
          bad ()
        else if r >= 2147483647.0 then 2147483647
        else Int.fromLarge (Real.toLargeInt IEEEReal.TO_ZERO r)
    in
      case vn of
        SqliteValue.Int i =>
          if i < 0 then bad ()
          else Int64.toInt (Int64.min (i, 2147483647))
      | SqliteValue.Real r => exactIntFromReal r
      | SqliteValue.Text s =>
          let
            val num = SqliteValue.applyAffinity (SqliteValue.AffinityNumeric, SqliteValue.Text s)
          in
            case num of
              SqliteValue.Int i =>
                if i < 0 then bad ()
                else Int64.toInt (Int64.min (i, 2147483647))
            | SqliteValue.Real r => exactIntFromReal r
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
    let
      val vn = normVal v
      fun exactPosFromReal (r : real) : Int64.int =
        if not (Real.isFinite r) orelse r < 1.0 orelse r >= 9223372036854775808.0 orelse
           not (Real.== (Real.realTrunc r, r))
        then raise WindowError msg
        else Int64.fromLarge (Real.toLargeInt IEEEReal.TO_ZERO r)
    in
      case vn of
        SqliteValue.Int i => if i >= 1 then i else raise WindowError msg
      | SqliteValue.Real r => exactPosFromReal r
      | SqliteValue.Text s =>
          (case SqliteValue.applyAffinity (SqliteValue.AffinityNumeric, SqliteValue.Text s) of
             SqliteValue.Int i => if i >= 1 then i else raise WindowError msg
           | SqliteValue.Real r => exactPosFromReal r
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
                        val (expr0, offExprOpt, defExprOpt) =
                          case #args wc of
                            [e0] => (e0, NONE, NONE)
                          | [e0, e1] => (e0, SOME e1, NONE)
                          | e0 :: e1 :: e2 :: _ => (e0, SOME e1, SOME e2)
                          | [] => raise WindowError "lag() requires at least 1 argument"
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
                        val (expr0, offExprOpt, defExprOpt) =
                          case #args wc of
                            [e0] => (e0, NONE, NONE)
                          | [e0, e1] => (e0, SOME e1, NONE)
                          | e0 :: e1 :: e2 :: _ => (e0, SOME e1, SOME e2)
                          | [] => raise WindowError "lead() requires at least 1 argument"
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
                              in
                                if SqliteValue.isNull target then Vector.sub (gStarts, Array.sub (groupOf, j))
                              else
                                BinarySearch.partitionPoint (fn mid =>
                                  let val midK = Vector.sub (Vector.sub (orderKeys, Array.sub (sorted, pStart + mid)), 0)
                                  in compareOrderKey (dir, nullsOrd, coll, midK, target) = LESS end) (0, m)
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
                              in
                                if SqliteValue.isNull target then Vector.sub (gEnds, Array.sub (groupOf, j))
                              else
                                BinarySearch.partitionPoint (fn mid =>
                                  let val midK = Vector.sub (Vector.sub (orderKeys, Array.sub (sorted, pStart + mid)), 0)
                                  in compareOrderKey (dir, nullsOrd, coll, midK, target) <> GREATER end) (0, m) - 1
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
                              val (e0, nExpr) =
                                case #args wc of
                                  e0 :: nExpr :: _ => (e0, nExpr)
                                | _ => raise WindowError "nth_value() requires 2 arguments"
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
                              val nArgs = List.length (#args wc)
                              val maxLenOpt = maxLenLimitOf hooks
                              val argColl =
                                case #args wc of
                                  arg0 :: _ => exprCollationFor (hooks, sampleEnv, arg0)
                                | [] => #getCollation hooks "BINARY"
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
                                else if ln = "json_group_array" then
                                  SOME (makeJsonGroupArrayWindowTagged maxLenOpt)
                                else if ln = "json_group_object" then
                                  SOME (makeJsonGroupObjectWindowTagged maxLenOpt)
                                else if isBuiltinWinAggName ln then NONE
                                else
                                  case (case #mkAggregateWithSubtypes ctx of
                                          SOME mk => mk (#name wc)
                                        | NONE => NONE) of
                                    SOME mkT => SOME (fn () =>
                                      let val a = mkT ()
                                      in {step = #step a, value = NONE, final = #final a}
                                      end)
                                  | NONE => NONE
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
                                    val isUnbStart =
                                      (case startB of Q.UnboundedPreceding => true | _ => false) andalso
                                      excl = Q.ExcludeNoOthers andalso
                                      Option.isSome (#value probeT)
                                  in
                                    if isUnbStart then
                                      let
                                        val accRef = ref probeT
                                        val curHi = ref ~1
                                        fun stepMono j =
                                          if j >= m then ()
                                          else
                                            let
                                              val () = #progressCheck ctx ()
                                              val (_, hiRaw) = frameRangeFor j
                                              val hi = Int.max (~1, hiRaw)
                                              val () =
                                                if hi < !curHi then
                                                  let
                                                    val fresh = mkTaggedWin ()
                                                    fun refeed k =
                                                      if k > hi then ()
                                                      else
                                                        (if Vector.sub (passFilter, k) then
                                                           (#step fresh) (Vector.sub (evaledTagged, k))
                                                         else ();
                                                         refeed (k + 1))
                                                  in
                                                    refeed 0;
                                                    accRef := fresh;
                                                    curHi := hi
                                                  end
                                                else
                                                  let
                                                    val acc = !accRef
                                                    fun adv k =
                                                      if k > hi then ()
                                                      else
                                                        (if Vector.sub (passFilter, k) then
                                                           (#step acc) (Vector.sub (evaledTagged, k))
                                                         else ();
                                                         adv (k + 1))
                                                  in
                                                    adv (!curHi + 1);
                                                    curHi := hi
                                                  end
                                              val acc = !accRef
                                              val valFn = Option.valOf (#value acc)
                                              val res = if j = m - 1 then (#final acc) () else valFn ()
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
                              val probeAcc = makeBuiltinWindowAcc (ctx, #name wc, #star wc, nArgs, argColl)
                              val hasInverse = Option.isSome (#inverse probeAcc) andalso Option.isSome (#value probeAcc)
                              val isUnbStart =
                                (case startB of Q.UnboundedPreceding => true | _ => false) andalso
                                excl = Q.ExcludeNoOthers andalso
                                Option.isSome (#value probeAcc)
                              val canUseSwag =
                                not hasCustomWin andalso
                                not hasInverse andalso
                                not isUnbStart andalso
                                excl = Q.ExcludeNoOthers andalso
                                (ln = "min" orelse ln = "max" orelse ln = "total" orelse
                                 ln = "avg" orelse ln = "sum")

                              fun evalSingleRowFallback (j : int, lo : int, hi : int) : SqliteValue.value =
                                let
                                  val acc = makeBuiltinWindowAcc (ctx, #name wc, #star wc, nArgs, argColl)
                                  fun feed k =
                                    if k > hi then ()
                                    else
                                      (if Vector.sub (passFilter, k) andalso not (isExcluded (j, k)) then
                                         (#step acc) (Vector.sub (evaledArgs, k))
                                       else ();
                                       feed (k + 1))
                                in
                                  feed lo;
                                  (#final acc) ()
                                end

                              fun runSwag {empty : 's,
                                           fromArgs : SqliteValue.value list -> 's,
                                           combine : 's * 's -> 's,
                                           toValue : 's -> SqliteValue.value} : unit =
                                let
                                  val front : ('s * 's) list ref = ref []
                                  val back : 's list ref = ref []
                                  val backAgg : 's ref = ref empty
                                  val curLo = ref 0
                                  val curHi = ref ~1
                                  fun clearQ () = (front := []; back := []; backAgg := empty)
                                  fun itemState (k : int) : 's =
                                    if Vector.sub (passFilter, k) then fromArgs (Vector.sub (evaledArgs, k))
                                    else empty
                                  fun pushBack (s : 's) =
                                    (back := s :: !back;
                                     backAgg := combine (!backAgg, s))
                                  fun popFront () =
                                    case !front of
                                      _ :: rest => front := rest
                                    | [] =>
                                        let
                                          fun xfer ([], _, acc) = acc
                                            | xfer (x :: xs, run, acc) =
                                                let val nxt = combine (x, run)
                                                in xfer (xs, nxt, (x, nxt) :: acc)
                                                end
                                          val moved = xfer (!back, empty, [])
                                        in
                                          back := [];
                                          backAgg := empty;
                                          case moved of
                                            _ :: rest => front := rest
                                          | [] => front := []
                                        end
                                  fun pushRange (a, b) =
                                    let fun lp k = if k > b then () else (pushBack (itemState k); lp (k + 1))
                                    in lp a
                                    end
                                  fun popN n = if n <= 0 then () else (popFront (); popN (n - 1))
                                  fun queryQ () : 's =
                                    case !front of
                                      [] => !backAgg
                                    | (_, fAgg) :: _ => combine (fAgg, !backAgg)
                                  fun loop j =
                                    if j >= m then ()
                                    else
                                      let
                                        val () = #progressCheck ctx ()
                                        val (lo, hi) = frameRangeFor j
                                        val () =
                                          if lo > hi then
                                            (clearQ (); curLo := lo; curHi := lo - 1)
                                          else if !curLo > !curHi then
                                            (clearQ (); pushRange (lo, hi); curLo := lo; curHi := hi)
                                          else if lo >= !curLo andalso hi >= !curHi then
                                            if lo > !curHi then
                                              (clearQ (); pushRange (lo, hi); curLo := lo; curHi := hi)
                                            else
                                              (pushRange (!curHi + 1, hi);
                                               popN (lo - !curLo);
                                               curLo := lo;
                                               curHi := hi)
                                          else
                                            (clearQ (); pushRange (lo, hi); curLo := lo; curHi := hi)
                                      in
                                        setRes (j, toValue (queryQ ()));
                                        loop (j + 1)
                                      end
                                in
                                  loop 0
                                end
                            in
                              if hasInverse then
                                let
                                  val invFn = Option.valOf (#inverse probeAcc)
                                  val valFn = Option.valOf (#value probeAcc)
                                  val active = Array.array (m, false)
                                  val prevLo = ref 0
                                  val prevHi = ref ~1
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
                                  fun updateRangeBounded (lo : int, hi : int, j : int) =
                                    let
                                      val pL = !prevLo
                                      val pH = !prevHi
                                      fun scanRange (a : int, b : int) =
                                        if a > b then ()
                                        else
                                          let
                                            val loC = Int.max (0, a)
                                            val hiC = Int.min (m - 1, b)
                                            fun lp k =
                                              if k > hiC then ()
                                              else
                                                let
                                                  val want =
                                                    k >= lo andalso k <= hi andalso
                                                    Vector.sub (passFilter, k) andalso
                                                    not (isExcluded (j, k))
                                                in
                                                  setActive (k, want);
                                                  lp (k + 1)
                                                end
                                          in
                                            lp loC
                                          end
                                    in
                                      if pL <= pH andalso lo <= hi then
                                        if pH < lo orelse hi < pL then
                                          (scanRange (pL, pH); scanRange (lo, hi))
                                        else
                                          scanRange (Int.min (pL, lo), Int.max (pH, hi))
                                      else if pL <= pH then
                                        scanRange (pL, pH)
                                      else if lo <= hi then
                                        scanRange (lo, hi)
                                      else ();
                                      prevLo := lo;
                                      prevHi := hi
                                    end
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
                                            updateRangeBounded (lo, hi, j)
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
                              else if isUnbStart then
                                let
                                  val accRef = ref probeAcc
                                  val curHi = ref ~1
                                  fun stepMono j =
                                    if j >= m then ()
                                    else
                                      let
                                        val () = #progressCheck ctx ()
                                        val (_, hiRaw) = frameRangeFor j
                                        val hi = Int.max (~1, hiRaw)
                                        val () =
                                          if hi < !curHi then
                                            let
                                              val fresh = makeBuiltinWindowAcc (ctx, #name wc, #star wc, nArgs, argColl)
                                              fun refeed k =
                                                if k > hi then ()
                                                else
                                                  (if Vector.sub (passFilter, k) then
                                                     (#step fresh) (Vector.sub (evaledArgs, k))
                                                   else ();
                                                   refeed (k + 1))
                                            in
                                              refeed 0;
                                              accRef := fresh;
                                              curHi := hi
                                            end
                                          else
                                            let
                                              val acc = !accRef
                                              fun adv k =
                                                if k > hi then ()
                                                else
                                                  (if Vector.sub (passFilter, k) then
                                                     (#step acc) (Vector.sub (evaledArgs, k))
                                                   else ();
                                                   adv (k + 1))
                                            in
                                              adv (!curHi + 1);
                                              curHi := hi
                                            end
                                        val acc = !accRef
                                        val valFn = Option.valOf (#value acc)
                                        val res = if j = m - 1 then (#final acc) () else valFn ()
                                      in
                                        setRes (j, res);
                                        stepMono (j + 1)
                                      end
                                in
                                  stepMono 0
                                end
                              else if canUseSwag then
                                if ln = "min" then
                                  runSwag
                                    {empty = NONE,
                                     fromArgs = fn vs =>
                                       (case vs of
                                          v :: _ =>
                                            let val vn = normVal v
                                            in if SqliteValue.isNull vn then NONE else SOME vn
                                            end
                                        | [] => NONE),
                                     combine = fn (a, b) =>
                                       (case (a, b) of
                                          (NONE, x) => x
                                        | (x, NONE) => x
                                        | (SOME va, SOME vb) =>
                                            if SqliteValue.compareWith argColl (vb, va) = LESS then SOME vb
                                            else SOME va),
                                     toValue = fn opt => Option.getOpt (opt, SqliteValue.Null)}
                                else if ln = "max" then
                                  runSwag
                                    {empty = NONE,
                                     fromArgs = fn vs =>
                                       (case vs of
                                          v :: _ =>
                                            let val vn = normVal v
                                            in if SqliteValue.isNull vn then NONE else SOME vn
                                            end
                                        | [] => NONE),
                                     combine = fn (a, b) =>
                                       (case (a, b) of
                                          (NONE, x) => x
                                        | (x, NONE) => x
                                        | (SOME va, SOME vb) =>
                                            if SqliteValue.compareWith argColl (vb, va) = GREATER then SOME vb
                                            else SOME va),
                                     toValue = fn opt => Option.getOpt (opt, SqliteValue.Null)}
                                else if ln = "total" then
                                  runSwag
                                    {empty = 0.0,
                                     fromArgs = fn vs =>
                                       (case vs of
                                          v :: _ =>
                                            (case normVal v of
                                               SqliteValue.Null => 0.0
                                             | vn =>
                                                 let val r = SqliteValue.toReal vn
                                                 in if Real.isNan r then 0.0 else r
                                                 end)
                                        | [] => 0.0),
                                     combine = fn (a, b) => a + b,
                                     toValue = fn s => SqliteValue.Real s}
                                else if ln = "sum" then
                                  let
                                    datatype sum_agg =
                                        SEmpty
                                      | SInt of Int64.int
                                      | SReal of real
                                      | SOverflow
                                    fun valToSum (v : SqliteValue.value) : sum_agg =
                                      case normVal v of
                                        SqliteValue.Null => SEmpty
                                      | SqliteValue.Int i => SInt i
                                      | SqliteValue.Real r => SReal r
                                      | other =>
                                          let val num = SqliteValue.applyAffinity (SqliteValue.AffinityNumeric, other)
                                          in
                                            case num of
                                              SqliteValue.Int i => SInt i
                                            | SqliteValue.Real r => SReal r
                                            | _ => SReal (SqliteValue.toReal other)
                                          end
                                    fun combineSum (a : sum_agg, b : sum_agg) : sum_agg =
                                      case (a, b) of
                                        (SEmpty, x) => x
                                      | (x, SEmpty) => x
                                      | (SOverflow, _) => SOverflow
                                      | (_, SOverflow) => SOverflow
                                      | (SInt x, SInt y) =>
                                          (SInt (Int64.+ (x, y)) handle Overflow => SOverflow)
                                      | (SInt x, SReal y) => SReal (Real.fromLargeInt (Int64.toLarge x) + y)
                                      | (SReal x, SInt y) => SReal (x + Real.fromLargeInt (Int64.toLarge y))
                                      | (SReal x, SReal y) => SReal (x + y)
                                    val front : (sum_agg * sum_agg) list ref = ref []
                                    val back : sum_agg list ref = ref []
                                    val backAgg : sum_agg ref = ref SEmpty
                                    val curLo = ref 0
                                    val curHi = ref ~1
                                    fun clearQ () = (front := []; back := []; backAgg := SEmpty)
                                    fun itemState k =
                                      if Vector.sub (passFilter, k) then
                                        (case Vector.sub (evaledArgs, k) of
                                           v :: _ => valToSum v
                                         | [] => SEmpty)
                                      else SEmpty
                                    fun pushBack s = (back := s :: !back; backAgg := combineSum (!backAgg, s))
                                    fun popFront () =
                                      case !front of
                                        _ :: rest => front := rest
                                      | [] =>
                                          let
                                            fun xfer ([], _, acc) = acc
                                              | xfer (x :: xs, run, acc) =
                                                  let val nxt = combineSum (x, run)
                                                  in xfer (xs, nxt, (x, nxt) :: acc)
                                                  end
                                            val moved = xfer (!back, SEmpty, [])
                                          in
                                            back := [];
                                            backAgg := SEmpty;
                                            case moved of _ :: rest => front := rest | [] => front := []
                                          end
                                    fun pushRange (a, b) =
                                      let fun lp k = if k > b then () else (pushBack (itemState k); lp (k + 1))
                                      in lp a
                                      end
                                    fun popN n = if n <= 0 then () else (popFront (); popN (n - 1))
                                    fun queryQ () =
                                      case !front of
                                        [] => !backAgg
                                      | (_, fAgg) :: _ => combineSum (fAgg, !backAgg)
                                    fun loop j =
                                      if j >= m then ()
                                      else
                                        let
                                          val () = #progressCheck ctx ()
                                          val (lo, hi) = frameRangeFor j
                                          val () =
                                            if lo > hi then
                                              (clearQ (); curLo := lo; curHi := lo - 1)
                                            else if !curLo > !curHi then
                                              (clearQ (); pushRange (lo, hi); curLo := lo; curHi := hi)
                                            else if lo >= !curLo andalso hi >= !curHi then
                                              if lo > !curHi then
                                                (clearQ (); pushRange (lo, hi); curLo := lo; curHi := hi)
                                              else
                                                (pushRange (!curHi + 1, hi);
                                                 popN (lo - !curLo);
                                                 curLo := lo;
                                                 curHi := hi)
                                            else
                                              (clearQ (); pushRange (lo, hi); curLo := lo; curHi := hi)
                                          val res =
                                            case queryQ () of
                                              SEmpty => SqliteValue.Null
                                            | SInt i => SqliteValue.Int i
                                            | SReal r => if Real.isNan r then SqliteValue.Null else SqliteValue.Real r
                                            | SOverflow => evalSingleRowFallback (j, lo, hi)
                                        in
                                          setRes (j, res);
                                          loop (j + 1)
                                        end
                                  in
                                    loop 0
                                  end
                                else (* avg *)
                                  runSwag
                                    {empty = (0 : Int64.int, 0.0),
                                     fromArgs = fn vs =>
                                       (case vs of
                                          v :: _ =>
                                            (case normVal v of
                                               SqliteValue.Null => (0 : Int64.int, 0.0)
                                             | vn =>
                                                 let val r = SqliteValue.toReal vn
                                                 in if Real.isNan r then (0 : Int64.int, 0.0) else (1 : Int64.int, r)
                                                 end)
                                        | [] => (0 : Int64.int, 0.0)),
                                     combine = fn ((c1, s1), (c2, s2)) => (Int64.+ (c1, c2), s1 + s2),
                                     toValue = fn (c, s) =>
                                       if c = 0 then SqliteValue.Null
                                       else SqliteValue.Real (s / Real.fromLargeInt (Int64.toLarge c))}
                              else
                                let
                                  fun stepPerRow j =
                                    if j >= m then ()
                                    else
                                      let
                                        val () = #progressCheck ctx ()
                                        val (lo, hi) = frameRangeFor j
                                      in
                                        setRes (j, evalSingleRowFallback (j, lo, hi));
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
